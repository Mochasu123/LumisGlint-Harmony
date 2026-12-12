import { common } from '@kit.AbilityKit';
import { LengthMetrics } from '@kit.ArkUI';
import { pasteboard } from '@kit.BasicServicesKit';
import { AwemeWork, CommentImageItem, CommentItem } from '../model/DouyinModels';
import { HapticHelper } from '../utils/HapticHelper';
import { formatCompactCount } from '../utils/JsonHelper';
import { gridCoverUrl } from '../utils/MediaUrls';
import {
  SPRING_POP_IN,
  activeLensGlideCurve,
  activeSwipePageCurve,
  getVisualSurface,
  springToolbarTransition,
  themeAccentColor,
  themeCardRim,
  themeCardShadow,
  themeCardSurface,
  themeInputBg,
  themePillBg,
  themeTextPrimary,
  themeTextTertiary,
} from '../utils/ThemeAndSpring';
import { CommentPanelContent } from './CommentPanelContent';
import { GlassReelCounter } from './GlassMotionKit';

@Component
export struct CommentsView {
  @StorageProp('topSafeHeight') topSafeHeight: number = 38;
  @StorageProp('bottomSafeHeight') bottomSafeHeight: number = 24;
  @StorageProp('isDarkMode') isDarkMode: boolean = false;
  @StorageProp('paperThemeActive') paperTheme: boolean = false;
  @StorageProp('galleryThemeId') galleryThemeId: string = 'sky';
  @StorageProp('motionStyle') motionStyle: string = 'bouncy';
  @StorageProp('translucentCards') translucentCards: boolean = false;

  @Prop galleryWorks: AwemeWork[] = [];
  @Prop @Watch('onTargetIdChanged') targetAwemeId: string = '';
  @Prop comments: CommentItem[] = [];
  @Prop images: CommentImageItem[] = [];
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
  @Prop isActiveTab: boolean = false;

  @Link previewImage: CommentImageItem | null;

  @State inputTarget: string = '';
  @State manualInputOpen: boolean = false;
  @State subtitleExpanded: boolean = false;

  listScroller: Scroller = new Scroller();
  private quickWorksScroller: Scroller = new Scroller();

  onTargetChange: (val: string) => void = (_v: string) => {};
  onLoadComments: (target: string, forceRefresh: boolean) => void = (_t: string, _f: boolean) => {};
  onLoadMoreComments: () => void = () => {};
  onToggleOrLoadReplies: (cid: string, loadMore: boolean) => void = (_c: string, _m: boolean) => {};
  onSaveSelectedToGallery: (context: common.UIAbilityContext, keys: string[]) => void = (
    _c: common.UIAbilityContext,
    _k: string[]
  ) => {};
  onShareSelectedImages: (context: common.UIAbilityContext, keys: string[]) => void = (
    _c: common.UIAbilityContext,
    _k: string[]
  ) => {};

  aboutToAppear(): void {
    if (this.targetAwemeId && !this.inputTarget) {
      this.inputTarget = this.targetAwemeId;
    }
  }

  onSavedTickChanged(): void {
    // trigger child prop refresh
  }

  onTargetIdChanged(): void {
    this.subtitleExpanded = false;
  }

  private effectiveInput(): string {
    return this.inputTarget || this.targetAwemeId;
  }

  private activeWorkMeta(): AwemeWork | null {
    if (!this.targetAwemeId) {
      return null;
    }
    for (let i = 0; i < this.galleryWorks.length; i++) {
      if (this.galleryWorks[i].awemeId === this.targetAwemeId) {
        return this.galleryWorks[i];
      }
    }
    return null;
  }

  private recentQuickWorks(): AwemeWork[] {
    return this.galleryWorks.slice(0, 24);
  }

  private activeSubtitleText(): string {
    const meta = this.activeWorkMeta();
    if (!meta) {
      return '';
    }
    return `@${meta.authorName || '作者'} · ${meta.title || this.targetAwemeId}`;
  }

  private subtitleLooksLong(): boolean {
    return this.activeSubtitleText().length > 34;
  }

  build() {
    Column({ space: 0 }) {
      // Transparent Floating Comments Header directly over the Full-Screen 60fps OpenGL ES 3.0 Living Shader
      // Row 1: Title + Buttons (0% chance of overlap); Row 2: Dedicated 2-line collapsible work description!
      Column({ space: 6 }) {
        Row({ space: 8 }) {
          Row({ space: 6 }) {
            Text('评论')
              .fontSize(22)
              .fontWeight(FontWeight.Bold)
              .fontColor(getVisualSurface(this.galleryThemeId, this.isDarkMode).headerInk)

            if (this.comments.length > 0) {
              Row({ space: 4 }) {
                GlassReelCounter({
                  value: this.comments.length,
                  suffix: '条',
                  fontSizeVp: 11.5,
                  textColor: getVisualSurface(this.galleryThemeId, this.isDarkMode).headerInk,
                  animateOnMount: false,
                })
                if (this.images.length > 0) {
                  Text(`· ${this.images.length}图`)
                    .fontSize(11)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(getVisualSurface(this.galleryThemeId, this.isDarkMode).headerInkSub)
                }
              }
              .padding({ left: 8, right: 8, top: 1.5, bottom: 1.5 })
              .backgroundColor(getVisualSurface(this.galleryThemeId, this.isDarkMode).headerPillBg)
              .border({
                width: 0.7,
                color: getVisualSurface(this.galleryThemeId, this.isDarkMode).headerPillBorder,
              })
              .borderRadius(10)
            }
          }
          .layoutWeight(1)
          .alignItems(VerticalAlign.Center)

          if (this.targetAwemeId) {
            Button({ type: ButtonType.Circle }) {
              if (this.loading) {
                LoadingProgress()
                  .width(14)
                  .height(14)
                  .color(getVisualSurface(this.galleryThemeId, this.isDarkMode).headerInk)
              } else {
                SymbolGlyph($r('sys.symbol.arrow_clockwise'))
                  .fontSize(14)
                  .fontColor([getVisualSurface(this.galleryThemeId, this.isDarkMode).headerInk])
              }
            }
            .width(32)
            .height(32)
            .backgroundColor(getVisualSurface(this.galleryThemeId, this.isDarkMode).headerPillBg)
            .border({
              width: 0.8,
              color: getVisualSurface(this.galleryThemeId, this.isDarkMode).headerPillBorder,
            })
            .flexShrink(0)
            .enabled(!this.loading)
            .onClick(() => {
              HapticHelper.light();
              this.onLoadComments(this.targetAwemeId, true);
            })
          }

          Button({ type: ButtonType.Capsule }) {
            Row({ space: 4 }) {
              SymbolGlyph($r('sys.symbol.link'))
                .fontSize(12.5)
                .fontColor([
                  this.manualInputOpen
                    ? Color.White
                    : getVisualSurface(this.galleryThemeId, this.isDarkMode).headerInk
                ])
              Text('链接查评')
                .fontSize(11)
                .fontWeight(FontWeight.Medium)
                .fontColor(
                  this.manualInputOpen
                    ? Color.White
                    : getVisualSurface(this.galleryThemeId, this.isDarkMode).headerInk
                )
                .maxLines(1)
            }
            .padding({ left: 10, right: 10 })
          }
          .height(32)
          .backgroundColor(
            this.manualInputOpen
              ? themeAccentColor(this.galleryThemeId, this.isDarkMode)
              : getVisualSurface(this.galleryThemeId, this.isDarkMode).headerPillBg
          )
          .border({
            width: 0.8,
            color: this.manualInputOpen
              ? themeAccentColor(this.galleryThemeId, this.isDarkMode)
              : getVisualSurface(this.galleryThemeId, this.isDarkMode).headerPillBorder,
          })
          .flexShrink(0)
          .onClick(() => {
            HapticHelper.tick();
            this.getUIContext().animateTo({ curve: SPRING_POP_IN }, () => {
              this.manualInputOpen = !this.manualInputOpen;
            });
          })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        // Constrained Multi-line Work Description (max 2 lines folded, tap to expand/collapse — never overlaps buttons!)
        if (this.activeWorkMeta() !== null) {
          Row({ space: 6 }) {
            Text(this.activeSubtitleText())
              .fontSize(11.5)
              .lineHeight(16.5)
              .fontColor(getVisualSurface(this.galleryThemeId, this.isDarkMode).headerInkSub)
              .maxLines(this.subtitleExpanded ? 6 : 2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)

            if (this.subtitleLooksLong()) {
              Text(this.subtitleExpanded ? '收起' : '展开')
                .fontSize(11)
                .fontWeight(FontWeight.Medium)
                .fontColor(getVisualSurface(this.galleryThemeId, this.isDarkMode).headerInk)
                .padding({ left: 7, right: 7, top: 2, bottom: 2 })
                .backgroundColor(getVisualSurface(this.galleryThemeId, this.isDarkMode).headerPillBg)
                .border({
                  width: 0.65,
                  color: getVisualSurface(this.galleryThemeId, this.isDarkMode).headerPillBorder,
                })
                .borderRadius(9)
                .flexShrink(0)
            }
          }
          .width('100%')
          .alignItems(VerticalAlign.Bottom)
          .onClick(() => {
            if (this.subtitleLooksLong()) {
              HapticHelper.tick();
              this.getUIContext().animateTo({ curve: SPRING_POP_IN }, () => {
                this.subtitleExpanded = !this.subtitleExpanded;
              });
            }
          })
        }
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: this.topSafeHeight + 8, bottom: 4 })
      .backgroundColor(Color.Transparent)

      // Comments Workspace Body
      Column({ space: 10 }) {
        // Expandable Manual URL / AwemeID Input Card
        if (this.manualInputOpen || this.galleryWorks.length === 0) {
          Row({ space: 8 }) {
            TextInput({
              placeholder: '粘贴抖音作品链接或作品 ID',
              text: this.effectiveInput(),
            })
              .layoutWeight(1)
              .height(36)
              .fontSize(13)
              .fontColor(themeTextPrimary(this.paperTheme, this.galleryThemeId, this.isDarkMode))
              .placeholderColor(themeTextTertiary(this.paperTheme, this.galleryThemeId, this.isDarkMode))
              .backgroundColor(themeInputBg(this.paperTheme, this.galleryThemeId, this.isDarkMode, this.translucentCards))
              .borderRadius(12)
              .onChange((val: string) => {
                this.inputTarget = val;
                this.onTargetChange(val);
              })

            PasteButton({
              icon: PasteIconStyle.LINES,
              buttonType: ButtonType.Circle,
            })
              .width(36)
              .height(36)
              .iconSize(15)
              .iconColor(themeAccentColor(this.galleryThemeId, this.isDarkMode))
              .backgroundColor(themePillBg(this.paperTheme, this.galleryThemeId, this.isDarkMode, this.translucentCards))
              .onClick((_ev: ClickEvent, res: PasteButtonOnClickResult) => {
                if (res === PasteButtonOnClickResult.SUCCESS) {
                  HapticHelper.light();
                  pasteboard.getSystemPasteboard().getData().then((d: pasteboard.PasteData) => {
                    const t = d.getPrimaryText();
                    if (t && t.trim()) {
                      this.inputTarget = t.trim();
                      this.onTargetChange(t.trim());
                      this.onLoadComments(t.trim(), false);
                    }
                  }).catch(() => {});
                }
              })

            Button(this.loading ? '加载中' : '加载')
              .height(36)
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(Color.White)
              .backgroundColor(themeAccentColor(this.galleryThemeId, this.isDarkMode))
              .borderRadius(18)
              .padding({ left: 16, right: 16 })
              .enabled(!this.loading && this.effectiveInput().trim().length > 0)
              .onClick(() => {
                HapticHelper.light();
                this.manualInputOpen = false;
                this.onLoadComments(this.effectiveInput(), false);
              })
          }
          .width('100%')
          .padding(10)
          .backgroundColor(themeCardSurface(this.galleryThemeId, this.isDarkMode, this.translucentCards))
          .border({ width: 0.85, color: themeCardRim(this.galleryThemeId, this.isDarkMode, this.translucentCards) })
          .borderRadius(16)
          .shadow({ radius: 8, color: themeCardShadow(this.isDarkMode, this.paperTheme, this.galleryThemeId), offsetY: 2 })
          .transition(springToolbarTransition(this.motionStyle))
        }

        // Gallery Works Quick Cover Ribbon (1-tap switch between works)
        if (this.recentQuickWorks().length > 0) {
          Scroll(this.quickWorksScroller) {
            Row({ space: 8 }) {
              ForEach(this.recentQuickWorks(), (w: AwemeWork) => {
                Stack({ alignContent: Alignment.BottomStart }) {
                  Image(gridCoverUrl(w))
                    .width('100%')
                    .height('100%')
                    .autoResize(true)
                    .objectFit(ImageFit.Cover)
                    .draggable(false)

                  if (w.commentCount > 0) {
                    Text(formatCompactCount(w.commentCount))
                      .fontSize(8.5)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(Color.White)
                      .padding({ left: 4, right: 4, top: 1, bottom: 1 })
                      .backgroundColor('rgba(0,0,0,0.62)')
                      .borderRadius(5)
                      .margin(3)
                  }
                }
                .width(52)
                .height(68)
                .borderRadius(10)
                .clip(true)
                .border({
                  width: this.targetAwemeId === w.awemeId ? 2.2 : 0.75,
                  color: this.targetAwemeId === w.awemeId
                    ? themeAccentColor(this.galleryThemeId, this.isDarkMode)
                    : themeCardRim(this.galleryThemeId, this.isDarkMode, this.translucentCards),
                })
                .opacity(this.targetAwemeId && this.targetAwemeId !== w.awemeId ? 0.74 : 1.0)
                .onClick(() => {
                  HapticHelper.tick();
                  this.inputTarget = w.awemeId;
                  this.onTargetChange(w.awemeId);
                  this.onLoadComments(w.awemeId, false);
                })
              }, (w: AwemeWork) => `qwork_${w.awemeId}_${this.targetAwemeId === w.awemeId ? 1 : 0}_${this.galleryThemeId}`)
            }
            .padding({ right: 8 })
          }
          .width('100%')
          .align(Alignment.Start)
          .scrollable(ScrollDirection.Horizontal)
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
          .fadingEdge(true, { fadingEdgeLength: LengthMetrics.vp(14) })
        }

        // Main Shared Comments + Image Gallery Body
        CommentPanelContent({
          comments: this.comments,
          images: this.images,
          voiceCount: this.voiceCount,
          loading: this.loading,
          loadingMore: this.loadingMore,
          hasMore: this.hasMore,
          rateLimited: this.rateLimited,
          loadingReplyCid: this.loadingReplyCid,
          warningMsg: this.warningMsg,
          busySavingImages: this.busySavingImages,
          busySharing: this.busySharing,
          savedUpdateTick: this.savedUpdateTick,
          sheetMode: false,
          emptyHint: this.targetAwemeId ? '暂无评论' : (this.galleryWorks.length > 0 ? '点上方作品封面查看热评' : '先解析作品，或点右上角输入链接'),
          emptySubHint: this.targetAwemeId ? '' : '已启用单页 20 条柔和防风控请求与本地磁盘缓存，避免触发限流',
          previewImage: $previewImage,
          listScroller: this.listScroller,
          onToggleOrLoadReplies: (cid: string, more: boolean) => {
            this.onToggleOrLoadReplies(cid, more);
          },
          onLoadMoreComments: () => {
            this.onLoadMoreComments();
          },
          onRefreshComments: () => {
            if (this.targetAwemeId) {
              this.onLoadComments(this.targetAwemeId, true);
            }
          },
          onSaveSelectedToGallery: (ctx: common.UIAbilityContext, keys: string[]) => {
            this.onSaveSelectedToGallery(ctx, keys);
          },
          onShareSelectedImages: (ctx: common.UIAbilityContext, keys: string[]) => {
            this.onShareSelectedImages(ctx, keys);
          },
        })
      }
      .width('100%')
      .layoutWeight(1)
      .padding({ left: 16, right: 16, top: 10, bottom: 0 })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Color.Transparent)
  }
}

@Component
export struct CommentImageLightbox {
  @StorageProp('topSafeHeight') topSafeHeight: number = 38;
  @StorageProp('bottomSafeHeight') bottomSafeHeight: number = 24;

  @Prop images: CommentImageItem[] = [];
  @Prop initialImage: CommentImageItem = new CommentImageItem();
  @Prop busySaving: boolean = false;
  @Prop busySharing: boolean = false;
  @Prop @Watch('onSavedTickChanged') savedUpdateTick: number = 0;

  @State currentIndex: number = 0;
  @State zoomScale: number = 1.0;
  @State baseScale: number = 1.0;
  @State resaveUnlockedKey: string = '';

  private swiperController: SwiperController = new SwiperController();

  onClose: () => void = () => {};
  onSaveImage: (context: common.UIAbilityContext, key: string) => void = (
    _c: common.UIAbilityContext,
    _k: string
  ) => {};
  onShareImage: (context: common.UIAbilityContext, key: string) => void = (
    _c: common.UIAbilityContext,
    _k: string
  ) => {};

  aboutToAppear(): void {
    const list = this.getDisplayList();
    let idx = 0;
    for (let i = 0; i < list.length; i++) {
      if (list[i].key === this.initialImage.key) {
        idx = i;
        break;
      }
    }
    this.currentIndex = idx;
  }

  onSavedTickChanged(): void {
    this.resaveUnlockedKey = '';
  }

  private getDisplayList(): CommentImageItem[] {
    if (this.images.length > 0) {
      for (let i = 0; i < this.images.length; i++) {
        if (this.images[i].key === this.initialImage.key) {
          return this.images;
        }
      }
    }
    return [this.initialImage];
  }

  private currentItem(): CommentImageItem {
    const list = this.getDisplayList();
    const idx = Math.max(0, Math.min(this.currentIndex, list.length - 1));
    return list[idx];
  }

  private isCurrentSaved(): boolean {
    const _tick = this.savedUpdateTick;
    if (_tick < 0) {
      return false;
    }
    return this.currentItem().savedToGallery;
  }

  build() {
    Column({ space: 10 }) {
      Row({ space: 8 }) {
        Text(
          `@${this.currentItem().nickname || '匿名'}${this.currentItem().isLive ? ' · 实况动图' : ''}`
        )
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(Color.White)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)

        if (this.getDisplayList().length > 1) {
          Text(`${this.currentIndex + 1}/${this.getDisplayList().length}`)
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(Color.White)
            .padding({ left: 10, right: 10, top: 5, bottom: 5 })
            .backgroundColor('rgba(255,255,255,0.16)')
            .borderRadius(14)
        }

        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.xmark'))
            .fontSize(16)
            .fontColor([Color.White])
        }
        .width(34)
        .height(34)
        .backgroundColor('rgba(255,255,255,0.18)')
        .onClick(() => {
          this.onClose();
        })
      }
      .width('100%')

      Swiper(this.swiperController) {
        ForEach(this.getDisplayList(), (item: CommentImageItem) => {
          Stack({ alignContent: Alignment.Center }) {
            Image(item.originUrls.length > 0 ? item.originUrls[0] : item.previewUrl)
              .alt(item.previewUrl)
              .width('100%')
              .height('100%')
              .objectFit(ImageFit.Contain)
              .draggable(false)
              .scale({ x: this.zoomScale, y: this.zoomScale })
              .gesture(
                GestureGroup(
                  GestureMode.Parallel,
                  PinchGesture({ fingers: 2 })
                    .onActionStart(() => {
                      this.baseScale = this.zoomScale;
                    })
                    .onActionUpdate((event: GestureEvent) => {
                      const next = this.baseScale * event.scale;
                      this.zoomScale = Math.max(1.0, Math.min(4.0, next));
                    }),
                  GestureGroup(
                    GestureMode.Exclusive,
                    TapGesture({ count: 2 })
                      .onAction(() => {
                        HapticHelper.light();
                        this.getUIContext().animateTo({ curve: activeLensGlideCurve() }, () => {
                          this.zoomScale = this.zoomScale > 1.05 ? 1.0 : 2.2;
                        });
                      }),
                    TapGesture({ count: 1 })
                      .onAction(() => {
                        this.onClose();
                      })
                  )
                )
              )
          }
          .width('100%')
          .height('100%')
        }, (item: CommentImageItem) => item.key)
      }
      .width('100%')
      .layoutWeight(1)
      .index(this.currentIndex)
      .cachedCount(1)
      .duration(300)
      .curve(activeSwipePageCurve())
      .effectMode(EdgeEffect.Spring)
      .indicator(false)
      .loop(false)
      .onAnimationStart((_idx: number, targetIdx: number) => {
        const list = this.getDisplayList();
        if (targetIdx >= 0 && targetIdx < list.length) {
          if (targetIdx !== this.currentIndex) {
            HapticHelper.tick();
          }
          this.currentIndex = targetIdx;
          this.zoomScale = 1.0;
          this.resaveUnlockedKey = '';
        }
      })
      .onChange((idx: number) => {
        const list = this.getDisplayList();
        if (idx >= 0 && idx < list.length) {
          this.currentIndex = idx;
          this.zoomScale = 1.0;
          this.resaveUnlockedKey = '';
        }
      })

      Row({ space: 10 }) {
        Button({ type: ButtonType.Capsule }) {
          Row({ space: 6 }) {
            if (this.busySharing) {
              LoadingProgress().width(14).height(14).color(Color.White)
            } else {
              SymbolGlyph($r('sys.symbol.share'))
                .fontSize(15)
                .fontColor([Color.White])
            }
            Text(this.busySharing ? '准备中' : '分享')
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor(Color.White)
          }
          .padding({ left: 16, right: 16 })
        }
        .height(40)
        .backgroundColor('#262830')
        .enabled(!this.busySharing)
        .onClick(() => {
          HapticHelper.light();
          const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
          this.onShareImage(ctx, this.currentItem().key);
        })

        if (this.isCurrentSaved() && this.resaveUnlockedKey !== this.currentItem().key) {
          Button({ type: ButtonType.Capsule }) {
            Row({ space: 6 }) {
              SymbolGlyph($r('sys.symbol.checkmark_circle_fill'))
                .fontSize(16)
                .fontColor(['#6EE7B7'])
              Text('已保存')
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor('#6EE7B7')
            }
            .padding({ left: 18, right: 18 })
          }
          .height(40)
          .backgroundColor('rgba(16,185,129,0.22)')
          .border({ width: 1, color: 'rgba(110,231,183,0.45)' })
          .onClick(() => {
            this.resaveUnlockedKey = this.currentItem().key;
          })
        } else {
          SaveButton({
            icon: SaveIconStyle.LINES,
            text: SaveDescription.SAVE,
            buttonType: ButtonType.Capsule,
          })
            .height(40)
            .fontSize(14)
            .iconSize(16)
            .padding({ left: 18, right: 18, top: 8, bottom: 8 })
            .backgroundColor('#262830')
            .fontColor(Color.White)
            .iconColor(Color.White)
            .enabled(!this.busySaving)
            .onClick((_ev: ClickEvent, result: SaveButtonOnClickResult) => {
              if (result === SaveButtonOnClickResult.SUCCESS) {
                HapticHelper.light();
                const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
                this.onSaveImage(ctx, this.currentItem().key);
              }
            })
        }
      }
      .width('100%')
      .justifyContent(FlexAlign.End)
      .padding({ top: 4, bottom: 4 })
    }
    .width('100%')
    .height('100%')
    .padding({
      left: 16,
      right: 16,
      top: this.topSafeHeight + 12,
      bottom: Math.max(20, this.bottomSafeHeight + 14),
    })
    .backgroundColor('rgba(0,0,0,0.95)')
  }
}
