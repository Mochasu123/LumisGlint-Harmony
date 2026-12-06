import { common } from '@kit.AbilityKit';
import { curves } from '@kit.ArkUI';
import { CommentImageItem, CommentItem } from '../model/DouyinModels';
import { formatCompactCount } from '../utils/JsonHelper';
import {
  PAPER_BORDER,
  themeCardBg,
  themeCardShadow,
  themeDividerColor,
  themeInputBg,
  themePillBg,
  themeTextPrimary,
  themeTextSecondary,
  themeTextTertiary,
} from '../utils/ThemeAndSpring';

@Component
export struct CommentsView {
  @StorageProp('topSafeHeight') topSafeHeight: number = 38;
  @StorageProp('bottomSafeHeight') bottomSafeHeight: number = 24;
  @StorageProp('isDarkMode') isDarkMode: boolean = false;
  @StorageProp('paperThemeActive') paperTheme: boolean = false;

  @Prop targetAwemeId: string = '';
  @Prop comments: CommentItem[] = [];
  @Prop images: CommentImageItem[] = [];
  @Prop voiceCount: number = 0;
  @Prop loading: boolean = false;
  @Prop loadingReplyCid: string = '';
  @Prop warningMsg: string = '';
  @Prop busySavingImages: boolean = false;
  @Prop @Watch('onSavedTickChanged') savedUpdateTick: number = 0;

  @State inputTarget: string = '';
  @State subTabIndex: number = 0;
  @State selectedKeys: string[] = [];
  @State onlyWithImages: boolean = false;
  @Link previewImage: CommentImageItem | null;
  @State resaveBatchUnlocked: boolean = false;

  listScroller: Scroller = new Scroller();
  private galleryGridScroller: Scroller = new Scroller();
  private subTabSwiperController: SwiperController = new SwiperController();

  onTargetChange: (val: string) => void = (_v: string) => {};
  onLoadComments: (target: string) => void = (_t: string) => {};
  onToggleOrLoadReplies: (cid: string, loadMore: boolean) => void = (_c: string, _m: boolean) => {};
  onDownloadSelectedImages: (keys: string[]) => void = (_k: string[]) => {};
  onSaveSelectedToGallery: (context: common.UIAbilityContext, keys: string[]) => void = (
    _c: common.UIAbilityContext,
    _k: string[]
  ) => {};

  aboutToAppear(): void {
    if (this.targetAwemeId && !this.inputTarget) {
      this.inputTarget = this.targetAwemeId;
    }
  }

  onSavedTickChanged(): void {
    this.resaveBatchUnlocked = false;
  }

  private openImagePreview(img: CommentImageItem): void {
    this.previewImage = img;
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

  private effectiveInput(): string {
    return this.inputTarget || this.targetAwemeId;
  }

  private filteredComments(): CommentItem[] {
    if (!this.onlyWithImages) {
      return this.comments;
    }
    const out: CommentItem[] = [];
    for (let i = 0; i < this.comments.length; i++) {
      const c = this.comments[i];
      if (c.images.length > 0) {
        out.push(c);
        continue;
      }
      let replyHasImg = false;
      for (let j = 0; j < c.replies.length; j++) {
        if (c.replies[j].images.length > 0) {
          replyHasImg = true;
          break;
        }
      }
      if (replyHasImg) {
        out.push(c);
      }
    }
    return out;
  }

  private isKeySelected(key: string): boolean {
    return this.selectedKeys.indexOf(key) >= 0;
  }

  private toggleKey(key: string): void {
    const next: string[] = [];
    let removed = false;
    for (let i = 0; i < this.selectedKeys.length; i++) {
      if (this.selectedIdsHas(this.selectedKeys[i], key)) {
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

  private selectedIdsHas(a: string, b: string): boolean {
    return a === b;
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

  build() {
    Stack() {
      Column({ space: 10 }) {
        // Header + target input card
        Column({ space: 10 }) {
          Row() {
            Text('评论图库')
              .fontSize(22)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.text_primary'))
              .layoutWeight(1)

            if (this.comments.length > 0) {
              Text(
                `${this.comments.length} 条 · 图 ${this.images.length}${this.voiceCount > 0 ? ` · 语音 ${this.voiceCount}` : ''}`
              )
                .fontSize(11)
                .fontColor(themeTextSecondary(this.paperTheme))
                .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                .backgroundColor(themePillBg(this.paperTheme))
                .borderRadius(10)
            }
          }
          .width('100%')

          Row({ space: 8 }) {
            TextInput({
              placeholder: '作品 ID 或链接',
              text: this.effectiveInput(),
            })
              .layoutWeight(1)
              .height(38)
              .fontSize(13)
              .fontColor(themeTextPrimary(this.paperTheme))
              .placeholderColor(themeTextTertiary(this.paperTheme))
              .backgroundColor(themeInputBg(this.paperTheme))
              .borderRadius(12)
              .onChange((val: string) => {
                this.inputTarget = val;
                this.onTargetChange(val);
              })

            Button(this.loading ? '加载中' : '加载')
              .height(38)
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(Color.White)
              .backgroundColor($r('app.color.accent'))
              .borderRadius(12)
              .padding({ left: 16, right: 16 })
              .enabled(!this.loading && this.effectiveInput().trim().length > 0)
              .onClick(() => {
                this.selectedKeys = [];
                this.onLoadComments(this.effectiveInput());
              })
          }
          .width('100%')

          if (this.warningMsg) {
            Text(this.warningMsg)
              .fontSize(11)
              .fontColor($r('app.color.warn_text'))
              .backgroundColor($r('app.color.warn_bg'))
              .padding({ left: 10, right: 10, top: 6, bottom: 6 })
              .borderRadius(8)
              .width('100%')
          }
        }
        .padding(14)
        .backgroundColor(themeCardBg(this.paperTheme))
        .border({ width: this.paperTheme ? 0.75 : 0, color: PAPER_BORDER })
        .borderRadius(20)
        .shadow({ radius: 10, color: themeCardShadow(this.isDarkMode, this.paperTheme), offsetY: 2 })
        .width('100%')

        // Segmented Sub-Tab Switcher
        Row({ space: 8 }) {
          Row({ space: 4 }) {
            Button(`评论列表 (${this.comments.length})`)
              .layoutWeight(1)
              .height(32)
              .fontSize(12)
              .fontWeight(this.subTabIndex === 0 ? FontWeight.Medium : FontWeight.Normal)
              .fontColor(this.subTabIndex === 0 ? Color.White : themeTextSecondary(this.paperTheme))
              .backgroundColor(this.subTabIndex === 0 ? $r('app.color.accent') : Color.Transparent)
              .borderRadius(12)
              .onClick(() => {
                this.subTabIndex = 0;
                this.subTabSwiperController.changeIndex(0, true);
              })

            Button(`评论图库 (${this.images.length})`)
              .layoutWeight(1)
              .height(32)
              .fontSize(12)
              .fontWeight(this.subTabIndex === 1 ? FontWeight.Medium : FontWeight.Normal)
              .fontColor(this.subTabIndex === 1 ? Color.White : themeTextSecondary(this.paperTheme))
              .backgroundColor(this.subTabIndex === 1 ? $r('app.color.accent') : Color.Transparent)
              .borderRadius(12)
              .onClick(() => {
                this.subTabIndex = 1;
                this.subTabSwiperController.changeIndex(1, true);
              })
          }
          .layoutWeight(1)
          .padding(4)
          .backgroundColor(themeCardBg(this.paperTheme))
          .border({ width: this.paperTheme ? 0.75 : 0, color: PAPER_BORDER })
          .borderRadius(16)

          if (this.subTabIndex === 0) {
            Button(this.onlyWithImages ? '仅看带图 ✓' : '仅看带图')
              .height(36)
              .fontSize(12)
              .fontColor(this.onlyWithImages ? $r('app.color.accent') : themeTextSecondary(this.paperTheme))
              .backgroundColor(this.onlyWithImages ? $r('app.color.accent_soft') : themeCardBg(this.paperTheme))
              .border({ width: this.paperTheme && !this.onlyWithImages ? 0.75 : 0, color: PAPER_BORDER })
              .borderRadius(14)
              .padding({ left: 12, right: 12 })
              .onClick(() => {
                this.onlyWithImages = !this.onlyWithImages;
              })
          }
        }
        .width('100%')

        // Swipeable Sub-Tab Pages: 评论列表 <-> 评论图库 (cascades to outer HdsTabs at edges)
        Swiper(this.subTabSwiperController) {
          // Page 0: Comments Text List
          Column() {
            if (this.filteredComments().length === 0) {
              Column({ space: 8 }) {
                Column() {
                  SymbolGlyph($r('sys.symbol.message'))
                    .fontSize(24)
                    .fontColor([$r('app.color.accent')])
                }
                .width(50)
                .height(50)
                .borderRadius(25)
                .backgroundColor($r('app.color.accent_soft'))
                .justifyContent(FlexAlign.Center)

                Text(this.loading ? '正在加载评论…' : '暂无评论')
                  .fontSize(14)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.text_secondary'))
              }
              .width('100%')
              .layoutWeight(1)
              .justifyContent(FlexAlign.Center)
              .margin({ bottom: this.bottomSafeHeight + 88 })
              .backgroundColor(themeCardBg(this.paperTheme))
              .border({ width: this.paperTheme ? 0.75 : 0, color: PAPER_BORDER })
              .borderRadius(20)
            } else {
              List({ space: 8, scroller: this.listScroller }) {
                ForEach(this.filteredComments(), (c: CommentItem) => {
                  ListItem() {
                    Column({ space: 6 }) {
                      Row() {
                        if (c.avatarUrl) {
                          Image(c.avatarUrl)
                            .width(26)
                            .height(26)
                            .borderRadius(13)
                            .draggable(false)
                            .margin({ right: 8 })
                        }
                        Text(c.nickname)
                          .fontSize(13)
                          .fontWeight(FontWeight.Medium)
                          .fontColor($r('app.color.accent'))
                          .layoutWeight(1)
                          .maxLines(1)
                        Row({ space: 4 }) {
                          if (c.hasAudio) {
                            Text('语音')
                              .fontSize(10)
                              .fontColor($r('app.color.accent'))
                              .padding({ left: 5, right: 5, top: 1, bottom: 1 })
                              .backgroundColor($r('app.color.accent_soft'))
                              .borderRadius(4)
                          }
                          if (c.ipLabel) {
                            Text(c.ipLabel)
                              .fontSize(11)
                              .fontColor($r('app.color.text_tertiary'))
                          }
                          SymbolGlyph($r('sys.symbol.heart'))
                            .fontSize(11)
                            .fontColor([$r('app.color.text_tertiary')])
                          Text(formatCompactCount(c.diggCount))
                            .fontSize(11)
                            .fontColor($r('app.color.text_tertiary'))
                        }
                      }
                      .width('100%')

                      if (c.text) {
                        Text(c.text)
                          .fontSize(13)
                          .lineHeight(19)
                          .fontColor($r('app.color.text_primary'))
                          .width('100%')
                      }

                      if (c.images.length > 0) {
                        Row({ space: 6 }) {
                          ForEach(c.images, (img: CommentImageItem) => {
                            Stack({ alignContent: Alignment.BottomEnd }) {
                              Image(img.previewUrl)
                                .width(68)
                                .height(68)
                                .objectFit(ImageFit.Cover)
                                .draggable(false)
                                .borderRadius(10)
                                .onClick(() => {
                                  this.openImagePreview(img);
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
                          }, (img: CommentImageItem) => img.key)
                        }
                        .width('100%')
                      }

                      if (c.timeText) {
                        Text(c.timeText)
                          .fontSize(10)
                          .fontColor($r('app.color.text_tertiary'))
                          .width('100%')
                      }

                      if (c.repliesExpanded && c.replies.length > 0) {
                        Column({ space: 8 }) {
                          ForEach(c.replies, (reply: CommentItem) => {
                            Column({ space: 4 }) {
                              Row({ space: 4 }) {
                                Text(reply.nickname)
                                  .fontSize(12)
                                  .fontWeight(FontWeight.Medium)
                                  .fontColor($r('app.color.text_primary'))
                                  .layoutWeight(1)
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
                                    .fontColor([$r('app.color.text_tertiary')])
                                  Text(formatCompactCount(reply.diggCount))
                                    .fontSize(10)
                                    .fontColor($r('app.color.text_tertiary'))
                                }
                              }
                              .width('100%')

                              if (reply.text) {
                                Text(reply.text)
                                  .fontSize(12)
                                  .fontColor($r('app.color.text_secondary'))
                                  .width('100%')
                              }

                              if (reply.images.length > 0) {
                                Row({ space: 6 }) {
                                  ForEach(reply.images, (rImg: CommentImageItem) => {
                                    Image(rImg.previewUrl)
                                      .width(52)
                                      .height(52)
                                      .objectFit(ImageFit.Cover)
                                      .draggable(false)
                                      .borderRadius(8)
                                      .onClick(() => {
                                        this.openImagePreview(rImg);
                                      })
                                  }, (rImg: CommentImageItem) => rImg.key)
                                }
                                .width('100%')
                              }
                            }
                            .width('100%')
                          }, (reply: CommentItem) => reply.cid)
                        }
                        .width('100%')
                        .padding({ left: 10, top: 4 })
                        .border({ width: { left: 2 }, color: themeDividerColor(this.paperTheme) })
                      }

                      if (c.replyCount > 0 || c.replies.length > 0) {
                        Row({ space: 12 }) {
                          if (this.loadingReplyCid === c.cid) {
                            Row({ space: 6 }) {
                              LoadingProgress()
                                .width(12)
                                .height(12)
                                .color($r('app.color.accent'))
                              Text('正在加载回复…')
                                .fontSize(11)
                                .fontColor($r('app.color.text_secondary'))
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
                                .fontColor($r('app.color.text_tertiary'))
                              SymbolGlyph($r('sys.symbol.chevron_up'))
                                .fontSize(11)
                                .fontColor([$r('app.color.text_tertiary')])
                            }
                            .padding({ top: 3, bottom: 3, right: 8 })
                            .onClick(() => {
                              this.onToggleOrLoadReplies(c.cid, false);
                            })
                          }
                        }
                        .width('100%')
                        .padding({ top: 2 })
                      }
                    }
                    .width('100%')
                    .padding(12)
                    .backgroundColor(themeCardBg(this.paperTheme))
                    .border({ width: this.paperTheme ? 0.75 : 0, color: PAPER_BORDER })
                    .borderRadius(16)
                  }
                }, (c: CommentItem) => `${c.cid}_${c.replies.length}_${c.repliesExpanded}_${this.loadingReplyCid === c.cid}`)

                ListItem() {
                  Column()
                    .width('100%')
                    .height(this.bottomSafeHeight + 92)
                }
              }
              .width('100%')
              .layoutWeight(1)
              .scrollBar(BarState.Off)
            }
          }
          .width('100%')
          .height('100%')

          // Page 1: Comment Image Gallery
          Column({ space: 8 }) {
            Row() {
              Text(`共 ${this.images.length} 张 · 已选 ${this.selectedKeys.length} 张`)
                .fontSize(12)
                .fontColor($r('app.color.text_secondary'))
                .layoutWeight(1)

              Button(this.selectedKeys.length === this.images.length && this.images.length > 0 ? '清空选择' : '全选')
                .height(30)
                .fontSize(12)
                .fontColor($r('app.color.accent'))
                .backgroundColor($r('app.color.accent_soft'))
                .borderRadius(15)
                .enabled(this.images.length > 0)
                .onClick(() => {
                  this.selectAllImages();
                })
            }
            .width('100%')

            if (this.images.length === 0) {
              Column() {
                Text('暂无图片')
                  .fontSize(13)
                  .fontColor($r('app.color.text_tertiary'))
              }
              .width('100%')
              .layoutWeight(1)
              .justifyContent(FlexAlign.Center)
              .margin({ bottom: this.bottomSafeHeight + 88 })
              .backgroundColor(themeCardBg(this.paperTheme))
              .border({ width: this.paperTheme ? 0.75 : 0, color: PAPER_BORDER })
              .borderRadius(20)
            } else {
              Grid(this.galleryGridScroller) {
                ForEach(this.images, (img: CommentImageItem) => {
                  GridItem() {
                    Stack({ alignContent: Alignment.TopStart }) {
                      Image(img.previewUrl)
                        .width('100%')
                        .aspectRatio(1)
                        .objectFit(ImageFit.Cover)
                        .draggable(false)
                        .borderRadius(12)
                        .onClick(() => {
                          this.openImagePreview(img);
                        })

                      Checkbox({ name: img.key, group: 'comment_imgs' })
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
                            .fontSize(10)
                            .fontColor(Color.White)
                            .backgroundColor('rgba(245,158,11,0.92)')
                            .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                            .borderRadius(8)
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
                                .fontSize(12)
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
                }, (img: CommentImageItem) => `${img.key}_${img.savedToGallery}_${this.savedUpdateTick}`)
              }
              .columnsTemplate('1fr 1fr 1fr')
              .columnsGap(8)
              .rowsGap(8)
              .width('100%')
              .layoutWeight(1)
              .scrollBar(BarState.Off)

              Row({ space: 10 }) {
                Button('缓存至沙箱')
                  .height(38)
                  .layoutWeight(1)
                  .fontSize(12)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.accent'))
                  .backgroundColor($r('app.color.accent_soft'))
                  .borderRadius(19)
                  .enabled(this.selectedKeys.length > 0 && !this.busySavingImages)
                  .onClick(() => {
                    this.onDownloadSelectedImages(this.selectedKeys);
                  })

                Row() {
                  if (this.allSelectedImagesSaved() && !this.resaveBatchUnlocked) {
                    Button({ type: ButtonType.Capsule }) {
                      Row({ space: 5 }) {
                        SymbolGlyph($r('sys.symbol.checkmark_circle_fill'))
                          .fontSize(14)
                          .fontColor(['#10B981'])
                        Text(this.selectedKeys.length === 1 ? '已保存这张图片' : '已保存所选图片')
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
              .padding({ bottom: this.bottomSafeHeight + 86 })
            }
          }
          .height('100%')
          .width('100%')
        }
        .width('100%')
        .layoutWeight(1)
        .index(this.subTabIndex)
        .loop(false)
        .indicator(false)
        .duration(380)
        .curve(curves.interpolatingSpring(0, 1, 145, 24))
        .effectMode(EdgeEffect.Spring)
        .nestedScroll(SwiperNestedScrollMode.SELF_FIRST)
        .onAnimationStart((_idx: number, targetIdx: number) => {
          this.subTabIndex = targetIdx;
        })
        .onChange((idx: number) => {
          this.subTabIndex = idx;
        })
      }
      .width('100%')
      .height('100%')
      .padding({ left: 16, right: 16, top: this.topSafeHeight + 8, bottom: 0 })
      .backgroundColor(this.paperTheme ? Color.Transparent : $r('app.color.page_bg'))
    }
    .width('100%')
    .height('100%')
  }
}

@Component
export struct CommentImageLightbox {
  @StorageProp('topSafeHeight') topSafeHeight: number = 38;
  @StorageProp('bottomSafeHeight') bottomSafeHeight: number = 24;

  @Prop images: CommentImageItem[] = [];
  @Prop initialImage: CommentImageItem = new CommentImageItem();
  @Prop busySaving: boolean = false;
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
                  TapGesture({ count: 2 })
                    .onAction(() => {
                      this.zoomScale = this.zoomScale > 1.05 ? 1.0 : 2.2;
                    }),
                  TapGesture({ count: 1 })
                    .onAction(() => {
                      this.onClose();
                    })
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
      .duration(340)
      .curve(curves.interpolatingSpring(0, 1, 155, 25))
      .indicator(false)
      .loop(false)
      .onAnimationStart((_idx: number, targetIdx: number) => {
        const list = this.getDisplayList();
        if (targetIdx >= 0 && targetIdx < list.length) {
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
