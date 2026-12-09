import { common } from '@kit.AbilityKit';
import { CommentImageItem, CommentItem } from '../model/DouyinModels';
import { ArrayDataSource } from '../utils/ArrayDataSource';
import { formatCompactCount } from '../utils/JsonHelper';
import {
  SPRING_POP_IN,
  activeSwipePageCurve,
  themeBorderColor,
  themeCardBg,
  themeDividerColor,
  themeInputBg,
  themePillBg,
  themeTextPrimary,
  themeTextSecondary,
  themeTextTertiary,
} from '../utils/ThemeAndSpring';
import { computeDepthMotion, LiquidGlassSegmentBar } from './LiquidGlassControls';

/**
 * Shared high-performance Comments & Comment-Images panel used by BOTH:
 * 1) Tab 2 (`CommentsView`) — full-screen workspace with gallery quick-switcher
 * 2) Tab 1 (`DouyinFeedView`) — Douyin-style bottom half-screen glass drawer
 *
 * Key architecture highlights:
 * - Virtualized `LazyForEach` for both comment items and 3-column image gallery (120fps)
 * - Strictly single-page on-demand scroll pagination (`onReachEnd`) for anti-ban pacing
 * - Local keyword search & "仅看带图" filter (zero network overhead)
 * - Direct system share (`ShareService`) decoupled from System Gallery saving
 */
@Component
export struct CommentPanelContent {
  @StorageProp('bottomSafeHeight') bottomSafeHeight: number = 24;
  @StorageProp('isDarkMode') isDarkMode: boolean = false;
  @StorageProp('paperThemeActive') paperTheme: boolean = false;
  @StorageProp('galleryThemeId') galleryThemeId: string = 'sky';
  @StorageProp('motionStyle') motionStyle: string = 'bouncy';

  @Prop @Watch('onCommentsDataChanged') comments: CommentItem[] = [];
  @Prop @Watch('onImagesDataChanged') images: CommentImageItem[] = [];
  @Prop voiceCount: number = 0;
  @Prop loading: boolean = false;
  @Prop loadingMore: boolean = false;
  @Prop hasMore: boolean = false;
  @Prop rateLimited: boolean = false;
  @Prop loadingReplyCid: string = '';
  @Prop warningMsg: string = '';
  @Prop busySavingImages: boolean = false;
  @Prop busySharing: boolean = false;
  @Prop @Watch('onSavedTickChanged') savedUpdateTick: number = 0;
  /** Compact sheet styling when embedded inside Roam tab's bottom half-screen drawer. */
  @Prop sheetMode: boolean = false;
  @Prop emptyHint: string = '';
  @Prop emptySubHint: string = '';

  @Link previewImage: CommentImageItem | null;

  @State subTabIndex: number = 0;
  @State swipeContinuousIdx: number = 0;
  @State pageScales: number[] = [1.0, 1.0];
  @State pageOpacities: number[] = [1.0, 1.0];
  @State onlyWithImages: boolean = false;
  @State localSearchOpen: boolean = false;
  @State localKeyword: string = '';
  @State selectedKeys: string[] = [];
  @State resaveBatchUnlocked: boolean = false;
  @State filteredCount: number = 0;

  listScroller: Scroller = new Scroller();
  private galleryGridScroller: Scroller = new Scroller();
  private subTabSwiperController: SwiperController = new SwiperController();
  private commentSource: ArrayDataSource<CommentItem> = new ArrayDataSource<CommentItem>();
  private imageSource: ArrayDataSource<CommentImageItem> = new ArrayDataSource<CommentImageItem>();
  private swiperWidthVp: number = 360;

  onToggleOrLoadReplies: (cid: string, loadMore: boolean) => void = (_c: string, _m: boolean) => {};
  onLoadMoreComments: () => void = () => {};
  onRefreshComments: () => void = () => {};
  onSaveSelectedToGallery: (context: common.UIAbilityContext, keys: string[]) => void = (
    _c: common.UIAbilityContext,
    _k: string[]
  ) => {};
  onShareSelectedImages: (context: common.UIAbilityContext, keys: string[]) => void = (
    _c: common.UIAbilityContext,
    _k: string[]
  ) => {};

  aboutToAppear(): void {
    this.rebuildCommentSource();
    this.imageSource.setData(this.images);
  }

  onCommentsDataChanged(): void {
    this.rebuildCommentSource();
  }

  onImagesDataChanged(): void {
    this.imageSource.setData(this.images);
  }

  onSavedTickChanged(): void {
    this.resaveBatchUnlocked = false;
  }

  private usePaper(): boolean {
    return this.paperTheme && !this.sheetMode;
  }

  private rebuildCommentSource(): void {
    const q = this.localKeyword.trim().toLowerCase();
    const out: CommentItem[] = [];
    for (let i = 0; i < this.comments.length; i++) {
      const c = this.comments[i];
      if (this.onlyWithImages) {
        let hasImg = c.images.length > 0;
        if (!hasImg) {
          for (let j = 0; j < c.replies.length; j++) {
            if (c.replies[j].images.length > 0) {
              hasImg = true;
              break;
            }
          }
        }
        if (!hasImg) {
          continue;
        }
      }
      if (q) {
        const hay = `${c.nickname} ${c.text} ${c.ipLabel}`.toLowerCase();
        if (hay.indexOf(q) < 0) {
          continue;
        }
      }
      out.push(c);
    }
    this.filteredCount = out.length;
    this.commentSource.setData(out);
  }

  private switchSubTab(target: number): void {
    if (target < 0 || target > 1 || target === this.subTabIndex) {
      return;
    }
    this.subTabSwiperController.changeIndex(target, SwiperAnimationMode.DEFAULT_ANIMATION);
  }

  private isKeySelected(key: string): boolean {
    return this.selectedKeys.indexOf(key) >= 0;
  }

  private toggleKey(key: string): void {
    const next: string[] = [];
    let removed = false;
    for (let i = 0; i < this.selectedKeys.length; i++) {
      if (this.selectedKeys[i] === key) {
        removed = true;
      } else {
        next.push(this.selectedKeys[i]);
      }
    }
    if (!removed) {
      next.push(key);
    }
    this.selectedKeys = next;
    this.resaveBatchUnlocked = false;
  }

  private selectAllImages(): void {
    if (this.selectedKeys.length === this.images.length && this.images.length > 0) {
      this.selectedKeys = [];
    } else {
      const all: string[] = [];
      for (let i = 0; i < this.images.length; i++) {
        all.push(this.images[i].key);
      }
      this.selectedKeys = all;
    }
    this.resaveBatchUnlocked = false;
  }

  private allSelectedImagesSaved(): boolean {
    const _tick = this.savedUpdateTick;
    if (_tick < 0 || this.selectedKeys.length === 0) {
      return false;
    }
    for (let i = 0; i < this.selectedKeys.length; i++) {
      const key = this.selectedKeys[i];
      let saved = false;
      for (let j = 0; j < this.images.length; j++) {
        if (this.images[j].key === key) {
          saved = this.images[j].savedToGallery;
          break;
        }
      }
      if (!saved) {
        return false;
      }
    }
    return true;
  }

  private bottomPad(): number {
    return this.sheetMode ? Math.max(18, this.bottomSafeHeight + 10) : this.bottomSafeHeight + 92;
  }

  /**
   * Computes a natural, undistorted thumbnail frame `[w, h]` for an inline comment image.
   * Single images keep their true aspect ratio (clamped between 0.58 portrait and 1.65 landscape),
   * while multi-image rows render clean uniform squares with `.autoResize(true)` + `ImageFit.Cover`.
   */
  private commentThumbDims(img: CommentImageItem, isSingle: boolean, isReply: boolean): [number, number] {
    if (!isSingle) {
      return isReply ? [64, 64] : [82, 82];
    }
    const maxW = isReply ? 124 : 156;
    const maxH = isReply ? 140 : 180;
    const minSide = isReply ? 64 : 78;
    if (img.width > 0 && img.height > 0) {
      const ratio = Math.max(0.58, Math.min(1.65, img.width / img.height));
      if (ratio >= 1.0) {
        const w = maxW;
        const h = Math.max(minSide, Math.min(maxH, Math.round(w / ratio)));
        return [w, h];
      }
      const h = maxH;
      const w = Math.max(minSide, Math.min(maxW, Math.round(h * ratio)));
      return [w, h];
    }
    return isReply ? [84, 108] : [104, 134];
  }

  @Builder
  commentCard(c: CommentItem) {
    Column({ space: 6 }) {
      Row({ space: 6 }) {
        if (c.avatarUrl) {
          Image(c.avatarUrl)
            .width(26)
            .height(26)
            .borderRadius(13)
            .autoResize(true)
            .objectFit(ImageFit.Cover)
            .draggable(false)
        } else {
          Column() {
            SymbolGlyph($r('sys.symbol.person_crop_circle_fill_1'))
              .fontSize(22)
              .fontColor([themeTextTertiary(this.usePaper())])
          }
          .width(26)
          .height(26)
          .justifyContent(FlexAlign.Center)
        }

        Row({ space: 4 }) {
          Text(c.nickname)
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(themeTextSecondary(this.usePaper()))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .constraintSize({ maxWidth: 140 })

          if (c.authorPinned) {
            Text('置顶')
              .fontSize(9)
              .fontWeight(FontWeight.Medium)
              .fontColor(Color.White)
              .padding({ left: 5, right: 5, top: 1, bottom: 1 })
              .backgroundColor('#EF4444')
              .borderRadius(4)
          } else if (c.labelText) {
            Text(c.labelText)
              .fontSize(9)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.accent'))
              .padding({ left: 5, right: 5, top: 1, bottom: 1 })
              .backgroundColor($r('app.color.accent_soft'))
              .borderRadius(4)
          }
        }
        .layoutWeight(1)

        Row({ space: 4 }) {
          if (c.hasAudio) {
            Text('语音')
              .fontSize(10)
              .fontColor($r('app.color.accent'))
              .padding({ left: 5, right: 5, top: 1, bottom: 1 })
              .backgroundColor($r('app.color.accent_soft'))
              .borderRadius(4)
          }
          SymbolGlyph($r('sys.symbol.heart'))
            .fontSize(11)
            .fontColor([themeTextTertiary(this.usePaper())])
          Text(formatCompactCount(c.diggCount))
            .fontSize(11)
            .fontColor(themeTextTertiary(this.usePaper()))
        }
      }
      .width('100%')

      if (c.text) {
        Text(c.text)
          .fontSize(13.5)
          .lineHeight(20)
          .fontColor(themeTextPrimary(this.usePaper()))
          .copyOption(CopyOptions.LocalDevice)
          .width('100%')
          .padding({ left: 32 })
      }

      if (c.images.length > 0) {
        Row({ space: 6 }) {
          ForEach(c.images, (img: CommentImageItem) => {
            Stack({ alignContent: Alignment.BottomEnd }) {
              Image(img.previewUrl)
                .width('100%')
                .height('100%')
                .autoResize(true)
                .objectFit(ImageFit.Cover)
                .draggable(false)
                .onClick(() => {
                  this.previewImage = img;
                })
              if (img.isLive) {
                Text('实况')
                  .fontSize(9)
                  .fontColor(Color.White)
                  .backgroundColor('rgba(245,158,11,0.92)')
                  .padding({ left: 4, right: 4, top: 1, bottom: 1 })
                  .borderRadius(4)
                  .margin(4)
              }
            }
            .width(this.commentThumbDims(img, c.images.length === 1, false)[0])
            .height(this.commentThumbDims(img, c.images.length === 1, false)[1])
            .borderRadius(10)
            .clip(true)
            .backgroundColor(themeInputBg(this.usePaper()))
          }, (img: CommentImageItem) => img.key)
        }
        .width('100%')
        .padding({ left: 32 })
      }

      // Meta row: time · IP · authorLiked
      Row({ space: 6 }) {
        if (c.timeText) {
          Text(c.timeText)
            .fontSize(10.5)
            .fontColor(themeTextTertiary(this.usePaper()))
        }
        if (c.ipLabel) {
          Text(`· ${c.ipLabel}`)
            .fontSize(10.5)
            .fontColor(themeTextTertiary(this.usePaper()))
        }
        if (c.authorLiked) {
          Text('作者赞过')
            .fontSize(9.5)
            .fontWeight(FontWeight.Medium)
            .fontColor('#FB7185')
            .padding({ left: 6, right: 6, top: 1.5, bottom: 1.5 })
            .backgroundColor(this.isDarkMode ? 'rgba(251,113,133,0.16)' : 'rgba(251,113,133,0.12)')
            .borderRadius(6)
        }
      }
      .width('100%')
      .padding({ left: 32 })

      // Nested Replies
      if (c.repliesExpanded && c.replies.length > 0) {
        Column({ space: 8 }) {
          ForEach(c.replies, (reply: CommentItem) => {
            Column({ space: 4 }) {
              Row({ space: 4 }) {
                Text(reply.nickname)
                  .fontSize(12)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(themeTextPrimary(this.usePaper()))
                  .layoutWeight(1)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                if (reply.hasAudio) {
                  Text('语音')
                    .fontSize(9)
                    .fontColor($r('app.color.accent'))
                    .padding({ left: 4, right: 4, top: 1, bottom: 1 })
                    .backgroundColor($r('app.color.accent_soft'))
                    .borderRadius(4)
                }
                Row({ space: 3 }) {
                  SymbolGlyph($r('sys.symbol.heart'))
                    .fontSize(10)
                    .fontColor([themeTextTertiary(this.usePaper())])
                  Text(formatCompactCount(reply.diggCount))
                    .fontSize(10)
                    .fontColor(themeTextTertiary(this.usePaper()))
                }
              }
              .width('100%')

              if (reply.text) {
                Text(reply.text)
                  .fontSize(12)
                  .lineHeight(18)
                  .fontColor(themeTextSecondary(this.usePaper()))
                  .copyOption(CopyOptions.LocalDevice)
                  .width('100%')
              }

              if (reply.images.length > 0) {
                Row({ space: 6 }) {
                  ForEach(reply.images, (rImg: CommentImageItem) => {
                    Stack({ alignContent: Alignment.BottomEnd }) {
                      Image(rImg.previewUrl)
                        .width('100%')
                        .height('100%')
                        .autoResize(true)
                        .objectFit(ImageFit.Cover)
                        .draggable(false)
                        .onClick(() => {
                          this.previewImage = rImg;
                        })
                    }
                    .width(this.commentThumbDims(rImg, reply.images.length === 1, true)[0])
                    .height(this.commentThumbDims(rImg, reply.images.length === 1, true)[1])
                    .borderRadius(8)
                    .clip(true)
                    .backgroundColor(themeInputBg(this.usePaper()))
                  }, (rImg: CommentImageItem) => rImg.key)
                }
                .width('100%')
              }
            }
            .width('100%')
          }, (reply: CommentItem) => reply.cid)
        }
        .width('100%')
        .margin({ left: 32 })
        .padding({ left: 10, top: 4 })
        .border({ width: { left: 2 }, color: themeDividerColor(this.usePaper()) })
      }

      // Expand / Load More Replies Trigger
      if (c.replyCount > 0 || c.replies.length > 0) {
        Row({ space: 12 }) {
          if (this.loadingReplyCid === c.cid) {
            Row({ space: 6 }) {
              LoadingProgress()
                .width(12)
                .height(12)
                .color($r('app.color.accent'))
              Text('正在安全加载回复…')
                .fontSize(11)
                .fontColor(themeTextSecondary(this.usePaper()))
            }
          } else if (!c.repliesExpanded) {
            Row({ space: 4 }) {
              Text(`展开 ${Math.max(c.replyCount, c.replies.length)} 条回复`)
                .fontSize(11)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.accent'))
              SymbolGlyph($r('sys.symbol.chevron_down'))
                .fontSize(11)
                .fontColor([$r('app.color.accent')])
            }
            .padding({ top: 3, bottom: 3, right: 8 })
            .onClick(() => {
              this.onToggleOrLoadReplies(c.cid, false);
            })
          } else {
            if (c.replyHasMore) {
              Text('加载更多回复')
                .fontSize(11)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.accent'))
                .padding({ top: 3, bottom: 3, right: 8 })
                .onClick(() => {
                  this.onToggleOrLoadReplies(c.cid, true);
                })
            }
            Row({ space: 3 }) {
              Text('收起回复')
                .fontSize(11)
                .fontColor(themeTextTertiary(this.usePaper()))
              SymbolGlyph($r('sys.symbol.chevron_up'))
                .fontSize(11)
                .fontColor([themeTextTertiary(this.usePaper())])
            }
            .padding({ top: 3, bottom: 3, right: 8 })
            .onClick(() => {
              this.onToggleOrLoadReplies(c.cid, false);
            })
          }
        }
        .width('100%')
        .padding({ left: 32, top: 2 })
      }
    }
    .width('100%')
    .padding(this.sheetMode ? { left: 10, right: 10, top: 10, bottom: 10 } : 12)
    .backgroundColor(
      this.sheetMode
        ? (this.isDarkMode ? 'rgba(255,255,255,0.05)' : 'rgba(15,23,42,0.035)')
        : themeCardBg(this.usePaper())
    )
    .border({ width: this.usePaper() ? 0.75 : 0, color: themeBorderColor(this.usePaper()) })
    .borderRadius(16)
  }

  build() {
    Column({ space: 8 }) {
      // Warning / Anti-Ban Pacing Banner
      if (this.warningMsg) {
        Row({ space: 6 }) {
          SymbolGlyph($r('sys.symbol.exclamationmark_triangle_fill'))
            .fontSize(13)
            .fontColor([$r('app.color.warn_text')])
          Text(this.warningMsg)
            .fontSize(11)
            .fontColor($r('app.color.warn_text'))
            .layoutWeight(1)
            .maxLines(2)
        }
        .width('100%')
        .padding({ left: 10, right: 10, top: 6, bottom: 6 })
        .backgroundColor($r('app.color.warn_bg'))
        .borderRadius(10)
      }

      // Liquid Glass Traveling Lens Switcher + Quick Filter Icons
      Row({ space: 6 }) {
        LiquidGlassSegmentBar({
          labels: ['热评', '图库'],
          counts: [this.comments.length, this.images.length],
          activeIndex: this.subTabIndex,
          continuousIndex: this.swipeContinuousIdx,
          darkOverlay: false,
          barHeight: 34,
          onSelect: (idx: number) => {
            this.switchSubTab(idx);
          },
        })
          .layoutWeight(1)

        if (this.subTabIndex === 0) {
          Button({ type: ButtonType.Capsule }) {
            Text(this.onlyWithImages ? '带图 ✓' : '带图')
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.onlyWithImages ? $r('app.color.accent') : themeTextSecondary(this.usePaper()))
              .padding({ left: 10, right: 10 })
          }
          .height(34)
          .backgroundColor(this.onlyWithImages ? $r('app.color.accent_soft') : themeCardBg(this.usePaper()))
          .border({ width: this.usePaper() && !this.onlyWithImages ? 0.75 : 0, color: themeBorderColor(this.usePaper()) })
          .flexShrink(0)
          .onClick(() => {
            this.onlyWithImages = !this.onlyWithImages;
            this.rebuildCommentSource();
          })

          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.magnifyingglass'))
              .fontSize(14)
              .fontColor([this.localSearchOpen || this.localKeyword ? $r('app.color.accent') : themeTextSecondary(this.usePaper())])
          }
          .width(34)
          .height(34)
          .backgroundColor(this.localSearchOpen || this.localKeyword ? $r('app.color.accent_soft') : themeCardBg(this.usePaper()))
          .border({ width: this.usePaper() && !(this.localSearchOpen || this.localKeyword) ? 0.75 : 0, color: themeBorderColor(this.usePaper()) })
          .flexShrink(0)
          .onClick(() => {
            this.getUIContext().animateTo({ curve: SPRING_POP_IN }, () => {
              this.localSearchOpen = !this.localSearchOpen;
              if (!this.localSearchOpen && this.localKeyword) {
                this.localKeyword = '';
                this.rebuildCommentSource();
              }
            });
          })
        }
      }
      .width('100%')

      // Local Comment Instant Search Bar (0 network requests!)
      if (this.localSearchOpen && this.subTabIndex === 0) {
        Row({ space: 8 }) {
          SymbolGlyph($r('sys.symbol.magnifyingglass'))
            .fontSize(14)
            .fontColor([themeTextTertiary(this.usePaper())])
          TextInput({ placeholder: '在已加载评论中本地筛选…', text: this.localKeyword })
            .layoutWeight(1)
            .height(32)
            .fontSize(12)
            .fontColor(themeTextPrimary(this.usePaper()))
            .placeholderColor(themeTextTertiary(this.usePaper()))
            .backgroundColor(Color.Transparent)
            .padding(0)
            .onChange((v: string) => {
              this.localKeyword = v;
              this.rebuildCommentSource();
            })
          if (this.localKeyword.length > 0) {
            Button({ type: ButtonType.Circle }) {
              SymbolGlyph($r('sys.symbol.xmark_circle_fill'))
                .fontSize(15)
                .fontColor([themeTextTertiary(this.usePaper())])
            }
            .width(24)
            .height(24)
            .backgroundColor(Color.Transparent)
            .onClick(() => {
              this.localKeyword = '';
              this.rebuildCommentSource();
            })
          }
        }
        .width('100%')
        .height(34)
        .padding({ left: 10, right: 8 })
        .backgroundColor(themeInputBg(this.usePaper()))
        .borderRadius(17)
      }

      // Depth-Transition Swipeable Pages: 热评列表 <-> 评论图库
      Swiper(this.subTabSwiperController) {
        // Page 0: Comments List
        Column() {
          if (this.loading && this.comments.length === 0) {
            Column({ space: 10 }) {
              LoadingProgress()
                .width(28)
                .height(28)
                .color($r('app.color.accent'))
              Text('正在加载首屏热评…')
                .fontSize(13)
                .fontColor(themeTextSecondary(this.usePaper()))
            }
            .width('100%')
            .layoutWeight(1)
            .justifyContent(FlexAlign.Center)
          } else if (this.filteredCount === 0) {
            Column({ space: 8 }) {
              Column() {
                SymbolGlyph($r('sys.symbol.message'))
                  .fontSize(22)
                  .fontColor([$r('app.color.accent')])
              }
              .width(48)
              .height(48)
              .borderRadius(24)
              .backgroundColor($r('app.color.accent_soft'))
              .justifyContent(FlexAlign.Center)

              Text(
                this.onlyWithImages || this.localKeyword.trim()
                  ? '没有符合筛选条件的评论'
                  : (this.emptyHint || '暂无评论')
              )
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor(themeTextSecondary(this.usePaper()))
                .textAlign(TextAlign.Center)

              if (!this.onlyWithImages && !this.localKeyword.trim() && this.emptySubHint) {
                Text(this.emptySubHint)
                  .fontSize(11.5)
                  .fontColor(themeTextTertiary(this.usePaper()))
                  .textAlign(TextAlign.Center)
                  .padding({ left: 28, right: 28 })
              }
            }
            .width('100%')
            .layoutWeight(1)
            .justifyContent(FlexAlign.Center)
            .padding({ bottom: this.sheetMode ? 24 : 76 })
          } else {
            List({ space: 8, scroller: this.listScroller }) {
              LazyForEach(this.commentSource, (c: CommentItem) => {
                ListItem() {
                  this.commentCard(c)
                }
              }, (c: CommentItem) =>
                `${c.cid}_${c.replies.length}_${c.repliesExpanded ? 1 : 0}_${this.loadingReplyCid === c.cid ? 1 : 0}`)

              // Footer: anti-ban guarded pagination control
              ListItem() {
                Column({ space: 6 }) {
                  if (this.loadingMore) {
                    Row({ space: 8 }) {
                      LoadingProgress()
                        .width(16)
                        .height(16)
                        .color($r('app.color.accent'))
                      Text('正在柔和加载更多评论…')
                        .fontSize(12)
                        .fontColor(themeTextSecondary(this.usePaper()))
                    }
                    .padding({ top: 10, bottom: 10 })
                  } else if (this.hasMore) {
                    Button(this.rateLimited ? '账号保护中 · 稍后点此继续' : '加载更多评论')
                      .height(34)
                      .fontSize(12)
                      .fontWeight(FontWeight.Medium)
                      .fontColor($r('app.color.accent'))
                      .backgroundColor($r('app.color.accent_soft'))
                      .borderRadius(17)
                      .padding({ left: 18, right: 18 })
                      .onClick(() => {
                        this.onLoadMoreComments();
                      })
                  } else {
                    Text(`已展示全部 ${this.comments.length} 条热评`)
                      .fontSize(11)
                      .fontColor(themeTextTertiary(this.usePaper()))
                      .padding({ top: 8, bottom: 8 })
                  }
                }
                .width('100%')
                .alignItems(HorizontalAlign.Center)
                .padding({ bottom: this.bottomPad() })
              }
            }
            .width('100%')
            .layoutWeight(1)
            .cachedCount(6)
            .scrollBar(BarState.Off)
            .edgeEffect(EdgeEffect.Spring)
            .onReachEnd(() => {
              if (this.hasMore && !this.loading && !this.loadingMore && !this.rateLimited) {
                this.onLoadMoreComments();
              }
            })
          }
        }
        .width('100%')
        .height('100%')
        .scale({ x: this.pageScales[0], y: this.pageScales[0] })
        .opacity(this.pageOpacities[0])

        // Page 1: Comment Image Gallery
        Column({ space: 8 }) {
          Row() {
            Text(`共 ${this.images.length} 张 · 已选 ${this.selectedKeys.length} 张`)
              .fontSize(12)
              .fontColor(themeTextSecondary(this.usePaper()))
              .layoutWeight(1)

            Button(this.selectedKeys.length === this.images.length && this.images.length > 0 ? '清空选择' : '全选')
              .height(28)
              .fontSize(11)
              .fontColor($r('app.color.accent'))
              .backgroundColor($r('app.color.accent_soft'))
              .borderRadius(14)
              .padding({ left: 12, right: 12 })
              .enabled(this.images.length > 0)
              .onClick(() => {
                this.selectAllImages();
              })
          }
          .width('100%')

          if (this.images.length === 0) {
            Column({ space: 6 }) {
              SymbolGlyph($r('sys.symbol.picture'))
                .fontSize(24)
                .fontColor([themeTextTertiary(this.usePaper())])
              Text('已加载的评论里暂无配图')
                .fontSize(13)
                .fontColor(themeTextTertiary(this.usePaper()))
              if (this.hasMore) {
                Button('加载更多评论以发现配图')
                  .height(32)
                  .fontSize(12)
                  .fontColor($r('app.color.accent'))
                  .backgroundColor($r('app.color.accent_soft'))
                  .borderRadius(16)
                  .margin({ top: 6 })
                  .onClick(() => {
                    this.onLoadMoreComments();
                  })
              }
            }
            .width('100%')
            .layoutWeight(1)
            .justifyContent(FlexAlign.Center)
            .padding({ bottom: this.sheetMode ? 24 : 76 })
          } else {
            Grid(this.galleryGridScroller) {
              LazyForEach(this.imageSource, (img: CommentImageItem) => {
                GridItem() {
                  Stack({ alignContent: Alignment.TopStart }) {
                    Image(img.previewUrl)
                      .width('100%')
                      .aspectRatio(1)
                      .autoResize(true)
                      .objectFit(ImageFit.Cover)
                      .draggable(false)
                      .borderRadius(12)
                      .onClick(() => {
                        this.previewImage = img;
                      })

                    Checkbox({ name: `${this.sheetMode ? 's' : 't'}_${img.key}`, group: 'comment_imgs' })
                      .select(this.isKeySelected(img.key))
                      .selectedColor($r('app.color.accent'))
                      .width(18)
                      .height(18)
                      .margin(6)
                      .onChange(() => {
                        this.toggleKey(img.key);
                      })

                    if (img.isLive) {
                      Row() {
                        Blank()
                        Text('实况')
                          .fontSize(9)
                          .fontColor(Color.White)
                          .backgroundColor('rgba(245,158,11,0.92)')
                          .padding({ left: 5, right: 5, top: 2, bottom: 2 })
                          .borderRadius(7)
                      }
                      .width('100%')
                      .padding(6)
                      .hitTestBehavior(HitTestMode.None)
                    }

                    if (img.savedToGallery) {
                      Column() {
                        Blank()
                        Row() {
                          Blank()
                          Row({ space: 2 }) {
                            SymbolGlyph($r('sys.symbol.checkmark_circle_fill'))
                              .fontSize(11)
                              .fontColor(['#10B981'])
                            Text('已存')
                              .fontSize(9)
                              .fontColor(Color.White)
                          }
                          .padding({ left: 5, right: 5, top: 2, bottom: 2 })
                          .backgroundColor('rgba(17,24,39,0.72)')
                          .borderRadius(8)
                        }
                        .width('100%')
                        .padding(5)
                      }
                      .width('100%')
                      .aspectRatio(1)
                      .hitTestBehavior(HitTestMode.None)
                    }
                  }
                  .border({
                    width: this.isKeySelected(img.key) ? 2 : 0,
                    color: $r('app.color.accent'),
                  })
                  .borderRadius(12)
                }
              }, (img: CommentImageItem) => `${img.key}_${img.savedToGallery ? 1 : 0}_${this.savedUpdateTick}`)
            }
            .columnsTemplate('1fr 1fr 1fr')
            .columnsGap(8)
            .rowsGap(8)
            .cachedCount(9)
            .width('100%')
            .layoutWeight(1)
            .scrollBar(BarState.Off)
            .edgeEffect(EdgeEffect.Spring)

            // Bottom Share + Save Action Row
            Row({ space: 10 }) {
              Button({ type: ButtonType.Capsule }) {
                Row({ space: 5 }) {
                  if (this.busySharing) {
                    LoadingProgress().width(14).height(14).color($r('app.color.accent'))
                  } else {
                    SymbolGlyph($r('sys.symbol.share'))
                      .fontSize(14)
                      .fontColor([$r('app.color.accent')])
                  }
                  Text(this.busySharing ? '准备中' : '直接分享')
                    .fontSize(12)
                    .fontWeight(FontWeight.Medium)
                    .fontColor($r('app.color.accent'))
                }
                .padding({ left: 12, right: 12 })
              }
              .height(38)
              .layoutWeight(1)
              .backgroundColor($r('app.color.accent_soft'))
              .enabled(this.selectedKeys.length > 0 && !this.busySharing)
              .onClick(() => {
                const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
                this.onShareSelectedImages(ctx, this.selectedKeys);
              })

              Row() {
                if (this.allSelectedImagesSaved() && !this.resaveBatchUnlocked) {
                  Button({ type: ButtonType.Capsule }) {
                    Row({ space: 5 }) {
                      SymbolGlyph($r('sys.symbol.checkmark_circle_fill'))
                        .fontSize(14)
                        .fontColor(['#10B981'])
                      Text(this.selectedKeys.length === 1 ? '已存相册' : '均已存相册')
                        .fontSize(12)
                        .fontWeight(FontWeight.Medium)
                        .fontColor('#10B981')
                    }
                    .padding({ left: 12, right: 12 })
                  }
                  .height(38)
                  .backgroundColor('rgba(16,185,129,0.14)')
                  .border({ width: 1, color: 'rgba(16,185,129,0.35)' })
                  .onClick(() => {
                    this.resaveBatchUnlocked = true;
                  })
                } else {
                  SaveButton({
                    icon: SaveIconStyle.LINES,
                    text: SaveDescription.SAVE,
                    buttonType: ButtonType.Capsule,
                  })
                    .height(38)
                    .backgroundColor($r('app.color.accent'))
                    .fontColor(Color.White)
                    .iconColor(Color.White)
                    .enabled(this.selectedKeys.length > 0 && !this.busySavingImages)
                    .onClick((_ev: ClickEvent, result: SaveButtonOnClickResult) => {
                      if (result === SaveButtonOnClickResult.SUCCESS && this.selectedKeys.length > 0) {
                        const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
                        this.onSaveSelectedToGallery(ctx, this.selectedKeys);
                      }
                    })
                }
              }
              .layoutWeight(1)
              .justifyContent(FlexAlign.Center)
            }
            .width('100%')
            .padding({ bottom: this.bottomPad() })
          }
        }
        .width('100%')
        .height('100%')
        .scale({ x: this.pageScales[1], y: this.pageScales[1] })
        .opacity(this.pageOpacities[1])
      }
      .width('100%')
      .layoutWeight(1)
      .loop(false)
      .indicator(false)
      .duration(300)
      .curve(activeSwipePageCurve(this.motionStyle))
      .effectMode(EdgeEffect.Spring)
      .nestedScroll(this.sheetMode ? SwiperNestedScrollMode.SELF_ONLY : SwiperNestedScrollMode.SELF_FIRST)
      .onAreaChange((_o: Area, n: Area) => {
        const w = Number(n.width);
        if (w > 60) {
          this.swiperWidthVp = w;
        }
      })
      .onGestureSwipe((index: number, extraInfo: SwiperAnimationEvent) => {
        const w = Math.max(120, this.swiperWidthVp);
        const prog = Math.max(0, Math.min(1, index - extraInfo.currentOffset / w));
        this.swipeContinuousIdx = prog;
      })
      .onContentDidScroll((_selIdx: number, index: number, position: number, _mainLen: number) => {
        if (index >= 0 && index < 2) {
          const m = computeDepthMotion(position);
          const nextS = this.pageScales.slice();
          const nextO = this.pageOpacities.slice();
          nextS[index] = m.scale;
          nextO[index] = m.opacity;
          this.pageScales = nextS;
          this.pageOpacities = nextO;
        }
      })
      .onAnimationStart((_idx: number, targetIdx: number) => {
        this.subTabIndex = targetIdx;
        this.swipeContinuousIdx = targetIdx;
      })
      .onChange((idx: number) => {
        this.subTabIndex = idx;
        this.swipeContinuousIdx = idx;
        this.pageScales = [1.0, 1.0];
        this.pageOpacities = [1.0, 1.0];
      })
    }
    .width('100%')
    .layoutWeight(1)
  }
}
