import { common } from '@kit.AbilityKit';
import { LengthMetrics, SymbolGlyphModifier } from '@kit.ArkUI';
import { pasteboard } from '@kit.BasicServicesKit';
import {
  AccountStatus,
  AwemeWork,
  GalleryTag,
  ToastKind,
  WorkFilterType,
  WorkSortMode,
} from '../model/DouyinModels';
import { ArrayDataSource } from '../utils/ArrayDataSource';
import { formatCompactCount } from '../utils/JsonHelper';
import { gridCoverUrl } from '../utils/MediaUrls';
import { extractUrlsFromText } from '../utils/UrlParser';
import { computeDepthMotion } from './LiquidGlassControls';
import { SpringTouchCard } from './SpringPaperEffects';
import {
  SPRING_POP_IN,
  activeLensGlideCurve,
  activeSwipePageCurve,
  glassSheetSurface,
  springBadgeTransition,
  springToolbarTransition,
  tagBorderRim,
  tagReadableText,
  tagSoftBg,
  tagSolidFg,
  themeBorderColor,
  themeCardBg,
  themeCardShadow,
  themeInputBg,
  themePillBg,
  themeTextPrimary,
  themeTextSecondary,
  themeTextTertiary,
} from '../utils/ThemeAndSpring';

const FILTER_TYPES: WorkFilterType[] = ['all', 'favorited', 'video', 'gallery', 'live_photo', 'unsaved'];
const FILTER_LABELS: string[] = ['全部', '收藏', '视频', '图文', '实况', '未存'];

@Component
export struct ParseView {
  @StorageProp('topSafeHeight') topSafeHeight: number = 38;
  @StorageProp('bottomSafeHeight') bottomSafeHeight: number = 24;
  @StorageProp('isDarkMode') isDarkMode: boolean = false;
  @StorageProp('paperThemeActive') paperTheme: boolean = false;
  @StorageProp('galleryThemeId') galleryThemeId: string = 'sky';
  @StorageProp('motionStyle') motionStyle: string = 'bouncy';

  @State linkInput: string = '';
  @State filterIndex: number = 0;
  @State filterType: WorkFilterType = 'all';
  @State activeTagId: string = '';
  @State sortMode: WorkSortMode = 'parsed';
  @State searchOpen: boolean = false;
  @State searchKeyword: string = '';
  @State authorFilterName: string = '';
  @State batchMode: boolean = false;
  @State selectedIds: string[] = [];
  @State manualInputOpen: boolean = false;
  @State catCounts: number[] = [0, 0, 0, 0, 0, 0];
  @State clipboardHasLink: boolean = false;
  @State pageScales: number[] = [1, 1, 1, 1, 1, 1];
  @State pageOpacities: number[] = [1, 1, 1, 1, 1, 1];

  @Link @Watch('onWorksChanged') works: AwemeWork[];
  @Prop @Watch('onTagsChanged') tags: GalleryTag[] = [];
  @Prop compactGrid: boolean = false;
  @Prop parsing: boolean = false;
  @Prop statusMessage: string = '';
  @Prop downloadingId: string = '';
  @Prop busySharing: boolean = false;
  @Prop accountStatus: AccountStatus = new AccountStatus();
  @Prop @Watch('onParseSuccessTickChanged') parseSuccessTick: number = 0;
  @Prop autoParseOnPaste: boolean = true;
  @Prop @Watch('onClipboardCheckTick') clipboardCheckTick: number = 0;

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
  private searchTimerId: number = -1;
  private lastPastedChangeCount: number = -1;

  onParseLinks: (rawText: string, autoDownload: boolean) => void = (_t: string, _a: boolean) => {};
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
  onToggleCompactGrid: () => void = () => {};
  onOpenComments: (work: AwemeWork) => void = (_w: AwemeWork) => {};
  onOpenAuthor: (work: AwemeWork) => void = (_w: AwemeWork) => {};
  onRemoveWork: (awemeId: string, deleteFiles: boolean) => void = (_id: string, _del: boolean) => {};
  onBatchDownload: (works: AwemeWork[]) => void = (_list: AwemeWork[]) => {};
  onBatchRemove: (ids: string[], deleteFiles: boolean) => void = (_ids: string[], _del: boolean) => {};
  onOpenSettings: () => void = () => {};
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

  private setManualInputOpen(open: boolean): void {
    this.manualInputOpen = open;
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
    const counts: number[] = [0, 0, 0, 0, 0, 0];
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

  private countWorksWithTag(tagId: string): number {
    let n = 0;
    for (let i = 0; i < this.works.length; i++) {
      const tids = this.works[i].tagIds;
      if (Array.isArray(tids) && tids.indexOf(tagId) >= 0) {
        n += 1;
      }
    }
    return n;
  }

  private filteredWorksFor(type: WorkFilterType): AwemeWork[] {
    const q = this.searchKeyword.trim().toLowerCase();
    const af = this.authorFilterName.trim();
    const tid = this.activeTagId;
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

  private selectCategoryChip(idx: number): void {
    if (idx === this.filterIndex || idx < 0 || idx >= FILTER_TYPES.length) {
      return;
    }
    const mode = Math.abs(idx - this.filterIndex) > 1
      ? SwiperAnimationMode.FAST_ANIMATION
      : SwiperAnimationMode.DEFAULT_ANIMATION;
    // Imperative-only switch avoids fighting declarative `.index()` and delivers smooth 120Hz spring motion!
    this.categorySwiperController.changeIndex(idx, mode);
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
      return this.compactGrid ? `实况` : `实况 ${cnt}P`;
    }
    if (w.mediaType === 'gallery') {
      return this.compactGrid ? `${cnt}P` : `图文 ${cnt}P`;
    }
    return this.compactGrid ? (w.durationText || '视频') : '视频';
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

  private confirmRemoveSingleWork(w: AwemeWork): void {
    this.getUIContext().showAlertDialog({
      title: '移出画廊？',
      message: `可将「${(w.title || w.awemeId).slice(0, 26)}」仅从列表移除，或同时清理本地沙箱缓存文件（已存系统相册的副本不受影响）。`,
      autoCancel: true,
      alignment: DialogAlignment.Bottom,
      offset: { dx: 0, dy: -20 },
      buttons: [
        {
          value: '仅移出列表',
          action: () => {
            this.onRemoveWork(w.awemeId, false);
          },
        },
        {
          value: '移除并清理缓存',
          fontColor: $r('app.color.danger_text'),
          action: () => {
            this.onRemoveWork(w.awemeId, true);
          },
        },
        {
          value: '取消',
          action: () => {},
        },
      ],
    });
  }

  private confirmBatchRemove(): void {
    if (this.selectedIds.length === 0) {
      return;
    }
    const ids = this.selectedIds.slice();
    this.getUIContext().showAlertDialog({
      title: `移除选中的 ${ids.length} 个作品？`,
      message: '已保存到系统相册的照片和视频不会被删除。',
      autoCancel: true,
      alignment: DialogAlignment.Bottom,
      offset: { dx: 0, dy: -20 },
      buttons: [
        {
          value: '仅移出列表',
          action: () => {
            this.selectedIds = [];
            this.batchMode = false;
            this.onBatchRemove(ids, false);
          },
        },
        {
          value: '移除并清缓存',
          fontColor: $r('app.color.danger_text'),
          action: () => {
            this.selectedIds = [];
            this.batchMode = false;
            this.onBatchRemove(ids, true);
          },
        },
        {
          value: '取消',
          action: () => {},
        },
      ],
    });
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
        symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.play_round_rectangle')),
        content: '从这里开始漫游',
      })
        .onClick(() => {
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
          this.onToggleFavorite(w);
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
          this.confirmRemoveSingleWork(w);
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
              .margin(6)
              .onChange(() => {
                this.toggleSelected(w.awemeId);
              })
          } else if (w.favorited) {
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
            if (!this.compactGrid && w.mediaType === 'gallery' && (w.hasMusic || (w.musicUrls?.length ?? 0) > 0 || (w.localMusicPath?.length ?? 0) > 0)) {
              Row() {
                SymbolGlyph($r('sys.symbol.music_fill'))
                  .fontSize(11)
                  .fontColor([Color.White])
              }
              .padding({ left: 6, right: 6, top: 3, bottom: 3 })
              .backgroundColor('rgba(17,24,39,0.70)')
              .borderRadius(10)
            }
            Text(this.badgeLabel(w))
              .fontSize(this.compactGrid ? 9 : 10)
              .fontWeight(FontWeight.Medium)
              .fontColor(Color.White)
              .padding({ left: this.compactGrid ? 5 : 7, right: this.compactGrid ? 5 : 7, top: 2.5, bottom: 2.5 })
              .backgroundColor(w.isLivePhoto ? 'rgba(245,158,11,0.92)' : 'rgba(17,24,39,0.70)')
              .borderRadius(9)
          }
          .width('100%')
          .padding(this.compactGrid ? 6 : 8)
          .hitTestBehavior(HitTestMode.None)

          Column() {
            Blank()
            Row() {
              if (this.compactGrid) {
                if (this.workTagColors(w).length > 0) {
                  Row({ space: 3 }) {
                    ForEach(this.workTagColors(w), (c: string, ti: number) => {
                      Circle().width(6.5).height(6.5).fill(c).stroke(Color.White).strokeWidth(0.7)
                    }, (c: string, ti: number) => `ct_${w.awemeId}_${ti}_${c}`)
                  }
                }
                Blank()
                if (this.savedAssetsCount(w) > 0) {
                  SymbolGlyph($r('sys.symbol.checkmark_circle_fill'))
                    .fontSize(12)
                    .fontColor(['#6EE7B7'])
                }
              } else {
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
          this.handleCardTap(w);
        })

        // Editorial metadata area shown in 2-column album mode (hidden in 3-column pure photo mode)
        if (!this.compactGrid) {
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

            Row({ space: 5 }) {
              Text(`@${w.authorName}`)
                .fontSize(11)
                .fontColor($r('app.color.accent'))
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1)
                .onClick(() => {
                  this.onOpenAuthor(w);
                })

              if (this.workTagColors(w).length > 0) {
                Row({ space: 3 }) {
                  ForEach(this.workTagColors(w), (c: string, ti: number) => {
                    Circle().width(6.5).height(6.5).fill(c)
                  }, (c: string, ti: number) => `et_${w.awemeId}_${ti}_${c}`)
                }
                .onClick(() => {
                  this.onOpenTagForWork(w);
                })
              }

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
      }
      .width('100%')
      .backgroundColor(themeCardBg(this.paperTheme))
      .borderRadius(this.compactGrid ? 12 : 16)
      .clip(true)
      .shadow({ radius: 10, color: themeCardShadow(this.isDarkMode, this.paperTheme), offsetY: 2 })
      .border({
        width: this.isSelected(w.awemeId) ? 2 : (this.paperTheme ? 0.75 : 0),
        color: this.isSelected(w.awemeId) ? $r('app.color.accent') : themeBorderColor(this.paperTheme),
      })
      .bindContextMenu(this.cardContextMenu(w), ResponseType.LongPress)
    }
  }

  @Builder
  manualInputSheet() {
    Column({ space: 12 }) {
      Row() {
        Text('解析抖音链接')
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(themeTextPrimary(this.paperTheme))
          .layoutWeight(1)

        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.xmark'))
            .fontSize(14)
            .fontColor([themeTextSecondary(this.paperTheme)])
        }
        .width(30)
        .height(30)
        .backgroundColor(themePillBg(this.paperTheme))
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
          .fontColor(themeTextPrimary(this.paperTheme))
          .placeholderColor(themeTextTertiary(this.paperTheme))
          .backgroundColor(themeInputBg(this.paperTheme))
          .borderRadius(14)
          .padding({ left: 12, right: 34, top: 10, bottom: 10 })
          .onChange((val: string) => {
            this.linkInput = val;
          })

        if (this.linkInput.length > 0) {
          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.xmark_circle_fill'))
              .fontSize(18)
              .fontColor([themeTextTertiary(this.paperTheme)])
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
          .fontColor(themeTextPrimary(this.paperTheme))
          .iconColor($r('app.color.accent'))
          .backgroundColor(themePillBg(this.paperTheme))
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
      Column({ space: 9 }) {
        // Gallery Header Row (Clean, Balanced, Zero Clutter)
        Row({ space: 7 }) {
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
            // Quick Roam (漫游) Entry Capsule — full-screen immersive Douyin feed without cluttering bottom tabs
            Button({ type: ButtonType.Capsule }) {
              Row({ space: 4 }) {
                SymbolGlyph($r('sys.symbol.play_round_rectangle_fill'))
                  .fontSize(13)
                  .fontColor([$r('app.color.accent')])
                Text('漫游')
                  .fontSize(12)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.accent'))
                  .maxLines(1)
              }
              .padding({ left: 10, right: 11 })
            }
            .height(32)
            .backgroundColor($r('app.color.accent_soft'))
            .flexShrink(0)
            .onClick(() => {
              this.onOpenRoam();
            })

            // 2-Column Album <-> 3-Column Pure Photo Grid Toggle
            Button({ type: ButtonType.Circle }) {
              SymbolGlyph(
                this.compactGrid ? $r('sys.symbol.square_grid_2x2') : $r('sys.symbol.grid')
              )
                .fontSize(14)
                .fontColor([themeTextPrimary(this.paperTheme)])
            }
            .width(32)
            .height(32)
            .backgroundColor(themeCardBg(this.paperTheme))
            .border({ width: this.paperTheme ? 0.75 : 0, color: themeBorderColor(this.paperTheme) })
            .flexShrink(0)
            .onClick(() => {
              this.getUIContext().animateTo({ curve: activeLensGlideCurve(this.motionStyle) }, () => {
                this.onToggleCompactGrid();
              });
            })

            Button({ type: ButtonType.Circle }) {
              SymbolGlyph($r('sys.symbol.magnifyingglass'))
                .fontSize(14)
                .fontColor([this.searchOpen || this.searchKeyword ? $r('app.color.accent') : themeTextPrimary(this.paperTheme)])
            }
            .width(32)
            .height(32)
            .backgroundColor(this.searchOpen || this.searchKeyword ? $r('app.color.accent_soft') : themeCardBg(this.paperTheme))
            .border({ width: this.paperTheme && !(this.searchOpen || this.searchKeyword) ? 0.75 : 0, color: themeBorderColor(this.paperTheme) })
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

            Button({ type: ButtonType.Circle }) {
              SymbolGlyph($r('sys.symbol.sort'))
                .fontSize(14)
                .fontColor([this.sortMode !== 'parsed' ? $r('app.color.accent') : themeTextPrimary(this.paperTheme)])
            }
            .width(32)
            .height(32)
            .backgroundColor(this.sortMode !== 'parsed' ? $r('app.color.accent_soft') : themeCardBg(this.paperTheme))
            .border({ width: this.paperTheme && this.sortMode === 'parsed' ? 0.75 : 0, color: themeBorderColor(this.paperTheme) })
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

        // Expandable Search Bar (searches title, author, ID, AND tag names!)
        if (this.searchOpen && this.works.length > 0) {
          Row({ space: 8 }) {
            SymbolGlyph($r('sys.symbol.magnifyingglass'))
              .fontSize(15)
              .fontColor([themeTextTertiary(this.paperTheme)])
            TextInput({ placeholder: '搜索标题 / 作者 / 标签 / 作品 ID', text: this.searchKeyword })
              .layoutWeight(1)
              .height(34)
              .fontSize(13)
              .fontColor(themeTextPrimary(this.paperTheme))
              .placeholderColor(themeTextTertiary(this.paperTheme))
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
                  .fontColor([themeTextTertiary(this.paperTheme)])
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
          .border({ width: this.paperTheme ? 0.75 : 0, color: themeBorderColor(this.paperTheme) })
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
                      .fontColor(this.filterIndex === idx ? Color.White : themeTextSecondary(this.paperTheme))
                      .maxLines(1)
                  }
                  .padding({ left: 11, right: 11 })
                }
                .height(30)
                .backgroundColor(this.filterIndex === idx ? $r('app.color.accent') : themeCardBg(this.paperTheme))
                .border({ width: this.paperTheme && this.filterIndex !== idx ? 0.75 : 0, color: themeBorderColor(this.paperTheme) })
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
                .fontColor(this.batchMode ? $r('app.color.accent') : themeTextSecondary(this.paperTheme))
                .maxLines(1)
                .padding({ left: 12, right: 12 })
            }
            .height(30)
            .backgroundColor(this.batchMode ? $r('app.color.accent_soft') : themeCardBg(this.paperTheme))
            .border({ width: this.paperTheme && !this.batchMode ? 0.75 : 0, color: themeBorderColor(this.paperTheme) })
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

        // iOS-Style Colored Tag Filter Ribbon (combines cleanly with Category!)
        if (this.works.length > 0 || this.tags.length > 0) {
          Scroll(this.tagChipScroller) {
            Row({ space: 6 }) {
              ForEach(this.tags, (tag: GalleryTag) => {
                Row({ space: 5 }) {
                  Circle()
                    .width(7.5)
                    .height(7.5)
                    .fill(this.activeTagId === tag.id ? tagSolidFg(tag.color) : tag.color)

                  Text(
                    this.countWorksWithTag(tag.id) > 0
                      ? `${tag.name} ${this.countWorksWithTag(tag.id)}`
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
                  this.activeTagId = this.activeTagId === tag.id ? '' : tag.id;
                  this.rebuildSources();
                })
                .gesture(
                  LongPressGesture({ duration: 380 })
                    .onAction(() => {
                      this.onOpenTagManager();
                    })
                )
              }, (tag: GalleryTag) => `gtag_${tag.id}_${tag.name}_${tag.color}_${this.activeTagId === tag.id ? 1 : 0}_${this.countWorksWithTag(tag.id)}`)

              // Quick "+ 标签" creator/manager chip
              Row({ space: 3 }) {
                SymbolGlyph($r('sys.symbol.plus'))
                  .fontSize(10.5)
                  .fontColor([themeTextSecondary(this.paperTheme)])
                Text(this.tags.length === 0 ? '新建彩色标签' : '标签')
                  .fontSize(11)
                  .fontColor(themeTextSecondary(this.paperTheme))
                  .maxLines(1)
              }
              .height(26)
              .padding({ left: 9, right: 10 })
              .borderRadius(13)
              .backgroundColor(themePillBg(this.paperTheme))
              .border({ width: this.paperTheme ? 0.75 : 0, color: themeBorderColor(this.paperTheme) })
              .flexShrink(0)
              .onClick(() => {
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

        // Live Parsing Card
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
                  .fontColor(themeTextTertiary(this.paperTheme))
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

        // Batch Actions Toolbar (Tag + Share + Cache + Remove)
        if (this.batchMode) {
          Row({ space: 6 }) {
            Text(`已选 ${this.selectedIds.length}`)
              .fontSize(11)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.accent'))
              .padding({ left: 7, right: 7, top: 4, bottom: 4 })
              .backgroundColor($r('app.color.accent_soft'))
              .borderRadius(10)

            Blank()

            Button('贴标签')
              .height(28)
              .fontSize(11)
              .fontColor(themeTextPrimary(this.paperTheme))
              .backgroundColor(themePillBg(this.paperTheme))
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
              .backgroundColor($r('app.color.accent'))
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
              .fontColor($r('app.color.accent'))
              .backgroundColor($r('app.color.accent_soft'))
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
          .backgroundColor(themeCardBg(this.paperTheme))
          .borderRadius(14)
          .border({ width: 1, color: $r('app.color.accent') })
          .transition(springToolbarTransition())
        }

        // 6-Category Depth-Parallax Swipeable Gallery Grid
        Swiper(this.categorySwiperController) {
          ForEach([0, 1, 2, 3, 4, 5], (catIdx: number) => {
            Stack() {
              if (this.catCounts[catIdx] === 0) {
                Column({ space: 10 }) {
                  Column() {
                    SymbolGlyph(catIdx === 1 ? $r('sys.symbol.heart') : $r('sys.symbol.picture'))
                      .fontSize(26)
                      .fontColor([$r('app.color.accent')])
                  }
                  .width(56)
                  .height(56)
                  .borderRadius(28)
                  .backgroundColor($r('app.color.accent_soft'))
                  .justifyContent(FlexAlign.Center)

                  Text(
                    this.searchKeyword.trim() || this.authorFilterName || this.activeTagId
                      ? '没有匹配的作品'
                      : (catIdx === 0
                        ? '画廊还是空的'
                        : (catIdx === 1 ? '在「漫游」双击画面即可收藏作品' : `暂无${FILTER_LABELS[catIdx]}作品`))
                  )
                    .fontSize(14)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(themeTextSecondary(this.paperTheme))
                    .textAlign(TextAlign.Center)

                  if (catIdx === 0 && !this.searchKeyword.trim() && !this.authorFilterName && !this.activeTagId) {
                    Text('在抖音点「分享 → 拾光影」，或复制链接后点右下角「粘贴」')
                      .fontSize(12)
                      .fontColor(themeTextTertiary(this.paperTheme))
                      .textAlign(TextAlign.Center)
                  }
                }
                .width('100%')
                .height('100%')
                .justifyContent(FlexAlign.Center)
                .padding({ bottom: this.bottomSafeHeight + 130, left: 24, right: 24 })
                .backgroundColor(themeCardBg(this.paperTheme))
                .border({ width: this.paperTheme ? 0.75 : 0, color: themeBorderColor(this.paperTheme) })
                .borderRadius(20)
              } else {
                Grid(this.scrollerForCategory(catIdx)) {
                  LazyForEach(this.sources[catIdx], (w: AwemeWork) => {
                    GridItem() {
                      this.workCard(w)
                    }
                  }, (w: AwemeWork) =>
                    `${w.awemeId}_${w.downloaded ? 1 : 0}_${w.favorited ? 1 : 0}_${w.savedToGallery ? 1 : 0}_${this.savedAssetsCount(w)}_${this.totalAssets(w)}_${w.localCoverPath.length}_${(w.tagIds || []).join(',')}_${this.sortMode}_${this.compactGrid ? 3 : 2}`)
                }
                .columnsTemplate(this.compactGrid ? '1fr 1fr 1fr' : '1fr 1fr')
                .columnsGap(this.compactGrid ? 7 : 10)
                .rowsGap(this.compactGrid ? 7 : 10)
                .cachedCount(this.compactGrid ? 9 : 4)
                .width('100%')
                .height('100%')
                .contentEndOffset(this.bottomSafeHeight + 150)
                .scrollBar(BarState.Off)
                .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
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
          this.filterIndex = targetIndex;
          this.filterType = FILTER_TYPES[targetIndex];
          if (targetIndex <= 1) {
            this.filterChipScroller.scrollEdge(Edge.Start);
          } else if (targetIndex >= 4) {
            this.filterChipScroller.scrollEdge(Edge.End);
          }
        })
        .onChange((index: number) => {
          this.filterIndex = index;
          this.filterType = FILTER_TYPES[index];
          this.pageScales = [1, 1, 1, 1, 1, 1];
          this.pageOpacities = [1, 1, 1, 1, 1, 1];
        })
      }
      .width('100%')
      .height('100%')
      .padding({ left: 16, right: 16, top: this.topSafeHeight + 8, bottom: 0 })

      // Right-Hand Thumb Floating Liquid Glass Paste-Parse Capsule (unlocked true API 26 ImmersiveMaterial!)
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
            .backgroundColor(
              this.isDarkMode
                ? 'rgba(255,255,255,0.14)'
                : (this.paperTheme ? 'rgba(138,108,74,0.13)' : 'rgba(15,23,42,0.08)')
            )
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
              // HarmonyOS Security Component PasteButton requires opaque backgroundColor (alpha is stripped)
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
                .backgroundColor($r('app.color.accent'))
                .onClick((_event: ClickEvent, result: PasteButtonOnClickResult) => {
                  if (result === PasteButtonOnClickResult.SUCCESS) {
                    this.pasteFromClipboard(false);
                  }
                })
            }
          }
          .padding(5)
          .borderRadius(25)
          // High-legibility frosted capsule so busy gallery card covers/text never bleed through
          .backgroundColor(
            this.isDarkMode
              ? 'rgba(28, 30, 38, 0.92)'
              : (this.paperTheme ? 'rgba(255, 252, 245, 0.95)' : 'rgba(255, 255, 255, 0.95)')
          )
          .backgroundBlurStyle(BlurStyle.COMPONENT_THICK)
          .border({
            width: 0.9,
            color: this.isDarkMode
              ? 'rgba(255,255,255,0.16)'
              : (this.paperTheme ? themeBorderColor(this.paperTheme) : 'rgba(15,23,42,0.10)'),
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
        .transition(springBadgeTransition())
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.paperTheme ? Color.Transparent : $r('app.color.page_bg'))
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
