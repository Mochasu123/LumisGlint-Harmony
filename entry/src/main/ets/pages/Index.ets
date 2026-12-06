import { common, ConfigurationConstant } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { SymbolGlyphModifier, uiMaterial, window } from '@kit.ArkUI';
import { HdsTabs, HdsTabsController, hdsMaterial } from '@kit.UIDesignKit';
import app from '@system.app';
import {
  AccountStatus,
  AppPreferences,
  AuthorProfile,
  AwemeWork,
  CommentImageItem,
  CommentItem,
  CommentsLoadResult,
  DownloadHistoryRecord,
  MediaAssetItem,
  ThemeMode,
  ToastKind,
  WorkSortMode,
} from '../model/DouyinModels';
import { DouyinWebBridge } from '../service/DouyinWebBridge';
import { MediaDownloadService } from '../service/MediaDownloadService';
import { StorageService } from '../service/StorageService';
import {
  extractUrlsFromText,
  isShortUrl,
  parseDouyinUrl,
  resolveShortUrl,
} from '../utils/UrlParser';
import { ParseView } from '../components/ParseView';
import { DouyinFeedView } from '../components/DouyinFeedView';
import { CommentImageLightbox, CommentsView } from '../components/CommentsView';
import { HistoryView } from '../components/HistoryView';
import { SettingsView } from '../components/SettingsView';
import { MediaViewerSheet } from '../components/MediaViewerSheet';
import { AuthorProfileSheet } from '../components/AuthorProfileSheet';
import { PaperAmbientBackdrop } from '../components/SpringPaperEffects';
import {
  PAPER_BG_BASE,
  PAPER_DOCK_MASK,
  SPRING_SPLASH_REVEAL,
  springModalTransition,
  springSheetSlideUpTransition,
  springToastTransition,
} from '../utils/ThemeAndSpring';

const COOKIE_REVERIFY_INTERVAL_MS = 15 * 24 * 60 * 60 * 1000;
/** Pixel size of resources/base/media/startIcon.png (the system start window centers it 1:1). */
const START_ICON_PX = 288;
/** Re-pasting a work parsed within this window reuses the cached detail instead of refetching. */
const REPARSE_REUSE_MS = 6 * 60 * 60 * 1000;
const PARSE_CONCURRENCY = 3;

class ParseOneResult {
  works: AwemeWork[] = [];
  reused: number = 0;
  errorMsg: string = '';
}

@Entry
@Component
struct Index {
  private bridge: DouyinWebBridge = DouyinWebBridge.getInstance();
  private storage: StorageService = StorageService.getInstance();
  private downloader: MediaDownloadService = MediaDownloadService.getInstance();

  private tabsController: HdsTabsController = new HdsTabsController();
  private parseGridScroller: Scroller = new Scroller();
  private commentsListScroller: Scroller = new Scroller();
  private historyListScroller: Scroller = new Scroller();
  private settingsScroller: Scroller = new Scroller();

  @StorageProp('topSafeHeight') topSafeHeight: number = 38;
  @StorageProp('bottomSafeHeight') bottomSafeHeight: number = 24;
  @StorageProp('isDarkMode') @Watch('onDarkModeChanged') isDarkMode: boolean = false;
  @StorageProp('paperThemeActive') paperTheme: boolean = false;
  @StorageProp('pendingSharedTick') @Watch('onPendingShareChanged') pendingSharedTick: number = 0;
  @State tabMaterialType: hdsMaterial.MaterialType = hdsMaterial.MaterialType.ADAPTIVE;
  @State tabMaterialLevel: hdsMaterial.MaterialLevel = hdsMaterial.MaterialLevel.ADAPTIVE;

  @State currentTabIndex: number = 0;
  @State works: AwemeWork[] = [];
  @State parsing: boolean = false;
  @State parseStatusMsg: string = '';
  @State parseSuccessTick: number = 0;
  @State downloadingId: string = '';

  @State viewerWork: AwemeWork | null = null;
  @State viewerBusyGallery: boolean = false;
  @State viewerBusyExportMusic: boolean = false;
  @State commentBusyGallery: boolean = false;
  @State gallerySaveTick: number = 0;

  @State authorSheetVisible: boolean = false;
  @State authorProfile: AuthorProfile | null = null;
  @State authorFallbackName: string = '';
  @State authorFallbackAvatar: string = '';
  @State authorTargetSecUid: string = '';
  @State authorWorks: AwemeWork[] = [];
  @State authorLoading: boolean = false;
  @State authorNextCursor: number = 0;
  @State authorHasMore: boolean = false;
  @State authorErrorMsg: string = '';

  @State commentTargetId: string = '';
  @State commentsList: CommentItem[] = [];
  @State commentImages: CommentImageItem[] = [];
  @State commentVoiceCount: number = 0;
  @State commentsLoading: boolean = false;
  @State loadingReplyCid: string = '';
  @State commentsWarning: string = '';
  private commentsCache: Map<string, CommentsLoadResult> = new Map();

  @State historyRecords: DownloadHistoryRecord[] = [];
  @State accountStatus: AccountStatus = new AccountStatus();
  @State checkingAccount: boolean = false;
  @State savedCookiePreview: string = '';
  @State preferences: AppPreferences = new AppPreferences();

  @State toastText: string = '';
  @State toastKind: ToastKind = 'info';
  @State captchaOverlayVisible: boolean = false;
  @State commentPreviewImage: CommentImageItem | null = null;
  @State splashVisible: boolean = true;
  @State splashExiting: boolean = false;
  @State bridgeMounted: boolean = false;
  @State clipboardCheckTick: number = 0;
  @State backgroundCaching: boolean = false;
  @State galleryFeedMode: boolean = false;
  @State galleryFeedFilterIdx: number = 0;
  @State galleryFeedSortMode: WorkSortMode = 'parsed';
  @State pageForeground: boolean = true;
  private cacheDir: string = '';
  private toastTimerId: number = -1;
  private splashIconVp: number = 88;
  private bgCacheQueue: AwemeWork[] = [];
  private bgCacheQueuedIds: Set<string> = new Set();
  private bgCacheRunning: boolean = false;

  aboutToAppear(): void {
    try {
      // Image memory cache is OFF by default (count 0): every viewer open / swipe back
      // re-decoded from disk. Keep decoded covers & slides around.
      app.setImageCacheCount(240);
      app.setImageRawDataCacheSize(96 * 1024 * 1024);
      app.setImageFileCacheSize(512 * 1024 * 1024);
    } catch (_e) {
      // ignore on unsupported platforms
    }
    try {
      this.splashIconVp = this.getUIContext().px2vp(START_ICON_PX);
    } catch (_e) {
      this.splashIconVp = 88;
    }
    try {
      const materialTypes: Array<hdsMaterial.MaterialType> = hdsMaterial.getSystemMaterialTypes();
      if (materialTypes.indexOf(hdsMaterial.MaterialType.IMMERSIVE) >= 0) {
        this.tabMaterialType = hdsMaterial.MaterialType.IMMERSIVE;
        this.tabMaterialLevel = hdsMaterial.MaterialLevel.ADAPTIVE;
      } else {
        this.tabMaterialType = hdsMaterial.MaterialType.ADAPTIVE;
        this.tabMaterialLevel = hdsMaterial.MaterialLevel.SMOOTH;
      }
    } catch (_err) {
      this.tabMaterialType = hdsMaterial.MaterialType.ADAPTIVE;
      this.tabMaterialLevel = hdsMaterial.MaterialLevel.ADAPTIVE;
    }
    this.tabsController.bindScroller(0, this.parseGridScroller);
    this.tabsController.bindScroller(1, this.commentsListScroller);
    this.tabsController.bindScroller(2, this.historyListScroller);
    this.tabsController.bindScroller(3, this.settingsScroller);

    const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
    this.cacheDir = ctx.cacheDir;
    this.storage.init(ctx.filesDir);
    this.works = this.storage.loadWorkspaceWorks();
    this.preferences = this.storage.loadPreferences();
    this.syncPaperThemeStorage();
    this.applyThemeMode(this.preferences.themeMode);
    this.savedCookiePreview = this.storage.loadSavedCookies();
    this.bridge.setCaptchaListener((visible: boolean) => {
      this.captchaOverlayVisible = visible;
    });
    const cached = this.storage.loadCachedAccountStatus();
    let needsVerify = false;
    if (this.savedCookiePreview.length === 0) {
      this.accountStatus = new AccountStatus();
    } else if (
      cached !== null &&
      cached.verified &&
      cached.verifiedAt > 0 &&
      (Date.now() - cached.verifiedAt) < COOKIE_REVERIFY_INTERVAL_MS
    ) {
      this.accountStatus = cached;
    } else {
      if (cached !== null) {
        this.accountStatus = cached;
      }
      needsVerify = true;
    }

    // First frame first: everything below is not needed to paint the gallery.
    setTimeout(() => {
      this.startSplashExit();
    }, 32);
    setTimeout(() => {
      // History tab is off-screen at launch; its JSON parse + per-file access() checks
      // no longer block the first frame.
      this.historyRecords = this.storage.loadHistory(true);
      if (needsVerify) {
        void this.refreshAccountStatus(false);
      }
      // Gently backfill permanent local covers so the gallery never relies on expiring CDN links.
      setTimeout(() => {
        this.syncCrossProcessShareQueues();
        void this.backfillLocalCovers();
      }, 900);
    }, 900);
  }

  /** Fade + gently scale the in-app splash (identical to the system start window) into the gallery. */
  private startSplashExit(): void {
    if (this.splashExiting) {
      return;
    }
    this.getUIContext().animateTo({
      curve: SPRING_SPLASH_REVEAL,
      onFinish: () => {
        this.splashVisible = false;
        // Mount the hidden ArkWeb bridge only after the reveal animation: creating the
        // Web engine costs ~150-250ms of UI thread time and would stutter the splash.
        this.bridgeMounted = true;
        setTimeout(() => {
          try {
            this.tabsController.preloadItems([1, 2, 3]);
          } catch (_e) {
          }
        }, 1200);
      },
    }, () => {
      this.splashExiting = true;
    });
  }

  aboutToDisappear(): void {
    this.tabsController.unbindScroller(this.parseGridScroller);
    this.tabsController.unbindScroller(this.commentsListScroller);
    this.tabsController.unbindScroller(this.historyListScroller);
    this.tabsController.unbindScroller(this.settingsScroller);
  }

  onPageShow(): void {
    this.pageForeground = true;
    // Returning from Douyin after "复制链接" or ShareExtensionAbility:
    // sync any works written by `:share` and light up the paste button if a URL is waiting.
    this.clipboardCheckTick += 1;
    this.syncCrossProcessShareQueues();
    this.consumePendingShare();
  }

  onPageHide(): void {
    this.pageForeground = false;
  }

  onPendingShareChanged(): void {
    this.syncCrossProcessShareQueues();
    this.consumePendingShare();
  }

  private syncCrossProcessShareQueues(): void {
    const dirty = this.storage.consumeShareDirtyToken();
    if (dirty) {
      this.works = this.storage.loadWorkspaceWorks();
      this.parseSuccessTick += 1;
    }

    const pendingCacheIds = this.storage.consumePendingCacheIds();
    if (pendingCacheIds.length > 0 && this.preferences.autoCacheLocal) {
      const idSet: Set<string> = new Set(pendingCacheIds);
      const targets: AwemeWork[] = [];
      for (let i = 0; i < this.works.length; i++) {
        const w = this.works[i];
        if (idSet.has(w.awemeId) && !w.downloaded) {
          targets.push(w);
        }
      }
      if (targets.length > 0) {
        this.enqueueBackgroundCache(targets, false);
      }
    }

    const pendingTexts = this.storage.consumePendingShareTexts();
    if (pendingTexts.length > 0) {
      if (!this.bridgeMounted) {
        this.bridgeMounted = true;
      }
      this.viewerWork = null;
      this.authorSheetVisible = false;
      this.tabsController.changeIndex(0);
      this.currentTabIndex = 0;
      void this.handleParseLinks(pendingTexts.join('\n'), false);
    }
  }

  private consumePendingShare(): void {
    const openTab = AppStorage.get<number>('pendingShareOpenTab') ?? -1;
    if (openTab >= 0) {
      AppStorage.setOrCreate('pendingShareOpenTab', -1);
      this.viewerWork = null;
      this.authorSheetVisible = false;
      this.setGalleryFeedMode(false);
      this.tabsController.changeIndex(openTab);
      this.currentTabIndex = openTab;
    }

    const shareErr = AppStorage.get<string>('pendingShareErrorMsg') || '';
    if (shareErr.trim().length > 0) {
      AppStorage.setOrCreate('pendingShareErrorMsg', '');
      this.showToast('warning', shareErr.trim());
    }

    const shared = AppStorage.get<string>('pendingSharedText') || '';
    if (!shared || !shared.trim()) {
      return;
    }
    AppStorage.setOrCreate('pendingSharedText', '');
    if (!this.bridgeMounted) {
      this.bridgeMounted = true;
    }
    this.viewerWork = null;
    this.authorSheetVisible = false;
    this.setGalleryFeedMode(false);
    this.tabsController.changeIndex(0);
    this.currentTabIndex = 0;
    void this.handleParseLinks(shared, false);
  }

  onBackPress(): boolean {
    if (this.captchaOverlayVisible) {
      this.bridge.cancelActiveCaptcha();
      return true;
    }
    if (this.commentPreviewImage !== null) {
      this.commentPreviewImage = null;
      return true;
    }
    if (this.viewerWork !== null) {
      this.viewerWork = null;
      return true;
    }
    if (this.authorSheetVisible) {
      this.authorSheetVisible = false;
      this.syncOverlaySystemBar();
      return true;
    }
    if (this.galleryFeedMode) {
      this.setGalleryFeedMode(false);
      return true;
    }
    return false;
  }

  private syncOverlaySystemBar(): void {
    try {
      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
      window.getLastWindow(ctx).then((win: window.Window) => {
        const useWhiteIcons = this.isDarkMode || (this.galleryFeedMode && !this.authorSheetVisible);
        const barContentColor = useWhiteIcons
          ? '#FFFFFF'
          : (this.paperTheme ? '#24201C' : '#111827');
        void win.setWindowSystemBarProperties({
          statusBarColor: '#00000000',
          statusBarContentColor: barContentColor,
          navigationBarColor: '#00000000',
          navigationBarContentColor: barContentColor,
        });
      }).catch(() => {
        // ignore
      });
    } catch {
      // ignore
    }
  }

  private setGalleryFeedMode(active: boolean): void {
    this.galleryFeedMode = active;
    this.syncOverlaySystemBar();
  }

  onDarkModeChanged(): void {
    this.syncPaperThemeStorage();
  }

  private syncPaperThemeStorage(): void {
    AppStorage.setOrCreate('paperGlowPref', this.preferences.paperGlow);
    AppStorage.setOrCreate('paperThemeActive', !this.isDarkMode && this.preferences.paperGlow);
  }

  private applyThemeMode(mode: ThemeMode): void {
    const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
    let colorMode = ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET;
    if (mode === 'light') {
      colorMode = ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT;
    } else if (mode === 'dark') {
      colorMode = ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
    }
    try {
      ctx.getApplicationContext().setColorMode(colorMode);
    } catch {
      // ignore unsupported platform
    }
    if (mode === 'light') {
      AppStorage.setOrCreate('paperThemeActive', this.preferences.paperGlow);
    } else if (mode === 'dark') {
      AppStorage.setOrCreate('paperThemeActive', false);
    }
  }

  private showToast(kind: ToastKind, msg: string): void {
    this.toastKind = kind;
    this.toastText = msg;
    if (this.toastTimerId >= 0) {
      clearTimeout(this.toastTimerId);
    }
    this.toastTimerId = setTimeout(() => {
      this.toastText = '';
      this.toastTimerId = -1;
    }, 3600);
  }

  private async refreshAccountStatus(notify: boolean): Promise<void> {
    if (!this.bridgeMounted) {
      this.bridgeMounted = true;
    }
    this.checkingAccount = true;
    try {
      const next = await this.bridge.checkAccountStatus(notify);
      if (next.verified) {
        next.verifiedAt = Date.now();
        this.storage.saveCachedAccountStatus(next);
      } else if (!next.hasCookie) {
        this.storage.saveCachedAccountStatus(null);
      }
      this.accountStatus = next;
      if (notify) {
        if (next.verified) {
          this.showToast('success', `${next.statusTitle}：${next.nickname || '可正常使用'}`);
        } else if (next.needsCaptcha) {
          this.showToast('warning', next.statusTitle);
        } else if (next.hasCookie) {
          this.showToast('error', `${next.statusTitle}：${next.statusDetail}`);
        } else {
          this.showToast('warning', next.statusTitle);
        }
      }
    } catch (err) {
      if (notify) {
        this.showToast('error', `验证异常：${String(err)}`);
      }
    } finally {
      this.checkingAccount = false;
    }
  }

  private async handleApplyCookies(raw: string): Promise<void> {
    this.checkingAccount = true;
    try {
      const count = await this.bridge.applyCookieString(raw);
      if (count <= 0) {
        this.showToast('error', '未识别到有效的 Cookie 键值对，请检查格式');
        return;
      }
      this.storage.saveSavedCookies(raw);
      this.savedCookiePreview = raw;
      await this.refreshAccountStatus(true);
    } catch (err) {
      this.showToast('error', `写入 Cookie 失败：${String(err)}`);
    } finally {
      this.checkingAccount = false;
    }
  }

  private upsertWorksFront(newWorks: AwemeWork[]): void {
    const idSet = new Set<string>();
    for (let i = 0; i < newWorks.length; i++) {
      const nw = newWorks[i];
      idSet.add(nw.awemeId);
      if (nw.detailLoaded && nw.assets.length > 0) {
        nw.assetCount = nw.assets.length;
        nw.hasMusic = nw.musicUrls.length > 0 || nw.localMusicPath.length > 0;
        this.storage.saveWorkDetail(nw);
      }
    }
    const merged: AwemeWork[] = newWorks.slice();
    for (let i = 0; i < this.works.length; i++) {
      if (!idSet.has(this.works[i].awemeId)) {
        merged.push(this.works[i]);
      }
    }
    this.works = merged;
    this.storage.saveWorkspaceWorks(this.works);
    void this.cacheCoversForWorks(newWorks);
  }

  private refreshWorkReference(updated: AwemeWork): void {
    if (updated.detailLoaded && updated.assets.length > 0) {
      updated.assetCount = updated.assets.length;
      updated.hasMusic = updated.musicUrls.length > 0 || updated.localMusicPath.length > 0;
      this.storage.saveWorkDetail(updated);
    }
    const next: AwemeWork[] = [];
    let foundInWorks = false;
    for (let i = 0; i < this.works.length; i++) {
      if (this.works[i].awemeId === updated.awemeId) {
        next.push(updated);
        foundInWorks = true;
      } else {
        next.push(this.works[i]);
      }
    }
    if (foundInWorks) {
      this.works = next;
      this.storage.saveWorkspaceWorks(this.works);
    }
    if (this.viewerWork && this.viewerWork.awemeId === updated.awemeId) {
      this.viewerWork = updated;
    }
  }

  private openViewerForWork(w: AwemeWork): void {
    const full = this.storage.hydrateWorkDetail(w);
    this.viewerWork = full;
    if (!full.downloaded && this.preferences.autoCacheLocal) {
      // Give the viewer full bandwidth for instant first frame, then cache locally in background.
      setTimeout(() => {
        if (!full.downloaded) {
          this.enqueueBackgroundCache([full], false);
        }
      }, 1500);
    }
  }

  private async cacheCoversForWorks(targets: AwemeWork[]): Promise<void> {
    const coversDir = this.storage.getCoversRoot();
    if (!coversDir || targets.length === 0) {
      return;
    }
    let changed = false;
    let idx = 0;
    const worker = async (): Promise<void> => {
      while (idx < targets.length) {
        const w = targets[idx];
        idx += 1;
        if (!w || !w.awemeId || w.localCoverPath) {
          continue;
        }
        // For gallery works, hydrate briefly so local cover uses clean slide #0 instead of black-barred video.cover
        if (w.mediaType === 'gallery' && !w.detailLoaded) {
          this.storage.hydrateWorkDetail(w);
        }
        const local = await this.downloader.cacheWorkCoverLocally(w, coversDir);
        if (local) {
          changed = true;
        }
      }
    };
    const pool: Promise<void>[] = [];
    const n = Math.min(2, targets.length);
    for (let i = 0; i < n; i++) {
      pool.push(worker());
    }
    await Promise.all(pool);
    if (changed) {
      this.works = this.works.slice();
      this.storage.saveWorkspaceWorks(this.works);
    }
  }

  private async backfillLocalCovers(): Promise<void> {
    const missing: AwemeWork[] = [];
    for (let i = 0; i < this.works.length; i++) {
      if (!this.works[i].localCoverPath) {
        missing.push(this.works[i]);
      }
    }
    if (missing.length > 0) {
      await this.cacheCoversForWorks(missing);
    }
  }

  private countUncachedWorks(): number {
    let n = 0;
    for (let i = 0; i < this.works.length; i++) {
      if (!this.works[i].downloaded) {
        n += 1;
      }
    }
    return n;
  }

  /**
   * Silently caches works to local sandbox in the background so every favorited work in
   * the gallery lives permanently on-device with zero link expiration.
   */
  private enqueueBackgroundCache(targets: AwemeWork[], notifySummary: boolean): void {
    let added = 0;
    for (let i = 0; i < targets.length; i++) {
      const w = targets[i];
      if (!w || !w.awemeId || w.downloaded || this.bgCacheQueuedIds.has(w.awemeId)) {
        continue;
      }
      this.bgCacheQueuedIds.add(w.awemeId);
      this.bgCacheQueue.push(w);
      added += 1;
    }
    if (added > 0 && !this.bgCacheRunning) {
      void this.drainBackgroundCache(notifySummary);
    }
  }

  private async drainBackgroundCache(notifySummary: boolean): Promise<void> {
    if (this.bgCacheRunning) {
      return;
    }
    this.bgCacheRunning = true;
    this.backgroundCaching = true;
    let okCount = 0;
    let failCount = 0;
    try {
      while (this.bgCacheQueue.length > 0) {
        const w = this.bgCacheQueue.shift();
        if (!w) {
          continue;
        }
        this.bgCacheQueuedIds.delete(w.awemeId);
        if (w.downloaded) {
          continue;
        }
        const full = this.storage.hydrateWorkDetail(w);
        let ok = await this.downloader.downloadWorkToSandbox(
          full,
          this.storage.getDownloadsRoot(),
          this.preferences.downloadGalleryMusic
        );
        if (!ok) {
          const refreshed = await this.handleRefreshWork(full);
          if (refreshed) {
            ok = await this.downloader.downloadWorkToSandbox(
              refreshed,
              this.storage.getDownloadsRoot(),
              this.preferences.downloadGalleryMusic
            );
          }
        }
        if (ok) {
          okCount += 1;
          if (!full.localCoverPath) {
            await this.downloader.cacheWorkCoverLocally(full, this.storage.getCoversRoot());
          }
          this.refreshWorkReference(full);
          this.historyRecords = this.storage.upsertHistoryFromWork(full);
        } else {
          failCount += 1;
        }
      }
      if (notifySummary && (okCount > 0 || failCount > 0)) {
        this.showToast(
          failCount > 0 ? 'warning' : 'success',
          `离线缓存完成：成功 ${okCount} 项${failCount > 0 ? `，失败 ${failCount} 项` : ''}`
        );
      }
    } finally {
      this.bgCacheRunning = false;
      this.backgroundCaching = false;
    }
  }

  private handleCacheAllOffline(): void {
    const targets: AwemeWork[] = [];
    for (let i = 0; i < this.works.length; i++) {
      if (!this.works[i].downloaded) {
        targets.push(this.works[i]);
      }
    }
    if (targets.length === 0) {
      this.showToast('info', '画廊作品已全部离线缓存');
      return;
    }
    this.showToast('info', `开始后台离线缓存 ${targets.length} 个作品…`);
    this.enqueueBackgroundCache(targets, true);
  }

  private findRecentWork(awemeId: string): AwemeWork | null {
    for (let i = 0; i < this.works.length; i++) {
      const w = this.works[i];
      if (w.awemeId === awemeId) {
        if (w.downloaded || (Date.now() - w.parsedAt) < REPARSE_REUSE_MS) {
          const full = this.storage.hydrateWorkDetail(w);
          return full.assets.length > 0 ? full : null;
        }
        return null;
      }
    }
    return null;
  }

  private async parseSingleUrl(rawUrl: string): Promise<ParseOneResult> {
    const out = new ParseOneResult();
    try {
      const resolved = isShortUrl(rawUrl) ? await resolveShortUrl(rawUrl) : rawUrl;
      const parsed = parseDouyinUrl(rawUrl, resolved);
      if ((parsed.linkType === 'video' || parsed.linkType === 'gallery') && parsed.awemeId) {
        const recent = this.findRecentWork(parsed.awemeId);
        if (recent !== null) {
          out.works.push(recent);
          out.reused = 1;
          return out;
        }
        const outcome = await this.bridge.getAwemeDetailDetailed(parsed.awemeId);
        if (outcome.work) {
          out.works.push(outcome.work);
        } else {
          out.errorMsg = outcome.errorMsg;
        }
      } else if (parsed.linkType === 'user' && parsed.secUid) {
        out.works = await this.bridge.getUserPosts(parsed.secUid, this.preferences.creatorMaxItems);
        if (out.works.length === 0) {
          out.errorMsg = '未能获取到该博主作品列表';
        }
      } else if (parsed.linkType === 'collection' && parsed.mixId) {
        out.works = await this.bridge.getMixAwemes(parsed.mixId, this.preferences.creatorMaxItems);
        if (out.works.length === 0) {
          out.errorMsg = '未能获取到该合集作品列表';
        }
      } else {
        out.errorMsg = `无法识别作品 ID（${resolved}）`;
      }
    } catch (err) {
      out.errorMsg = String(err);
    }
    return out;
  }

  private async handleParseLinks(rawText: string, autoDownload: boolean): Promise<void> {
    const urls = extractUrlsFromText(rawText);
    if (urls.length === 0) {
      this.showToast('warning', '未识别到有效的抖音链接或作品 ID');
      return;
    }
    if (this.parsing) {
      return;
    }
    if (!this.bridgeMounted) {
      this.bridgeMounted = true;
    }
    this.parsing = true;
    this.parseStatusMsg = urls.length > 1 ? `正在解析 ${urls.length} 个链接…` : '正在解析…';
    const parsedWorks: AwemeWork[] = [];
    let lastError = '';
    let reusedCount = 0;
    let finished = 0;
    let nextIdx = 0;

    // Up to 3 links in flight; each finished work is inserted into the gallery immediately
    // instead of waiting for the whole batch.
    const worker = async (): Promise<void> => {
      while (nextIdx < urls.length) {
        const myIdx = nextIdx;
        nextIdx += 1;
        const res = await this.parseSingleUrl(urls[myIdx]);
        finished += 1;
        if (res.works.length > 0) {
          for (let j = 0; j < res.works.length; j++) {
            parsedWorks.push(res.works[j]);
          }
          reusedCount += res.reused;
          this.upsertWorksFront(res.works);
        } else if (res.errorMsg) {
          lastError = res.errorMsg;
        }
        if (urls.length > 1) {
          this.parseStatusMsg = `已完成 ${finished}/${urls.length}…`;
        }
      }
    };

    try {
      const pool: Promise<void>[] = [];
      const n = Math.min(PARSE_CONCURRENCY, urls.length);
      for (let i = 0; i < n; i++) {
        pool.push(worker());
      }
      await Promise.all(pool);

      if (parsedWorks.length > 0) {
        this.parseSuccessTick += 1;
        const reuseNote = reusedCount > 0 && reusedCount === parsedWorks.length ? '（已在画廊中，已置顶）' : '';
        this.showToast('success', `解析成功，共 ${parsedWorks.length} 个作品${reuseNote}`);
        if (this.preferences.autoOpenAfterSingleParse && urls.length === 1 && parsedWorks.length === 1) {
          this.openViewerForWork(parsedWorks[0]);
        }
        if (autoDownload) {
          await this.handleBatchDownload(parsedWorks);
        } else if (this.preferences.autoCacheLocal) {
          // Local-first gallery: silently cache parsed media to device storage so links never expire.
          this.enqueueBackgroundCache(parsedWorks, false);
        }
      } else {
        this.showToast('error', `解析失败：${lastError || '请检查 Cookie 是否有效'}`);
      }
    } catch (err) {
      this.showToast('error', `解析出错：${String(err)}`);
    } finally {
      this.parsing = false;
      this.parseStatusMsg = '';
    }
  }

  /**
   * Re-fetches fresh CDN URLs for an existing gallery work (Douyin video links expire after ~2h)
   * while preserving downloaded files and saved-to-gallery marks.
   */
  private async handleRefreshWork(work: AwemeWork): Promise<AwemeWork | null> {
    if (!work || !work.awemeId) {
      return null;
    }
    this.storage.hydrateWorkDetail(work);
    if (!this.bridgeMounted) {
      this.bridgeMounted = true;
    }
    try {
      const outcome = await this.bridge.getAwemeDetailDetailed(work.awemeId);
      const fresh = outcome.work;
      if (!fresh) {
        return null;
      }
      if (fresh.coverUrl) {
        work.coverUrl = fresh.coverUrl;
      }
      if (fresh.musicUrls.length > 0) {
        work.musicUrls = fresh.musicUrls.slice();
      }
      if (fresh.resolution) {
        work.resolution = fresh.resolution;
      }
      if (fresh.durationMs > 0) {
        work.durationMs = fresh.durationMs;
      }
      work.parsedAt = Date.now();
      for (let i = 0; i < fresh.assets.length; i++) {
        if (i < work.assets.length) {
          if (fresh.assets[i].videoUrls.length > 0) {
            work.assets[i].videoUrls = fresh.assets[i].videoUrls.slice();
          }
          if (fresh.assets[i].imageUrls.length > 0) {
            work.assets[i].imageUrls = fresh.assets[i].imageUrls.slice();
          }
          if (fresh.assets[i].thumbUrl) {
            work.assets[i].thumbUrl = fresh.assets[i].thumbUrl;
          }
          if (fresh.assets[i].width > 0) {
            work.assets[i].width = fresh.assets[i].width;
          }
          if (fresh.assets[i].height > 0) {
            work.assets[i].height = fresh.assets[i].height;
          }
        } else {
          work.assets.push(fresh.assets[i]);
        }
      }
      this.refreshWorkReference(work);
      return work;
    } catch {
      return null;
    }
  }

  private async handleDownloadWork(work: AwemeWork): Promise<boolean> {
    this.storage.hydrateWorkDetail(work);
    this.downloadingId = work.awemeId;
    try {
      let ok = await this.downloader.downloadWorkToSandbox(
        work,
        this.storage.getDownloadsRoot(),
        this.preferences.downloadGalleryMusic
      );
      if (!ok) {
        const refreshed = await this.handleRefreshWork(work);
        if (refreshed) {
          ok = await this.downloader.downloadWorkToSandbox(
            refreshed,
            this.storage.getDownloadsRoot(),
            this.preferences.downloadGalleryMusic
          );
        }
      }
      if (ok) {
        this.refreshWorkReference(work);
        this.historyRecords = this.storage.upsertHistoryFromWork(work);
        this.showToast('success', `已缓存：${work.title}`);
      } else {
        this.showToast('error', '下载失败（请检查网络或 Cookie 是否有效）');
      }
      return ok;
    } finally {
      this.downloadingId = '';
    }
  }

  private async handleBatchDownload(targets: AwemeWork[]): Promise<void> {
    let okCount = 0;
    let failCount = 0;
    for (let i = 0; i < targets.length; i++) {
      this.parseStatusMsg = `正在下载 (${i + 1}/${targets.length})：${targets[i].title}`;
      const ok = await this.handleDownloadWork(targets[i]);
      if (ok) {
        okCount += 1;
      } else {
        failCount += 1;
      }
    }
    this.parseStatusMsg = '';
    this.showToast(
      failCount > 0 ? 'warning' : 'success',
      `下载完成：成功 ${okCount} 项，失败 ${failCount} 项`
    );
  }

  private async handleEnsureSlideCached(work: AwemeWork, slideIdx: number): Promise<boolean> {
    this.storage.hydrateWorkDetail(work);
    const ok = await this.downloader.downloadSingleAssetToSandbox(
      work,
      slideIdx,
      this.storage.getDownloadsRoot()
    );
    if (ok) {
      this.refreshWorkReference(work);
    }
    return ok;
  }

  private async handleEnsureMusicCached(work: AwemeWork): Promise<string> {
    const path = await this.downloader.downloadWorkMusicToSandbox(
      work,
      this.storage.getDownloadsRoot()
    );
    if (path) {
      this.refreshWorkReference(work);
      if (work.downloaded) {
        this.historyRecords = this.storage.upsertHistoryFromWork(work);
      }
    }
    return path;
  }

  private async handleExportWorkMusic(
    context: common.UIAbilityContext,
    work: AwemeWork
  ): Promise<void> {
    this.viewerBusyExportMusic = true;
    try {
      const musicPath = await this.handleEnsureMusicCached(work);
      if (!musicPath) {
        this.showToast('error', '配乐下载失败');
        return;
      }
      const exported = await this.downloader.exportAudioToDevice(
        context,
        musicPath,
        work.musicTitle || `${work.title}_bgm`
      );
      if (exported) {
        this.showToast('success', '背景音乐已导出至设备文件');
      }
    } catch (err) {
      this.showToast('error', `导出配乐失败：${String(err)}`);
    } finally {
      this.viewerBusyExportMusic = false;
    }
  }

  private async handleSaveSelectedAssetsToGallery(
    context: common.UIAbilityContext,
    work: AwemeWork,
    indices: number[]
  ): Promise<void> {
    this.storage.hydrateWorkDetail(work);
    this.viewerBusyGallery = true;
    try {
      let res = await this.downloader.saveSelectedWorkAssetsToSystemGallery(
        context,
        work,
        indices,
        this.storage.getDownloadsRoot()
      );
      if (res.saved === 0 && res.failed > 0) {
        // Retry once after refreshing expired CDN URLs (e.g. saving a video parsed days ago)
        const refreshed = await this.handleRefreshWork(work);
        if (refreshed) {
          res = await this.downloader.saveSelectedWorkAssetsToSystemGallery(
            context,
            refreshed,
            indices,
            this.storage.getDownloadsRoot()
          );
        }
      }
      if (res.saved > 0) {
        work.downloaded = true;
        this.refreshWorkReference(work);
        this.historyRecords = this.storage.upsertHistoryFromWork(work);
        this.gallerySaveTick += 1;
        const videoNote = res.savedAsVideo > 0 ? '（超10秒实况已按完整视频保存）' : '';
        this.showToast(
          'success',
          `已存入相册 ${res.saved} 项${res.failed > 0 ? `，失败 ${res.failed} 项` : ''}${videoNote}`
        );
      } else {
        this.showToast('error', `存入相册失败：${res.errorMsg || '请检查权限'}`);
      }
    } finally {
      this.viewerBusyGallery = false;
    }
  }

  private async handleOpenAuthorProfile(secUid: string, name: string, avatar: string): Promise<void> {
    if (!secUid) {
      this.showToast('warning', '该作品暂缺作者标识');
      return;
    }
    this.viewerWork = null;
    this.authorSheetVisible = true;
    this.syncOverlaySystemBar();
    this.authorTargetSecUid = secUid;
    this.authorFallbackName = name;
    this.authorFallbackAvatar = avatar;
    this.authorProfile = null;
    this.authorWorks = [];
    this.authorNextCursor = 0;
    this.authorHasMore = false;
    this.authorErrorMsg = '';
    this.authorLoading = true;

    try {
      const profile = await this.bridge.getUserProfile(secUid);
      if (this.authorTargetSecUid !== secUid) {
        return;
      }
      this.authorProfile = profile;
      const page = await this.bridge.getUserPostsPage(secUid, 0, 18);
      if (this.authorTargetSecUid !== secUid) {
        return;
      }
      this.authorWorks = page.works;
      this.authorNextCursor = page.nextCursor;
      this.authorHasMore = page.hasMore;
      if (page.works.length === 0 && page.errorMsg) {
        this.authorErrorMsg = page.errorMsg;
      }
    } catch (err) {
      this.authorErrorMsg = String(err);
      this.showToast('error', `加载作者主页失败：${String(err)}`);
    } finally {
      this.authorLoading = false;
    }
  }

  private async handleLoadMoreAuthorPosts(): Promise<void> {
    if (this.authorLoading || !this.authorHasMore || !this.authorTargetSecUid) {
      return;
    }
    this.authorLoading = true;
    const secUid = this.authorTargetSecUid;
    try {
      const page = await this.bridge.getUserPostsPage(secUid, this.authorNextCursor, 18);
      if (this.authorTargetSecUid !== secUid) {
        return;
      }
      const seen = new Set<string>();
      for (let i = 0; i < this.authorWorks.length; i++) {
        seen.add(this.authorWorks[i].awemeId);
      }
      const appended = this.authorWorks.slice();
      for (let i = 0; i < page.works.length; i++) {
        if (!seen.has(page.works[i].awemeId)) {
          appended.push(page.works[i]);
        }
      }
      this.authorWorks = appended;
      this.authorNextCursor = page.nextCursor;
      this.authorHasMore = page.hasMore;
    } finally {
      this.authorLoading = false;
    }
  }

  private openCommentsForAweme(awemeId: string): void {
    this.viewerWork = null;
    this.authorSheetVisible = false;
    if (this.galleryFeedMode) {
      this.setGalleryFeedMode(false);
    }
    this.commentTargetId = awemeId;
    this.tabsController.changeIndex(1);
    this.currentTabIndex = 1;
    const cached = this.commentsCache.get(awemeId);
    if (cached && cached.comments.length > 0) {
      this.commentsList = cached.comments;
      this.commentImages = cached.images;
      this.commentVoiceCount = cached.voiceCount;
      this.commentsWarning = cached.warning;
      return;
    }
    void this.handleLoadComments(awemeId);
  }

  private async handleLoadComments(targetRaw: string): Promise<void> {
    this.commentsLoading = true;
    this.commentsWarning = '';
    try {
      let cleanId = targetRaw.trim();
      if (cleanId.indexOf('http') >= 0 || cleanId.indexOf('douyin.com') >= 0) {
        const urls = extractUrlsFromText(cleanId);
        const first = urls.length > 0 ? urls[0] : cleanId;
        const resolved = isShortUrl(first) ? await resolveShortUrl(first) : first;
        const parsed = parseDouyinUrl(first, resolved);
        if (parsed.awemeId) {
          cleanId = parsed.awemeId;
        }
      }
      if (!cleanId) {
        this.showToast('warning', '请输入有效的作品 ID 或链接');
        return;
      }

      this.commentTargetId = cleanId;
      const res = await this.bridge.getAwemeComments(cleanId, false, 100);
      this.commentsList = res.comments;
      this.commentImages = res.images;
      this.commentVoiceCount = res.voiceCount;
      this.commentsWarning = res.warning;
      this.commentsCache.set(cleanId, res);
      if (res.warning) {
        this.showToast('warning', `已加载 ${res.comments.length} 条评论（${res.warning}）`);
      } else {
        this.showToast(
          'success',
          `共 ${res.comments.length} 条评论 · ${res.images.length} 图${res.voiceCount > 0 ? ` · ${res.voiceCount} 语音` : ''}`
        );
      }
    } catch (err) {
      this.showToast('error', `评论加载失败：${String(err)}`);
    } finally {
      this.commentsLoading = false;
    }
  }

  private async handleLoadCommentReplies(cid: string, loadMore: boolean): Promise<void> {
    if (!cid || !this.commentTargetId) {
      return;
    }
    let targetIdx = -1;
    for (let i = 0; i < this.commentsList.length; i++) {
      if (this.commentsList[i].cid === cid) {
        targetIdx = i;
        break;
      }
    }
    if (targetIdx < 0) {
      return;
    }
    const target = this.commentsList[targetIdx];
    if (!loadMore && target.repliesLoaded) {
      target.repliesExpanded = !target.repliesExpanded;
      this.commentsList = this.commentsList.slice();
      return;
    }
    if (this.loadingReplyCid.length > 0) {
      return;
    }
    this.loadingReplyCid = cid;
    try {
      const res = await this.bridge.getCommentReplies(
        this.commentTargetId,
        cid,
        loadMore ? target.replyCursor : 0,
        20
      );
      if (res.errorMsg) {
        this.showToast('warning', res.errorMsg);
        return;
      }
      const seenReply = new Set<string>();
      for (let i = 0; i < target.replies.length; i++) {
        seenReply.add(target.replies[i].cid);
      }
      let newVoices = 0;
      const mergedReplies = target.replies.slice();
      for (let i = 0; i < res.replies.length; i++) {
        const rep = res.replies[i];
        if (!seenReply.has(rep.cid)) {
          seenReply.add(rep.cid);
          mergedReplies.push(rep);
          if (rep.hasAudio) {
            newVoices += 1;
          }
        }
      }
      target.replies = mergedReplies;
      target.replyCursor = res.nextCursor;
      target.replyHasMore = res.hasMore;
      target.repliesLoaded = true;
      target.repliesExpanded = true;

      if (res.images.length > 0) {
        const imgKeys = new Set<string>();
        for (let i = 0; i < this.commentImages.length; i++) {
          imgKeys.add(this.commentImages[i].key);
        }
        const mergedImgs = this.commentImages.slice();
        for (let i = 0; i < res.images.length; i++) {
          if (!imgKeys.has(res.images[i].key)) {
            imgKeys.add(res.images[i].key);
            mergedImgs.push(res.images[i]);
          }
        }
        this.commentImages = mergedImgs;
      }
      if (newVoices > 0) {
        this.commentVoiceCount += newVoices;
      }
      this.commentsList = this.commentsList.slice();
      const cached = this.commentsCache.get(this.commentTargetId);
      if (cached) {
        cached.comments = this.commentsList;
        cached.images = this.commentImages;
        cached.voiceCount = this.commentVoiceCount;
      }
    } catch (err) {
      this.showToast('error', `加载回复失败：${String(err)}`);
    } finally {
      this.loadingReplyCid = '';
    }
  }

  private async handleDownloadCommentImages(keys: string[]): Promise<CommentImageItem[]> {
    const selected: CommentImageItem[] = [];
    for (let i = 0; i < this.commentImages.length; i++) {
      if (keys.indexOf(this.commentImages[i].key) >= 0) {
        selected.push(this.commentImages[i]);
      }
    }
    if (selected.length === 0) {
      return [];
    }
    const count = await this.downloader.downloadCommentImagesToSandbox(
      this.commentTargetId || 'comments',
      selected,
      this.storage.getDownloadsRoot()
    );
    this.showToast('success', `评论图片已缓存 ${count}/${selected.length} 项到沙箱`);
    return selected;
  }

  private async handleSaveCommentImagesToGallery(
    context: common.UIAbilityContext,
    keys: string[]
  ): Promise<void> {
    this.commentBusyGallery = true;
    try {
      const selected = await this.handleDownloadCommentImages(keys);
      if (selected.length === 0) {
        return;
      }
      const res = await this.downloader.saveCommentImagesToSystemGallery(context, selected);
      if (res.saved > 0) {
        this.commentImages = this.commentImages.slice();
        this.gallerySaveTick += 1;
        const videoNote = res.savedAsVideo > 0 ? '（超10秒实况已按完整视频保存）' : '';
        this.showToast(
          'success',
          `已存入相册 ${res.saved} 项${res.failed > 0 ? `，失败 ${res.failed} 项` : ''}${videoNote}`
        );
      } else {
        this.showToast('error', `保存相册失败：${res.errorMsg || '请检查权限'}`);
      }
    } finally {
      this.commentBusyGallery = false;
    }
  }

  private workFromHistoryRecord(record: DownloadHistoryRecord): AwemeWork {
    for (let i = 0; i < this.works.length; i++) {
      if (this.works[i].awemeId === record.awemeId) {
        return this.storage.hydrateWorkDetail(this.works[i]);
      }
    }
    const w = new AwemeWork();
    w.awemeId = record.awemeId;
    w.title = record.title;
    w.mediaType = record.awemeType;
    w.isLivePhoto = record.isLivePhoto;
    w.authorName = record.authorName;
    w.authorSecUid = record.authorSecUid;
    w.authorAvatarUrl = record.authorAvatarUrl || '';
    w.coverUrl = record.coverUrl;
    w.sandboxDir = record.sandboxDir;
    w.localMusicPath = record.localMusicPath || '';
    w.musicTitle = record.musicTitle || '';
    w.musicUrls = Array.isArray(record.musicUrls) ? record.musicUrls.slice() : [];
    w.commentCount = record.commentCount || 0;
    w.downloaded = record.fileExists;
    w.savedToGallery = record.savedToGallery;
    w.savedAssetIndices = Array.isArray(record.savedAssetIndices) ? record.savedAssetIndices.slice() : [];

    if (record.awemeType === 'video') {
      const a = new MediaAssetItem();
      a.kind = 'video';
      a.localVideoPath = record.primaryFile;
      a.savedToGallery = w.savedAssetIndices.indexOf(0) >= 0 || record.savedToGallery;
      w.assets.push(a);
    } else {
      const videosByStem = new Map<string, string>();
      const images: string[] = [];
      for (let i = 0; i < record.localFiles.length; i++) {
        const p = record.localFiles[i];
        const lower = p.toLowerCase();
        if (lower.endsWith('.mp4')) {
          const stem = p.slice(0, p.length - 4);
          videosByStem.set(stem, p);
        } else if (
          lower.endsWith('.jpg') ||
          lower.endsWith('.jpeg') ||
          lower.endsWith('.png') ||
          lower.endsWith('.webp') ||
          lower.endsWith('.gif')
        ) {
          images.push(p);
        }
      }
      for (let i = 0; i < images.length; i++) {
        const imgPath = images[i];
        const dotIdx = imgPath.lastIndexOf('.');
        const stem = dotIdx > 0 ? imgPath.slice(0, dotIdx) : imgPath;
        const matchedVideo = videosByStem.get(stem) || '';
        const isMergedLive = !matchedVideo && this.downloader.isMergedLivePhotoFile(imgPath);
        const a = new MediaAssetItem();
        a.index = i;
        a.kind = (matchedVideo || isMergedLive) ? 'live_photo' : 'image';
        a.localImagePath = imgPath;
        a.localVideoPath = matchedVideo;
        a.savedToGallery = w.savedAssetIndices.indexOf(i) >= 0;
        w.assets.push(a);
      }
    }
    return w;
  }

  private handleDeleteHistoryRecords(ids: string[], deleteFiles: boolean): void {
    let filesRemoved = 0;
    const kept: DownloadHistoryRecord[] = [];
    for (let i = 0; i < this.historyRecords.length; i++) {
      const rec = this.historyRecords[i];
      if (ids.indexOf(rec.awemeId) >= 0) {
        if (deleteFiles) {
          const toDelete = rec.localFiles.slice();
          if (rec.localMusicPath) {
            toDelete.push(rec.localMusicPath);
          }
          filesRemoved += this.downloader.deleteSandboxFiles(rec.sandboxDir, toDelete);
        }
      } else {
        kept.push(rec);
      }
    }
    this.historyRecords = kept;
    this.storage.saveHistory(kept);
    this.showToast(
      'success',
      deleteFiles
        ? `已删除 ${ids.length} 条记录，清理 ${filesRemoved} 个源文件`
        : `已移除 ${ids.length} 条记录`
    );
  }

  /** Forget every remembered "已存入相册" mark (works + history). Files in the gallery are untouched. */
  private handleClearSavedMarks(): void {
    let cleared = 0;
    const next: AwemeWork[] = [];
    for (let i = 0; i < this.works.length; i++) {
      const w = this.works[i];
      if (w.savedToGallery || w.savedAssetIndices.length > 0) {
        cleared += 1;
      }
      w.savedToGallery = false;
      w.savedAssetIndices = [];
      for (let j = 0; j < w.assets.length; j++) {
        w.assets[j].savedToGallery = false;
      }
      next.push(w);
    }
    this.works = next;
    this.storage.saveWorkspaceWorks(next);
    this.historyRecords = this.storage.clearHistorySavedMarks();
    for (let i = 0; i < this.commentImages.length; i++) {
      this.commentImages[i].savedToGallery = false;
    }
    this.commentImages = this.commentImages.slice();
    this.gallerySaveTick += 1;
    this.showToast('success', cleared > 0 ? `已清除 ${cleared} 个作品的入库标记` : '已清除入库标记');
  }

  private toastBg(): string {
    if (this.toastKind === 'success') {
      return '#065F46';
    }
    if (this.toastKind === 'error') {
      return '#991B1B';
    }
    if (this.toastKind === 'warning') {
      return '#92400E';
    }
    return '#1F2937';
  }

  private buildBottomTabStyle(
    label: string,
    normalSym: Resource,
    selectedSym: Resource
  ): BottomTabBarStyle {
    return new BottomTabBarStyle(
      {
        normal: new SymbolGlyphModifier(normalSym)
          .fontColor([$r('sys.color.ohos_id_color_bottom_tab_icon_off')]),
        selected: new SymbolGlyphModifier(selectedSym)
          .fontColor([$r('sys.color.ohos_id_color_activated')]),
      },
      label
    ).labelStyle({
      selectedColor: $r('sys.color.ohos_id_color_activated'),
      unselectedColor: $r('sys.color.ohos_id_color_bottom_tab_text_off'),
    });
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      // Persistent ArkWeb JS Signature & Captcha Bridge (promoted visibly only on captcha).
      // Mounted right after the splash reveal so Web engine init never blocks the first frame.
      if (this.bridgeMounted) {
      Column() {
        if (this.captchaOverlayVisible) {
          Row({ space: 10 }) {
            Column({ space: 2 }) {
              Text('抖音安全验证')
                .fontSize(16)
                .fontWeight(FontWeight.Bold)
                .fontColor($r('app.color.text_primary'))
              Text('完成下方验证后自动继续解析')
                .fontSize(12)
                .fontColor($r('app.color.text_secondary'))
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)

            Button('取消')
              .height(34)
              .fontSize(13)
              .fontColor($r('app.color.text_secondary'))
              .backgroundColor($r('app.color.pill_bg'))
              .borderRadius(17)
              .padding({ left: 16, right: 16 })
              .onClick(() => {
                this.bridge.cancelActiveCaptcha();
              })
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: this.topSafeHeight + 8, bottom: 10 })
          .backgroundColor($r('app.color.card_bg'))
          .border({ width: { bottom: 0.5 }, color: $r('app.color.divider') })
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
                hilog.warn(0x0000, 'DouyinBridge', 'blocked non-web navigation: %{public}s', reqUrl.slice(0, 120));
                return true;
              }
            } catch {
              // ignore
            }
            return false;
          })
          .onInterceptRequest((event: OnInterceptRequestEvent): WebResourceResponse | null => {
            // Stop the hidden /jingxuan feed from downloading background video streams (saves bandwidth, CPU & battery)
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
      .height('100%')
      .backgroundColor(this.captchaOverlayVisible ? $r('app.color.card_bg') : Color.Transparent)
      .opacity(this.captchaOverlayVisible ? 1 : 0)
      .zIndex(this.captchaOverlayVisible ? 95 : 0)
      .enabled(this.captchaOverlayVisible)
      .hitTestBehavior(this.captchaOverlayVisible ? HitTestMode.Default : HitTestMode.None)
      }

      // Optional "棉纸暖白 (Paper)" static radial glow backdrop (0% idle CPU; hidden in Douyin feed)
      if (this.paperTheme && !this.galleryFeedMode) {
        PaperAmbientBackdrop()
          .zIndex(0)
          .transition(TransitionEffect.OPACITY.animation({ duration: 280, curve: Curve.EaseInOut }))
      }

      // Main 4-Tab Workspace with official HarmonyOS 沉浸光感 floating bar
      HdsTabs({ controller: this.tabsController }) {
        TabContent() {
          ParseView({
            works: $works,
            parsing: this.parsing,
            statusMessage: this.parseStatusMsg,
            downloadingId: this.downloadingId,
            accountStatus: this.accountStatus,
            parseSuccessTick: this.parseSuccessTick,
            autoParseOnPaste: this.preferences.autoParseOnPaste,
            clipboardCheckTick: this.clipboardCheckTick,
            gridScroller: this.parseGridScroller,
            onParseLinks: (raw: string, autoDl: boolean) => {
              void this.handleParseLinks(raw, autoDl);
            },
            onOpenViewer: (w: AwemeWork) => {
              this.openViewerForWork(w);
            },
            onDownloadWork: (w: AwemeWork) => {
              void this.handleDownloadWork(w);
            },
            onOpenComments: (w: AwemeWork) => {
              this.openCommentsForAweme(w.awemeId);
            },
            onOpenAuthor: (w: AwemeWork) => {
              void this.handleOpenAuthorProfile(w.authorSecUid, w.authorName, w.authorAvatarUrl);
            },
            onRemoveWork: (id: string) => {
              this.works = this.works.filter((item: AwemeWork) => item.awemeId !== id);
              this.storage.saveWorkspaceWorks(this.works);
              this.storage.deleteWorkArtifacts(id);
            },
            onBatchDownload: (list: AwemeWork[]) => {
              void this.handleBatchDownload(list);
            },
            onClearWorkspace: () => {
              this.works = [];
              this.storage.saveWorkspaceWorks([]);
            },
            onOpenSettings: () => {
              this.tabsController.changeIndex(3);
              this.currentTabIndex = 3;
            },
            onEnterFeedMode: (filterIdx: number, sortMode: WorkSortMode) => {
              this.galleryFeedFilterIdx = filterIdx;
              this.galleryFeedSortMode = sortMode;
              this.setGalleryFeedMode(true);
            },
            onShowToast: (kind: ToastKind, msg: string) => {
              this.showToast(kind, msg);
            },
          })
        }
        .tabBar(this.buildBottomTabStyle(
          '画廊',
          $r('sys.symbol.picture'),
          $r('sys.symbol.picture_fill')
        ))

        TabContent() {
          CommentsView({
            targetAwemeId: this.commentTargetId,
            comments: this.commentsList,
            images: this.commentImages,
            voiceCount: this.commentVoiceCount,
            loading: this.commentsLoading,
            loadingReplyCid: this.loadingReplyCid,
            warningMsg: this.commentsWarning,
            busySavingImages: this.commentBusyGallery,
            savedUpdateTick: this.gallerySaveTick,
            previewImage: $commentPreviewImage,
            listScroller: this.commentsListScroller,
            onTargetChange: (val: string) => {
              this.commentTargetId = val;
            },
            onLoadComments: (target: string) => {
              void this.handleLoadComments(target);
            },
            onToggleOrLoadReplies: (cid: string, loadMore: boolean) => {
              void this.handleLoadCommentReplies(cid, loadMore);
            },
            onDownloadSelectedImages: (keys: string[]) => {
              void this.handleDownloadCommentImages(keys);
            },
            onSaveSelectedToGallery: (ctx: common.UIAbilityContext, keys: string[]) => {
              void this.handleSaveCommentImagesToGallery(ctx, keys);
            },
          })
        }
        .tabBar(this.buildBottomTabStyle(
          '评论',
          $r('sys.symbol.message'),
          $r('sys.symbol.message_fill')
        ))

        TabContent() {
          HistoryView({
            records: this.historyRecords,
            listScroller: this.historyListScroller,
            onRefresh: () => {
              this.historyRecords = this.storage.loadHistory(true);
              this.showToast('info', '历史记录已刷新');
            },
            onOpenViewer: (rec: DownloadHistoryRecord) => {
              this.viewerWork = this.workFromHistoryRecord(rec);
            },
            onOpenAuthor: (rec: DownloadHistoryRecord) => {
              void this.handleOpenAuthorProfile(rec.authorSecUid, rec.authorName, rec.authorAvatarUrl);
            },
            onConfirmDelete: (ids: string[], delFiles: boolean) => {
              this.handleDeleteHistoryRecords(ids, delFiles);
            },
          })
        }
        .tabBar(this.buildBottomTabStyle(
          '记录',
          $r('sys.symbol.clock'),
          $r('sys.symbol.clock_fill')
        ))

        TabContent() {
          SettingsView({
            accountStatus: this.accountStatus,
            preferences: this.preferences,
            checkingAccount: this.checkingAccount,
            savedCookiePreview: this.savedCookiePreview,
            uncachedWorkCount: this.countUncachedWorks(),
            backgroundCaching: this.backgroundCaching,
            scrollScroller: this.settingsScroller,
            onApplyCookieString: (raw: string) => {
              void this.handleApplyCookies(raw);
            },
            onCheckAccount: () => {
              void this.refreshAccountStatus(true);
            },
            onClearCookies: () => {
              this.storage.saveSavedCookies('');
              this.storage.saveCachedAccountStatus(null);
              this.savedCookiePreview = '';
              this.bridge.clearCookies();
              this.accountStatus = new AccountStatus();
              this.showToast('success', '已清除保存的 Cookie');
            },
            onUpdatePrefs: (prefs: AppPreferences) => {
              this.preferences = prefs;
              this.storage.savePreferences(prefs);
              this.syncPaperThemeStorage();
            },
            onThemeModeChange: (mode: ThemeMode) => {
              this.applyThemeMode(mode);
            },
            onClearWorkspaceCache: () => {
              this.works = [];
              this.storage.saveWorkspaceWorks([]);
              this.showToast('success', '已清空解析工作台缓存');
            },
            onClearSavedMarks: () => {
              this.handleClearSavedMarks();
            },
            onCacheAllOffline: () => {
              this.handleCacheAllOffline();
            },
            onShowToast: (kind: ToastKind, msg: string) => {
              this.showToast(kind, msg);
            },
          })
        }
        .tabBar(this.buildBottomTabStyle(
          '设置',
          $r('sys.symbol.gearshape'),
          $r('sys.symbol.gearshape_fill')
        ))
      }
      .width('100%')
      .height('100%')
      .scale({ x: this.splashExiting ? 1 : 0.965, y: this.splashExiting ? 1 : 0.965 })
      .vertical(false)
      .barPosition(BarPosition.End)
      .barOverlap(true)
      .scrollable(true)
      .animationDuration(380)
      .barFloatingStyle({
        barBottomMargin: this.bottomSafeHeight > 0 ? this.bottomSafeHeight : 16,
        adaptToHandedness: true,
        gradientMask: {
          maskColor: this.isDarkMode
            ? '#99000000'
            : (this.paperTheme ? PAPER_DOCK_MASK : '#CCF1F3F5'),
          maskHeight: (this.bottomSafeHeight > 0 ? this.bottomSafeHeight : 16) + 74,
        },
        systemMaterialEffect: {
          materialType: this.tabMaterialType,
          materialLevel: this.tabMaterialLevel,
        },
      })
      .zIndex(1)
      .onSelected((idx: number) => {
        this.currentTabIndex = idx;
      })
      .onChange((idx: number) => {
        this.currentTabIndex = idx;
        hilog.info(0x0000, 'DouyinTabs', 'Tab switched to index=%{public}d', idx);
      })

      // Full-Screen Immersive Douyin Feed Overlay (completely hides bottom HdsTabs dock)
      if (this.galleryFeedMode) {
        Column() {
          DouyinFeedView({
            works: this.works,
            initialFilterIndex: this.galleryFeedFilterIdx,
            initialSortMode: this.galleryFeedSortMode,
            isActive: this.pageForeground &&
              this.viewerWork === null &&
              !this.authorSheetVisible &&
              this.commentPreviewImage === null,
            busySavingGallery: this.viewerBusyGallery,
            savedUpdateTick: this.gallerySaveTick,
            onExitFeed: () => {
              this.setGalleryFeedMode(false);
            },
            onHydrateWork: (w: AwemeWork): AwemeWork => {
              return this.storage.hydrateWorkDetail(w);
            },
            onRefreshWork: async (w: AwemeWork): Promise<AwemeWork | null> => {
              return await this.handleRefreshWork(w);
            },
            onSaveSelectedToGallery: (
              ctx: common.UIAbilityContext,
              w: AwemeWork,
              indices: number[]
            ) => {
              void this.handleSaveSelectedAssetsToGallery(ctx, w, indices);
            },
            onOpenViewer: (w: AwemeWork) => {
              this.openViewerForWork(w);
            },
            onOpenComments: (w: AwemeWork) => {
              this.openCommentsForAweme(w.awemeId);
            },
            onOpenAuthor: (w: AwemeWork) => {
              void this.handleOpenAuthorProfile(w.authorSecUid, w.authorName, w.authorAvatarUrl);
            },
          })
        }
        .width('100%')
        .height('100%')
        .zIndex(30)
        .transition(springModalTransition())
      }

      // Author Profile Modal Sheet
      if (this.authorSheetVisible) {
        Column() {
          AuthorProfileSheet({
            profile: this.authorProfile,
            fallbackName: this.authorFallbackName,
            fallbackAvatar: this.authorFallbackAvatar,
            works: this.authorWorks,
            loading: this.authorLoading,
            hasMore: this.authorHasMore,
            errorMsg: this.authorErrorMsg,
            onClose: () => {
              this.authorSheetVisible = false;
              this.syncOverlaySystemBar();
            },
            onOpenWork: (w: AwemeWork) => {
              this.openViewerForWork(w);
            },
            onAddWorksToWorkspace: (list: AwemeWork[]) => {
              this.upsertWorksFront(list);
              this.showToast('success', `已将 ${list.length} 个作品加入工作台`);
            },
            onLoadMore: () => {
              void this.handleLoadMoreAuthorPosts();
            },
            onRetry: () => {
              void this.handleOpenAuthorProfile(
                this.authorTargetSecUid,
                this.authorFallbackName,
                this.authorFallbackAvatar
              );
            },
          })
        }
        .width('100%')
        .height('100%')
        .zIndex(40)
        .transition(springSheetSlideUpTransition())
      }

      // Interactive Media Viewer Modal
      if (this.viewerWork !== null) {
        Column() {
          MediaViewerSheet({
            work: this.viewerWork,
            busySavingGallery: this.viewerBusyGallery,
            busyExportingMusic: this.viewerBusyExportMusic,
            cacheDir: this.cacheDir,
            savedUpdateTick: this.gallerySaveTick,
            viewerTheme: this.preferences.viewerTheme,
            liveAutoLoop: this.preferences.liveAutoLoop,
            onClose: () => {
              this.viewerWork = null;
            },
            onSaveSelectedToGallery: (
              ctx: common.UIAbilityContext,
              w: AwemeWork,
              indices: number[]
            ) => {
              void this.handleSaveSelectedAssetsToGallery(ctx, w, indices);
            },
            onEnsureSlideCached: async (w: AwemeWork, idx: number): Promise<boolean> => {
              return await this.handleEnsureSlideCached(w, idx);
            },
            onEnsureMusicCached: async (w: AwemeWork): Promise<string> => {
              return await this.handleEnsureMusicCached(w);
            },
            onRefreshWork: async (w: AwemeWork): Promise<AwemeWork | null> => {
              return await this.handleRefreshWork(w);
            },
            onExportMusic: (ctx: common.UIAbilityContext, w: AwemeWork) => {
              void this.handleExportWorkMusic(ctx, w);
            },
            onOpenComments: (w: AwemeWork) => {
              this.openCommentsForAweme(w.awemeId);
            },
            onOpenAuthor: (w: AwemeWork) => {
              void this.handleOpenAuthorProfile(w.authorSecUid, w.authorName, w.authorAvatarUrl);
            },
          })
        }
        .width('100%')
        .height('100%')
        .zIndex(50)
        .transition(springModalTransition())
      }

      // Full-Screen Swipeable Comment Image Lightbox (above floating HdsTabs)
      if (this.commentPreviewImage !== null) {
        Column() {
          CommentImageLightbox({
            images: this.commentImages,
            initialImage: this.commentPreviewImage,
            busySaving: this.commentBusyGallery,
            savedUpdateTick: this.gallerySaveTick,
            onClose: () => {
              this.commentPreviewImage = null;
            },
            onSaveImage: (ctx: common.UIAbilityContext, key: string) => {
              void this.handleSaveCommentImagesToGallery(ctx, [key]);
            },
          })
        }
        .width('100%')
        .height('100%')
        .zIndex(55)
        .transition(springModalTransition())
      }

      // Top Semantic Toast Banner
      if (this.toastText.length > 0) {
        Row({ space: 8 }) {
          SymbolGlyph(
            this.toastKind === 'success'
              ? $r('sys.symbol.checkmark_circle_fill')
              : (this.toastKind === 'error'
                ? $r('sys.symbol.xmark_circle_fill')
                : $r('sys.symbol.exclamationmark_triangle_fill'))
          )
            .fontSize(16)
            .fontColor([Color.White])

          Text(this.toastText)
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(Color.White)
            .layoutWeight(1)
            .maxLines(3)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .padding({ left: 14, right: 14, top: 10, bottom: 10 })
        .backgroundColor(this.toastBg())
        .borderRadius(16)
        .systemMaterial(new uiMaterial.ImmersiveMaterial({
          style: uiMaterial.ImmersiveStyle.THIN,
          applyShadow: true,
        }))
        .margin({ top: this.topSafeHeight + 8, left: 16, right: 16 })
        .zIndex(100)
        .transition(springToastTransition())
        .onClick(() => {
          this.toastText = '';
        })
      }

      // In-app splash: pixel-identical to the system start window (same icon, same centered
      // position, same background), so the hand-off is seamless; then a soft light ring
      // ripples out while the icon lifts and fades to reveal the gallery underneath.
      if (this.splashVisible) {
        Stack() {
          Circle()
            .width(this.splashIconVp)
            .height(this.splashIconVp)
            .fill(Color.Transparent)
            .stroke($r('app.color.accent'))
            .strokeWidth(2)
            .opacity(this.splashExiting ? 0 : 0.55)
            .scale({ x: this.splashExiting ? 2.4 : 1, y: this.splashExiting ? 2.4 : 1 })

          Image($r('app.media.startIcon'))
            .width(this.splashIconVp)
            .height(this.splashIconVp)
            .objectFit(ImageFit.Contain)
            .draggable(false)
            .syncLoad(true)
            .scale({ x: this.splashExiting ? 1.18 : 1, y: this.splashExiting ? 1.18 : 1 })
            .opacity(this.splashExiting ? 0 : 1)
        }
        .width('100%')
        .height('100%')
        .alignContent(Alignment.Center)
        .backgroundColor(this.paperTheme ? PAPER_BG_BASE : $r('app.color.start_window_background'))
        .opacity(this.splashExiting ? 0 : 1)
        .hitTestBehavior(this.splashExiting ? HitTestMode.None : HitTestMode.Default)
        .zIndex(300)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.paperTheme ? PAPER_BG_BASE : $r('app.color.page_bg'))
  }
}
