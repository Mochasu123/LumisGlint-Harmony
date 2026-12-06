import { common, UIExtensionContentSession } from '@kit.AbilityKit';
import { systemShare } from '@kit.ShareKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AwemeWork } from '../model/DouyinModels';
import { DouyinWebBridge } from '../service/DouyinWebBridge';
import { MediaDownloadService } from '../service/MediaDownloadService';
import { StorageService } from '../service/StorageService';
import {
  extractUrlsFromText,
  isShortUrl,
  parseDouyinUrl,
  resolveShortUrl,
} from '../utils/UrlParser';
import { gridCoverUrl } from '../utils/MediaUrls';

const LOG_DOMAIN = 0x0000;
const LOG_TAG = 'ShareReceiver';
const APP_BUNDLE_NAME = 'com.mochasu.douyindownloader';
const REPARSE_REUSE_MS = 6 * 60 * 60 * 1000;

type SharePhase = 'parsing' | 'success' | 'error';

@Entry
@Component
struct ShareReceiver {
  private bridge: DouyinWebBridge = DouyinWebBridge.getInstance();
  private storage: StorageService = StorageService.getInstance();
  private downloader: MediaDownloadService = MediaDownloadService.getInstance();
  private session: UIExtensionContentSession | undefined = undefined;
  private dismissTimerId: number = -1;
  private finishedOrClosed: boolean = false;
  private runSeq: number = 0;

  @State isDarkMode: boolean = false;
  @State sharedText: string = '';
  @State phase: SharePhase = 'parsing';
  @State stageText: string = '正在识别分享链接…';
  @State urlPreview: string = '';
  @State errorMessage: string = '';
  @State suggestSettings: boolean = false;
  @State captchaOverlayVisible: boolean = false;
  @State parsedCount: number = 0;
  @State alreadyExisted: boolean = false;
  @State previewWork: AwemeWork | null = null;
  @State previewCoverSrc: string = '';

  aboutToAppear(): void {
    const ctx = this.getUIContext().getHostContext() as common.UIExtensionContext;
    this.storage.init(ctx.filesDir);

    const ls = this.getUIContext().getSharedLocalStorage();
    if (ls) {
      this.session = ls.get<UIExtensionContentSession>('shareSession');
      this.sharedText = ls.get<string>('sharedText') ?? '';
      this.isDarkMode = ls.get<boolean>('isDarkMode') ?? false;
    }

    this.bridge.setCaptchaListener((visible: boolean) => {
      this.captchaOverlayVisible = visible;
    });

    void this.runAutoParse();
  }

  aboutToDisappear(): void {
    this.finishedOrClosed = true;
    this.runSeq += 1;
    if (this.dismissTimerId >= 0) {
      clearTimeout(this.dismissTimerId);
      this.dismissTimerId = -1;
    }
    this.bridge.cancelActiveCaptcha();
    this.bridge.markDetached();
  }

  onBackPress(): boolean {
    if (this.captchaOverlayVisible) {
      this.bridge.cancelActiveCaptcha();
      return true;
    }
    this.closePanel(true);
    return true;
  }

  /**
   * Close the Share detail page. Passing `dismissAll=true` sends
   * `ShareAbilityResultCode.CLOSE` so HarmonyOS dismisses the entire system share
   * sheet and returns straight to Douyin instead of popping back to the share menu.
   */
  private closePanel(dismissAll: boolean = true): void {
    if (this.finishedOrClosed) {
      return;
    }
    this.finishedOrClosed = true;
    if (this.dismissTimerId >= 0) {
      clearTimeout(this.dismissTimerId);
      this.dismissTimerId = -1;
    }
    if (this.session) {
      const code = dismissAll
        ? systemShare.ShareAbilityResultCode.CLOSE
        : systemShare.ShareAbilityResultCode.BACK;
      this.session.terminateSelfWithResult({ resultCode: code }).catch((err: Object) => {
        hilog.warn(LOG_DOMAIN, LOG_TAG, 'terminateSelfWithResult failed: %{public}s', String(err));
        try {
          if (this.session) {
            void this.session.terminateSelf();
          }
        } catch {
          // ignore
        }
      });
    }
  }

  private deferToMainApp(): void {
    if (this.sharedText.trim().length > 0) {
      this.storage.appendPendingShareText(this.sharedText);
    }
    this.closePanel();
  }

  private async openMainApp(forwardLink: boolean): Promise<void> {
    if (forwardLink && this.sharedText.trim().length > 0) {
      this.storage.appendPendingShareText(this.sharedText);
    }
    try {
      const ctx = this.getUIContext().getHostContext() as common.UIExtensionContext;
      await ctx.startAbility({
        bundleName: APP_BUNDLE_NAME,
        abilityName: 'EntryAbility',
        parameters: {
          fromSharePanel: true,
          openTab: this.suggestSettings ? 3 : 0,
          shareErrorMsg: this.errorMessage,
        },
      });
    } catch (err) {
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'startAbility EntryAbility failed: %{public}s', String(err));
    }
    this.closePanel();
  }

  private findReusableExisting(awemeId: string, existing: AwemeWork[]): AwemeWork | null {
    for (let i = 0; i < existing.length; i++) {
      const w = existing[i];
      if (w.awemeId === awemeId) {
        if (w.downloaded || (Date.now() - w.parsedAt) < REPARSE_REUSE_MS) {
          const full = this.storage.hydrateWorkDetail(w);
          if (full.assets.length > 0) {
            return full;
          }
        }
        return null;
      }
    }
    return null;
  }

  private isCookieRelatedError(msg: string): boolean {
    const low = msg.toLowerCase();
    return (
      low.indexOf('cookie') >= 0 ||
      low.indexOf('登录') >= 0 ||
      low.indexOf('失效') >= 0 ||
      low.indexOf('未配置') >= 0 ||
      low.indexOf('403') >= 0 ||
      low.indexOf('风控') >= 0
    );
  }

  private async runAutoParse(): Promise<void> {
    this.runSeq += 1;
    const seq = this.runSeq;
    this.phase = 'parsing';
    this.errorMessage = '';
    this.suggestSettings = false;
    this.parsedCount = 0;
    this.alreadyExisted = false;
    this.previewWork = null;
    this.previewCoverSrc = '';
    this.stageText = '正在识别分享链接…';

    const urls = extractUrlsFromText(this.sharedText);
    if (urls.length === 0) {
      this.phase = 'error';
      this.errorMessage = '未识别到有效的抖音作品、合集或主页链接';
      return;
    }
    this.urlPreview = urls[0];

    const prefs = this.storage.loadPreferences();
    const existingList = this.storage.loadWorkspaceWorks();
    const collected: AwemeWork[] = [];
    let reusedCount = 0;
    let lastErr = '';

    try {
      for (let i = 0; i < urls.length; i++) {
        if (seq !== this.runSeq || this.finishedOrClosed) {
          return;
        }
        const rawUrl = urls[i];
        this.stageText = urls.length > 1
          ? `正在解析链接 (${i + 1}/${urls.length})…`
          : '正在解析短链与作品信息…';
        const resolved = isShortUrl(rawUrl) ? await resolveShortUrl(rawUrl) : rawUrl;
        if (seq !== this.runSeq || this.finishedOrClosed) {
          return;
        }
        const parsed = parseDouyinUrl(rawUrl, resolved);
        if ((parsed.linkType === 'video' || parsed.linkType === 'gallery') && parsed.awemeId) {
          const existing = this.findReusableExisting(parsed.awemeId, existingList);
          if (existing !== null) {
            collected.push(existing);
            reusedCount += 1;
            continue;
          }
          this.stageText = '正在连接抖音获取高清媒体…';
          const outcome = await this.bridge.getAwemeDetailDetailed(parsed.awemeId);
          if (outcome.work) {
            collected.push(outcome.work);
          } else {
            lastErr = outcome.errorMsg || '作品信息获取失败';
          }
        } else if (parsed.linkType === 'user' && parsed.secUid) {
          this.stageText = '正在获取博主作品列表…';
          const list = await this.bridge.getUserPosts(parsed.secUid, prefs.creatorMaxItems);
          if (list.length > 0) {
            for (let k = 0; k < list.length; k++) {
              collected.push(list[k]);
            }
          } else {
            lastErr = '未能获取到该博主作品列表';
          }
        } else if (parsed.linkType === 'collection' && parsed.mixId) {
          this.stageText = '正在获取合集作品列表…';
          const list = await this.bridge.getMixAwemes(parsed.mixId, prefs.creatorMaxItems);
          if (list.length > 0) {
            for (let k = 0; k < list.length; k++) {
              collected.push(list[k]);
            }
          } else {
            lastErr = '未能获取到该合集作品列表';
          }
        } else {
          lastErr = `暂不支持的链接格式（${resolved.slice(0, 60)}）`;
        }
      }

      if (seq !== this.runSeq || this.finishedOrClosed) {
        return;
      }

      if (collected.length === 0) {
        const hasCookie = this.storage.loadSavedCookies().trim().length > 0;
        this.phase = 'error';
        this.errorMessage = lastErr || (hasCookie ? '解析失败，请稍后重试或前往拾光影查看' : '尚未配置 Cookie，请前往拾光影设置后重试');
        this.suggestSettings = !hasCookie || this.isCookieRelatedError(this.errorMessage);
        return;
      }

      this.stageText = '正在写入拾光影画廊…';
      // Cache cover locally for the first few works so the gallery grid shows them offline immediately.
      const coverCap = Math.min(collected.length, 3);
      for (let i = 0; i < coverCap; i++) {
        if (!collected[i].localCoverPath) {
          try {
            await this.downloader.cacheWorkCoverLocally(collected[i], this.storage.getCoversRoot());
          } catch {
            // non-fatal: main app will backfill cover later
          }
        }
      }

      this.storage.mergeUpsertWorksSync(collected);
      if (prefs.autoCacheLocal) {
        const needCacheIds: string[] = [];
        for (let i = 0; i < collected.length; i++) {
          if (!collected[i].downloaded && collected[i].awemeId) {
            needCacheIds.push(collected[i].awemeId);
          }
        }
        if (needCacheIds.length > 0) {
          this.storage.appendPendingCacheIds(needCacheIds);
        }
      }

      this.parsedCount = collected.length;
      this.alreadyExisted = reusedCount > 0 && reusedCount === collected.length;
      this.previewWork = collected[0];
      this.previewCoverSrc = gridCoverUrl(collected[0]);
      this.phase = 'success';
      hilog.info(LOG_DOMAIN, LOG_TAG, 'share auto-parse succeeded count=%{public}d', collected.length);

      this.dismissTimerId = setTimeout(() => {
        this.dismissTimerId = -1;
        this.closePanel(true);
      }, 500);
    } catch (err) {
      if (seq !== this.runSeq || this.finishedOrClosed) {
        return;
      }
      this.phase = 'error';
      this.errorMessage = `解析异常：${String(err)}`;
      this.suggestSettings = this.isCookieRelatedError(this.errorMessage);
    }
  }

  private cardBg(): string {
    return this.isDarkMode ? '#1E2026' : '#FFFFFF';
  }

  private pillBg(): string {
    return this.isDarkMode ? '#2A2D36' : '#EBECEF';
  }

  private fgPrimary(): string {
    return this.isDarkMode ? '#F5F5F7' : '#111827';
  }

  private fgSecondary(): string {
    return this.isDarkMode ? '#9CA3AF' : '#6B7280';
  }

  private workBadgeText(work: AwemeWork): string {
    if (work.mediaType === 'video') {
      return work.durationText ? `视频 · ${work.durationText}` : '视频';
    }
    const count = work.assets.length > 0 ? work.assets.length : work.assetCount;
    if (work.isLivePhoto) {
      return count > 1 ? `实况 ${count}P` : '实况';
    }
    return count > 1 ? `图文 ${count}P` : '图片';
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      // Hidden ArkWeb signing engine — kept compact (220vp) when invisible so it never
      // forces the host sheet taller; expands full height only if interactive captcha triggers.
      Column() {
        if (this.captchaOverlayVisible) {
          Row({ space: 8 }) {
            Column({ space: 2 }) {
              Text('抖音安全验证')
                .fontSize(15)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.fgPrimary())
              Text('完成验证后自动入库并返回抖音')
                .fontSize(12)
                .fontColor(this.fgSecondary())
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)

            Button('去拾光影')
              .height(32)
              .fontSize(12)
              .fontColor('#0A59F7')
              .backgroundColor(this.pillBg())
              .borderRadius(16)
              .padding({ left: 12, right: 12 })
              .onClick(() => {
                this.bridge.cancelActiveCaptcha();
                void this.openMainApp(true);
              })

            Button('取消')
              .height(32)
              .fontSize(12)
              .fontColor(this.fgSecondary())
              .backgroundColor(this.pillBg())
              .borderRadius(16)
              .padding({ left: 12, right: 12 })
              .onClick(() => {
                this.bridge.cancelActiveCaptcha();
                this.closePanel(true);
              })
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 14, bottom: 10 })
          .backgroundColor(this.cardBg())
        }

        Web({ src: 'about:blank', controller: this.bridge.webController })
          .width('100%')
          .layoutWeight(1)
          .enabled(this.captchaOverlayVisible)
          .hitTestBehavior(this.captchaOverlayVisible ? HitTestMode.Default : HitTestMode.None)
          .javaScriptAccess(true)
          .domStorageAccess(true)
          .fileAccess(false)
          .allowDrop(null)
          .mixedMode(MixedMode.All)
          .mediaPlayGestureAccess(true)
          .onLoadIntercept((event: OnLoadInterceptEvent): boolean => {
            try {
              const reqUrl = event && event.data ? event.data.getRequestUrl() : '';
              if (reqUrl && (reqUrl.startsWith('file://') || reqUrl.startsWith('data:'))) {
                return true;
              }
            } catch {
              // ignore
            }
            return false;
          })
          .onInterceptRequest((event: OnInterceptRequestEvent): WebResourceResponse | null => {
            if (this.captchaOverlayVisible) {
              return null;
            }
            try {
              const reqUrl = event && event.request ? event.request.getRequestUrl().toLowerCase() : '';
              if (
                reqUrl.indexOf('douyinvod.com') >= 0 ||
                reqUrl.indexOf('bytevcloud.com') >= 0 ||
                reqUrl.indexOf('.mp4') >= 0 ||
                reqUrl.indexOf('.m4s') >= 0 ||
                reqUrl.indexOf('.flv') >= 0
              ) {
                const blocked = new WebResourceResponse();
                blocked.setResponseData('');
                blocked.setResponseEncoding('utf-8');
                blocked.setResponseMimeType('text/plain');
                blocked.setResponseCode(204);
                blocked.setReasonMessage('Blocked');
                blocked.setResponseIsReady(true);
                return blocked;
              }
            } catch {
              // ignore
            }
            return null;
          })
          .javaScriptProxy({
            object: this.bridge.jsProxyTarget,
            name: '__dyNativeBridge',
            methodList: ['onFetchStage', 'onFetchReady', 'onCaptchaState', 'onFetchChunk'],
            controller: this.bridge.webController,
          })
          .onControllerAttached(() => {
            this.bridge.onControllerAttached(this.storage.loadSavedCookies());
          })
          .onPageBegin((event: OnPageBeginEvent) => {
            if (event && event.url) {
              this.bridge.onPageStarted(event.url);
            }
          })
          .onPageEnd((event: OnPageEndEvent) => {
            if (event && event.url) {
              this.bridge.onPageFinished(event.url);
            }
          })
          .onConsole((event: OnConsoleEvent): boolean => {
            if (event && event.message) {
              this.bridge.logWebConsole(
                Number(event.message.getMessageLevel()),
                event.message.getMessage()
              );
            }
            return false;
          })
      }
      .width('100%')
      .height(this.captchaOverlayVisible ? '100%' : 220)
      .backgroundColor(this.captchaOverlayVisible ? this.cardBg() : Color.Transparent)
      .opacity(this.captchaOverlayVisible ? 1 : 0)
      .zIndex(this.captchaOverlayVisible ? 50 : 0)
      .enabled(this.captchaOverlayVisible)
      .hitTestBehavior(this.captchaOverlayVisible ? HitTestMode.Default : HitTestMode.None)

      // Foreground Compact Share Status Panel (auto-height, inherits system sheet surface seamlessly)
      Column({ space: 14 }) {
        // Header Row
        Row({ space: 10 }) {
          Image($r('app.media.startIcon'))
            .width(30)
            .height(30)
            .borderRadius(8)
            .objectFit(ImageFit.Cover)
            .draggable(false)

          Column({ space: 1 }) {
            Text('拾光影')
              .fontSize(16)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.fgPrimary())
            Text(
              this.phase === 'parsing'
                ? '正在后台静默入库，完成后自动返回'
                : (this.phase === 'success' ? '已收入本地画廊' : '后台解析未完成')
            )
              .fontSize(12)
              .fontColor(this.fgSecondary())
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)

          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.xmark'))
              .fontSize(14)
              .fontColor([this.fgPrimary()])
          }
          .width(32)
          .height(32)
          .backgroundColor(this.pillBg())
          .onClick(() => {
            this.closePanel(true);
          })
        }
        .width('100%')

        // Main Status Card Body
        if (this.phase === 'parsing') {
          Column({ space: 12 }) {
            Row({ space: 12 }) {
              LoadingProgress()
                .width(26)
                .height(26)
                .color('#0A59F7')

              Column({ space: 4 }) {
                Text(this.stageText)
                  .fontSize(15)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.fgPrimary())
                if (this.urlPreview) {
                  Text(this.urlPreview)
                    .fontSize(12)
                    .fontColor(this.fgSecondary())
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                }
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
            }
            .width('100%')
            .padding(16)
            .backgroundColor(this.cardBg())
            .borderRadius(16)

            Row({ space: 10 }) {
              Button('稍后在应用内解析')
                .layoutWeight(1)
                .height(40)
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.fgPrimary())
                .backgroundColor(this.pillBg())
                .borderRadius(20)
                .onClick(() => {
                  this.deferToMainApp();
                })

              Button('取消')
                .height(40)
                .fontSize(13)
                .fontColor(this.fgSecondary())
                .backgroundColor(this.pillBg())
                .borderRadius(20)
                .padding({ left: 18, right: 18 })
                .onClick(() => {
                  this.closePanel(true);
                })
            }
            .width('100%')
          }
          .width('100%')
        } else if (this.phase === 'success') {
          Column({ space: 12 }) {
            Row({ space: 12 }) {
              if (this.previewCoverSrc) {
                Image(this.previewCoverSrc)
                  .width(48)
                  .height(62)
                  .borderRadius(10)
                  .objectFit(ImageFit.Cover)
                  .draggable(false)
              } else {
                Column() {
                  SymbolGlyph($r('sys.symbol.checkmark_circle_fill'))
                    .fontSize(26)
                    .fontColor(['#10B981'])
                }
                .width(48)
                .height(48)
                .justifyContent(FlexAlign.Center)
              }

              Column({ space: 4 }) {
                Row({ space: 6 }) {
                  SymbolGlyph($r('sys.symbol.checkmark_circle_fill'))
                    .fontSize(16)
                    .fontColor(['#10B981'])
                  Text(
                    this.alreadyExisted
                      ? '已在画廊中，已置顶'
                      : (this.parsedCount > 1 ? `已收入 ${this.parsedCount} 个作品` : '已收入拾光影画廊')
                  )
                    .fontSize(15)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(this.fgPrimary())
                }

                if (this.previewWork !== null) {
                  Text(this.previewWork.title || `@${this.previewWork.authorName || '抖音作品'}`)
                    .fontSize(12)
                    .fontColor(this.fgSecondary())
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  Text(`${this.workBadgeText(this.previewWork)} · 打开拾光影后自动离线缓存`)
                    .fontSize(11)
                    .fontColor(this.fgSecondary())
                    .maxLines(1)
                }
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
            }
            .width('100%')
            .padding(14)
            .backgroundColor(this.cardBg())
            .borderRadius(16)
          }
          .width('100%')
        } else {
          // Error state: stays visible with explicit guidance & one-tap jump to main app
          Column({ space: 12 }) {
            Row({ space: 12 }) {
              SymbolGlyph($r('sys.symbol.exclamationmark_triangle_fill'))
                .fontSize(26)
                .fontColor(['#F59E0B'])

              Column({ space: 4 }) {
                Text('解析失败')
                  .fontSize(15)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.fgPrimary())
                Text(this.errorMessage || '请前往拾光影查看 Cookie 状态或手动解析')
                  .fontSize(13)
                  .lineHeight(19)
                  .fontColor(this.fgSecondary())
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
            }
            .width('100%')
            .padding(16)
            .backgroundColor(this.cardBg())
            .borderRadius(16)

            Row({ space: 10 }) {
              Button('重试')
                .height(42)
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.fgPrimary())
                .backgroundColor(this.pillBg())
                .borderRadius(21)
                .padding({ left: 22, right: 22 })
                .onClick(() => {
                  void this.runAutoParse();
                })

              Button(this.suggestSettings ? '前往拾光影检查设置' : '前往拾光影查看')
                .layoutWeight(1)
                .height(42)
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor(Color.White)
                .backgroundColor('#0A59F7')
                .borderRadius(21)
                .onClick(() => {
                  void this.openMainApp(!this.suggestSettings);
                })
            }
            .width('100%')
          }
          .width('100%')
        }
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 16, bottom: 20 })
      .backgroundColor(Color.Transparent)
      .zIndex(10)
    }
    .width('100%')
    .constraintSize({ minHeight: this.captchaOverlayVisible ? '100%' : 0 })
    .backgroundColor(Color.Transparent)
  }
}
