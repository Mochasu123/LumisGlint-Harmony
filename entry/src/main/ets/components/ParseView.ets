import { uiMaterial } from '@kit.ArkUI';
import { pasteboard } from '@kit.BasicServicesKit';
import { AccountStatus, AwemeWork, ToastKind, WorkFilterType } from '../model/DouyinModels';
import { formatCompactCount } from '../utils/JsonHelper';

const FILTER_TYPES: WorkFilterType[] = ['all', 'video', 'gallery', 'live_photo'];
const FILTER_LABELS: string[] = ['全部', '视频', '图文', '实况'];

@Component
export struct ParseView {
  @StorageProp('topSafeHeight') topSafeHeight: number = 38;
  @StorageProp('bottomSafeHeight') bottomSafeHeight: number = 24;
  @StorageProp('isDarkMode') isDarkMode: boolean = false;

  @State linkInput: string = '';
  @State filterIndex: number = 0;
  @State filterType: WorkFilterType = 'all';
  @State searchKeyword: string = '';
  @State batchMode: boolean = false;
  @State selectedIds: string[] = [];
  @State pasteCollapsed: boolean = false;

  @Prop works: AwemeWork[] = [];
  @Prop parsing: boolean = false;
  @Prop statusMessage: string = '';
  @Prop downloadingId: string = '';
  @Prop accountStatus: AccountStatus = new AccountStatus();
  @Prop @Watch('onParseSuccessTickChanged') parseSuccessTick: number = 0;

  gridScroller: Scroller = new Scroller();
  private videoScroller: Scroller = new Scroller();
  private galleryScroller: Scroller = new Scroller();
  private liveScroller: Scroller = new Scroller();
  private categorySwiperController: SwiperController = new SwiperController();
  private lastCollapseToggleAt: number = 0;

  onParseLinks: (rawText: string, autoDownload: boolean) => void = (_t: string, _a: boolean) => {};
  onOpenViewer: (work: AwemeWork) => void = (_w: AwemeWork) => {};
  onDownloadWork: (work: AwemeWork) => void = (_w: AwemeWork) => {};
  onOpenComments: (work: AwemeWork) => void = (_w: AwemeWork) => {};
  onOpenAuthor: (work: AwemeWork) => void = (_w: AwemeWork) => {};
  onRemoveWork: (awemeId: string) => void = (_id: string) => {};
  onBatchDownload: (works: AwemeWork[]) => void = (_list: AwemeWork[]) => {};
  onClearWorkspace: () => void = () => {};
  onOpenSettings: () => void = () => {};
  onShowToast: (kind: ToastKind, msg: string) => void = (_k: ToastKind, _m: string) => {};

  onParseSuccessTickChanged(): void {
    this.linkInput = '';
  }

  private setPasteCollapsed(collapsed: boolean): void {
    if (this.pasteCollapsed === collapsed) {
      return;
    }
    this.lastCollapseToggleAt = Date.now();
    this.getUIContext().animateTo({
      duration: 220,
      curve: Curve.FastOutSlowIn,
    }, () => {
      this.pasteCollapsed = collapsed;
    });
  }

  private pasteFromClipboard(expandAfterPaste: boolean): void {
    const sysPb = pasteboard.getSystemPasteboard();
    sysPb.getData().then((data: pasteboard.PasteData) => {
      const text = data.getPrimaryText();
      if (text && text.trim()) {
        this.linkInput = this.linkInput.trim()
          ? `${this.linkInput.trim()}\n${text.trim()}`
          : text.trim();
        if (expandAfterPaste) {
          this.setPasteCollapsed(false);
        }
      } else {
        this.onShowToast('warning', '剪贴板暂无文本内容');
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
    return this.gridScroller;
  }

  private handleCategoryGridScroll(catIdx: number, yOffset: number): void {
    const curY = this.scrollerForCategory(catIdx).currentOffset()?.yOffset ?? 0;
    const now = Date.now();
    if (!this.pasteCollapsed && (curY > 36 || yOffset > 6) && (now - this.lastCollapseToggleAt > 350)) {
      this.setPasteCollapsed(true);
    } else if (this.pasteCollapsed && curY <= 4 && yOffset < -4 && (now - this.lastCollapseToggleAt > 350)) {
      this.setPasteCollapsed(false);
    }
  }

  private filteredWorksFor(type: WorkFilterType): AwemeWork[] {
    const q = this.searchKeyword.trim().toLowerCase();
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
      if (q) {
        const hay = `${w.title} ${w.authorName} ${w.awemeId}`.toLowerCase();
        if (hay.indexOf(q) < 0) {
          continue;
        }
      }
      out.push(w);
    }
    return out;
  }

  private filteredWorks(): AwemeWork[] {
    return this.filteredWorksFor(this.filterType);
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
    if (w.isLivePhoto) {
      return `实况 ${w.assets.length}P`;
    }
    if (w.mediaType === 'gallery') {
      return `图文 ${w.assets.length}P`;
    }
    return '视频';
  }

  private savedAssetsCount(w: AwemeWork): number {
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

  private bottomOverlayText(w: AwemeWork): string {
    const total = w.assets.length;
    const saved = this.savedAssetsCount(w);
    if (saved > 0) {
      if (total > 1 && saved < total) {
        return `已存 ${saved}/${total}`;
      }
      return '全部入相册';
    }
    if (w.downloaded) {
      return '已缓存';
    }
    return w.durationText;
  }

  build() {
    Column({ space: 10 }) {
      // Top Title Row + Account Status Pill
      Row({ space: 10 }) {
        Text('拾光影')
          .fontSize(22)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
          .layoutWeight(1)

        Button({ type: ButtonType.Capsule }) {
          Row({ space: 5 }) {
            SymbolGlyph(
              this.accountStatus.verified
                ? $r('sys.symbol.checkmark_circle_fill')
                : $r('sys.symbol.exclamationmark_triangle_fill')
            )
              .fontSize(13)
              .fontColor([this.accountStatus.verified ? $r('app.color.success_text') : $r('app.color.warn_text')])

            Text(
              this.accountStatus.verified
                ? (this.accountStatus.nickname || '已就绪')
                : '配置 Cookie'
            )
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.accountStatus.verified ? $r('app.color.success_text') : $r('app.color.warn_text'))
              .maxLines(1)
          }
          .padding({ left: 10, right: 10 })
        }
        .height(30)
        .backgroundColor(this.accountStatus.verified ? $r('app.color.success_bg') : $r('app.color.warn_bg'))
        .onClick(() => {
          this.onOpenSettings();
        })
      }
      .width('100%')

      // Collapsible Link Input Card / Compact Bar
      if (!this.pasteCollapsed) {
        Column({ space: 10 }) {
          Stack({ alignContent: Alignment.TopEnd }) {
            TextArea({
              placeholder: '粘贴抖音链接',
              text: this.linkInput,
            })
              .height(78)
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
            PasteButton({
              icon: PasteIconStyle.LINES,
              text: PasteDescription.PASTE,
              buttonType: ButtonType.Capsule,
            })
              .height(36)
              .fontColor($r('app.color.text_primary'))
              .iconColor($r('app.color.accent'))
              .backgroundColor($r('app.color.pill_bg'))
              .onClick((_event: ClickEvent, result: PasteButtonOnClickResult) => {
                if (result === PasteButtonOnClickResult.SUCCESS) {
                  this.pasteFromClipboard(false);
                }
              })

            if (this.works.length > 0) {
              Button({ type: ButtonType.Circle }) {
                SymbolGlyph($r('sys.symbol.chevron_up'))
                  .fontSize(15)
                  .fontColor([$r('app.color.text_secondary')])
              }
              .width(34)
              .height(34)
              .backgroundColor($r('app.color.pill_bg'))
              .onClick(() => {
                this.setPasteCollapsed(true);
              })
            }

            Blank()

            Button(this.parsing ? '解析中…' : '解析')
              .height(36)
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(Color.White)
              .backgroundColor($r('app.color.accent'))
              .borderRadius(18)
              .padding({ left: 22, right: 22 })
              .enabled(!this.parsing && this.linkInput.trim().length > 0)
              .onClick(() => {
                this.onParseLinks(this.linkInput, false);
              })
          }
          .width('100%')

          if (this.statusMessage.length > 0) {
            Row({ space: 8 }) {
              if (this.parsing) {
                LoadingProgress()
                  .width(16)
                  .height(16)
                  .color($r('app.color.accent'))
              }
              Text(this.statusMessage)
                .fontSize(12)
                .fontColor($r('app.color.accent'))
                .layoutWeight(1)
                .maxLines(2)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            .width('100%')
            .padding({ left: 12, right: 12, top: 8, bottom: 8 })
            .backgroundColor($r('app.color.accent_soft'))
            .borderRadius(12)
          }
        }
        .width('100%')
        .padding(14)
        .backgroundColor($r('app.color.card_bg'))
        .borderRadius(20)
        .shadow({ radius: 12, color: this.isDarkMode ? 'rgba(0,0,0,0.35)' : 'rgba(15,23,42,0.05)', offsetY: 3 })
      } else {
        Column({ space: 6 }) {
          Row({ space: 8 }) {
            Row({ space: 6 }) {
              SymbolGlyph($r('sys.symbol.link'))
                .fontSize(14)
                .fontColor([$r('app.color.accent')])
              Text(this.linkInput.trim() ? this.linkInput.trim() : '粘贴抖音链接')
                .fontSize(12)
                .fontColor(this.linkInput.trim() ? $r('app.color.text_primary') : $r('app.color.text_secondary'))
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1)
            }
            .layoutWeight(1)
            .onClick(() => {
              this.setPasteCollapsed(false);
            })

            PasteButton({
              icon: PasteIconStyle.LINES,
              text: PasteDescription.PASTE,
              buttonType: ButtonType.Capsule,
            })
              .height(32)
              .fontColor($r('app.color.text_primary'))
              .iconColor($r('app.color.accent'))
              .backgroundColor($r('app.color.pill_bg'))
              .onClick((_event: ClickEvent, result: PasteButtonOnClickResult) => {
                if (result === PasteButtonOnClickResult.SUCCESS) {
                  this.pasteFromClipboard(true);
                }
              })

            if (this.linkInput.trim().length > 0) {
              Button(this.parsing ? '…' : '解析')
                .height(32)
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor(Color.White)
                .backgroundColor($r('app.color.accent'))
                .borderRadius(16)
                .padding({ left: 14, right: 14 })
                .enabled(!this.parsing)
                .onClick(() => {
                  this.onParseLinks(this.linkInput, false);
                })
            }

            Button({ type: ButtonType.Circle }) {
              SymbolGlyph($r('sys.symbol.chevron_down'))
                .fontSize(14)
                .fontColor([$r('app.color.text_secondary')])
            }
            .width(30)
            .height(30)
            .backgroundColor($r('app.color.pill_bg'))
            .onClick(() => {
              this.setPasteCollapsed(false);
            })
          }
          .width('100%')
          .height(44)
          .padding({ left: 14, right: 6 })
          .borderRadius(22)
          .backgroundColor(this.isDarkMode ? 'rgba(28,28,30,0.86)' : 'rgba(255,255,255,0.88)')
          .systemMaterial(new uiMaterial.ImmersiveMaterial({
            style: uiMaterial.ImmersiveStyle.ULTRA_THIN,
            applyShadow: true,
            interactive: true,
            lightEffect: { color: Color.White },
          }))

          if (this.statusMessage.length > 0) {
            Row({ space: 6 }) {
              if (this.parsing) {
                LoadingProgress()
                  .width(14)
                  .height(14)
                  .color($r('app.color.accent'))
              }
              Text(this.statusMessage)
                .fontSize(11)
                .fontColor($r('app.color.accent'))
                .layoutWeight(1)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            .width('100%')
            .padding({ left: 12, right: 12, top: 6, bottom: 6 })
            .backgroundColor($r('app.color.accent_soft'))
            .borderRadius(12)
          }
        }
        .width('100%')
      }

      // Search Bar (when works exist)
      if (this.works.length > 0) {
        Row({ space: 8 }) {
          SymbolGlyph($r('sys.symbol.magnifyingglass'))
            .fontSize(15)
            .fontColor([$r('app.color.text_tertiary')])
          TextInput({ placeholder: '搜索作品', text: this.searchKeyword })
            .layoutWeight(1)
            .height(34)
            .fontSize(13)
            .fontColor($r('app.color.text_primary'))
            .placeholderColor($r('app.color.text_tertiary'))
            .backgroundColor(Color.Transparent)
            .padding(0)
            .onChange((val: string) => {
              this.searchKeyword = val;
            })
        }
        .width('100%')
        .height(38)
        .padding({ left: 12, right: 12 })
        .backgroundColor($r('app.color.card_bg'))
        .borderRadius(19)
      }

      // Filter Chips & Manage Row
      Row({ space: 6 }) {
        ForEach([0, 1, 2, 3], (idx: number) => {
          Button(FILTER_LABELS[idx])
            .height(30)
            .fontSize(12)
            .fontWeight(this.filterIndex === idx ? FontWeight.Medium : FontWeight.Normal)
            .fontColor(this.filterIndex === idx ? Color.White : $r('app.color.text_secondary'))
            .backgroundColor(this.filterIndex === idx ? $r('app.color.accent') : $r('app.color.card_bg'))
            .borderRadius(15)
            .padding({ left: 12, right: 12 })
            .onClick(() => {
              this.filterIndex = idx;
              this.filterType = FILTER_TYPES[idx];
              this.categorySwiperController.changeIndex(idx, true);
            })
        }, (idx: number) => `fchip_${idx}`)

        Blank()

        if (this.works.length > 0) {
          Button(this.batchMode ? '完成' : '多选')
            .height(30)
            .fontSize(12)
            .fontColor(this.batchMode ? $r('app.color.accent') : $r('app.color.text_secondary'))
            .backgroundColor(this.batchMode ? $r('app.color.accent_soft') : $r('app.color.card_bg'))
            .borderRadius(15)
            .padding({ left: 12, right: 12 })
            .onClick(() => {
              this.batchMode = !this.batchMode;
              if (!this.batchMode) {
                this.selectedIds = [];
              }
            })
        }
      }
      .width('100%')

      if (this.batchMode) {
        Row({ space: 8 }) {
          Text(`已选 ${this.selectedIds.length} 项`)
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.accent'))
          Blank()
          Button('清空列表')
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
          Button(`下载选中 (${this.selectedIds.length})`)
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
        .backgroundColor($r('app.color.card_bg'))
        .borderRadius(14)
        .border({ width: 1, color: $r('app.color.accent') })
      }

      // Swipeable Category Pages (全部 -> 视频 -> 图文 -> 实况 -> 评论 Tab)
      Swiper(this.categorySwiperController) {
        ForEach([0, 1, 2, 3], (catIdx: number) => {
          if (this.filteredWorksFor(FILTER_TYPES[catIdx]).length === 0) {
            Column({ space: 10 }) {
              Column() {
                SymbolGlyph($r('sys.symbol.link'))
                  .fontSize(26)
                  .fontColor([$r('app.color.accent')])
              }
              .width(56)
              .height(56)
              .borderRadius(28)
              .backgroundColor($r('app.color.accent_soft'))
              .justifyContent(FlexAlign.Center)

              Text(catIdx === 0 ? '暂无作品' : `暂无${FILTER_LABELS[catIdx]}作品`)
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_secondary'))
            }
            .width('100%')
            .height('100%')
            .justifyContent(FlexAlign.Center)
            .padding({ bottom: this.bottomSafeHeight + 88, left: 24, right: 24 })
            .backgroundColor($r('app.color.card_bg'))
            .borderRadius(20)
          } else {
            Grid(this.scrollerForCategory(catIdx)) {
              ForEach(this.filteredWorksFor(FILTER_TYPES[catIdx]), (w: AwemeWork) => {
                GridItem() {
                  Column() {
                    Stack({ alignContent: Alignment.TopStart }) {
                      Image(w.coverUrl)
                        .width('100%')
                        .aspectRatio(0.75)
                        .objectFit(ImageFit.Cover)
                        .backgroundColor($r('app.color.input_bg'))
                        .draggable(false)
                        .onClick(() => {
                          if (this.batchMode) {
                            this.toggleSelected(w.awemeId);
                          } else {
                            this.onOpenViewer(w);
                          }
                        })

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
                        if (w.mediaType === 'gallery' && ((w.musicUrls?.length ?? 0) > 0 || (w.localMusicPath?.length ?? 0) > 0)) {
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
                        .backgroundColor('rgba(0,0,0,0.48)')
                      }
                      .width('100%')
                      .aspectRatio(0.75)
                      .hitTestBehavior(HitTestMode.None)
                    }
                    .onClick(() => {
                      if (this.batchMode) {
                        this.toggleSelected(w.awemeId);
                      } else {
                        this.onOpenViewer(w);
                      }
                    })

                    Column({ space: 4 }) {
                      Text(w.title || '无标题')
                        .fontSize(13)
                        .fontWeight(FontWeight.Medium)
                        .fontColor($r('app.color.text_primary'))
                        .maxLines(2)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                        .onClick(() => {
                          this.onOpenViewer(w);
                        })

                      Text(`@${w.authorName}`)
                        .fontSize(11)
                        .fontColor($r('app.color.accent'))
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                        .onClick(() => {
                          this.onOpenAuthor(w);
                        })

                      Row({ space: 6 }) {
                        if (!w.downloaded || this.downloadingId === w.awemeId) {
                          Button(this.downloadingId === w.awemeId ? '下载中' : '下载')
                            .height(28)
                            .layoutWeight(1)
                            .fontSize(11)
                            .fontWeight(FontWeight.Medium)
                            .fontColor(Color.White)
                            .backgroundColor($r('app.color.accent'))
                            .borderRadius(14)
                            .enabled(this.downloadingId !== w.awemeId)
                            .onClick(() => {
                              this.onDownloadWork(w);
                            })

                          Button({ type: ButtonType.Capsule }) {
                            Row({ space: 3 }) {
                              SymbolGlyph($r('sys.symbol.message'))
                                .fontSize(12)
                                .fontColor([$r('app.color.text_secondary')])
                              if (w.commentCount > 0) {
                                Text(formatCompactCount(w.commentCount))
                                  .fontSize(10)
                                  .fontColor($r('app.color.text_secondary'))
                              }
                            }
                            .padding({ left: 8, right: 8 })
                          }
                          .height(28)
                          .backgroundColor($r('app.color.pill_bg'))
                          .onClick(() => {
                            this.onOpenComments(w);
                          })
                        } else {
                          Button({ type: ButtonType.Capsule }) {
                            Row({ space: 4 }) {
                              SymbolGlyph($r('sys.symbol.message'))
                                .fontSize(12)
                                .fontColor([$r('app.color.text_primary')])
                              Text(w.commentCount > 0 ? `评论 ${formatCompactCount(w.commentCount)}` : '评论')
                                .fontSize(11)
                                .fontWeight(FontWeight.Medium)
                                .fontColor($r('app.color.text_primary'))
                            }
                            .padding({ left: 10, right: 10 })
                          }
                          .height(28)
                          .backgroundColor($r('app.color.pill_bg'))
                          .onClick(() => {
                            this.onOpenComments(w);
                          })

                          Blank()
                        }

                        Button({ type: ButtonType.Circle }) {
                          SymbolGlyph($r('sys.symbol.trash'))
                            .fontSize(13)
                            .fontColor([$r('app.color.text_tertiary')])
                        }
                        .width(28)
                        .height(28)
                        .backgroundColor($r('app.color.pill_bg'))
                        .onClick(() => {
                          this.onRemoveWork(w.awemeId);
                        })
                      }
                      .width('100%')
                      .padding({ top: 4 })
                    }
                    .padding(10)
                    .width('100%')
                    .alignItems(HorizontalAlign.Start)
                  }
                  .width('100%')
                  .backgroundColor($r('app.color.card_bg'))
                  .borderRadius(16)
                  .clip(true)
                  .shadow({ radius: 8, color: this.isDarkMode ? 'rgba(0,0,0,0.3)' : 'rgba(15,23,42,0.04)', offsetY: 2 })
                  .border({
                    width: this.isSelected(w.awemeId) ? 2 : 0,
                    color: $r('app.color.accent'),
                  })
                }
              }, (w: AwemeWork) => `${w.awemeId}_${w.downloaded}_${w.savedToGallery}_${this.savedAssetsCount(w)}`)

              GridItem() {
                Column()
                  .width('100%')
                  .height(this.bottomSafeHeight + 92)
              }
              .columnStart(0)
              .columnEnd(1)
            }
            .columnsTemplate('1fr 1fr')
            .columnsGap(10)
            .rowsGap(10)
            .width('100%')
            .height('100%')
            .scrollBar(BarState.Off)
            .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
            .onDidScroll((_xOffset: number, yOffset: number) => {
              this.handleCategoryGridScroll(catIdx, yOffset);
            })
          }
        }, (catIdx: number) => `cat_page_${catIdx}`)
      }
      .width('100%')
      .layoutWeight(1)
      .index(this.filterIndex)
      .loop(false)
      .indicator(false)
      .duration(240)
      .effectMode(EdgeEffect.Spring)
      .nestedScroll(SwiperNestedScrollMode.SELF_FIRST)
      .onAnimationStart((_index: number, targetIndex: number) => {
        this.filterIndex = targetIndex;
        this.filterType = FILTER_TYPES[targetIndex];
      })
      .onChange((index: number) => {
        this.filterIndex = index;
        this.filterType = FILTER_TYPES[index];
      })
    }
    .width('100%')
    .height('100%')
    .padding({ left: 16, right: 16, top: this.topSafeHeight + 8, bottom: 0 })
    .backgroundColor($r('app.color.page_bg'))
  }
}
