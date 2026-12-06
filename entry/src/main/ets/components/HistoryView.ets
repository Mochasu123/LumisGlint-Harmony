import { curves } from '@kit.ArkUI';
import { DownloadHistoryRecord } from '../model/DouyinModels';
import { formatCompactCount, formatTimestamp } from '../utils/JsonHelper';
import {
  PAPER_BORDER,
  PAPER_CARD_SOLID,
  SPRING_POP_IN,
  springModalTransition,
  springToolbarTransition,
  themeCardBg,
  themeCardShadow,
  themeInputBg,
  themePillBg,
  themeTextPrimary,
  themeTextSecondary,
  themeTextTertiary,
} from '../utils/ThemeAndSpring';

const HISTORY_FILTER_TYPES: string[] = ['all', 'video', 'gallery'];
const HISTORY_FILTER_LABELS: string[] = ['全部', '视频', '图文'];

@Component
export struct HistoryView {
  @StorageProp('topSafeHeight') topSafeHeight: number = 38;
  @StorageProp('bottomSafeHeight') bottomSafeHeight: number = 24;
  @StorageProp('isDarkMode') isDarkMode: boolean = false;
  @StorageProp('paperThemeActive') paperTheme: boolean = false;

  @Prop records: DownloadHistoryRecord[] = [];
  @State searchKeyword: string = '';
  @State filterIndex: number = 0;
  @State filterType: string = 'all';
  @State managing: boolean = false;
  @State selectedIds: string[] = [];

  @State showDeleteDialog: boolean = false;
  @State deleteTargetIds: string[] = [];
  @State deleteTargetTitle: string = '';
  @State deleteSourceFiles: boolean = false;

  listScroller: Scroller = new Scroller();
  private videoScroller: Scroller = new Scroller();
  private galleryScroller: Scroller = new Scroller();
  private filterSwiperController: SwiperController = new SwiperController();

  onRefresh: () => void = () => {};
  onOpenViewer: (record: DownloadHistoryRecord) => void = (_r: DownloadHistoryRecord) => {};
  onOpenAuthor: (record: DownloadHistoryRecord) => void = (_r: DownloadHistoryRecord) => {};
  onConfirmDelete: (ids: string[], deleteFiles: boolean) => void = (
    _ids: string[],
    _del: boolean
  ) => {};

  private scrollerForTab(idx: number): Scroller {
    if (idx === 1) {
      return this.videoScroller;
    }
    if (idx === 2) {
      return this.galleryScroller;
    }
    return this.listScroller;
  }

  private filteredRecordsFor(type: string): DownloadHistoryRecord[] {
    const q = this.searchKeyword.trim().toLowerCase();
    const out: DownloadHistoryRecord[] = [];
    for (let i = 0; i < this.records.length; i++) {
      const r = this.records[i];
      if (type === 'video' && r.awemeType !== 'video') {
        continue;
      }
      if (type === 'gallery' && r.awemeType !== 'gallery') {
        continue;
      }
      if (q) {
        const hay = `${r.title} ${r.authorName} ${r.awemeId}`.toLowerCase();
        if (hay.indexOf(q) < 0) {
          continue;
        }
      }
      out.push(r);
    }
    return out;
  }

  private filteredRecords(): DownloadHistoryRecord[] {
    return this.filteredRecordsFor(this.filterType);
  }

  private countByType(t: string): number {
    let n = 0;
    for (let i = 0; i < this.records.length; i++) {
      if (this.records[i].awemeType === t) {
        n += 1;
      }
    }
    return n;
  }

  private countSavedGallery(): number {
    let n = 0;
    for (let i = 0; i < this.records.length; i++) {
      if (this.savedCountOf(this.records[i]) > 0) {
        n += 1;
      }
    }
    return n;
  }

  private savedCountOf(r: DownloadHistoryRecord): number {
    if (Array.isArray(r.savedAssetIndices) && r.savedAssetIndices.length > 0) {
      return r.savedAssetIndices.length;
    }
    return r.savedToGallery ? Math.max(1, r.assetCount) : 0;
  }

  private galleryStatusText(r: DownloadHistoryRecord): string {
    const saved = this.savedCountOf(r);
    const total = Math.max(1, r.assetCount);
    if (saved <= 0) {
      return '未入相册';
    }
    if (saved >= total) {
      return '全部已入相册';
    }
    return `部分入相册 ${saved}/${total}`;
  }

  private formatBytes(bytes: number): string {
    if (!(bytes > 0)) {
      return '';
    }
    if (bytes >= 1024 * 1024) {
      return `${(bytes / (1024 * 1024)).toFixed(1)} MB`;
    }
    return `${Math.max(1, Math.round(bytes / 1024))} KB`;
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

  private selectAllFiltered(): void {
    const filtered = this.filteredRecords();
    const allSelected =
      filtered.length > 0 && filtered.every((r: DownloadHistoryRecord) => this.isSelected(r.awemeId));
    if (allSelected) {
      this.selectedIds = [];
    } else {
      const next: string[] = [];
      for (let i = 0; i < filtered.length; i++) {
        next.push(filtered[i].awemeId);
      }
      this.selectedIds = next;
    }
  }

  private invertFilteredSelection(): void {
    const filtered = this.filteredRecords();
    const next: string[] = [];
    for (let i = 0; i < filtered.length; i++) {
      const id = filtered[i].awemeId;
      if (!this.isSelected(id)) {
        next.push(id);
      }
    }
    this.selectedIds = next;
  }

  private selectMissingFiles(): void {
    const filtered = this.filteredRecords();
    const next: string[] = [];
    for (let i = 0; i < filtered.length; i++) {
      if (!filtered[i].fileExists) {
        next.push(filtered[i].awemeId);
      }
    }
    this.selectedIds = next;
  }

  private openDeleteModal(ids: string[], title: string = ''): void {
    if (ids.length === 0) {
      return;
    }
    this.deleteTargetIds = ids.slice();
    this.deleteTargetTitle = title;
    this.deleteSourceFiles = false;
    this.showDeleteDialog = true;
  }

  build() {
    Stack() {
      Column({ space: 10 }) {
        // Header
        Row() {
          Text('下载记录')
            .fontSize(22)
            .fontWeight(FontWeight.Bold)
            .fontColor(themeTextPrimary(this.paperTheme))
            .layoutWeight(1)

          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.arrow_clockwise'))
              .fontSize(16)
              .fontColor([themeTextSecondary(this.paperTheme)])
          }
          .width(34)
          .height(34)
          .backgroundColor(themeCardBg(this.paperTheme))
          .border({ width: this.paperTheme ? 0.75 : 0, color: PAPER_BORDER })
          .onClick(() => {
            this.onRefresh();
          })
        }
        .width('100%')

        // Stats Strip
        Row({ space: 8 }) {
          Column({ space: 2 }) {
            Text('累计').fontSize(11).fontColor(themeTextSecondary(this.paperTheme))
            Text(`${this.records.length}`).fontSize(18).fontWeight(FontWeight.Bold).fontColor(themeTextPrimary(this.paperTheme))
          }
          .layoutWeight(1)
          .padding(10)
          .backgroundColor(themeCardBg(this.paperTheme))
          .border({ width: this.paperTheme ? 0.75 : 0, color: PAPER_BORDER })
          .borderRadius(14)

          Column({ space: 2 }) {
            Text('视频').fontSize(11).fontColor(themeTextSecondary(this.paperTheme))
            Text(`${this.countByType('video')}`).fontSize(18).fontWeight(FontWeight.Bold).fontColor(themeTextPrimary(this.paperTheme))
          }
          .layoutWeight(1)
          .padding(10)
          .backgroundColor(themeCardBg(this.paperTheme))
          .border({ width: this.paperTheme ? 0.75 : 0, color: PAPER_BORDER })
          .borderRadius(14)

          Column({ space: 2 }) {
            Text('图文实况').fontSize(11).fontColor(themeTextSecondary(this.paperTheme))
            Text(`${this.countByType('gallery')}`).fontSize(18).fontWeight(FontWeight.Bold).fontColor(themeTextPrimary(this.paperTheme))
          }
          .layoutWeight(1)
          .padding(10)
          .backgroundColor(themeCardBg(this.paperTheme))
          .border({ width: this.paperTheme ? 0.75 : 0, color: PAPER_BORDER })
          .borderRadius(14)

          Column({ space: 2 }) {
            Text('已入相册').fontSize(11).fontColor(themeTextSecondary(this.paperTheme))
            Text(`${this.countSavedGallery()}`).fontSize(18).fontWeight(FontWeight.Bold).fontColor($r('app.color.accent'))
          }
          .layoutWeight(1)
          .padding(10)
          .backgroundColor(themeCardBg(this.paperTheme))
          .border({ width: this.paperTheme ? 0.75 : 0, color: PAPER_BORDER })
          .borderRadius(14)
        }
        .width('100%')

        // Dedicated Full-Width Search Bar
        Row({ space: 8 }) {
          SymbolGlyph($r('sys.symbol.magnifyingglass'))
            .fontSize(15)
            .fontColor([themeTextTertiary(this.paperTheme)])
          TextInput({ placeholder: '搜索记录', text: this.searchKeyword })
            .layoutWeight(1)
            .height(34)
            .fontSize(13)
            .fontColor(themeTextPrimary(this.paperTheme))
            .placeholderColor(themeTextTertiary(this.paperTheme))
            .backgroundColor(Color.Transparent)
            .padding(0)
            .onChange((v: string) => {
              this.searchKeyword = v;
            })
        }
        .width('100%')
        .height(38)
        .padding({ left: 12, right: 12 })
        .backgroundColor(themeCardBg(this.paperTheme))
        .border({ width: this.paperTheme ? 0.75 : 0, color: PAPER_BORDER })
        .borderRadius(19)

        // Filter Chips + Manage Toggle
        Row({ space: 6 }) {
          ForEach([0, 1, 2], (idx: number) => {
            Button({ type: ButtonType.Capsule }) {
              Text(HISTORY_FILTER_LABELS[idx])
                .fontSize(12)
                .fontWeight(this.filterIndex === idx ? FontWeight.Medium : FontWeight.Normal)
                .fontColor(this.filterIndex === idx ? Color.White : themeTextSecondary(this.paperTheme))
                .maxLines(1)
                .padding({ left: 12, right: 12 })
            }
            .height(30)
            .backgroundColor(this.filterIndex === idx ? $r('app.color.accent') : themeCardBg(this.paperTheme))
            .border({ width: this.paperTheme && this.filterIndex !== idx ? 0.75 : 0, color: PAPER_BORDER })
            .flexShrink(0)
            .onClick(() => {
              this.filterIndex = idx;
              this.filterType = HISTORY_FILTER_TYPES[idx];
              this.filterSwiperController.changeIndex(idx, true);
            })
          }, (idx: number) => `hchip_${idx}`)

          Blank()

          Button({ type: ButtonType.Capsule }) {
            Text(this.managing ? '完成管理' : '管理')
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.managing ? Color.White : $r('app.color.accent'))
              .maxLines(1)
              .padding({ left: 14, right: 14 })
          }
          .height(30)
          .backgroundColor(this.managing ? $r('app.color.accent') : $r('app.color.accent_soft'))
          .flexShrink(0)
          .onClick(() => {
            this.getUIContext().animateTo({ curve: SPRING_POP_IN }, () => {
              this.managing = !this.managing;
              if (!this.managing) {
                this.selectedIds = [];
              }
            });
          })
        }
        .width('100%')

        // Batch Management Bar
        if (this.managing) {
          Row({ space: 6 }) {
            Text(`已选 ${this.selectedIds.length}`)
              .fontSize(11)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.accent'))
              .padding({ left: 8, right: 8, top: 4, bottom: 4 })
              .backgroundColor($r('app.color.accent_soft'))
              .borderRadius(10)

            Button('全选')
              .height(28)
              .fontSize(11)
              .fontColor($r('app.color.text_primary'))
              .backgroundColor($r('app.color.pill_bg'))
              .borderRadius(10)
              .onClick(() => {
                this.selectAllFiltered();
              })

            Button('反选')
              .height(28)
              .fontSize(11)
              .fontColor($r('app.color.text_primary'))
              .backgroundColor($r('app.color.pill_bg'))
              .borderRadius(10)
              .onClick(() => {
                this.invertFilteredSelection();
              })

            Button('选失效')
              .height(28)
              .fontSize(11)
              .fontColor($r('app.color.text_primary'))
              .backgroundColor($r('app.color.pill_bg'))
              .borderRadius(10)
              .onClick(() => {
                this.selectMissingFiles();
              })

            Blank()

            Button(`删除 (${this.selectedIds.length})`)
              .height(28)
              .fontSize(11)
              .fontColor(Color.White)
              .backgroundColor($r('app.color.danger_text'))
              .borderRadius(10)
              .enabled(this.selectedIds.length > 0)
              .onClick(() => {
                this.openDeleteModal(this.selectedIds);
              })
          }
          .width('100%')
          .padding(8)
          .backgroundColor(themeCardBg(this.paperTheme))
          .borderRadius(14)
          .border({ width: 1, color: $r('app.color.accent') })
          .transition(springToolbarTransition())
        }

        // Swipeable 3-Category History Pages (全部 <-> 视频 <-> 图文; cascades cleanly to outer HdsTabs)
        Swiper(this.filterSwiperController) {
          ForEach([0, 1, 2], (tabIdx: number) => {
            Stack() {
              if (this.filteredRecordsFor(HISTORY_FILTER_TYPES[tabIdx]).length === 0) {
                Column({ space: 8 }) {
                  Column() {
                    SymbolGlyph($r('sys.symbol.clock'))
                      .fontSize(24)
                      .fontColor([$r('app.color.accent')])
                  }
                  .width(50)
                  .height(50)
                  .borderRadius(25)
                  .backgroundColor($r('app.color.accent_soft'))
                  .justifyContent(FlexAlign.Center)

                  Text(tabIdx === 0 ? '暂无记录' : `暂无${HISTORY_FILTER_LABELS[tabIdx]}记录`)
                    .fontSize(15)
                    .fontWeight(FontWeight.Medium)
                    .fontColor($r('app.color.text_secondary'))
                }
                .width('100%')
                .height('100%')
                .justifyContent(FlexAlign.Center)
                .padding({ bottom: this.bottomSafeHeight + 88 })
                .backgroundColor(themeCardBg(this.paperTheme))
                .border({ width: this.paperTheme ? 0.75 : 0, color: PAPER_BORDER })
                .borderRadius(20)
              } else {
                List({ space: 8, scroller: this.scrollerForTab(tabIdx) }) {
                  ForEach(this.filteredRecordsFor(HISTORY_FILTER_TYPES[tabIdx]), (r: DownloadHistoryRecord) => {
                    ListItem() {
                      Row({ space: 10 }) {
                        if (this.managing) {
                          Checkbox({ name: `${tabIdx}_${r.awemeId}`, group: `hist_select_${tabIdx}` })
                            .select(this.isSelected(r.awemeId))
                            .selectedColor($r('app.color.accent'))
                            .width(20)
                            .height(20)
                            .onChange(() => {
                              this.toggleSelected(r.awemeId);
                            })
                        }

                        Image(r.coverUrl)
                          .autoResize(true)
                          .width(72)
                          .height(94)
                          .objectFit(ImageFit.Cover)
                          .borderRadius(12)
                          .backgroundColor($r('app.color.input_bg'))
                          .onClick(() => {
                            if (this.managing) {
                              this.toggleSelected(r.awemeId);
                            } else {
                              this.onOpenViewer(r);
                            }
                          })

                        Column({ space: 5 }) {
                          Text(r.title || '无标题')
                            .fontSize(13)
                            .fontWeight(FontWeight.Medium)
                            .fontColor($r('app.color.text_primary'))
                            .maxLines(2)
                            .textOverflow({ overflow: TextOverflow.Ellipsis })

                          Row({ space: 6 }) {
                            Text(`@${r.authorName}`)
                              .fontSize(11)
                              .fontColor($r('app.color.accent'))
                              .maxLines(1)
                              .onClick(() => {
                                this.onOpenAuthor(r);
                              })

                            Text(`· ${formatTimestamp(r.downloadTime)}`)
                              .fontSize(11)
                              .fontColor($r('app.color.text_secondary'))
                              .maxLines(1)
                          }

                          Row({ space: 6 }) {
                            Text(
                              r.isLivePhoto
                                ? `实况 ${Math.max(1, r.assetCount)}P`
                                : (r.awemeType === 'gallery' ? `图文 ${Math.max(1, r.assetCount)}P` : '视频')
                            )
                              .fontSize(10)
                              .fontColor($r('app.color.text_secondary'))
                              .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                              .backgroundColor($r('app.color.pill_bg'))
                              .borderRadius(6)

                            if (r.totalSizeBytes > 0) {
                              Text(this.formatBytes(r.totalSizeBytes))
                                .fontSize(10)
                                .fontColor($r('app.color.text_secondary'))
                                .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                                .backgroundColor($r('app.color.pill_bg'))
                                .borderRadius(6)
                            }

                            if ((r.localMusicPath?.length ?? 0) > 0 || (r.musicUrls?.length ?? 0) > 0) {
                              Text('配乐')
                                .fontSize(10)
                                .fontColor($r('app.color.accent'))
                                .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                                .backgroundColor($r('app.color.accent_soft'))
                                .borderRadius(6)
                            }
                          }

                          Row({ space: 6 }) {
                            Text(this.galleryStatusText(r))
                              .fontSize(10)
                              .fontWeight(FontWeight.Medium)
                              .fontColor(
                                this.savedCountOf(r) <= 0
                                  ? $r('app.color.text_tertiary')
                                  : (this.savedCountOf(r) >= Math.max(1, r.assetCount)
                                    ? $r('app.color.success_text')
                                    : $r('app.color.accent'))
                              )
                              .padding({ left: 7, right: 7, top: 3, bottom: 3 })
                              .backgroundColor(
                                this.savedCountOf(r) <= 0
                                  ? $r('app.color.pill_bg')
                                  : (this.savedCountOf(r) >= Math.max(1, r.assetCount)
                                    ? $r('app.color.success_bg')
                                    : $r('app.color.accent_soft'))
                              )
                              .borderRadius(8)

                            if (r.commentCount > 0) {
                              Row({ space: 2 }) {
                                SymbolGlyph($r('sys.symbol.message'))
                                  .fontSize(10)
                                  .fontColor([$r('app.color.text_tertiary')])
                                Text(formatCompactCount(r.commentCount))
                                  .fontSize(10)
                                  .fontColor($r('app.color.text_tertiary'))
                              }
                            }

                            Blank()

                            Button({ type: ButtonType.Circle }) {
                              SymbolGlyph($r('sys.symbol.trash'))
                                .fontSize(13)
                                .fontColor([$r('app.color.danger_text')])
                            }
                            .width(26)
                            .height(26)
                            .backgroundColor($r('app.color.danger_bg'))
                            .onClick(() => {
                              this.openDeleteModal([r.awemeId], r.title || r.awemeId);
                            })
                          }
                          .width('100%')
                          .padding({ top: 2 })
                        }
                        .layoutWeight(1)
                        .alignItems(HorizontalAlign.Start)
                      }
                      .width('100%')
                      .padding(10)
                      .backgroundColor(themeCardBg(this.paperTheme))
                      .borderRadius(16)
                      .shadow({ radius: 8, color: themeCardShadow(this.isDarkMode, this.paperTheme), offsetY: 2 })
                      .border({
                        width: this.isSelected(r.awemeId) ? 2 : (this.paperTheme ? 0.75 : 0),
                        color: this.isSelected(r.awemeId) ? $r('app.color.accent') : PAPER_BORDER,
                      })
                      .onClick(() => {
                        if (this.managing) {
                          this.toggleSelected(r.awemeId);
                        } else {
                          this.onOpenViewer(r);
                        }
                      })
                    }
                  }, (r: DownloadHistoryRecord) => `${tabIdx}_${r.awemeId}_${this.savedCountOf(r)}_${r.downloadTime}_${r.totalSizeBytes}`)

                  ListItem() {
                    Column()
                      .width('100%')
                      .height(this.bottomSafeHeight + 92)
                  }
                }
                .width('100%')
                .height('100%')
                .scrollBar(BarState.Off)
                .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
              }
            }
            .width('100%')
            .height('100%')
          }, (tabIdx: number) => `hist_tab_${tabIdx}`)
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
        .onAnimationStart((_idx: number, targetIdx: number) => {
          this.filterIndex = targetIdx;
          this.filterType = HISTORY_FILTER_TYPES[targetIdx];
        })
        .onChange((idx: number) => {
          this.filterIndex = idx;
          this.filterType = HISTORY_FILTER_TYPES[idx];
        })
      }
      .width('100%')
      .height('100%')
      .padding({ left: 16, right: 16, top: this.topSafeHeight + 8, bottom: 0 })
      .backgroundColor(this.paperTheme ? Color.Transparent : $r('app.color.page_bg'))

      // Delete Confirmation Overlay
      if (this.showDeleteDialog) {
        Column() {
          Column({ space: 12 }) {
            Text('确认删除记录')
              .fontSize(16)
              .fontWeight(FontWeight.Bold)
              .fontColor(themeTextPrimary(this.paperTheme))
              .width('100%')

            Text(
              this.deleteTargetIds.length === 1 && this.deleteTargetTitle
                ? `即将移除「${this.deleteTargetTitle}」的记录`
                : `即将移除选中的 ${this.deleteTargetIds.length} 条记录`
            )
              .fontSize(13)
              .fontColor(themeTextSecondary(this.paperTheme))
              .width('100%')

            Row({ space: 10 }) {
              Checkbox({ name: 'del_files', group: 'del_confirm' })
                .select(this.deleteSourceFiles)
                .selectedColor($r('app.color.danger_text'))
                .width(18)
                .height(18)
                .onChange((checked: boolean) => {
                  this.deleteSourceFiles = checked;
                })

              Column({ space: 2 }) {
                Text('同时删除本地源文件')
                  .fontSize(13)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.deleteSourceFiles ? $r('app.color.danger_text') : themeTextPrimary(this.paperTheme))
                Text(
                  this.deleteSourceFiles
                    ? '将清除应用内部缓存的视频/图片/配乐（已导入相册的副本不受影响）'
                    : '仅清理列表记录，保留已下载文件'
                )
                  .fontSize(11)
                  .fontColor(themeTextSecondary(this.paperTheme))
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
            }
            .width('100%')
            .padding(12)
            .backgroundColor(this.deleteSourceFiles ? $r('app.color.danger_bg') : themeInputBg(this.paperTheme))
            .borderRadius(12)
            .border({
              width: 1,
              color: this.deleteSourceFiles ? $r('app.color.danger_text') : (this.paperTheme ? PAPER_BORDER : $r('app.color.divider')),
            })
            .onClick(() => {
              this.deleteSourceFiles = !this.deleteSourceFiles;
            })

            Row({ space: 10 }) {
              Button('取消')
                .layoutWeight(1)
                .height(38)
                .fontSize(13)
                .fontColor(themeTextPrimary(this.paperTheme))
                .backgroundColor(themePillBg(this.paperTheme))
                .borderRadius(19)
                .onClick(() => {
                  this.showDeleteDialog = false;
                })

              Button(this.deleteSourceFiles ? '删除记录并删文件' : '仅删除记录')
                .layoutWeight(1)
                .height(38)
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor(Color.White)
                .backgroundColor($r('app.color.danger_text'))
                .borderRadius(19)
                .onClick(() => {
                  const ids = this.deleteTargetIds.slice();
                  const delFiles = this.deleteSourceFiles;
                  this.showDeleteDialog = false;
                  this.selectedIds = this.selectedIds.filter(
                    (id: string) => ids.indexOf(id) < 0
                  );
                  this.onConfirmDelete(ids, delFiles);
                })
            }
            .width('100%')
          }
          .width('90%')
          .padding(18)
          .backgroundColor(this.paperTheme ? PAPER_CARD_SOLID : $r('app.color.card_bg'))
          .border({ width: this.paperTheme ? 0.75 : 0, color: PAPER_BORDER })
          .borderRadius(20)
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .backgroundColor('rgba(0,0,0,0.55)')
        .transition(springModalTransition())
        .onClick(() => {
          this.showDeleteDialog = false;
        })
      }
    }
    .width('100%')
    .height('100%')
  }
}
