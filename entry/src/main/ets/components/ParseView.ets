import { curves, LengthMetrics, SymbolGlyphModifier, uiMaterial } from '@kit.ArkUI';
import { pasteboard } from '@kit.BasicServicesKit';
import {
  AccountStatus,
  AwemeWork,
  ToastKind,
  WorkFilterType,
  WorkSortMode,
} from '../model/DouyinModels';
import { ArrayDataSource } from '../utils/ArrayDataSource';
import { formatCompactCount } from '../utils/JsonHelper';
import { gridCoverUrl } from '../utils/MediaUrls';
import { extractUrlsFromText } from '../utils/UrlParser';
import { SpringTouchCard } from './SpringPaperEffects';
import {
  PAPER_BORDER,
  PAPER_CAPSULE_BG,
  PAPER_CARD_SOLID,
  PAPER_SHADOW_FLOAT,
  SPRING_POP_IN,
  springBadgeTransition,
  springToolbarTransition,
  themeCardBg,
  themeCardShadow,
  themeInputBg,
  themePillBg,
  themeTextPrimary,
  themeTextSecondary,
  themeTextTertiary,
} from '../utils/ThemeAndSpring';

const FILTER_TYPES: WorkFilterType[] = ['all', 'video', 'gallery', 'live_photo', 'unsaved'];
const FILTER_LABELS: string[] = ['全部', '视频', '图文', '实况', '未存'];

@Component
export struct ParseView {
  @StorageProp('topSafeHeight') topSafeHeight: number = 38;
  @StorageProp('bottomSafeHeight') bottomSafeHeight: number = 24;
  @StorageProp('isDarkMode') isDarkMode: boolean = false;
  @StorageProp('paperThemeActive') paperTheme: boolean = false;

  @State linkInput: string = '';
  @State filterIndex: number = 0;
  @State filterType: WorkFilterType = 'all';
  @State sortMode: WorkSortMode = 'parsed';
  @State searchOpen: boolean = false;
  @State searchKeyword: string = '';
  @State authorFilterName: string = '';
  @State batchMode: boolean = false;
  @State selectedIds: string[] = [];
  @State manualInputOpen: boolean = false;
  @State catCounts: number[] = [0, 0, 0, 0, 0];
  @State clipboardHasLink: boolean = false;

  @Link @Watch('onWorksChanged') works: AwemeWork[];
  @Prop parsing: boolean = false;
  @Prop statusMessage: string = '';
  @Prop downloadingId: string = '';
  @Prop accountStatus: AccountStatus = new AccountStatus();
  @Prop @Watch('onParseSuccessTickChanged') parseSuccessTick: number = 0;
  @Prop autoParseOnPaste: boolean = true;
  @Prop @Watch('onClipboardCheckTick') clipboardCheckTick: number = 0;

  gridScroller: Scroller = new Scroller();
  private videoScroller: Scroller = new Scroller();
  private galleryScroller: Scroller = new Scroller();
  private liveScroller: Scroller = new Scroller();
  private unsavedScroller: Scroller = new Scroller();
  private filterChipScroller: Scroller = new Scroller();
  private categorySwiperController: SwiperController = new SwiperController();
  private sources: ArrayDataSource<AwemeWork>[] = [
    new ArrayDataSource<AwemeWork>(),
    new ArrayDataSource<AwemeWork>(),
    new ArrayDataSource<AwemeWork>(),
    new ArrayDataSource<AwemeWork>(),
    new ArrayDataSource<AwemeWork>(),
  ];
  private searchTimerId: number = -1;
  private lastPastedChangeCount: number = -1;

  onParseLinks: (rawText: string, autoDownload: boolean) => void = (_t: string, _a: boolean) => {};
  onOpenViewer: (work: AwemeWork) => void = (_w: AwemeWork) => {};
  onDownloadWork: (work: AwemeWork) => void = (_w: AwemeWork) => {};
  onOpenComments: (work: AwemeWork) => void = (_w: AwemeWork) => {};
  onOpenAuthor: (work: AwemeWork) => void = (_w: AwemeWork) => {};
  onRemoveWork: (awemeId: string) => void = (_id: string) => {};
  onBatchDownload: (works: AwemeWork[]) => void = (_list: AwemeWork[]) => {};
  onClearWorkspace: () => void = () => {};
  onOpenSettings: () => void = () => {};
  onEnterFeedMode: (filterIdx: number, sortMode: WorkSortMode) => void = () => {};
  onShowToast: (kind: ToastKind, msg: string) => void = (_k: ToastKind, _m: string) => {};

  aboutToAppear(): void {
    this.rebuildSources();
    this.checkClipboardForLink();
  }

  aboutToDisappear(): void {
    if (this.searchTimerId >= 0) {
      clearTimeout(this.searchTimerId);
      this.searchTimerId = -1;
    }
  }

  onWorksChanged(): void {
    this.rebuildSources();
  }

  onParseSuccessTickChanged(): void {
    this.linkInput = '';
    if (this.manualInputOpen) {
      this.setManualInputOpen(false);
    }
  }

  onClipboardCheckTick(): void {
    this.checkClipboardForLink();
  }

  private setManualInputOpen(open: boolean): void {
    this.getUIContext().animateTo({
      duration: 240,
      curve: curves.springMotion(0.38, 0.9),
    }, () => {
      this.manualInputOpen = open;
    });
  }

  private checkClipboardForLink(): void {
    try {
      const sysPb = pasteboard.getSystemPasteboard();
      let changeCount = -2;
      try {
        changeCount = sysPb.getChangeCount();
      } catch (_e) {
        changeCount = -2;
      }
      if (changeCount >= 0 && changeCount === this.lastPastedChangeCount) {
        this.clipboardHasLink = false;
        return;
      }
      sysPb.detectPatterns([pasteboard.Pattern.URL]).then((found: Array<pasteboard.Pattern>) => {
        this.clipboardHasLink = found.length > 0;
      }).catch(() => {
        this.clipboardHasLink = false;
      });
    } catch (_e) {
      this.clipboardHasLink = false;
    }
  }

  private copyShareLink(work: AwemeWork): void {
    const link = work.shareUrl || `https://www.douyin.com/video/${work.awemeId}`;
    try {
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, link);
      pasteboard.getSystemPasteboard().setData(data).then(() => {
        this.onShowToast('success', '已复制作品链接');
      }).catch(() => {
        this.onShowToast('error', '复制失败');
      });
    } catch {
      this.onShowToast('error', '复制失败');
    }
  }

  private rebuildSources(): void {
    const counts: number[] = [0, 0, 0, 0, 0];
    for (let c = 0; c < FILTER_TYPES.length; c++) {
      const list = this.filteredWorksFor(FILTER_TYPES[c]);
      counts[c] = list.length;
      this.sources[c].setData(list);
    }
    this.catCounts = counts;
  }

  private pasteFromClipboard(fromSheet: boolean): void {
    const sysPb = pasteboard.getSystemPasteboard();
    sysPb.getData().then((data: pasteboard.PasteData) => {
      try {
        this.lastPastedChangeCount = sysPb.getChangeCount();
      } catch (_e) {
        this.lastPastedChangeCount = -1;
      }
      this.clipboardHasLink = false;
      const text = data.getPrimaryText();
      if (!text || !text.trim()) {
        this.onShowToast('warning', '剪贴板暂无文本内容');
        return;
      }
      const pasted = text.trim();
      if (!fromSheet && this.autoParseOnPaste && !this.parsing && extractUrlsFromText(pasted).length > 0) {
        this.linkInput = pasted;
        this.onParseLinks(pasted, false);
        return;
      }
      this.linkInput = this.linkInput.trim() ? `${this.linkInput.trim()}\n${pasted}` : pasted;
      if (!fromSheet) {
        this.setManualInputOpen(true);
      }
    }).catch(() => {
      this.onShowToast('error', '读取剪贴板失败');
    });
  }

  private scrollerForCategory(catIdx: number): Scroller {
    if (catIdx === 1) {
      return this.videoScroller;
    }
    if (catIdx === 2) {
      return this.galleryScroller;
    }
    if (catIdx === 3) {
      return this.liveScroller;
    }
    if (catIdx === 4) {
      return this.unsavedScroller;
    }
    return this.gridScroller;
  }

  private totalAssets(w: AwemeWork): number {
    return w.assets.length > 0 ? w.assets.length : Math.max(0, w.assetCount);
  }

  private savedAssetsCount(w: AwemeWork): number {
    if (w.assets.length > 0) {
      let cnt = 0;
      for (let i = 0; i < w.assets.length; i++) {
        if (
          w.assets[i].savedToGallery ||
          (Array.isArray(w.savedAssetIndices) && w.savedAssetIndices.indexOf(i) >= 0)
        ) {
          cnt += 1;
        }
      }
      return cnt;
    }
    if (Array.isArray(w.savedAssetIndices) && w.savedAssetIndices.length > 0) {
      return w.savedAssetIndices.length;
    }
    return w.savedToGallery ? Math.max(1, this.totalAssets(w)) : 0;
  }

  private isWorkFullySaved(w: AwemeWork): boolean {
    const total = Math.max(1, this.totalAssets(w));
    return this.savedAssetsCount(w) >= total;
  }

  private filteredWorksFor(type: WorkFilterType): AwemeWork[] {
    const q = this.searchKeyword.trim().toLowerCase();
    const af = this.authorFilterName.trim();
    const out: AwemeWork[] = [];
    for (let i = 0; i < this.works.length; i++) {
      const w = this.works[i];
      if (type === 'video' && w.mediaType !== 'video') {
        continue;
      }
      if (type === 'gallery' && w.mediaType !== 'gallery') {
        continue;
      }
      if (type === 'live_photo' && !w.isLivePhoto) {
        continue;
      }
      if (type === 'unsaved' && this.isWorkFullySaved(w)) {
        continue;
      }
      if (af && w.authorName !== af) {
        continue;
      }
      if (q) {
        const hay = `${w.title} ${w.authorName} ${w.awemeId}`.toLowerCase();
        if (hay.indexOf(q) < 0) {
          continue;
        }
      }
      out.push(w);
    }
    if (this.sortMode === 'likes') {
      out.sort((a: AwemeWork, b: AwemeWork) => b.likeCount - a.likeCount);
    } else if (this.sortMode === 'publish') {
      out.sort((a: AwemeWork, b: AwemeWork) => b.createTime - a.createTime);
    }
    return out;
  }

  private sortLabel(): string {
    if (this.sortMode === 'likes') {
      return '最多赞';
    }
    if (this.sortMode === 'publish') {
      return '发布时间';
    }
    return '入库时间';
  }

  private applySort(mode: WorkSortMode): void {
    if (this.sortMode === mode) {
      return;
    }
    this.sortMode = mode;
    this.rebuildSources();
  }

  private isSelected(id: string): boolean {
    return this.selectedIds.indexOf(id) >= 0;
  }

  private toggleSelected(id: string): void {
    const next: string[] = [];
    let removed = false;
    for (let i = 0; i < this.selectedIds.length; i++) {
      if (this.selectedIds[i] === id) {
        removed = true;
      } else {
        next.push(this.selectedIds[i]);
      }
    }
    if (!removed) {
      next.push(id);
    }
    this.selectedIds = next;
  }

  private badgeLabel(w: AwemeWork): string {
    const cnt = this.totalAssets(w);
    if (w.isLivePhoto) {
      return `实况 ${cnt}P`;
    }
    if (w.mediaType === 'gallery') {
      return `图文 ${cnt}P`;
    }
    return '视频';
  }

  private bottomOverlayText(w: AwemeWork): string {
    const total = this.totalAssets(w);
    const saved = this.savedAssetsCount(w);
    if (saved > 0) {
      if (total > 1 && saved < total) {
        return `已存 ${saved}/${total}`;
      }
      return '已入相册';
    }
    return w.durationText;
  }

  private handleCardTap(w: AwemeWork): void {
    if (this.batchMode) {
      this.toggleSelected(w.awemeId);
    } else {
      this.onOpenViewer(w);
    }
  }

  @Builder
  sortMenu() {
    Menu() {
      MenuItem({ content: '按入库时间' })
        .selected(this.sortMode === 'parsed')
        .onClick(() => {
          this.applySort('parsed');
        })
      MenuItem({ content: '按点赞数' })
        .selected(this.sortMode === 'likes')
        .onClick(() => {
          this.applySort('likes');
        })
      MenuItem({ content: '按发布时间' })
        .selected(this.sortMode === 'publish')
        .onClick(() => {
          this.applySort('publish');
        })
    }
  }

  @Builder
  cardContextMenu(w: AwemeWork) {
    Menu() {
      MenuItem({
        symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.picture')),
        content: '预览作品',
      })
        .onClick(() => {
          this.onOpenViewer(w);
        })

      if (w.authorName) {
        MenuItem({
          symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.person')),
          content: `只看 @${w.authorName}`,
        })
          .onClick(() => {
            this.authorFilterName = w.authorName;
            this.rebuildSources();
          })
      }

      MenuItem({
        symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.person_crop_circle_fill_1')),
        content: '打开作者主页',
      })
        .onClick(() => {
          this.onOpenAuthor(w);
        })

      MenuItem({
        symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.message')),
        content: w.commentCount > 0 ? `查看评论 (${formatCompactCount(w.commentCount)})` : '查看评论',
      })
        .onClick(() => {
          this.onOpenComments(w);
        })

      MenuItem({
        symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.link')),
        content: '复制作品链接',
      })
        .onClick(() => {
          this.copyShareLink(w);
        })

      if (!w.downloaded) {
        MenuItem({
          symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.square_and_arrow_down')),
          content: '缓存到本地',
        })
          .onClick(() => {
            this.onDownloadWork(w);
          })
      }

      MenuItem({
        symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.trash')).fontColor([$r('app.color.danger_text')]),
        content: '从画廊移除',
      })
        .contentFontColor($r('app.color.danger_text'))
        .onClick(() => {
          this.onRemoveWork(w.awemeId);
        })
    }
  }

  @Builder
  workCard(w: AwemeWork) {
    SpringTouchCard() {
      Column() {
        Stack({ alignContent: Alignment.TopStart }) {
          Image(gridCoverUrl(w))
            .width('100%')
            .aspectRatio(0.75)
            .objectFit(ImageFit.Cover)
            .autoResize(true)
            .backgroundColor(themeInputBg(this.paperTheme))
            .draggable(false)

          if (this.batchMode) {
            Checkbox({ name: w.awemeId, group: 'parse_works' })
              .select(this.isSelected(w.awemeId))
              .selectedColor($r('app.color.accent'))
              .width(20)
              .height(20)
              .margin(8)
              .onChange(() => {
                this.toggleSelected(w.awemeId);
              })
          }

          Row({ space: 4 }) {
            Blank()
            if (w.mediaType === 'gallery' && (w.hasMusic || (w.musicUrls?.length ?? 0) > 0 || (w.localMusicPath?.length ?? 0) > 0)) {
              Row() {
                SymbolGlyph($r('sys.symbol.music_fill'))
                  .fontSize(11)
                  .fontColor([Color.White])
              }
              .padding({ left: 6, right: 6, top: 3, bottom: 3 })
              .backgroundColor('rgba(17,24,39,0.72)')
              .borderRadius(10)
            }
            Text(this.badgeLabel(w))
              .fontSize(10)
              .fontWeight(FontWeight.Medium)
              .fontColor(Color.White)
              .padding({ left: 7, right: 7, top: 3, bottom: 3 })
              .backgroundColor(w.isLivePhoto ? 'rgba(245,158,11,0.92)' : 'rgba(17,24,39,0.72)')
              .borderRadius(10)
          }
          .width('100%')
          .padding(8)
          .hitTestBehavior(HitTestMode.None)

          Column() {
            Blank()
            Row() {
              Row({ space: 3 }) {
                SymbolGlyph($r('sys.symbol.heart'))
                  .fontSize(10)
                  .fontColor([Color.White])
                Text(formatCompactCount(w.likeCount))
                  .fontSize(10)
                  .fontColor(Color.White)
              }
              Blank()
              Text(this.bottomOverlayText(w))
                .fontSize(10)
                .fontColor(this.savedAssetsCount(w) > 0 ? '#6EE7B7' : Color.White)
            }
            .width('100%')
            .padding({ left: 8, right: 8, top: 6, bottom: 6 })
            .linearGradient({
              direction: GradientDirection.Bottom,
              colors: [['rgba(0,0,0,0)', 0.0], ['rgba(0,0,0,0.62)', 1.0]],
            })
          }
          .width('100%')
          .aspectRatio(0.75)
          .hitTestBehavior(HitTestMode.None)
        }
        .onClick(() => {
          this.handleCardTap(w);
        })

        Column({ space: 4 }) {
          Text(w.title || '无标题')
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(themeTextPrimary(this.paperTheme))
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .onClick(() => {
              this.handleCardTap(w);
            })

          Row({ space: 6 }) {
            Text(`@${w.authorName}`)
              .fontSize(11)
              .fontColor($r('app.color.accent'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
              .onClick(() => {
                this.onOpenAuthor(w);
              })

            if (w.commentCount > 0) {
              Row({ space: 2 }) {
                SymbolGlyph($r('sys.symbol.message'))
                  .fontSize(11)
                  .fontColor([themeTextTertiary(this.paperTheme)])
                Text(formatCompactCount(w.commentCount))
                  .fontSize(10)
                  .fontColor(themeTextTertiary(this.paperTheme))
              }
              .onClick(() => {
                this.onOpenComments(w);
              })
            }
          }
          .width('100%')
        }
        .padding({ left: 10, right: 10, top: 8, bottom: 10 })
        .width('100%')
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .backgroundColor(themeCardBg(this.paperTheme))
      .borderRadius(16)
      .clip(true)
      .shadow({ radius: 10, color: themeCardShadow(this.isDarkMode, this.paperTheme), offsetY: 2 })
      .border({
        width: this.isSelected(w.awemeId) ? 2 : (this.paperTheme ? 0.75 : 0),
        color: this.isSelected(w.awemeId) ? $r('app.color.accent') : PAPER_BORDER,
      })
      .bindContextMenu(this.cardContextMenu(w), ResponseType.LongPress)
    }
  }

  @Builder
  manualInputSheet() {
    // Rendered via native bindSheet (system modal overlay layer): rises ABOVE HdsTabs and
    // automatically avoids the soft keyboard — zero bottom-bar occlusion.
    Column({ space: 12 }) {
      Row() {
        Text('解析抖音链接')
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
          .layoutWeight(1)

        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.xmark'))
            .fontSize(14)
            .fontColor([$r('app.color.text_secondary')])
        }
        .width(30)
        .height(30)
        .backgroundColor($r('app.color.pill_bg'))
        .onClick(() => {
          this.manualInputOpen = false;
        })
      }
      .width('100%')

      Stack({ alignContent: Alignment.TopEnd }) {
        TextArea({
          placeholder: '支持作品、图集、实况、博主主页或合集链接，每行一个可批量解析',
          text: this.linkInput,
        })
          .height(104)
          .fontSize(13)
          .fontColor($r('app.color.text_primary'))
          .placeholderColor($r('app.color.text_tertiary'))
          .backgroundColor($r('app.color.input_bg'))
          .borderRadius(14)
          .padding({ left: 12, right: 34, top: 10, bottom: 10 })
          .onChange((val: string) => {
            this.linkInput = val;
          })

        if (this.linkInput.length > 0) {
          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.xmark_circle_fill'))
              .fontSize(18)
              .fontColor([$r('app.color.text_tertiary')])
          }
          .width(28)
          .height(28)
          .backgroundColor(Color.Transparent)
          .margin({ top: 6, right: 6 })
          .onClick(() => {
            this.linkInput = '';
          })
        }
      }
      .width('100%')

      Row({ space: 8 }) {
        Blank()

        PasteButton({
          icon: PasteIconStyle.LINES,
          text: PasteDescription.PASTE,
          buttonType: ButtonType.Capsule,
        })
          .height(38)
          .fontColor($r('app.color.text_primary'))
          .iconColor($r('app.color.accent'))
          .backgroundColor($r('app.color.pill_bg'))
          .enabled(!this.parsing)
          .onClick((_ev: ClickEvent, result: PasteButtonOnClickResult) => {
            if (result === PasteButtonOnClickResult.SUCCESS) {
              this.pasteFromClipboard(true);
            }
          })

        Button(this.parsing ? '解析中…' : '解析')
          .height(38)
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor(Color.White)
          .backgroundColor($r('app.color.accent'))
          .borderRadius(19)
          .padding({ left: 22, right: 22 })
          .enabled(!this.parsing && this.linkInput.trim().length > 0)
          .onClick(() => {
            this.manualInputOpen = false;
            this.onParseLinks(this.linkInput, false);
          })
      }
      .width('100%')
    }
    .width('100%')
    .padding({
      left: 16,
      right: 16,
      top: 12,
      bottom: Math.max(24, this.bottomSafeHeight + 16),
    })
  }

  build() {
    Stack({ alignContent: Alignment.BottomEnd }) {
      Column({ space: 10 }) {
        // Gallery Header Row
        Row({ space: 8 }) {
          Row({ space: 6 }) {
            Text('画廊')
              .fontSize(22)
              .fontWeight(FontWeight.Bold)
              .fontColor(themeTextPrimary(this.paperTheme))
            if (this.works.length > 0) {
              Text(`${this.works.length}`)
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor(themeTextSecondary(this.paperTheme))
                .padding({ left: 7, right: 7, top: 2, bottom: 2 })
                .backgroundColor(themePillBg(this.paperTheme))
                .borderRadius(10)
            }
          }

          Blank()

          if (this.works.length > 0) {
            Button({ type: ButtonType.Capsule }) {
              Row({ space: 4 }) {
                SymbolGlyph($r('sys.symbol.play_square'))
                  .fontSize(13)
                  .fontColor([$r('app.color.accent')])
                Text('刷抖音')
                  .fontSize(11)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.accent'))
                  .maxLines(1)
              }
              .padding({ left: 9, right: 10 })
            }
            .height(32)
            .backgroundColor($r('app.color.accent_soft'))
            .flexShrink(0)
            .onClick(() => {
              this.onEnterFeedMode(this.filterIndex, this.sortMode);
            })

            Button({ type: ButtonType.Circle }) {
              SymbolGlyph($r('sys.symbol.magnifyingglass'))
                .fontSize(15)
                .fontColor([this.searchOpen || this.searchKeyword ? $r('app.color.accent') : themeTextPrimary(this.paperTheme)])
            }
            .width(32)
            .height(32)
            .backgroundColor(this.searchOpen || this.searchKeyword ? $r('app.color.accent_soft') : themeCardBg(this.paperTheme))
            .border({ width: this.paperTheme && !(this.searchOpen || this.searchKeyword) ? 0.75 : 0, color: PAPER_BORDER })
            .flexShrink(0)
            .onClick(() => {
              this.getUIContext().animateTo({ curve: SPRING_POP_IN }, () => {
                this.searchOpen = !this.searchOpen;
                if (!this.searchOpen && this.searchKeyword) {
                  this.searchKeyword = '';
                  this.rebuildSources();
                }
              });
            })

            Button({ type: ButtonType.Capsule }) {
              Row({ space: 3 }) {
                SymbolGlyph($r('sys.symbol.sort'))
                  .fontSize(13)
                  .fontColor([themeTextPrimary(this.paperTheme)])
                Text(this.sortLabel())
                  .fontSize(11)
                  .fontColor(themeTextPrimary(this.paperTheme))
                  .maxLines(1)
              }
              .padding({ left: 8, right: 9 })
            }
            .height(32)
            .backgroundColor(themeCardBg(this.paperTheme))
            .border({ width: this.paperTheme ? 0.75 : 0, color: PAPER_BORDER })
            .flexShrink(0)
            .bindMenu(this.sortMenu())
          }

          Button({ type: ButtonType.Capsule }) {
            Row({ space: 4 }) {
              SymbolGlyph(
                this.accountStatus.verified
                  ? $r('sys.symbol.checkmark_circle_fill')
                  : $r('sys.symbol.exclamationmark_triangle_fill')
              )
                .fontSize(13)
                .fontColor([this.accountStatus.verified ? $r('app.color.success_text') : $r('app.color.warn_text')])

              if (!this.accountStatus.verified) {
                Text('Cookie')
                  .fontSize(11)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.warn_text'))
              }
            }
            .padding({ left: 9, right: 9 })
          }
          .height(32)
          .backgroundColor(this.accountStatus.verified ? $r('app.color.success_bg') : $r('app.color.warn_bg'))
          .onClick(() => {
            this.onOpenSettings();
          })
        }
        .width('100%')

        // Expandable Search Bar
        if (this.searchOpen && this.works.length > 0) {
          Row({ space: 8 }) {
            SymbolGlyph($r('sys.symbol.magnifyingglass'))
              .fontSize(15)
              .fontColor([$r('app.color.text_tertiary')])
            TextInput({ placeholder: '搜索标题 / 作者 / 作品 ID', text: this.searchKeyword })
              .layoutWeight(1)
              .height(34)
              .fontSize(13)
              .fontColor($r('app.color.text_primary'))
              .placeholderColor($r('app.color.text_tertiary'))
              .backgroundColor(Color.Transparent)
              .padding(0)
              .onChange((val: string) => {
                this.searchKeyword = val;
                if (this.searchTimerId >= 0) {
                  clearTimeout(this.searchTimerId);
                }
                this.searchTimerId = setTimeout(() => {
                  this.searchTimerId = -1;
                  this.rebuildSources();
                }, 120);
              })
            if (this.searchKeyword.length > 0) {
              Button({ type: ButtonType.Circle }) {
                SymbolGlyph($r('sys.symbol.xmark_circle_fill'))
                  .fontSize(16)
                  .fontColor([$r('app.color.text_tertiary')])
              }
              .width(26)
              .height(26)
              .backgroundColor(Color.Transparent)
              .onClick(() => {
                this.searchKeyword = '';
                this.rebuildSources();
              })
            }
          }
          .width('100%')
          .height(38)
          .padding({ left: 12, right: 10 })
          .backgroundColor(themeCardBg(this.paperTheme))
          .border({ width: this.paperTheme ? 0.75 : 0, color: PAPER_BORDER })
          .borderRadius(19)
          .transition(springToolbarTransition())
        }

        // Active Author Filter Banner
        if (this.authorFilterName.length > 0) {
          Row({ space: 8 }) {
            SymbolGlyph($r('sys.symbol.person'))
              .fontSize(13)
              .fontColor([$r('app.color.accent')])
            Text(`仅显示 @${this.authorFilterName}`)
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.accent'))
              .layoutWeight(1)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            Text('清除')
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.accent'))
              .onClick(() => {
                this.authorFilterName = '';
                this.rebuildSources();
              })
          }
          .width('100%')
          .padding({ left: 12, right: 12, top: 7, bottom: 7 })
          .backgroundColor($r('app.color.accent_soft'))
          .borderRadius(12)
          .transition(springToolbarTransition())
        }

        // Filter Chips & Batch Toggle Row
        Row({ space: 8 }) {
          Scroll(this.filterChipScroller) {
            Row({ space: 6 }) {
              ForEach([0, 1, 2, 3, 4], (idx: number) => {
                Button({ type: ButtonType.Capsule }) {
                  Text(
                    this.catCounts[idx] > 0 && idx > 0
                      ? `${FILTER_LABELS[idx]} ${this.catCounts[idx]}`
                      : FILTER_LABELS[idx]
                  )
                    .fontSize(12)
                    .fontWeight(this.filterIndex === idx ? FontWeight.Medium : FontWeight.Normal)
                    .fontColor(this.filterIndex === idx ? Color.White : themeTextSecondary(this.paperTheme))
                    .maxLines(1)
                    .padding({ left: 11, right: 11 })
                }
                .height(30)
                .backgroundColor(this.filterIndex === idx ? $r('app.color.accent') : themeCardBg(this.paperTheme))
                .border({ width: this.paperTheme && this.filterIndex !== idx ? 0.75 : 0, color: PAPER_BORDER })
                .flexShrink(0)
                .onClick(() => {
                  this.filterIndex = idx;
                  this.filterType = FILTER_TYPES[idx];
                  this.categorySwiperController.changeIndex(idx, true);
                })
              }, (idx: number) => `fchip_${idx}`)
            }
            .padding({ right: 12 })
          }
          .scrollable(ScrollDirection.Horizontal)
          .scrollBar(BarState.Off)
          .fadingEdge(true, { fadingEdgeLength: LengthMetrics.vp(16) })
          .layoutWeight(1)

          if (this.works.length > 0) {
            Button({ type: ButtonType.Capsule }) {
              Text(this.batchMode ? '完成' : '多选')
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.batchMode ? $r('app.color.accent') : themeTextSecondary(this.paperTheme))
                .maxLines(1)
                .padding({ left: 12, right: 12 })
            }
            .height(30)
            .backgroundColor(this.batchMode ? $r('app.color.accent_soft') : themeCardBg(this.paperTheme))
            .border({ width: this.paperTheme && !this.batchMode ? 0.75 : 0, color: PAPER_BORDER })
            .flexShrink(0)
            .onClick(() => {
              this.getUIContext().animateTo({ curve: SPRING_POP_IN }, () => {
                this.batchMode = !this.batchMode;
                if (!this.batchMode) {
                  this.selectedIds = [];
                }
              });
            })
          }
        }
        .width('100%')

        // Live Parsing Card (appears immediately when parsing starts)
        if (this.parsing || this.statusMessage.length > 0) {
          Row({ space: 10 }) {
            if (this.parsing) {
              LoadingProgress()
                .width(18)
                .height(18)
                .color($r('app.color.accent'))
            }
            Column({ space: 2 }) {
              Text(this.statusMessage || '正在解析链接…')
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.accent'))
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
              if (this.parsing) {
                Text('完成后将自动置顶到画廊')
                  .fontSize(10)
                  .fontColor($r('app.color.text_tertiary'))
              }
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)
          }
          .width('100%')
          .padding({ left: 12, right: 12, top: 9, bottom: 9 })
          .backgroundColor($r('app.color.accent_soft'))
          .borderRadius(14)
          .transition(springToolbarTransition())
        }

        // Batch Actions Toolbar
        if (this.batchMode) {
          Row({ space: 8 }) {
            Text(`已选 ${this.selectedIds.length} 项`)
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.accent'))
            Blank()
            Button('清空画廊')
              .height(28)
              .fontSize(11)
              .fontColor($r('app.color.danger_text'))
              .backgroundColor($r('app.color.danger_bg'))
              .borderRadius(14)
              .onClick(() => {
                this.selectedIds = [];
                this.batchMode = false;
                this.onClearWorkspace();
              })
            Button(`缓存选中 (${this.selectedIds.length})`)
              .height(28)
              .fontSize(11)
              .fontColor(Color.White)
              .backgroundColor($r('app.color.accent'))
              .borderRadius(14)
              .enabled(this.selectedIds.length > 0)
              .onClick(() => {
                const targets: AwemeWork[] = [];
                for (let i = 0; i < this.works.length; i++) {
                  if (this.isSelected(this.works[i].awemeId)) {
                    targets.push(this.works[i]);
                  }
                }
                this.onBatchDownload(targets);
              })
          }
          .width('100%')
          .padding({ left: 12, right: 12, top: 8, bottom: 8 })
          .backgroundColor(themeCardBg(this.paperTheme))
          .borderRadius(14)
          .border({ width: 1, color: $r('app.color.accent') })
          .transition(springToolbarTransition())
        }

        // 5-Category Swipeable Gallery Grid (全部 -> 视频 -> 图文 -> 实况 -> 未存 -> 评论 Tab)
        Swiper(this.categorySwiperController) {
          ForEach([0, 1, 2, 3, 4], (catIdx: number) => {
            Stack() {
              if (this.catCounts[catIdx] === 0) {
                Column({ space: 10 }) {
                  Column() {
                    SymbolGlyph($r('sys.symbol.picture'))
                      .fontSize(26)
                      .fontColor([$r('app.color.accent')])
                  }
                  .width(56)
                  .height(56)
                  .borderRadius(28)
                  .backgroundColor($r('app.color.accent_soft'))
                  .justifyContent(FlexAlign.Center)

                  Text(
                    this.searchKeyword.trim() || this.authorFilterName
                      ? '没有匹配的作品'
                      : (catIdx === 0 ? '画廊还是空的' : `暂无${FILTER_LABELS[catIdx]}作品`)
                  )
                    .fontSize(15)
                    .fontWeight(FontWeight.Medium)
                    .fontColor($r('app.color.text_secondary'))

                  if (catIdx === 0 && !this.searchKeyword.trim() && !this.authorFilterName) {
                    Text('在抖音点「分享 → 拾光影」，或复制链接后点右下角「粘贴」')
                      .fontSize(12)
                      .fontColor($r('app.color.text_tertiary'))
                      .textAlign(TextAlign.Center)
                  }
                }
                .width('100%')
                .height('100%')
                .justifyContent(FlexAlign.Center)
                .padding({ bottom: this.bottomSafeHeight + 130, left: 24, right: 24 })
                .backgroundColor(themeCardBg(this.paperTheme))
                .border({ width: this.paperTheme ? 0.75 : 0, color: PAPER_BORDER })
                .borderRadius(20)
              } else {
                Grid(this.scrollerForCategory(catIdx)) {
                  LazyForEach(this.sources[catIdx], (w: AwemeWork) => {
                    GridItem() {
                      this.workCard(w)
                    }
                  }, (w: AwemeWork) =>
                    `${w.awemeId}_${w.downloaded ? 1 : 0}_${w.savedToGallery ? 1 : 0}_${this.savedAssetsCount(w)}_${this.totalAssets(w)}_${w.localCoverPath.length}_${this.sortMode}`)
                }
                .columnsTemplate('1fr 1fr')
                .columnsGap(10)
                .rowsGap(10)
                .cachedCount(4)
                .width('100%')
                .height('100%')
                .contentEndOffset(this.bottomSafeHeight + 150)
                .scrollBar(BarState.Off)
                .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
              }
            }
            .width('100%')
            .height('100%')
          }, (catIdx: number) => `cat_page_${catIdx}`)
        }
        .width('100%')
        .layoutWeight(1)
        .index(this.filterIndex)
        .loop(false)
        .indicator(false)
        .duration(380)
        .curve(curves.interpolatingSpring(0, 1, 145, 24))
        .effectMode(EdgeEffect.Spring)
        .nestedScroll(SwiperNestedScrollMode.SELF_FIRST)
        .onAnimationStart((_index: number, targetIndex: number) => {
          this.filterIndex = targetIndex;
          this.filterType = FILTER_TYPES[targetIndex];
          if (targetIndex <= 1) {
            this.filterChipScroller.scrollEdge(Edge.Start);
          } else if (targetIndex >= 3) {
            this.filterChipScroller.scrollEdge(Edge.End);
          }
        })
        .onChange((index: number) => {
          this.filterIndex = index;
          this.filterType = FILTER_TYPES[index];
        })
      }
      .width('100%')
      .height('100%')
      .padding({ left: 16, right: 16, top: this.topSafeHeight + 8, bottom: 0 })

      // Right-Hand Thumb Floating Paste-Parse Capsule (sits right above HdsTabs dock)
      if (!this.manualInputOpen) {
        Column({ space: 6 }) {
          if (this.clipboardHasLink && !this.parsing) {
            Text('检测到链接 · 点粘贴解析')
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor(Color.White)
              .padding({ left: 10, right: 10, top: 4, bottom: 4 })
              .backgroundColor($r('app.color.accent'))
              .borderRadius(12)
              .shadow({ radius: 8, color: 'rgba(10,89,247,0.35)', offsetY: 2 })
              .transition(springBadgeTransition())
          }

          Row({ space: 6 }) {
            Button({ type: ButtonType.Circle }) {
              SymbolGlyph($r('sys.symbol.link'))
                .fontSize(16)
                .fontColor([themeTextPrimary(this.paperTheme)])
            }
            .width(38)
            .height(38)
            .backgroundColor(themePillBg(this.paperTheme))
            .onClick(() => {
              this.setManualInputOpen(true);
            })

            if (this.parsing) {
              Row({ space: 6 }) {
                LoadingProgress()
                  .width(16)
                  .height(16)
                  .color(Color.White)
                Text('解析中')
                  .fontSize(13)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(Color.White)
              }
              .height(38)
              .padding({ left: 14, right: 16 })
              .backgroundColor($r('app.color.accent'))
              .borderRadius(19)
            } else {
              PasteButton({
                icon: PasteIconStyle.LINES,
                text: PasteDescription.PASTE,
                buttonType: ButtonType.Capsule,
              })
                .height(38)
                .fontSize(13)
                .iconSize(15)
                .padding({ left: 14, right: 16, top: 8, bottom: 8 })
                .fontColor(this.clipboardHasLink ? Color.White : themeTextPrimary(this.paperTheme))
                .iconColor(this.clipboardHasLink ? Color.White : $r('app.color.accent'))
                .backgroundColor(this.clipboardHasLink ? $r('app.color.accent') : themePillBg(this.paperTheme))
                .onClick((_event: ClickEvent, result: PasteButtonOnClickResult) => {
                  if (result === PasteButtonOnClickResult.SUCCESS) {
                    this.pasteFromClipboard(false);
                  }
                })
            }
          }
          .padding(5)
          .borderRadius(25)
          .backgroundColor(
            this.isDarkMode
              ? 'rgba(28,28,30,0.88)'
              : (this.paperTheme ? PAPER_CAPSULE_BG : 'rgba(255,255,255,0.92)')
          )
          .border({
            width: 0.75,
            color: this.isDarkMode
              ? 'rgba(255,255,255,0.12)'
              : (this.paperTheme ? PAPER_BORDER : 'rgba(15,23,42,0.08)'),
          })
          .systemMaterial(new uiMaterial.ImmersiveMaterial({
            style: uiMaterial.ImmersiveStyle.THIN,
            applyShadow: true,
            interactive: true,
            lightEffect: { color: Color.White },
          }))
          .shadow({
            radius: 14,
            color: this.isDarkMode
              ? 'rgba(0,0,0,0.45)'
              : (this.paperTheme ? PAPER_SHADOW_FLOAT : 'rgba(15,23,42,0.12)'),
            offsetY: 4,
          })
        }
        .alignItems(HorizontalAlign.End)
        .margin({
          right: 16,
          bottom: (this.bottomSafeHeight > 0 ? this.bottomSafeHeight : 16) + 76,
        })
        .zIndex(15)
        .transition(springBadgeTransition())
      }

      // Native bindSheet renders above HdsTabs and automatically dodges the keyboard
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.paperTheme ? Color.Transparent : $r('app.color.page_bg'))
    .bindSheet($$this.manualInputOpen, this.manualInputSheet(), {
      height: SheetSize.FIT_CONTENT,
      dragBar: true,
      showClose: false,
      preferType: SheetType.BOTTOM,
      backgroundColor: this.paperTheme ? PAPER_CARD_SOLID : $r('app.color.card_bg'),
    })
  }
}
