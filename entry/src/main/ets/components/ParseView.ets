import { common } from '@kit.AbilityKit';
import { curves, LengthMetrics, SymbolGlyphModifier } from '@kit.ArkUI';
import { pasteboard } from '@kit.BasicServicesKit';
import {
  AccountStatus,
  AwemeWork,
  GalleryTag,
  GalleryViewMode,
  ToastKind,
  WorkFilterType,
  WorkSortMode,
} from '../model/DouyinModels';
import { ArrayDataSource } from '../utils/ArrayDataSource';
import { HapticHelper } from '../utils/HapticHelper';
import { formatCompactCount } from '../utils/JsonHelper';
import { gridCoverUrl } from '../utils/MediaUrls';
import { extractUrlsFromText } from '../utils/UrlParser';
import {
  GalleryGlassSearchBar,
  GlassCheckbox,
  GlassConfirmRequest,
  GlassReelCounter,
  GlassSwapText,
} from './GlassMotionKit';
import { computeDepthMotion } from './LiquidGlassControls';
import { SpringTouchCard } from './SpringPaperEffects';
import { TalentCardDeckView, trueRandomShuffleWorks } from './TalentCardShowcase';
import {
  SPRING_POP_IN,
  activeLensGlideCurve,
  activeSwipePageCurve,
  getVisualSurface,
  glassSheetSurface,
  springBadgeTransition,
  springToolbarTransition,
  tagBorderRim,
  tagReadableText,
  tagSoftBg,
  tagSolidFg,
  themeAccentColor,
  themeAccentSoftBg,
  themeCardRim,
  themeCardShadow,
  themeCardSurface,
  themeHeaderIsDark,
  themeInputBg,
  themePillBg,
  themeTextPrimary,
  themeTextSecondary,
  themeTextTertiary,
} from '../utils/ThemeAndSpring';

const FILTER_TYPES: WorkFilterType[] = ['all', 'favorited', 'video', 'gallery', 'live_photo', 'unsaved'];
const FILTER_LABELS: string[] = ['全部', '收藏', '视频', '图文', '实况', '未存'];
const FILTER_TITLES: string[] = ['画廊', '收藏', '视频', '图文', '实况', '未存'];

/**
 * Isolated 2-Col / 3-Col Gallery Card with juicy Long-Press 3D Perspective Wobble -> Context Menu!
 * Each card owns its own lightweight wobble state so long-pressing 1 card never re-renders the grid.
 */
@Component
struct GalleryWorkCard {
  @StorageProp('isDarkMode') isDarkMode: boolean = false;
  @StorageProp('paperThemeActive') paperTheme: boolean = false;
  @StorageProp('galleryThemeId') galleryThemeId: string = 'sky';
  @StorageProp('translucentCards') translucentCards: boolean = false;

  @Prop work: AwemeWork = new AwemeWork();
  @Prop compactGrid: boolean = false;
  @Prop batchMode: boolean = false;
  @Prop selected: boolean = false;
  @Prop savedCount: number = 0;
  @Prop totalAssetCount: number = 1;
  @Prop tagColors: string[] = [];

  onTapCard: () => void = () => {};
  onToggleSelected: () => void = () => {};
  onJumpToRoam: () => void = () => {};
  onShareWork: (ctx: common.UIAbilityContext) => void = () => {};
  onOpenTag: () => void = () => {};
  onToggleFavorite: () => void = () => {};
  onFilterAuthor: () => void = () => {};
  onOpenAuthor: () => void = () => {};
  onOpenComments: () => void = () => {};
  onCopyLink: () => void = () => {};
  onDownloadWork: () => void = () => {};
  onRemoveWork: () => void = () => {};

  @State private wobbleScale: number = 1.0;
  @State private wobbleRotY: number = 0;
  @State private wobbleRotZ: number = 0;
  @State private menuOpen: boolean = false;
  private wobbleTimers: number[] = [];
  private disposed: boolean = false;

  aboutToDisappear(): void {
    this.disposed = true;
    for (let i = 0; i < this.wobbleTimers.length; i++) {
      clearTimeout(this.wobbleTimers[i]);
    }
    this.wobbleTimers = [];
  }

  private badgeLabel(): string {
    const cnt = this.totalAssetCount;
    if (this.work.isLivePhoto) {
      return this.compactGrid ? '实况' : `实况 ${cnt}P`;
    }
    if (this.work.mediaType === 'gallery') {
      return this.compactGrid ? `${cnt}P` : `图文 ${cnt}P`;
    }
    return this.compactGrid ? (this.work.durationText || '视频') : '视频';
  }

  private bottomOverlayText(): string {
    const total = this.totalAssetCount;
    const saved = this.savedCount;
    if (saved > 0) {
      if (total > 1 && saved < total) {
        return `已存 ${saved}/${total}`;
      }
      return '已入相册';
    }
    return this.work.durationText;
  }

  private triggerLongPressWobble(): void {
    HapticHelper.medium();
    for (let i = 0; i < this.wobbleTimers.length; i++) {
      clearTimeout(this.wobbleTimers[i]);
    }
    this.wobbleTimers = [];

    try {
      this.getUIContext().animateTo({ duration: 64, curve: Curve.EaseOut }, () => {
        this.wobbleScale = 0.935;
        this.wobbleRotY = -11;
        this.wobbleRotZ = -2.6;
      });
    } catch (_e) {}

    const t1 = setTimeout(() => {
      if (this.disposed) {
        return;
      }
      try {
        this.getUIContext().animateTo({ duration: 70, curve: Curve.EaseInOut }, () => {
          this.wobbleScale = 1.045;
          this.wobbleRotY = 11;
          this.wobbleRotZ = 2.4;
        });
      } catch (_e) {}
    }, 64);

    const t2 = setTimeout(() => {
      if (this.disposed) {
        return;
      }
      try {
        this.getUIContext().animateTo({ curve: curves.interpolatingSpring(0, 1, 290, 20) }, () => {
          this.wobbleScale = 1.0;
          this.wobbleRotY = 0;
          this.wobbleRotZ = 0;
        });
      } catch (_e) {
        this.wobbleScale = 1.0;
        this.wobbleRotY = 0;
        this.wobbleRotZ = 0;
      }
    }, 136);

    const t3 = setTimeout(() => {
      if (!this.disposed) {
        this.menuOpen = true;
      }
    }, 205);

    this.wobbleTimers = [t1, t2, t3];
  }

  @Builder
  cardMenu() {
    Menu() {
      MenuItem({
        symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.play_round_rectangle')),
        content: '从这里开始漫游',
      })
        .onClick(() => {
          HapticHelper.light();
          this.onJumpToRoam();
        })

      MenuItem({
        symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.share')),
        content: this.totalAssetCount > 1
          ? `分享全部 ${this.totalAssetCount} 项到其他应用`
          : '直接分享到其他应用',
      })
        .onClick(() => {
          const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
          this.onShareWork(ctx);
        })

      MenuItem({
        symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.bookmark')),
        content: '贴标签',
      })
        .onClick(() => {
          this.onOpenTag();
        })

      MenuItem({
        symbolStartIcon: new SymbolGlyphModifier(this.work.favorited ? $r('sys.symbol.heart_fill') : $r('sys.symbol.heart')),
        content: this.work.favorited ? '取消收藏' : '加入收藏',
      })
        .onClick(() => {
          HapticHelper.light();
          this.onToggleFavorite();
        })

      if (this.work.authorName) {
        MenuItem({
          symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.person')),
          content: `只看 @${this.work.authorName}`,
        })
          .onClick(() => {
            this.onFilterAuthor();
          })
      }

      MenuItem({
        symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.person_crop_circle_fill_1')),
        content: '打开作者主页',
      })
        .onClick(() => {
          this.onOpenAuthor();
        })

      MenuItem({
        symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.message')),
        content: this.work.commentCount > 0 ? `查看评论 (${formatCompactCount(this.work.commentCount)})` : '查看评论',
      })
        .onClick(() => {
          this.onOpenComments();
        })

      MenuItem({
        symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.link')),
        content: '复制作品链接',
      })
        .onClick(() => {
          this.onCopyLink();
        })

      if (!this.work.downloaded) {
        MenuItem({
          symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.square_and_arrow_down')),
          content: '缓存到本地',
        })
          .onClick(() => {
            this.onDownloadWork();
          })
      }

      MenuItem({
        symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.trash')).fontColor([$r('app.color.danger_text')]),
        content: '从画廊移除',
      })
        .contentFontColor($r('app.color.danger_text'))
        .onClick(() => {
          this.onRemoveWork();
        })
    }
  }

  build() {
    SpringTouchCard() {
      Column() {
        Stack({ alignContent: Alignment.TopStart }) {
          Image(gridCoverUrl(this.work))
            .width('100%')
            .aspectRatio(0.75)
            .objectFit(ImageFit.Cover)
            .autoResize(true)
            .backgroundColor(themeInputBg(this.paperTheme, this.galleryThemeId, this.isDarkMode, this.translucentCards))
            .draggable(false)

          if (this.batchMode) {
            Column() {
              GlassCheckbox({
                checked: this.selected,
                boxSize: 21,
                activeColor: themeAccentColor(this.galleryThemeId, this.isDarkMode),
                idleBorderColor: '#CCFFFFFF',
                idleFillColor: '#66111827',
                onToggle: () => {
                  this.onToggleSelected();
                },
              })
            }
            .margin(5)
          } else if (this.work.favorited) {
            Row() {
              SymbolGlyph($r('sys.symbol.heart_fill'))
                .fontSize(this.compactGrid ? 10 : 11)
                .fontColor(['#FB7185'])
            }
            .padding(this.compactGrid ? 4 : 5)
            .backgroundColor('rgba(17,24,39,0.58)')
            .borderRadius(10)
            .margin(6)
            .hitTestBehavior(HitTestMode.None)
          }

          Row({ space: 4 }) {
            Blank()
            if (!this.compactGrid && this.work.mediaType === 'gallery' && (this.work.hasMusic || (this.work.musicUrls?.length ?? 0) > 0 || (this.work.localMusicPath?.length ?? 0) > 0)) {
              Row() {
                SymbolGlyph($r('sys.symbol.music_fill'))
                  .fontSize(11)
                  .fontColor([Color.White])
              }
              .padding({ left: 6, right: 6, top: 3, bottom: 3 })
              .backgroundColor('rgba(17,24,39,0.70)')
              .borderRadius(10)
            }
            Text(this.badgeLabel())
              .fontSize(this.compactGrid ? 9 : 10)
              .fontWeight(FontWeight.Medium)
              .fontColor(Color.White)
              .padding({ left: this.compactGrid ? 5 : 7, right: this.compactGrid ? 5 : 7, top: 2.5, bottom: 2.5 })
              .backgroundColor(this.work.isLivePhoto ? 'rgba(245,158,11,0.92)' : 'rgba(17,24,39,0.70)')
              .borderRadius(9)
          }
          .width('100%')
          .padding(this.compactGrid ? 6 : 8)
          .hitTestBehavior(HitTestMode.None)

          Column() {
            Blank()
            Row() {
              if (this.compactGrid) {
                if (this.tagColors.length > 0) {
                  Row({ space: 3 }) {
                    ForEach(this.tagColors, (c: string, ti: number) => {
                      Circle().width(6.5).height(6.5).fill(c).stroke(Color.White).strokeWidth(0.7)
                    }, (c: string, ti: number) => `ct_${this.work.awemeId}_${ti}_${c}`)
                  }
                }
                Blank()
                if (this.savedCount > 0) {
                  SymbolGlyph($r('sys.symbol.checkmark_circle_fill'))
                    .fontSize(12)
                    .fontColor(['#6EE7B7'])
                }
              } else {
                Row({ space: 3 }) {
                  SymbolGlyph($r('sys.symbol.heart'))
                    .fontSize(10)
                    .fontColor([Color.White])
                  Text(formatCompactCount(this.work.likeCount))
                    .fontSize(10)
                    .fontColor(Color.White)
                }
                Blank()
                Text(this.bottomOverlayText())
                  .fontSize(10)
                  .fontColor(this.savedCount > 0 ? '#6EE7B7' : Color.White)
              }
            }
            .width('100%')
            .padding({ left: 7, right: 7, top: 6, bottom: 6 })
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
          this.onTapCard();
        })

        if (!this.compactGrid) {
          Column({ space: 4 }) {
            Text(this.work.title || '无标题')
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(themeTextPrimary(this.paperTheme, this.galleryThemeId, this.isDarkMode))
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .onClick(() => {
                this.onTapCard();
              })

            Row({ space: 5 }) {
              Text(`@${this.work.authorName}`)
                .fontSize(11)
                .fontColor(themeAccentColor(this.galleryThemeId, this.isDarkMode))
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1)
                .onClick(() => {
                  this.onOpenAuthor();
                })

              if (this.tagColors.length > 0) {
                Row({ space: 3 }) {
                  ForEach(this.tagColors, (c: string, ti: number) => {
                    Circle().width(6.5).height(6.5).fill(c)
                  }, (c: string, ti: number) => `et_${this.work.awemeId}_${ti}_${c}`)
                }
                .onClick(() => {
                  this.onOpenTag();
                })
              }

              if (this.work.commentCount > 0) {
                Row({ space: 2 }) {
                  SymbolGlyph($r('sys.symbol.message'))
                    .fontSize(11)
                    .fontColor([themeTextTertiary(this.paperTheme, this.galleryThemeId, this.isDarkMode)])
                  Text(formatCompactCount(this.work.commentCount))
                    .fontSize(10)
                    .fontColor(themeTextTertiary(this.paperTheme, this.galleryThemeId, this.isDarkMode))
                }
                .onClick(() => {
                  this.onOpenComments();
                })
              }
            }
            .width('100%')
          }
          .padding({ left: 10, right: 10, top: 8, bottom: 10 })
          .width('100%')
          .alignItems(HorizontalAlign.Start)
        }
      }
      .width('100%')
      .backgroundColor(themeCardSurface(this.galleryThemeId, this.isDarkMode, this.translucentCards))
      .borderRadius(this.compactGrid ? 12 : 16)
      .clip(true)
      .shadow({ radius: 10, color: themeCardShadow(this.isDarkMode, this.paperTheme, this.galleryThemeId), offsetY: 2 })
      .border({
        width: this.selected ? 2 : (this.translucentCards ? 0.9 : 0.6),
        color: this.selected
          ? themeAccentColor(this.galleryThemeId, this.isDarkMode)
          : themeCardRim(this.galleryThemeId, this.isDarkMode, this.translucentCards),
      })
      .scale({ x: this.wobbleScale, y: this.wobbleScale })
      .rotate({ x: 0, y: 1, z: 0, angle: this.wobbleRotY, perspective: 820 })
      .rotate({ x: 0, y: 0, z: 1, angle: this.wobbleRotZ })
      .bindContextMenu(this.menuOpen, this.cardMenu(), {
        onDisappear: () => {
          this.menuOpen = false;
        },
      })
      .priorityGesture(
        LongPressGesture({ duration: 340 })
          .onAction(() => {
            this.triggerLongPressWobble();
          })
      )
    }
  }
}

@Component
export struct ParseView {
  @StorageProp('topSafeHeight') topSafeHeight: number = 38;
  @StorageProp('bottomSafeHeight') bottomSafeHeight: number = 24;
  @StorageProp('isDarkMode') isDarkMode: boolean = false;
  @StorageProp('paperThemeActive') paperTheme: boolean = false;
  @StorageProp('galleryThemeId') galleryThemeId: string = 'sky';
  @StorageProp('motionStyle') motionStyle: string = 'bouncy';
  @StorageProp('translucentCards') translucentCards: boolean = false;

  @State linkInput: string = '';
  @State filterIndex: number = 0;
  @State filterType: WorkFilterType = 'all';
  @State activeTagId: string = '';
  @State sortMode: WorkSortMode = 'parsed';
  @State searchOpen: boolean = false;
  @State searchKeyword: string = '';
  @State quickFacet: string = 'all'; // 'all' | 'cached' | 'has_comment'
  @State authorFilterName: string = '';
  @State batchMode: boolean = false;
  @State selectedIds: string[] = [];
  @State manualInputOpen: boolean = false;
  @State catCounts: number[] = [0, 0, 0, 0, 0, 0];
  @State activeCategoryWorks: AwemeWork[] = [];
  @State localShuffleNonce: number = 0;
  @State clipboardHasLink: boolean = false;
  @State pageScales: number[] = [1, 1, 1, 1, 1, 1];
  @State pageOpacities: number[] = [1, 1, 1, 1, 1, 1];

  // Scroll-driven LiquidGlass Cascading Header Collapse / Bloom state
  @State headerCollapsed: boolean = false;
  @State headerReveal: number = 1; // 1 = full shader banner, 0 = compact glass bar
  @State trayReveal: number = 1;   // 1 = filter/tag tray open, 0 = tucked cleanly

  @Link @Watch('onWorksChanged') works: AwemeWork[];
  @Prop @Watch('onTagsChanged') tags: GalleryTag[] = [];
  @Prop @Watch('onViewModeChanged') viewMode: GalleryViewMode = 'album';
  @Prop talentShuffleNonce: number = 0;
  @Prop hidePasteCapsule: boolean = false;
  @Prop parsing: boolean = false;
  @Prop statusMessage: string = '';
  @Prop downloadingId: string = '';
  @Prop busySharing: boolean = false;
  @Prop accountStatus: AccountStatus = new AccountStatus();
  @Prop @Watch('onParseSuccessTickChanged') parseSuccessTick: number = 0;
  @Prop autoParseOnPaste: boolean = true;
  @Prop @Watch('onClipboardCheckTick') clipboardCheckTick: number = 0;
  @Prop isActiveTab: boolean = true;

  gridScroller: Scroller = new Scroller();
  private favScroller: Scroller = new Scroller();
  private videoScroller: Scroller = new Scroller();
  private galleryScroller: Scroller = new Scroller();
  private liveScroller: Scroller = new Scroller();
  private unsavedScroller: Scroller = new Scroller();
  private filterChipScroller: Scroller = new Scroller();
  private tagChipScroller: Scroller = new Scroller();
  private categorySwiperController: SwiperController = new SwiperController();
  private sources: ArrayDataSource<AwemeWork>[] = [
    new ArrayDataSource<AwemeWork>(),
    new ArrayDataSource<AwemeWork>(),
    new ArrayDataSource<AwemeWork>(),
    new ArrayDataSource<AwemeWork>(),
    new ArrayDataSource<AwemeWork>(),
    new ArrayDataSource<AwemeWork>(),
  ];
  private categoryLists: AwemeWork[][] = [[], [], [], [], [], []];
  private randomOrderMap: Map<string, number> = new Map();
  private tagCountMap: Map<string, number> = new Map();
  private searchTimerId: number = -1;
  private lastPastedChangeCount: number = -1;
  private scrollAccumY: number = 0;
  private lastHeaderToggleMs: number = 0;

  onParseLinks: (rawText: string, autoDownload: boolean) => void = (_t: string, _a: boolean) => {};
  onHydrateWork: (work: AwemeWork) => AwemeWork = (w: AwemeWork) => w;
  onRefreshWork: (work: AwemeWork) => Promise<AwemeWork | null> = async () => null;
  onOpenViewer: (work: AwemeWork) => void = (_w: AwemeWork) => {};
  onOpenRoam: () => void = () => {};
  onJumpToRoam: (work: AwemeWork) => void = (_w: AwemeWork) => {};
  onDownloadWork: (work: AwemeWork) => void = (_w: AwemeWork) => {};
  onShareWork: (ctx: common.UIAbilityContext, work: AwemeWork) => void = () => {};
  onShareBatchWorks: (ctx: common.UIAbilityContext, list: AwemeWork[]) => void = () => {};
  onToggleFavorite: (work: AwemeWork) => void = (_w: AwemeWork) => {};
  onOpenTagForWork: (work: AwemeWork) => void = (_w: AwemeWork) => {};
  onOpenTagForBatch: (workIds: string[]) => void = (_ids: string[]) => {};
  onOpenTagManager: () => void = () => {};
  onCycleViewMode: () => void = () => {};
  onOpenComments: (work: AwemeWork) => void = (_w: AwemeWork) => {};
  onOpenAuthor: (work: AwemeWork) => void = (_w: AwemeWork) => {};
  onRemoveWork: (awemeId: string, deleteFiles: boolean) => void = (_id: string, _del: boolean) => {};
  onBatchDownload: (works: AwemeWork[]) => void = (_list: AwemeWork[]) => {};
  onBatchRemove: (ids: string[], deleteFiles: boolean) => void = (_ids: string[], _del: boolean) => {};
  onOpenSettings: () => void = () => {};
  onShowToast: (kind: ToastKind, msg: string) => void = (_k: ToastKind, _m: string) => {};
  onRequestConfirm: (req: GlassConfirmRequest) => void = (_r: GlassConfirmRequest) => {};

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

  onTagsChanged(): void {
    if (this.activeTagId) {
      let exists = false;
      for (let i = 0; i < this.tags.length; i++) {
        if (this.tags[i].id === this.activeTagId) {
          exists = true;
          break;
        }
      }
      if (!exists) {
        this.activeTagId = '';
      }
    }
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

  onViewModeChanged(): void {
    if (this.viewMode === 'card' && this.headerCollapsed) {
      this.setHeaderCollapsed(false);
    }
  }

  private isCompactGrid(): boolean {
    return this.viewMode === 'compact';
  }

  private isCardMode(): boolean {
    return this.viewMode === 'card';
  }

  private viewModeSymbol(): Resource {
    if (this.viewMode === 'card') {
      return $r('sys.symbol.rectangle_portrait');
    }
    if (this.viewMode === 'compact') {
      return $r('sys.symbol.grid');
    }
    return $r('sys.symbol.square_grid_2x2');
  }

  private setManualInputOpen(open: boolean): void {
    this.manualInputOpen = open;
  }

  private dismissKeyboard(): void {
    try {
      this.getUIContext().getFocusController().clearFocus();
    } catch (_e) {}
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
    HapticHelper.light();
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
    // Memoize tag usage counts once (eliminates O(N) re-scans during build & ForEach keys)
    const tMap: Map<string, number> = new Map();
    for (let i = 0; i < this.works.length; i++) {
      const tids = this.works[i].tagIds;
      if (Array.isArray(tids)) {
        for (let t = 0; t < tids.length; t++) {
          const prev = tMap.get(tids[t]) ?? 0;
          tMap.set(tids[t], prev + 1);
        }
      }
    }
    this.tagCountMap = tMap;

    const counts: number[] = [0, 0, 0, 0, 0, 0];
    const nextLists: AwemeWork[][] = [[], [], [], [], [], []];
    for (let c = 0; c < FILTER_TYPES.length; c++) {
      const list = this.filteredWorksFor(FILTER_TYPES[c]);
      counts[c] = list.length;
      nextLists[c] = list;
      this.sources[c].setData(list);
    }
    this.categoryLists = nextLists;
    this.catCounts = counts;
    this.activeCategoryWorks = nextLists[this.filterIndex] ? nextLists[this.filterIndex].slice() : [];
    if (counts[this.filterIndex] === 0 && this.headerCollapsed) {
      this.setHeaderCollapsed(false);
    }
  }

  private cachedTagCount(tagId: string): number {
    return this.tagCountMap.get(tagId) ?? 0;
  }

  private pasteFromClipboard(fromSheet: boolean): void {
    HapticHelper.light();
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
      return this.favScroller;
    }
    if (catIdx === 2) {
      return this.videoScroller;
    }
    if (catIdx === 3) {
      return this.galleryScroller;
    }
    if (catIdx === 4) {
      return this.liveScroller;
    }
    if (catIdx === 5) {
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

  private tagNameById(tagId: string): string {
    for (let i = 0; i < this.tags.length; i++) {
      if (this.tags[i].id === tagId) {
        return this.tags[i].name;
      }
    }
    return '';
  }

  private workTagColors(w: AwemeWork): string[] {
    if (!Array.isArray(w.tagIds) || w.tagIds.length === 0) {
      return [];
    }
    const colors: string[] = [];
    for (let i = 0; i < w.tagIds.length && colors.length < 3; i++) {
      const tid = w.tagIds[i];
      for (let j = 0; j < this.tags.length; j++) {
        if (this.tags[j].id === tid) {
          colors.push(this.tags[j].color);
          break;
        }
      }
    }
    return colors;
  }

  private filteredWorksFor(type: WorkFilterType): AwemeWork[] {
    const q = this.searchKeyword.trim().toLowerCase();
    const af = this.authorFilterName.trim();
    const tid = this.activeTagId;
    const facet = this.quickFacet;
    const out: AwemeWork[] = [];
    for (let i = 0; i < this.works.length; i++) {
      const w = this.works[i];
      if (type === 'favorited' && !w.favorited) {
        continue;
      }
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
      if (facet === 'cached' && !w.downloaded) {
        continue;
      }
      if (facet === 'has_comment' && !(w.commentCount > 0)) {
        continue;
      }
      if (tid && (!Array.isArray(w.tagIds) || w.tagIds.indexOf(tid) < 0)) {
        continue;
      }
      if (af && w.authorName !== af) {
        continue;
      }
      if (q) {
        let tagText = '';
        if (Array.isArray(w.tagIds)) {
          for (let t = 0; t < w.tagIds.length; t++) {
            tagText += ` ${this.tagNameById(w.tagIds[t])}`;
          }
        }
        const hay = `${w.title} ${w.authorName} ${w.awemeId} ${tagText}`.toLowerCase();
        if (hay.indexOf(q) < 0) {
          continue;
        }
      }
      out.push(w);
    }
    if (this.sortMode === 'parsed_asc') {
      out.reverse();
    } else if (this.sortMode === 'likes') {
      out.sort((a: AwemeWork, b: AwemeWork) => b.likeCount - a.likeCount);
    } else if (this.sortMode === 'publish') {
      out.sort((a: AwemeWork, b: AwemeWork) => b.createTime - a.createTime);
    } else if (this.sortMode === 'publish_asc') {
      out.sort((a: AwemeWork, b: AwemeWork) => a.createTime - b.createTime);
    } else if (this.sortMode === 'random') {
      out.sort((a: AwemeWork, b: AwemeWork) => {
        const ra = this.randomOrderMap.get(a.awemeId) ?? 999999;
        const rb = this.randomOrderMap.get(b.awemeId) ?? 999999;
        return ra - rb;
      });
    }
    return out;
  }

  private activeHeadingText(): string {
    if (this.activeTagId) {
      const tName = this.tagNameById(this.activeTagId);
      if (tName) {
        return `#${tName}`;
      }
    }
    return FILTER_TITLES[this.filterIndex] || '画廊';
  }

  private activeCountValue(): number {
    return this.catCounts[this.filterIndex] ?? this.works.length;
  }

  private compactPillLabel(): string {
    const base = this.activeTagId
      ? `#${this.tagNameById(this.activeTagId) || '标签'}`
      : (FILTER_LABELS[this.filterIndex] || '全部');
    return `${base} · ${this.activeCountValue()}`;
  }

  // ---- Scroll-Driven LiquidGlass Cascade Collapse / Bloom ----
  // Fixed underlying XComponent height + outer Stack animated numeric height => 0 SET_BUFFER_GEOMETRY thrash!

  private hasTagRow(): boolean {
    return this.works.length > 0 || this.tags.length > 0;
  }

  private getTrayFullHeight(): number {
    // Filter chip row (32) + gap (8) + Tag row (28) + bottom cushion (6)
    return this.hasTagRow() ? 74 : 38;
  }

  private getHeaderExpandedHeight(): number {
    // Status bar + top padding (8) + title row (36) + subtle breathing room (6)
    return this.topSafeHeight + 50;
  }

  private getHeaderCurrentHeight(): number {
    const compactH = this.topSafeHeight + 44;
    const fullH = this.getHeaderExpandedHeight();
    return compactH + (fullH - compactH) * Math.max(0, Math.min(1, this.headerReveal));
  }

  private canCollapseHeader(): boolean {
    return !this.isCardMode() && !this.batchMode && !this.searchOpen && !this.parsing && this.authorFilterName.length === 0;
  }

  private setHeaderCollapsed(collapsed: boolean): void {
    if (this.headerCollapsed === collapsed) {
      return;
    }
    this.lastHeaderToggleMs = Date.now();
    this.scrollAccumY = 0;
    this.headerCollapsed = collapsed;
    HapticHelper.tick();

    try {
      if (collapsed) {
        // Staggered Cascade Collapse: Filter/Tag tray tucks up first, Header compacts 28ms later
        this.getUIContext().animateTo({
          curve: curves.interpolatingSpring(0, 1, 255, 24),
        }, () => {
          this.trayReveal = 0;
        });
        this.getUIContext().animateTo({
          delay: 28,
          curve: curves.interpolatingSpring(0, 1, 240, 23),
        }, () => {
          this.headerReveal = 0;
        });
      } else {
        // Staggered Cascade Bloom: Header blooms first, Filter/Tag tray cascades out 42ms later
        this.getUIContext().animateTo({
          curve: curves.interpolatingSpring(5, 1, 225, 17),
        }, () => {
          this.headerReveal = 1;
        });
        this.getUIContext().animateTo({
          delay: 42,
          curve: curves.interpolatingSpring(5, 1, 220, 17),
        }, () => {
          this.trayReveal = 1;
        });
      }
    } catch (_e) {
      this.headerReveal = collapsed ? 0 : 1;
      this.trayReveal = collapsed ? 0 : 1;
    }
  }

  private handleGridScroll(catIdx: number, scrollOffset: number, scrollState: ScrollState): void {
    if (catIdx !== this.filterIndex || scrollState === ScrollState.Idle) {
      return;
    }
    if (!this.canCollapseHeader()) {
      if (this.headerCollapsed) {
        this.setHeaderCollapsed(false);
      }
      return;
    }
    let curY = 0;
    try {
      const off = this.scrollerForCategory(catIdx).currentOffset();
      if (off !== undefined) {
        curY = off.yOffset;
      }
    } catch (_e) {}

    // Always restore full header near top
    if (curY <= 8) {
      if (this.headerCollapsed) {
        this.setHeaderCollapsed(false);
      }
      this.scrollAccumY = 0;
      return;
    }

    // 360ms layout-resize lockout prevents oscillation bounce from container height change
    if (Date.now() - this.lastHeaderToggleMs < 360) {
      this.scrollAccumY = 0;
      return;
    }

    // Direction-reversal hysteresis reset
    if ((scrollOffset > 0 && this.scrollAccumY < 0) || (scrollOffset < 0 && this.scrollAccumY > 0)) {
      this.scrollAccumY = 0;
    }
    this.scrollAccumY += scrollOffset;

    if (!this.headerCollapsed && this.scrollAccumY > 40 && curY > 48) {
      this.setHeaderCollapsed(true);
    } else if (this.headerCollapsed && this.scrollAccumY < -28) {
      this.setHeaderCollapsed(false);
    }
  }

  private regenerateGridRandomOrder(): void {
    const shuffled = trueRandomShuffleWorks(this.works);
    const map: Map<string, number> = new Map();
    for (let i = 0; i < shuffled.length; i++) {
      map.set(shuffled[i].awemeId, i);
    }
    this.randomOrderMap = map;
  }

  private applySort(mode: WorkSortMode): void {
    HapticHelper.tick();
    if (mode === 'random') {
      this.regenerateGridRandomOrder();
      this.sortMode = 'random';
      this.rebuildSources();
      this.onShowToast('info', '已随机打乱画廊排列');
      return;
    }
    if (this.sortMode === mode) {
      return;
    }
    this.sortMode = mode;
    this.rebuildSources();
  }

  private selectCategoryChip(idx: number): void {
    if (idx === this.filterIndex || idx < 0 || idx >= FILTER_TYPES.length) {
      return;
    }
    HapticHelper.tick();
    if (this.isCardMode()) {
      this.filterIndex = idx;
      this.filterType = FILTER_TYPES[idx];
      this.activeCategoryWorks = this.categoryLists[idx] ? this.categoryLists[idx].slice() : [];
      return;
    }
    const mode = Math.abs(idx - this.filterIndex) > 1
      ? SwiperAnimationMode.FAST_ANIMATION
      : SwiperAnimationMode.DEFAULT_ANIMATION;
    this.categorySwiperController.changeIndex(idx, mode);
  }

  private headerIsDarkOptical(): boolean {
    return themeHeaderIsDark(this.galleryThemeId, this.isDarkMode);
  }

  private headerInkColor(): string {
    return getVisualSurface(this.galleryThemeId, this.isDarkMode).headerInk;
  }

  private headerSubInkColor(): string {
    return getVisualSurface(this.galleryThemeId, this.isDarkMode).headerInkSub;
  }

  private headerPillBgColor(): string {
    return getVisualSurface(this.galleryThemeId, this.isDarkMode).headerPillBg;
  }

  private headerPillBorderColor(): string {
    return getVisualSurface(this.galleryThemeId, this.isDarkMode).headerPillBorder;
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

  private selectedWorksList(): AwemeWork[] {
    const targets: AwemeWork[] = [];
    for (let i = 0; i < this.works.length; i++) {
      if (this.isSelected(this.works[i].awemeId)) {
        targets.push(this.works[i]);
      }
    }
    return targets;
  }

  private badgeLabel(w: AwemeWork): string {
    const cnt = this.totalAssets(w);
    if (w.isLivePhoto) {
      return this.isCompactGrid() ? `实况` : `实况 ${cnt}P`;
    }
    if (w.mediaType === 'gallery') {
      return this.isCompactGrid() ? `${cnt}P` : `图文 ${cnt}P`;
    }
    return this.isCompactGrid() ? (w.durationText || '视频') : '视频';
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
      HapticHelper.light();
      this.toggleSelected(w.awemeId);
    } else {
      this.onOpenViewer(w);
    }
  }

  private confirmRemoveSingleWork(w: AwemeWork): void {
    const req = new GlassConfirmRequest();
    req.title = '移出画廊？';
    req.message = `可将「${(w.title || w.awemeId).slice(0, 26)}」仅移出列表（4 秒内可撤销），或同时清理本地沙箱缓存（不影响系统相册）。`;
    req.dangerMode = true;
    req.secondaryLabel = '仅移出列表（可撤销）';
    req.primaryLabel = '移除并清理本地缓存';
    req.cancelLabel = '取消';
    req.onSecondary = () => {
      this.onRemoveWork(w.awemeId, false);
    };
    req.onPrimary = () => {
      this.onRemoveWork(w.awemeId, true);
    };
    this.onRequestConfirm(req);
  }

  private confirmBatchRemove(): void {
    if (this.selectedIds.length === 0) {
      return;
    }
    const ids = this.selectedIds.slice();
    const req = new GlassConfirmRequest();
    req.title = `移除选中的 ${ids.length} 个作品？`;
    req.message = '仅移出列表支持 4 秒内一键撤销；已存入系统相册的文件不受影响。';
    req.dangerMode = true;
    req.secondaryLabel = '仅移出列表（可撤销）';
    req.primaryLabel = '移除并清理缓存';
    req.cancelLabel = '取消';
    req.onSecondary = () => {
      this.selectedIds = [];
      this.batchMode = false;
      this.onBatchRemove(ids, false);
    };
    req.onPrimary = () => {
      this.selectedIds = [];
      this.batchMode = false;
      this.onBatchRemove(ids, true);
    };
    this.onRequestConfirm(req);
  }

  @Builder
  sortMenu() {
    Menu() {
      MenuItem({ content: '入库时间 · 倒序' })
        .selected(this.sortMode === 'parsed')
        .onClick(() => {
          this.applySort('parsed');
        })
      MenuItem({ content: '入库时间 · 正序' })
        .selected(this.sortMode === 'parsed_asc')
        .onClick(() => {
          this.applySort('parsed_asc');
        })
      MenuItem({ content: '发布时间 · 倒序' })
        .selected(this.sortMode === 'publish')
        .onClick(() => {
          this.applySort('publish');
        })
      MenuItem({ content: '发布时间 · 正序' })
        .selected(this.sortMode === 'publish_asc')
        .onClick(() => {
          this.applySort('publish_asc');
        })
      MenuItem({ content: '按点赞数优先' })
        .selected(this.sortMode === 'likes')
        .onClick(() => {
          this.applySort('likes');
        })
      MenuItem({
        symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.shuffle')),
        content: this.sortMode === 'random' ? '随机排列（再打乱）' : '随机排列',
      })
        .selected(this.sortMode === 'random')
        .onClick(() => {
          this.applySort('random');
        })
    }
  }

  @Builder
  cardContextMenu(w: AwemeWork) {
    Menu() {
      MenuItem({
        symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.play_round_rectangle')),
        content: '从这里开始漫游',
      })
        .onClick(() => {
          HapticHelper.light();
          this.onJumpToRoam(w);
        })

      MenuItem({
        symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.share')),
        content: this.totalAssets(w) > 1
          ? `分享全部 ${this.totalAssets(w)} 项到其他应用`
          : '直接分享到其他应用',
      })
        .onClick(() => {
          const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
          this.onShareWork(ctx, w);
        })

      MenuItem({
        symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.bookmark')),
        content: '贴标签',
      })
        .onClick(() => {
          this.onOpenTagForWork(w);
        })

      MenuItem({
        symbolStartIcon: new SymbolGlyphModifier(w.favorited ? $r('sys.symbol.heart_fill') : $r('sys.symbol.heart')),
        content: w.favorited ? '取消收藏' : '加入收藏',
      })
        .onClick(() => {
          HapticHelper.light();
          this.onToggleFavorite(w);
        })

      if (w.authorName) {
        MenuItem({
          symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.person')),
          content: `只看 @${w.authorName}`,
        })
          .onClick(() => {
            this.authorFilterName = w.authorName;
            this.setHeaderCollapsed(false);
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
          this.confirmRemoveSingleWork(w);
        })
    }
  }

  @Builder
  workCard(w: AwemeWork) {
    GalleryWorkCard({
      work: w,
      compactGrid: this.isCompactGrid(),
      batchMode: this.batchMode,
      selected: this.isSelected(w.awemeId),
      savedCount: this.savedAssetsCount(w),
      totalAssetCount: this.totalAssets(w),
      tagColors: this.workTagColors(w),
      onTapCard: () => {
        this.handleCardTap(w);
      },
      onToggleSelected: () => {
        this.toggleSelected(w.awemeId);
      },
      onJumpToRoam: () => {
        this.onJumpToRoam(w);
      },
      onShareWork: (ctx: common.UIAbilityContext) => {
        this.onShareWork(ctx, w);
      },
      onOpenTag: () => {
        this.onOpenTagForWork(w);
      },
      onToggleFavorite: () => {
        this.onToggleFavorite(w);
      },
      onFilterAuthor: () => {
        this.authorFilterName = w.authorName;
        this.setHeaderCollapsed(false);
        this.rebuildSources();
      },
      onOpenAuthor: () => {
        this.onOpenAuthor(w);
      },
      onOpenComments: () => {
        this.onOpenComments(w);
      },
      onCopyLink: () => {
        this.copyShareLink(w);
      },
      onDownloadWork: () => {
        this.onDownloadWork(w);
      },
      onRemoveWork: () => {
        this.confirmRemoveSingleWork(w);
      },
    })
  }

  @Builder
  manualInputSheet() {
    Column({ space: 12 }) {
      Row() {
        Text('解析抖音链接')
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(themeTextPrimary(this.paperTheme, this.galleryThemeId, this.isDarkMode))
          .layoutWeight(1)

        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.xmark'))
            .fontSize(14)
            .fontColor([themeTextSecondary(this.paperTheme, this.galleryThemeId, this.isDarkMode)])
        }
        .width(30)
        .height(30)
        .backgroundColor(themePillBg(this.paperTheme, this.galleryThemeId, this.isDarkMode, false))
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
          .fontColor(themeTextPrimary(this.paperTheme, this.galleryThemeId, this.isDarkMode))
          .placeholderColor(themeTextTertiary(this.paperTheme, this.galleryThemeId, this.isDarkMode))
          .backgroundColor(themeInputBg(this.paperTheme, this.galleryThemeId, this.isDarkMode, false))
          .borderRadius(14)
          .padding({ left: 12, right: 34, top: 10, bottom: 10 })
          .onChange((val: string) => {
            this.linkInput = val;
          })

        if (this.linkInput.length > 0) {
          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.xmark_circle_fill'))
              .fontSize(18)
              .fontColor([themeTextTertiary(this.paperTheme, this.galleryThemeId, this.isDarkMode)])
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
          .fontColor(themeTextPrimary(this.paperTheme, this.galleryThemeId, this.isDarkMode))
          .iconColor(themeAccentColor(this.galleryThemeId, this.isDarkMode))
          .backgroundColor(themePillBg(this.paperTheme, this.galleryThemeId, this.isDarkMode, false))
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
          .backgroundColor(themeAccentColor(this.galleryThemeId, this.isDarkMode))
          .borderRadius(19)
          .padding({ left: 22, right: 22 })
          .enabled(!this.parsing && this.linkInput.trim().length > 0)
          .onClick(() => {
            HapticHelper.light();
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
      Column({ space: 0 }) {
        // 1) Floating Transparent Header Bar directly over the Full-Screen 60fps OpenGL ES 3.0 Living Shader
        Stack({ alignContent: Alignment.Top }) {
          // Foreground Header Controls Row
          Row({ space: 7 }) {
            // Zero-squeeze Cross-Morphing Title <-> Compact Active Filter Pill
            Stack({ alignContent: Alignment.Start }) {
              // Expanded Title + 3D Rolling Count Pill
              Row({ space: 6 }) {
                GlassSwapText({
                  text: this.activeHeadingText(),
                  fontSizeVp: 22,
                  textColor: this.headerInkColor(),
                  isBold: true,
                })

                if (this.works.length > 0) {
                  Row() {
                    GlassReelCounter({
                      value: this.activeCountValue(),
                      fontSizeVp: 12,
                      textColor: this.headerInkColor(),
                      animateOnMount: false,
                    })
                  }
                  .padding({ left: 7, right: 7, top: 1, bottom: 1 })
                  .backgroundColor(this.headerPillBgColor())
                  .border({
                    width: 0.7,
                    color: this.headerPillBorderColor(),
                  })
                  .borderRadius(10)
                }
              }
              .opacity(Math.max(0, Math.min(1, (this.headerReveal - 0.35) / 0.65)))
              .translate({ y: (1 - this.headerReveal) * -8 })
              .scale({ x: 0.94 + 0.06 * this.headerReveal, y: 0.94 + 0.06 * this.headerReveal })
              .hitTestBehavior(this.headerReveal > 0.5 ? HitTestMode.Default : HitTestMode.None)

              // Collapsed Compact Frosted Filter Capsule (tap to scroll top & bloom header!)
              Row({ space: 5 }) {
                Text(this.compactPillLabel())
                  .fontSize(12.5)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.headerInkColor())
                  .maxLines(1)
                SymbolGlyph($r('sys.symbol.chevron_up'))
                  .fontSize(10.5)
                  .fontColor([this.headerSubInkColor()])
              }
              .height(30)
              .padding({ left: 11, right: 10 })
              .backgroundColor(this.headerPillBgColor())
              .border({
                width: 0.8,
                color: this.headerPillBorderColor(),
              })
              .borderRadius(15)
              .opacity(Math.max(0, Math.min(1, (0.55 - this.headerReveal) / 0.55)))
              .translate({ y: this.headerReveal * 8 })
              .scale({ x: 1.0 - 0.06 * this.headerReveal, y: 1.0 - 0.06 * this.headerReveal })
              .hitTestBehavior(this.headerReveal <= 0.5 ? HitTestMode.Default : HitTestMode.None)
              .onClick(() => {
                HapticHelper.light();
                this.setHeaderCollapsed(false);
                try {
                  this.scrollerForCategory(this.filterIndex).scrollEdge(Edge.Top);
                } catch (_e) {}
              })
            }
            .height(34)

            Blank()

            if (this.works.length > 0) {
              // Quick Roam (漫游) Entry Capsule
              Button({ type: ButtonType.Capsule }) {
                Row({ space: 4 }) {
                  SymbolGlyph($r('sys.symbol.play_round_rectangle_fill'))
                    .fontSize(12.5)
                    .fontColor([this.headerInkColor()])
                  Text('漫游')
                    .fontSize(12)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.headerInkColor())
                    .maxLines(1)
                }
                .padding({ left: 10, right: 11 })
              }
              .height(32)
              .backgroundColor(this.headerPillBgColor())
              .border({
                width: 0.8,
                color: this.headerPillBorderColor(),
              })
              .flexShrink(0)
              .onClick(() => {
                HapticHelper.light();
                this.onOpenRoam();
              })

              // 3-Mode Display Toggle: 2-Col Album -> 3-Col Pure Photo -> 1-Card Wanxiangqi Holographic Showcase
              Button({ type: ButtonType.Circle }) {
                SymbolGlyph(this.viewModeSymbol())
                  .fontSize(14)
                  .fontColor([
                    this.isCardMode()
                      ? Color.White
                      : this.headerInkColor()
                  ])
              }
              .width(32)
              .height(32)
              .backgroundColor(
                this.isCardMode()
                  ? themeAccentColor(this.galleryThemeId, this.isDarkMode)
                  : this.headerPillBgColor()
              )
              .border({
                width: this.isCardMode() ? 1.0 : 0.8,
                color: this.isCardMode()
                  ? (this.headerIsDarkOptical() ? 'rgba(255,255,255,0.58)' : themeAccentColor(this.galleryThemeId, this.isDarkMode))
                  : this.headerPillBorderColor(),
              })
              .shadow(this.isCardMode() ? { radius: 10, color: 'rgba(0,0,0,0.22)', offsetY: 2 } : { radius: 0, color: Color.Transparent })
              .flexShrink(0)
              .onClick(() => {
                HapticHelper.tick();
                this.getUIContext().animateTo({ curve: activeLensGlideCurve(this.motionStyle) }, () => {
                  this.onCycleViewMode();
                });
              })

              // Search Bar Toggle
              Button({ type: ButtonType.Circle }) {
                SymbolGlyph($r('sys.symbol.magnifyingglass'))
                  .fontSize(13.5)
                  .fontColor([
                    this.searchOpen || this.searchKeyword || this.quickFacet !== 'all'
                      ? Color.White
                      : this.headerInkColor()
                  ])
              }
              .width(32)
              .height(32)
              .backgroundColor(
                this.searchOpen || this.searchKeyword || this.quickFacet !== 'all'
                  ? themeAccentColor(this.galleryThemeId, this.isDarkMode)
                  : this.headerPillBgColor()
              )
              .border({
                width: 0.8,
                color: this.searchOpen || this.searchKeyword || this.quickFacet !== 'all'
                  ? themeAccentColor(this.galleryThemeId, this.isDarkMode)
                  : this.headerPillBorderColor(),
              })
              .flexShrink(0)
              .onClick(() => {
                HapticHelper.tick();
                this.getUIContext().animateTo({ curve: SPRING_POP_IN }, () => {
                  this.searchOpen = !this.searchOpen;
                  if (this.searchOpen) {
                    this.setHeaderCollapsed(false);
                  } else {
                    if (this.searchKeyword || this.quickFacet !== 'all') {
                      this.searchKeyword = '';
                      this.quickFacet = 'all';
                      this.rebuildSources();
                    }
                  }
                });
              })

              // Sort Menu in 2-col/3-col OR Instant True-Random Re-Shuffle button in 1-card Talent Showcase!
              if (this.isCardMode()) {
                Button({ type: ButtonType.Circle }) {
                  SymbolGlyph($r('sys.symbol.shuffle'))
                    .fontSize(13.5)
                    .fontColor([this.headerInkColor()])
                }
                .width(32)
                .height(32)
                .backgroundColor(this.headerPillBgColor())
                .border({
                  width: 0.8,
                  color: this.headerPillBorderColor(),
                })
                .flexShrink(0)
                .onClick(() => {
                  HapticHelper.light();
                  this.localShuffleNonce += 1;
                  this.onShowToast('info', '已重新随机洗牌');
                })
              } else {
                Button({ type: ButtonType.Circle }) {
                  SymbolGlyph(this.sortMode === 'random' ? $r('sys.symbol.shuffle') : $r('sys.symbol.sort'))
                    .fontSize(13.5)
                    .fontColor([
                      this.sortMode !== 'parsed'
                        ? Color.White
                        : this.headerInkColor()
                    ])
                }
                .width(32)
                .height(32)
                .backgroundColor(
                  this.sortMode !== 'parsed'
                    ? themeAccentColor(this.galleryThemeId, this.isDarkMode)
                    : this.headerPillBgColor()
                )
                .border({
                  width: 0.8,
                  color: this.sortMode !== 'parsed'
                    ? (this.headerIsDarkOptical() ? 'rgba(255,255,255,0.52)' : themeAccentColor(this.galleryThemeId, this.isDarkMode))
                    : this.headerPillBorderColor(),
                })
                .flexShrink(0)
                .bindMenu(this.sortMenu())
              }
            }

            // Top-Right Settings Gear Icon Entry (with tiny amber dot badge when Cookie is unverified)
            Stack({ alignContent: Alignment.TopEnd }) {
              Button({ type: ButtonType.Circle }) {
                SymbolGlyph($r('sys.symbol.gearshape_fill'))
                  .fontSize(15)
                  .fontColor([this.headerInkColor()])
              }
              .width(32)
              .height(32)
              .backgroundColor(this.headerPillBgColor())
              .border({
                width: 0.8,
                color: this.headerPillBorderColor(),
              })
              .onClick(() => {
                HapticHelper.light();
                this.onOpenSettings();
              })

              if (!this.accountStatus.verified) {
                Circle()
                  .width(7.5)
                  .height(7.5)
                  .fill('#F59E0B')
                  .stroke(this.headerIsDarkOptical() ? '#18181B' : '#FFFFFF')
                  .strokeWidth(1.2)
                  .margin({ top: 1, right: 1 })
                  .hitTestBehavior(HitTestMode.None)
              }
            }
            .flexShrink(0)
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: this.topSafeHeight + 8 })
        }
        .width('100%')
        .height(this.getHeaderCurrentHeight())
        .backgroundColor(Color.Transparent)

        // 2) Gallery Content Body (full-bleed so 1-card Wanxiangqi neighbors peek cleanly from screen edges!)
        Column({ space: 8 }) {
          // LiquidGlass Droplet Budding & Melting Search Bar
          if (this.searchOpen && this.works.length > 0) {
            Column() {
              GalleryGlassSearchBar({
                searchText: $searchKeyword,
                quickFacet: $quickFacet,
                placeholderText: '搜索标题 / 作者 / 标签 / ID',
                onSearchTextChange: (_val: string) => {
                  if (this.searchTimerId >= 0) {
                    clearTimeout(this.searchTimerId);
                  }
                  this.searchTimerId = setTimeout(() => {
                    this.searchTimerId = -1;
                    this.rebuildSources();
                  }, 110);
                },
                onFacetChange: (_facet: string) => {
                  this.rebuildSources();
                },
              })
            }
            .width('100%')
            .padding({ left: 16, right: 16, top: 2 })
            .transition(springToolbarTransition(this.motionStyle))
          }

          // Active Author Filter Banner
          if (this.authorFilterName.length > 0) {
            Column() {
              Row({ space: 8 }) {
                SymbolGlyph($r('sys.symbol.person'))
                  .fontSize(13)
                  .fontColor([themeAccentColor(this.galleryThemeId, this.isDarkMode)])
                Text(`仅显示 @${this.authorFilterName}`)
                  .fontSize(12)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(themeAccentColor(this.galleryThemeId, this.isDarkMode))
                  .layoutWeight(1)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                Text('清除')
                  .fontSize(12)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(themeAccentColor(this.galleryThemeId, this.isDarkMode))
                  .onClick(() => {
                    HapticHelper.tick();
                    this.authorFilterName = '';
                    this.rebuildSources();
                  })
              }
              .width('100%')
              .padding({ left: 12, right: 12, top: 7, bottom: 7 })
              .backgroundColor(themeAccentSoftBg(this.galleryThemeId, this.isDarkMode))
              .borderRadius(12)
            }
            .width('100%')
            .padding({ left: 16, right: 16 })
            .transition(springToolbarTransition(this.motionStyle))
          }

          // Collapsible Filter Chips + Colored Tag Ribbon Tray (numeric height animation, zero resting blur!)
          Column({ space: 7 }) {
            // Category Filter Chips + Batch Toggle Row
            Row({ space: 8 }) {
              Scroll(this.filterChipScroller) {
                Row({ space: 6 }) {
                  ForEach([0, 1, 2, 3, 4, 5], (idx: number) => {
                    Button({ type: ButtonType.Capsule }) {
                      Row({ space: 3 }) {
                        if (idx === 1) {
                          SymbolGlyph($r('sys.symbol.heart_fill'))
                            .fontSize(10)
                            .fontColor([this.filterIndex === idx ? Color.White : '#FB7185'])
                        }
                        Text(
                          this.catCounts[idx] > 0 && idx > 0
                            ? `${FILTER_LABELS[idx]} ${this.catCounts[idx]}`
                            : FILTER_LABELS[idx]
                        )
                          .fontSize(12)
                          .fontWeight(this.filterIndex === idx ? FontWeight.Medium : FontWeight.Normal)
                          .fontColor(
                            this.filterIndex === idx
                              ? Color.White
                              : themeTextSecondary(this.paperTheme, this.galleryThemeId, this.isDarkMode)
                          )
                          .maxLines(1)
                      }
                      .padding({ left: 11, right: 11 })
                    }
                    .height(30)
                    .backgroundColor(
                      this.filterIndex === idx
                        ? themeAccentColor(this.galleryThemeId, this.isDarkMode)
                        : themeCardSurface(this.galleryThemeId, this.isDarkMode, this.translucentCards)
                    )
                    .border({
                      width: this.filterIndex === idx
                        ? (this.headerIsDarkOptical() ? 1.0 : 0)
                        : 0.8,
                      color: this.filterIndex === idx
                        ? 'rgba(255,255,255,0.55)'
                        : themeCardRim(this.galleryThemeId, this.isDarkMode, this.translucentCards),
                    })
                    .shadow(this.filterIndex === idx && this.headerIsDarkOptical()
                      ? { radius: 10, color: 'rgba(0,0,0,0.22)', offsetY: 2 }
                      : { radius: 0, color: Color.Transparent })
                    .animation({ curve: activeLensGlideCurve(this.motionStyle) })
                    .flexShrink(0)
                    .onClick(() => {
                      this.selectCategoryChip(idx);
                    })
                  }, (idx: number) => `fchip_${idx}`)
                }
                .padding({ right: 12 })
              }
              .scrollable(ScrollDirection.Horizontal)
              .align(Alignment.Start)
              .scrollBar(BarState.Off)
              .fadingEdge(true, { fadingEdgeLength: LengthMetrics.vp(16) })
              .layoutWeight(1)

              if (this.works.length > 0) {
                Button({ type: ButtonType.Capsule }) {
                  Text(this.batchMode ? '完成' : '多选')
                    .fontSize(12)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(
                      this.batchMode
                        ? themeAccentColor(this.galleryThemeId, this.isDarkMode)
                        : themeTextSecondary(this.paperTheme, this.galleryThemeId, this.isDarkMode)
                    )
                    .maxLines(1)
                    .padding({ left: 12, right: 12 })
                }
                .height(30)
                .backgroundColor(
                  this.batchMode
                    ? themeAccentSoftBg(this.galleryThemeId, this.isDarkMode)
                    : themeCardSurface(this.galleryThemeId, this.isDarkMode, this.translucentCards)
                )
                .border({
                  width: !this.batchMode ? 0.8 : 0.9,
                  color: this.batchMode
                    ? themeAccentColor(this.galleryThemeId, this.isDarkMode)
                    : themeCardRim(this.galleryThemeId, this.isDarkMode, this.translucentCards),
                })
                .flexShrink(0)
                .onClick(() => {
                  HapticHelper.light();
                  this.getUIContext().animateTo({ curve: SPRING_POP_IN }, () => {
                    this.batchMode = !this.batchMode;
                    if (this.batchMode) {
                      this.setHeaderCollapsed(false);
                    } else {
                      this.selectedIds = [];
                    }
                  });
                })
              }
            }
            .width('100%')

            // iOS-Style Colored Tag Filter Ribbon
            if (this.hasTagRow()) {
              Scroll(this.tagChipScroller) {
                Row({ space: 6 }) {
                  ForEach(this.tags, (tag: GalleryTag) => {
                    Row({ space: 5 }) {
                      Circle()
                        .width(7.5)
                        .height(7.5)
                        .fill(this.activeTagId === tag.id ? tagSolidFg(tag.color) : tag.color)

                      Text(
                        this.cachedTagCount(tag.id) > 0
                          ? `${tag.name} ${this.cachedTagCount(tag.id)}`
                          : tag.name
                      )
                        .fontSize(11)
                        .fontWeight(this.activeTagId === tag.id ? FontWeight.Medium : FontWeight.Normal)
                        .fontColor(
                          this.activeTagId === tag.id
                            ? tagSolidFg(tag.color)
                            : tagReadableText(tag.color, this.isDarkMode)
                        )
                        .maxLines(1)
                    }
                    .height(26)
                    .padding({ left: 9, right: 10 })
                    .borderRadius(13)
                    .backgroundColor(
                      this.activeTagId === tag.id ? tag.color : tagSoftBg(tag.color, this.isDarkMode)
                    )
                    .border({
                      width: 0.9,
                      color: this.activeTagId === tag.id ? tag.color : tagBorderRim(tag.color, this.isDarkMode),
                    })
                    .animation({ curve: activeLensGlideCurve(this.motionStyle) })
                    .flexShrink(0)
                    .onClick(() => {
                      HapticHelper.light();
                      this.activeTagId = this.activeTagId === tag.id ? '' : tag.id;
                      this.rebuildSources();
                    })
                    .gesture(
                      LongPressGesture({ duration: 380 })
                        .onAction(() => {
                          HapticHelper.medium();
                          this.onOpenTagManager();
                        })
                    )
                  }, (tag: GalleryTag) => `gtag_${tag.id}_${tag.name}_${tag.color}_${this.activeTagId === tag.id ? 1 : 0}_${this.cachedTagCount(tag.id)}`)

                  Row({ space: 3 }) {
                    SymbolGlyph($r('sys.symbol.plus'))
                      .fontSize(10.5)
                      .fontColor([themeTextSecondary(this.paperTheme, this.galleryThemeId, this.isDarkMode)])
                    Text(this.tags.length === 0 ? '新建彩色标签' : '标签')
                      .fontSize(11)
                      .fontColor(themeTextSecondary(this.paperTheme, this.galleryThemeId, this.isDarkMode))
                      .maxLines(1)
                  }
                  .height(26)
                  .padding({ left: 9, right: 10 })
                  .borderRadius(13)
                  .backgroundColor(themePillBg(this.paperTheme, this.galleryThemeId, this.isDarkMode, this.translucentCards))
                  .border({ width: 0.75, color: themeCardRim(this.galleryThemeId, this.isDarkMode, this.translucentCards) })
                  .flexShrink(0)
                  .onClick(() => {
                    HapticHelper.light();
                    this.onOpenTagManager();
                  })
                }
                .padding({ right: 12 })
              }
              .width('100%')
              .align(Alignment.Start)
              .scrollable(ScrollDirection.Horizontal)
              .scrollBar(BarState.Off)
              .fadingEdge(true, { fadingEdgeLength: LengthMetrics.vp(14) })
            }
          }
          .width('100%')
          .padding({ left: 16, right: 16 })
          .height(Math.max(0, this.getTrayFullHeight() * this.trayReveal))
          .opacity(Math.max(0, Math.min(1, this.trayReveal)))
          .translate({ y: (1 - this.trayReveal) * -10 })
          .clip(true)

          // Live Parsing Card
          if (this.parsing || this.statusMessage.length > 0) {
            Column() {
              Row({ space: 10 }) {
                if (this.parsing) {
                  LoadingProgress()
                    .width(18)
                    .height(18)
                    .color(themeAccentColor(this.galleryThemeId, this.isDarkMode))
                }
                Column({ space: 2 }) {
                  Text(this.statusMessage || '正在解析链接…')
                    .fontSize(12)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(themeAccentColor(this.galleryThemeId, this.isDarkMode))
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  if (this.parsing) {
                    Text('完成后将自动置顶到画廊')
                      .fontSize(10)
                      .fontColor(themeTextTertiary(this.paperTheme, this.galleryThemeId, this.isDarkMode))
                  }
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start)
              }
              .width('100%')
              .padding({ left: 12, right: 12, top: 9, bottom: 9 })
              .backgroundColor(themeAccentSoftBg(this.galleryThemeId, this.isDarkMode))
              .borderRadius(14)
            }
            .width('100%')
            .padding({ left: 16, right: 16 })
            .transition(springToolbarTransition(this.motionStyle))
          }

          // Batch Actions Toolbar (Tag + Share + Cache + Remove)
          if (this.batchMode) {
            Column() {
              Row({ space: 6 }) {
                Text(`已选 ${this.selectedIds.length}`)
                  .fontSize(11)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(themeAccentColor(this.galleryThemeId, this.isDarkMode))
                  .padding({ left: 7, right: 7, top: 4, bottom: 4 })
                  .backgroundColor(themeAccentSoftBg(this.galleryThemeId, this.isDarkMode))
                  .borderRadius(10)

                Blank()

                Button('贴标签')
                  .height(28)
                  .fontSize(11)
                  .fontColor(themeTextPrimary(this.paperTheme, this.galleryThemeId, this.isDarkMode))
                  .backgroundColor(themePillBg(this.paperTheme, this.galleryThemeId, this.isDarkMode, this.translucentCards))
                  .borderRadius(14)
                  .padding({ left: 10, right: 10 })
                  .enabled(this.selectedIds.length > 0)
                  .onClick(() => {
                    this.onOpenTagForBatch(this.selectedIds.slice());
                  })

                Button(this.busySharing ? '准备中' : '分享')
                  .height(28)
                  .fontSize(11)
                  .fontColor(Color.White)
                  .backgroundColor(themeAccentColor(this.galleryThemeId, this.isDarkMode))
                  .borderRadius(14)
                  .padding({ left: 10, right: 10 })
                  .enabled(this.selectedIds.length > 0 && !this.busySharing)
                  .onClick(() => {
                    const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
                    this.onShareBatchWorks(ctx, this.selectedWorksList());
                  })

                Button('缓存')
                  .height(28)
                  .fontSize(11)
                  .fontColor(themeAccentColor(this.galleryThemeId, this.isDarkMode))
                  .backgroundColor(themeAccentSoftBg(this.galleryThemeId, this.isDarkMode))
                  .borderRadius(14)
                  .padding({ left: 10, right: 10 })
                  .enabled(this.selectedIds.length > 0)
                  .onClick(() => {
                    this.onBatchDownload(this.selectedWorksList());
                  })

                Button('移除')
                  .height(28)
                  .fontSize(11)
                  .fontColor($r('app.color.danger_text'))
                  .backgroundColor($r('app.color.danger_bg'))
                  .borderRadius(14)
                  .padding({ left: 10, right: 10 })
                  .enabled(this.selectedIds.length > 0)
                  .onClick(() => {
                    this.confirmBatchRemove();
                  })
              }
              .width('100%')
              .padding({ left: 10, right: 10, top: 8, bottom: 8 })
              .backgroundColor(themeCardSurface(this.galleryThemeId, this.isDarkMode, this.translucentCards))
              .borderRadius(14)
              .border({ width: 1, color: themeAccentColor(this.galleryThemeId, this.isDarkMode) })
            }
            .width('100%')
            .padding({ left: 16, right: 16 })
            .transition(springToolbarTransition(this.motionStyle))
          }

          // Dedicated Single-Stage 1-Card Wanxiangqi Talent Deck (120fps, GPU Ice-Water Shatter, True Random, Auto Sound/Video!)
          if (this.isCardMode()) {
            if (this.activeCategoryWorks.length === 0) {
              Column() {
                Column({ space: 10 }) {
                  Column() {
                    SymbolGlyph(this.filterIndex === 1 ? $r('sys.symbol.heart') : $r('sys.symbol.picture'))
                      .fontSize(26)
                      .fontColor([themeAccentColor(this.galleryThemeId, this.isDarkMode)])
                  }
                  .width(56)
                  .height(56)
                  .borderRadius(28)
                  .backgroundColor(themeAccentSoftBg(this.galleryThemeId, this.isDarkMode))
                  .justifyContent(FlexAlign.Center)

                  Text(
                    this.searchKeyword.trim() || this.authorFilterName || this.activeTagId || this.quickFacet !== 'all'
                      ? '没有匹配的作品'
                      : (this.filterIndex === 0
                        ? '画廊还是空的'
                        : (this.filterIndex === 1 ? '在「漫游」双击画面即可收藏作品' : `暂无${FILTER_LABELS[this.filterIndex]}作品`))
                  )
                    .fontSize(14)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(themeTextPrimary(this.paperTheme, this.galleryThemeId, this.isDarkMode))
                    .textAlign(TextAlign.Center)
                }
                .width('84%')
                .padding({ left: 22, right: 22, top: 26, bottom: 26 })
                .backgroundColor(this.isDarkMode ? 'rgba(24, 28, 38, 0.78)' : 'rgba(255, 255, 255, 0.80)')
                .border({ width: 0.9, color: themeCardRim(this.galleryThemeId, this.isDarkMode, true) })
                .borderRadius(22)
              }
              .width('100%')
              .layoutWeight(1)
              .justifyContent(FlexAlign.Center)
              .padding({ bottom: this.bottomSafeHeight + 120 })
            } else {
              TalentCardDeckView({
                works: this.activeCategoryWorks,
                shuffleNonce: this.talentShuffleNonce + this.localShuffleNonce,
                tags: this.tags,
                batchMode: this.batchMode,
                selectedIds: this.selectedIds,
                isActive: this.isActiveTab,
                hidePasteCapsule: this.hidePasteCapsule,
                getSavedCount: (w: AwemeWork) => this.savedAssetsCount(w),
                getTotalAssets: (w: AwemeWork) => this.totalAssets(w),
                onHydrateWork: (w: AwemeWork): AwemeWork => this.onHydrateWork(w),
                onRefreshWork: async (w: AwemeWork): Promise<AwemeWork | null> => {
                  return await this.onRefreshWork(w);
                },
                onTapWork: (w: AwemeWork) => {
                  this.handleCardTap(w);
                },
                onToggleFavorite: (w: AwemeWork) => {
                  this.onToggleFavorite(w);
                },
                onShareWork: (ctx: common.UIAbilityContext, w: AwemeWork) => {
                  this.onShareWork(ctx, w);
                },
                onJumpToRoam: (w: AwemeWork) => {
                  this.onJumpToRoam(w);
                },
                onOpenAuthor: (w: AwemeWork) => {
                  this.onOpenAuthor(w);
                },
                onFilterAuthor: (w: AwemeWork) => {
                  this.authorFilterName = w.authorName;
                  this.setHeaderCollapsed(false);
                  this.rebuildSources();
                },
                onOpenComments: (w: AwemeWork) => {
                  this.onOpenComments(w);
                },
                onOpenTagForWork: (w: AwemeWork) => {
                  this.onOpenTagForWork(w);
                },
                onCopyLink: (w: AwemeWork) => {
                  this.copyShareLink(w);
                },
                onDownloadWork: (w: AwemeWork) => {
                  this.onDownloadWork(w);
                },
                onRemoveWork: (w: AwemeWork) => {
                  this.confirmRemoveSingleWork(w);
                },
              })
                .layoutWeight(1)
            }
          } else {
          // 6-Category Depth-Parallax Swipeable Gallery Grid (2-Col Album / 3-Col Pure Photo)
          Swiper(this.categorySwiperController) {
            ForEach([0, 1, 2, 3, 4, 5], (catIdx: number) => {
              Stack() {
                if (this.catCounts[catIdx] === 0) {
                  // Floating compact empty-state glass card so full-screen live animated shader shines all around!
                  Column() {
                    Column({ space: 10 }) {
                      Column() {
                        SymbolGlyph(catIdx === 1 ? $r('sys.symbol.heart') : $r('sys.symbol.picture'))
                          .fontSize(26)
                          .fontColor([themeAccentColor(this.galleryThemeId, this.isDarkMode)])
                      }
                      .width(56)
                      .height(56)
                      .borderRadius(28)
                      .backgroundColor(themeAccentSoftBg(this.galleryThemeId, this.isDarkMode))
                      .justifyContent(FlexAlign.Center)

                      Text(
                        this.searchKeyword.trim() || this.authorFilterName || this.activeTagId || this.quickFacet !== 'all'
                          ? '没有匹配的作品'
                          : (catIdx === 0
                            ? '画廊还是空的'
                            : (catIdx === 1 ? '在「漫游」双击画面即可收藏作品' : `暂无${FILTER_LABELS[catIdx]}作品`))
                      )
                        .fontSize(14)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(themeTextPrimary(this.paperTheme, this.galleryThemeId, this.isDarkMode))
                        .textAlign(TextAlign.Center)

                      if (catIdx === 0 && !this.searchKeyword.trim() && !this.authorFilterName && !this.activeTagId && this.quickFacet === 'all') {
                        Text('在抖音点「分享 → 拾光影」，或复制链接后点右下角「粘贴」')
                          .fontSize(12)
                          .fontColor(themeTextSecondary(this.paperTheme, this.galleryThemeId, this.isDarkMode))
                          .textAlign(TextAlign.Center)
                      }
                    }
                    .width('84%')
                    .padding({ left: 22, right: 22, top: 26, bottom: 26 })
                    .backgroundColor(this.isDarkMode ? 'rgba(24, 28, 38, 0.78)' : 'rgba(255, 255, 255, 0.80)')
                    .border({ width: 0.9, color: themeCardRim(this.galleryThemeId, this.isDarkMode, true) })
                    .borderRadius(22)
                    .shadow({ radius: 18, color: themeCardShadow(this.isDarkMode, this.paperTheme, this.galleryThemeId), offsetY: 4 })
                  }
                  .width('100%')
                  .height('100%')
                  .justifyContent(FlexAlign.Center)
                  .padding({ bottom: this.bottomSafeHeight + 120 })
                } else {
                  Grid(this.scrollerForCategory(catIdx)) {
                    LazyForEach(this.sources[catIdx], (w: AwemeWork) => {
                      GridItem() {
                        this.workCard(w)
                      }
                    }, (w: AwemeWork) =>
                      `${w.awemeId}_${w.downloaded ? 1 : 0}_${w.favorited ? 1 : 0}_${w.savedToGallery ? 1 : 0}_${this.savedAssetsCount(w)}_${this.totalAssets(w)}_${w.localCoverPath.length}_${(w.tagIds || []).join(',')}_${this.sortMode}_${this.viewMode}_${this.translucentCards ? 'g' : 's'}_${this.galleryThemeId}`)
                  }
                  .columnsTemplate(this.isCompactGrid() ? '1fr 1fr 1fr' : '1fr 1fr')
                  .columnsGap(this.isCompactGrid() ? 7 : 10)
                  .rowsGap(this.isCompactGrid() ? 7 : 10)
                  .cachedCount(this.isCompactGrid() ? 9 : 4)
                  .width('100%')
                  .height('100%')
                  .padding({ left: 16, right: 16 })
                  .contentEndOffset(this.bottomSafeHeight + 150)
                  .scrollBar(BarState.Off)
                  .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
                  .onScrollStart(() => {
                    this.dismissKeyboard();
                  })
                  .onDidScroll((scrollOffset: number, scrollState: ScrollState) => {
                    this.handleGridScroll(catIdx, scrollOffset, scrollState);
                  })
                }
              }
              .width('100%')
              .height('100%')
              .scale({ x: this.pageScales[catIdx], y: this.pageScales[catIdx] })
              .opacity(this.pageOpacities[catIdx])
            }, (catIdx: number) => `cat_page_${catIdx}`)
          }
          .width('100%')
          .layoutWeight(1)
          .index(this.filterIndex)
          .loop(false)
          .indicator(false)
          .duration(300)
          .curve(activeSwipePageCurve(this.motionStyle))
          .effectMode(EdgeEffect.Spring)
          .nestedScroll(SwiperNestedScrollMode.SELF_FIRST)
          .onContentDidScroll((_selIdx: number, index: number, position: number, _mainLen: number) => {
            if (index >= 0 && index < 6) {
              const m = computeDepthMotion(position);
              const nextS = this.pageScales.slice();
              const nextO = this.pageOpacities.slice();
              nextS[index] = m.scale;
              nextO[index] = m.opacity;
              this.pageScales = nextS;
              this.pageOpacities = nextO;
            }
          })
          .onAnimationStart((_index: number, targetIndex: number) => {
            if (targetIndex !== this.filterIndex) {
              HapticHelper.tick();
            }
            this.filterIndex = targetIndex;
            this.filterType = FILTER_TYPES[targetIndex];
            this.activeCategoryWorks = this.categoryLists[targetIndex] ? this.categoryLists[targetIndex].slice() : [];
            if (this.headerCollapsed) {
              this.setHeaderCollapsed(false);
            }
            if (targetIndex <= 1) {
              this.filterChipScroller.scrollEdge(Edge.Start);
            } else if (targetIndex >= 4) {
              this.filterChipScroller.scrollEdge(Edge.End);
            }
          })
          .onChange((index: number) => {
            this.filterIndex = index;
            this.filterType = FILTER_TYPES[index];
            this.activeCategoryWorks = this.categoryLists[index] ? this.categoryLists[index].slice() : [];
            this.pageScales = [1, 1, 1, 1, 1, 1];
            this.pageOpacities = [1, 1, 1, 1, 1, 1];
          })
          }
        }
        .width('100%')
        .layoutWeight(1)
        .padding({ top: 6, bottom: 0 })
      }
      .width('100%')
      .height('100%')

      // Right-Hand Thumb Floating Liquid Glass Paste-Parse Capsule (can be hidden in Settings!)
      if (!this.manualInputOpen && !this.hidePasteCapsule) {
        Column({ space: 6 }) {
          if (this.clipboardHasLink && !this.parsing) {
            Text('检测到链接 · 点粘贴解析')
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor(Color.White)
              .padding({ left: 10, right: 10, top: 4, bottom: 4 })
              .backgroundColor(themeAccentColor(this.galleryThemeId, this.isDarkMode))
              .borderRadius(12)
              .shadow({ radius: 8, color: 'rgba(15,23,42,0.28)', offsetY: 2 })
              .transition(springBadgeTransition(this.motionStyle))
          }

          Row({ space: 6 }) {
            Button({ type: ButtonType.Circle }) {
              SymbolGlyph($r('sys.symbol.link'))
                .fontSize(16)
                .fontColor([themeTextPrimary(this.paperTheme, this.galleryThemeId, this.isDarkMode)])
            }
            .width(38)
            .height(38)
            .backgroundColor(themePillBg(this.paperTheme, this.galleryThemeId, this.isDarkMode, false))
            .onClick(() => {
              HapticHelper.light();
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
              .backgroundColor(themeAccentColor(this.galleryThemeId, this.isDarkMode))
              .borderRadius(19)
            } else {
              // HarmonyOS Security Component PasteButton requires opaque backgroundColor
              PasteButton({
                icon: PasteIconStyle.LINES,
                text: PasteDescription.PASTE,
                buttonType: ButtonType.Capsule,
              })
                .height(38)
                .fontSize(13)
                .iconSize(15)
                .padding({ left: 14, right: 16, top: 8, bottom: 8 })
                .fontColor(Color.White)
                .iconColor(Color.White)
                .backgroundColor(themeAccentColor(this.galleryThemeId, this.isDarkMode))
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
              ? 'rgba(24, 28, 38, 0.90)'
              : 'rgba(255, 255, 255, 0.92)'
          )
          .backgroundBlurStyle(BlurStyle.COMPONENT_THICK)
          .border({
            width: 0.9,
            color: themeCardRim(this.galleryThemeId, this.isDarkMode, true),
          })
          .shadow({
            radius: 16,
            color: this.isDarkMode ? 'rgba(0,0,0,0.48)' : 'rgba(15,23,42,0.14)',
            offsetY: 4,
          })
        }
        .alignItems(HorizontalAlign.End)
        .margin({
          right: 16,
          bottom: (this.bottomSafeHeight > 0 ? this.bottomSafeHeight : 16) + 76,
        })
        .zIndex(15)
        .transition(springBadgeTransition(this.motionStyle))
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Color.Transparent)
    .bindSheet($$this.manualInputOpen, this.manualInputSheet(), {
      height: SheetSize.FIT_CONTENT,
      dragBar: true,
      showClose: false,
      preferType: SheetType.BOTTOM,
      backgroundColor: Color.Transparent,
      systemMaterial: glassSheetSurface(this.paperTheme),
    })
  }
}
