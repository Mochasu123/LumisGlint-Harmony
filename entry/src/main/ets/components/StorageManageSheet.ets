import { DownloadHistoryRecord, StorageSummary } from '../model/DouyinModels';
import { formatTimestamp } from '../utils/JsonHelper';
import {
  PAPER_BORDER,
  SPRING_POP_IN,
  themeCardBg,
  themeInputBg,
  themePillBg,
  themeTextPrimary,
  themeTextSecondary,
  themeTextTertiary,
} from '../utils/ThemeAndSpring';

const STORAGE_FILTERS: string[] = ['all', 'video', 'gallery', 'missing'];
const STORAGE_LABELS: string[] = ['全部', '视频', '图文', '失效'];

/**
 * Storage & Local Cache Manager sheet (accessible from Settings -> 画廊与存储).
 * Cleanly inherits the storage-management and sandbox-cleanup capabilities of the
 * retired History tab without occupying a primary bottom tab slot.
 */
@Component
export struct StorageManageSheet {
  @StorageProp('bottomSafeHeight') bottomSafeHeight: number = 24;
  @StorageProp('isDarkMode') isDarkMode: boolean = false;
  @StorageProp('paperThemeActive') paperTheme: boolean = false;

  @Prop summary: StorageSummary = new StorageSummary();
  @Prop records: DownloadHistoryRecord[] = [];
  @Prop uncachedWorkCount: number = 0;
  @Prop backgroundCaching: boolean = false;

  @State filterIdx: number = 0;
  @State searchKeyword: string = '';
  @State selectedIds: string[] = [];
  @State managing: boolean = false;

  onClose: () => void = () => {};
  onRefresh: () => void = () => {};
  onOpenViewer: (rec: DownloadHistoryRecord) => void = (_r: DownloadHistoryRecord) => {};
  onDeleteRecords: (ids: string[], deleteFiles: boolean) => void = (_ids: string[], _del: boolean) => {};
  onClearCommentsCache: () => void = () => {};
  onCacheAllOffline: () => void = () => {};

  private formatBytes(bytes: number): string {
    if (!(bytes > 0)) {
      return '0 KB';
    }
    if (bytes >= 1024 * 1024 * 1024) {
      return `${(bytes / (1024 * 1024 * 1024)).toFixed(2)} GB`;
    }
    if (bytes >= 1024 * 1024) {
      return `${(bytes / (1024 * 1024)).toFixed(1)} MB`;
    }
    return `${Math.max(1, Math.round(bytes / 1024))} KB`;
  }

  private filteredRecords(): DownloadHistoryRecord[] {
    const f = STORAGE_FILTERS[this.filterIdx] || 'all';
    const q = this.searchKeyword.trim().toLowerCase();
    const out: DownloadHistoryRecord[] = [];
    for (let i = 0; i < this.records.length; i++) {
      const r = this.records[i];
      if (f === 'video' && r.awemeType !== 'video') {
        continue;
      }
      if (f === 'gallery' && r.awemeType !== 'gallery') {
        continue;
      }
      if (f === 'missing' && r.fileExists) {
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
    const list = this.filteredRecords();
    if (list.length > 0 && list.every((r: DownloadHistoryRecord) => this.isSelected(r.awemeId))) {
      this.selectedIds = [];
      return;
    }
    const next: string[] = [];
    for (let i = 0; i < list.length; i++) {
      next.push(list[i].awemeId);
    }
    this.selectedIds = next;
  }

  private confirmDelete(ids: string[], label: string): void {
    if (ids.length === 0) {
      return;
    }
    this.getUIContext().showAlertDialog({
      title: '清理本地缓存？',
      message: `${label}。已存入系统相册的照片和视频完全不受影响。`,
      autoCancel: true,
      alignment: DialogAlignment.Bottom,
      offset: { dx: 0, dy: -20 },
      buttons: [
        {
          value: '仅删记录',
          action: () => {
            this.selectedIds = this.selectedIds.filter((x: string) => ids.indexOf(x) < 0);
            this.onDeleteRecords(ids, false);
          },
        },
        {
          value: '同时删沙箱源文件',
          fontColor: $r('app.color.danger_text'),
          action: () => {
            this.selectedIds = this.selectedIds.filter((x: string) => ids.indexOf(x) < 0);
            this.onDeleteRecords(ids, true);
          },
        },
        {
          value: '取消',
          action: () => {},
        },
      ],
    });
  }

  private segmentWeight(part: number): number {
    const total = Math.max(1, this.summary.totalBytes);
    const ratio = Math.round((part / total) * 100);
    return Math.max(part > 0 ? 4 : 0, ratio);
  }

  build() {
    Column({ space: 12 }) {
      // Header
      Row({ space: 8 }) {
        Column({ space: 2 }) {
          Text('存储与本地缓存')
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor(themeTextPrimary(this.paperTheme))
          Text(`共占用 ${this.formatBytes(this.summary.totalBytes)} · ${this.summary.cachedWorks}/${this.summary.totalWorks} 作品已离线`)
            .fontSize(12)
            .fontColor(themeTextSecondary(this.paperTheme))
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.arrow_clockwise'))
            .fontSize(14)
            .fontColor([themeTextSecondary(this.paperTheme)])
        }
        .width(32)
        .height(32)
        .backgroundColor(themePillBg(this.paperTheme))
        .onClick(() => {
          this.onRefresh();
        })

        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.xmark'))
            .fontSize(14)
            .fontColor([themeTextSecondary(this.paperTheme)])
        }
        .width(32)
        .height(32)
        .backgroundColor(themePillBg(this.paperTheme))
        .onClick(() => {
          this.onClose();
        })
      }
      .width('100%')

      // Visual Breakdown Bar Card
      Column({ space: 10 }) {
        Row({ space: 3 }) {
          if (this.summary.totalBytes <= 0) {
            Column()
              .layoutWeight(1)
              .height(8)
              .borderRadius(4)
              .backgroundColor(themePillBg(this.paperTheme))
          } else {
            if (this.summary.videoBytes > 0) {
              Column()
                .layoutWeight(this.segmentWeight(this.summary.videoBytes))
                .height(8)
                .borderRadius(4)
                .backgroundColor('#0A59F7')
            }
            if (this.summary.galleryBytes > 0) {
              Column()
                .layoutWeight(this.segmentWeight(this.summary.galleryBytes))
                .height(8)
                .borderRadius(4)
                .backgroundColor('#10B981')
            }
            if (this.summary.coverBytes + this.summary.commentCacheBytes > 0) {
              Column()
                .layoutWeight(this.segmentWeight(this.summary.coverBytes + this.summary.commentCacheBytes))
                .height(8)
                .borderRadius(4)
                .backgroundColor('#F59E0B')
            }
          }
        }
        .width('100%')

        Row({ space: 12 }) {
          Row({ space: 4 }) {
            Circle().width(7).height(7).fill('#0A59F7')
            Text(`视频 ${this.formatBytes(this.summary.videoBytes)}`)
              .fontSize(11)
              .fontColor(themeTextSecondary(this.paperTheme))
          }
          Row({ space: 4 }) {
            Circle().width(7).height(7).fill('#10B981')
            Text(`图文 ${this.formatBytes(this.summary.galleryBytes)}`)
              .fontSize(11)
              .fontColor(themeTextSecondary(this.paperTheme))
          }
          Row({ space: 4 }) {
            Circle().width(7).height(7).fill('#F59E0B')
            Text(`封面/评论 ${this.formatBytes(this.summary.coverBytes + this.summary.commentCacheBytes)}`)
              .fontSize(11)
              .fontColor(themeTextSecondary(this.paperTheme))
          }
        }
        .width('100%')

        Row({ space: 8 }) {
          if (this.uncachedWorkCount > 0 || this.backgroundCaching) {
            Button(
              this.backgroundCaching
                ? '正在缓存未下载作品…'
                : `离线缓存剩余 ${this.uncachedWorkCount} 项`
            )
              .layoutWeight(1)
              .height(34)
              .fontSize(11.5)
              .fontWeight(FontWeight.Medium)
              .fontColor(Color.White)
              .backgroundColor($r('app.color.accent'))
              .borderRadius(17)
              .enabled(!this.backgroundCaching)
              .onClick(() => {
                this.onCacheAllOffline();
              })
          }

          Button(`清理评论缓存 (${this.formatBytes(this.summary.commentCacheBytes)})`)
            .layoutWeight(1)
            .height(34)
            .fontSize(11.5)
            .fontColor(themeTextPrimary(this.paperTheme))
            .backgroundColor(themePillBg(this.paperTheme))
            .borderRadius(17)
            .enabled(this.summary.commentCacheBytes > 0)
            .onClick(() => {
              this.onClearCommentsCache();
            })
        }
        .width('100%')
      }
      .width('100%')
      .padding(12)
      .backgroundColor(themeCardBg(this.paperTheme))
      .border({ width: this.paperTheme ? 0.75 : 0, color: PAPER_BORDER })
      .borderRadius(16)

      // Search & Filter Bar
      Row({ space: 6 }) {
        ForEach([0, 1, 2, 3], (idx: number) => {
          Button({ type: ButtonType.Capsule }) {
            Text(STORAGE_LABELS[idx])
              .fontSize(11.5)
              .fontWeight(this.filterIdx === idx ? FontWeight.Medium : FontWeight.Normal)
              .fontColor(this.filterIdx === idx ? Color.White : themeTextSecondary(this.paperTheme))
              .padding({ left: 10, right: 10 })
          }
          .height(28)
          .backgroundColor(this.filterIdx === idx ? $r('app.color.accent') : themeCardBg(this.paperTheme))
          .border({ width: this.paperTheme && this.filterIdx !== idx ? 0.75 : 0, color: PAPER_BORDER })
          .onClick(() => {
            this.filterIdx = idx;
          })
        }, (idx: number) => `stf_${idx}`)

        Blank()

        Button({ type: ButtonType.Capsule }) {
          Text(this.managing ? '完成' : '管理')
            .fontSize(11.5)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.managing ? Color.White : $r('app.color.accent'))
            .padding({ left: 12, right: 12 })
        }
        .height(28)
        .backgroundColor(this.managing ? $r('app.color.accent') : $r('app.color.accent_soft'))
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

      if (this.managing) {
        Row({ space: 8 }) {
          Text(`已选 ${this.selectedIds.length}`)
            .fontSize(11)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.accent'))
          Button('全选')
            .height(26)
            .fontSize(11)
            .fontColor(themeTextPrimary(this.paperTheme))
            .backgroundColor(themePillBg(this.paperTheme))
            .borderRadius(13)
            .onClick(() => {
              this.selectAllFiltered();
            })
          Blank()
          Button(`清理 (${this.selectedIds.length})`)
            .height(26)
            .fontSize(11)
            .fontColor(Color.White)
            .backgroundColor($r('app.color.danger_text'))
            .borderRadius(13)
            .enabled(this.selectedIds.length > 0)
            .onClick(() => {
              this.confirmDelete(this.selectedIds.slice(), `即将清理选中的 ${this.selectedIds.length} 项记录`);
            })
        }
        .width('100%')
        .padding({ left: 10, right: 10, top: 6, bottom: 6 })
        .backgroundColor(themeCardBg(this.paperTheme))
        .borderRadius(12)
        .border({ width: 1, color: $r('app.color.accent') })
      }

      // Search Input
      Row({ space: 6 }) {
        SymbolGlyph($r('sys.symbol.magnifyingglass'))
          .fontSize(13)
          .fontColor([themeTextTertiary(this.paperTheme)])
        TextInput({ placeholder: '按标题或作者查找本地文件…', text: this.searchKeyword })
          .layoutWeight(1)
          .height(32)
          .fontSize(12)
          .fontColor(themeTextPrimary(this.paperTheme))
          .placeholderColor(themeTextTertiary(this.paperTheme))
          .backgroundColor(Color.Transparent)
          .padding(0)
          .onChange((v: string) => {
            this.searchKeyword = v;
          })
      }
      .width('100%')
      .height(34)
      .padding({ left: 10, right: 10 })
      .backgroundColor(themeInputBg(this.paperTheme))
      .borderRadius(17)

      // Cached Works List
      if (this.filteredRecords().length === 0) {
        Column({ space: 6 }) {
          SymbolGlyph($r('sys.symbol.folder'))
            .fontSize(24)
            .fontColor([themeTextTertiary(this.paperTheme)])
          Text('暂无匹配的缓存记录')
            .fontSize(13)
            .fontColor(themeTextSecondary(this.paperTheme))
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else {
        List({ space: 8 }) {
          ForEach(this.filteredRecords(), (r: DownloadHistoryRecord) => {
            ListItem() {
              Row({ space: 10 }) {
                if (this.managing) {
                  Checkbox({ name: `st_${r.awemeId}`, group: 'st_manage' })
                    .select(this.isSelected(r.awemeId))
                    .selectedColor($r('app.color.accent'))
                    .width(18)
                    .height(18)
                    .onChange(() => {
                      this.toggleSelected(r.awemeId);
                    })
                }

                Image(r.coverUrl)
                  .width(48)
                  .height(62)
                  .borderRadius(9)
                  .objectFit(ImageFit.Cover)
                  .autoResize(true)
                  .draggable(false)
                  .backgroundColor(themeInputBg(this.paperTheme))

                Column({ space: 3 }) {
                  Text(r.title || '无标题')
                    .fontSize(13)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(themeTextPrimary(this.paperTheme))
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })

                  Text(`@${r.authorName} · ${formatTimestamp(r.downloadTime)}`)
                    .fontSize(11)
                    .fontColor(themeTextTertiary(this.paperTheme))
                    .maxLines(1)

                  Row({ space: 6 }) {
                    Text(r.isLivePhoto ? `实况 ${Math.max(1, r.assetCount)}P` : (r.awemeType === 'gallery' ? `图文 ${Math.max(1, r.assetCount)}P` : '视频'))
                      .fontSize(10)
                      .fontColor(themeTextSecondary(this.paperTheme))
                      .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                      .backgroundColor(themePillBg(this.paperTheme))
                      .borderRadius(6)

                    if (r.totalSizeBytes > 0) {
                      Text(this.formatBytes(r.totalSizeBytes))
                        .fontSize(10)
                        .fontWeight(FontWeight.Medium)
                        .fontColor($r('app.color.accent'))
                        .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                        .backgroundColor($r('app.color.accent_soft'))
                        .borderRadius(6)
                    }

                    if (!r.fileExists) {
                      Text('文件缺失')
                        .fontSize(10)
                        .fontColor($r('app.color.warn_text'))
                        .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                        .backgroundColor($r('app.color.warn_bg'))
                        .borderRadius(6)
                    }
                  }
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start)

                if (!this.managing) {
                  Button({ type: ButtonType.Circle }) {
                    SymbolGlyph($r('sys.symbol.trash'))
                      .fontSize(13)
                      .fontColor([$r('app.color.danger_text')])
                  }
                  .width(28)
                  .height(28)
                  .backgroundColor($r('app.color.danger_bg'))
                  .onClick(() => {
                    this.confirmDelete([r.awemeId], `即将清理「${(r.title || r.awemeId).slice(0, 24)}」`);
                  })
                }
              }
              .width('100%')
              .padding(10)
              .backgroundColor(themeCardBg(this.paperTheme))
              .border({ width: this.paperTheme ? 0.75 : 0, color: PAPER_BORDER })
              .borderRadius(14)
              .onClick(() => {
                if (this.managing) {
                  this.toggleSelected(r.awemeId);
                } else {
                  this.onClose();
                  this.onOpenViewer(r);
                }
              })
            }
          }, (r: DownloadHistoryRecord) => `strec_${r.awemeId}_${r.totalSizeBytes}_${r.fileExists ? 1 : 0}`)

          ListItem() {
            Column().width('100%').height(Math.max(16, this.bottomSafeHeight + 12))
          }
        }
        .width('100%')
        .layoutWeight(1)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
      }
    }
    .width('100%')
    .height('100%')
    .padding({ left: 16, right: 16, top: 14, bottom: 0 })
  }
}
