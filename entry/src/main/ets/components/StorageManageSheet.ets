import { curves } from '@kit.ArkUI';
import { DownloadHistoryRecord, StorageSummary } from '../model/DouyinModels';
import { HapticHelper } from '../utils/HapticHelper';
import { formatTimestamp } from '../utils/JsonHelper';
import {
  SPRING_POP_IN,
  themeAccentColor,
  themeAccentSoftBg,
  themeCardRim,
  themeCardSurface,
  themeInputBg,
  themePillBg,
  themeTextPrimary,
  themeTextSecondary,
  themeTextTertiary,
} from '../utils/ThemeAndSpring';
import { GlassCheckbox, GlassConfirmModal, GlassConfirmRequest, GlassReelCounter } from './GlassMotionKit';

const STORAGE_FILTERS: string[] = ['all', 'video', 'gallery', 'missing'];
const STORAGE_LABELS: string[] = ['全部', '视频', '图文', '失效'];

function formatStorageBytes(bytes: number): string {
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

/**
 * Non-occluding LiquidGlass Swipeable Storage Row (ported from LumiLedger):
 * - Left thumbnail & work metadata remain 100% stationary and unclipped during swipe!
 * - Right size pill shrinks smoothly (anchored centerX: '100%') to yield space for a sleek
 *   gradient glass capsule "清理" pill + whisper-subtle 0.8vp hairline armed border.
 * - Single-row coordination via @Link openedRowId & bidirectional rubber-band elasticity.
 */
@Component
struct SwipeableStorageRow {
  @StorageProp('isDarkMode') isDarkMode: boolean = false;
  @StorageProp('paperThemeActive') paperTheme: boolean = false;
  @StorageProp('galleryThemeId') galleryThemeId: string = 'sky';
  @StorageProp('translucentCards') translucentCards: boolean = false;

  @Prop record: DownloadHistoryRecord = new DownloadHistoryRecord();
  @Prop managing: boolean = false;
  @Prop selected: boolean = false;
  @Link @Watch('onOpenedRowChanged') openedRowId: string;

  onTapRow: () => void = () => {};
  onToggleSelect: () => void = () => {};
  onRequestDelete: () => void = () => {};

  @State swipeProgress: number = 0;
  @State elasticShiftX: number = 0;
  private dragStartProgress: number = 0;
  private armHapticFired: boolean = false;

  onOpenedRowChanged(): void {
    if (this.openedRowId !== this.record.awemeId && (this.swipeProgress > 0.01 || Math.abs(this.elasticShiftX) > 0.5)) {
      this.snapTo(0);
    }
  }

  private snapTo(target: number): void {
    try {
      this.getUIContext().animateTo({
        curve: target > 0.5
          ? curves.interpolatingSpring(4, 1, 225, 16)
          : curves.interpolatingSpring(0, 1, 210, 18),
      }, () => {
        this.swipeProgress = target;
        this.elasticShiftX = 0;
      });
    } catch (_e) {
      this.swipeProgress = target;
      this.elasticShiftX = 0;
    }
  }

  build() {
    Column() {
      // Whisper-subtle 0.8vp hairline top cue while armed
      if (this.swipeProgress > 0.04) {
        Row()
          .width('100%')
          .height(0.8)
          .backgroundColor('#DC2626')
          .opacity(Math.min(0.32, this.swipeProgress * 0.32))
      }

      Row({ space: 10 }) {
        if (this.managing) {
          GlassCheckbox({
            checked: this.selected,
            boxSize: 20,
            activeColor: themeAccentColor(this.galleryThemeId, this.isDarkMode),
            idleBorderColor: this.isDarkMode ? '#6B7280' : '#94A3B8',
            onToggle: () => {
              this.onToggleSelect();
            },
          })
        }

        // Left Thumbnail + Metadata (NEVER pushed off-screen or clipped!)
        Image(this.record.coverUrl)
          .width(46)
          .height(60)
          .borderRadius(9)
          .objectFit(ImageFit.Cover)
          .autoResize(true)
          .draggable(false)
          .backgroundColor(themeInputBg(this.paperTheme, this.galleryThemeId, this.isDarkMode, this.translucentCards))

        Column({ space: 3 }) {
          Text(this.record.title || '无标题')
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(themeTextPrimary(this.paperTheme, this.galleryThemeId, this.isDarkMode))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })

          Text(`@${this.record.authorName} · ${formatTimestamp(this.record.downloadTime)}`)
            .fontSize(11)
            .fontColor(themeTextTertiary(this.paperTheme, this.galleryThemeId, this.isDarkMode))
            .maxLines(1)

          Row({ space: 5 }) {
            Text(
              this.record.isLivePhoto
                ? `实况 ${Math.max(1, this.record.assetCount)}P`
                : (this.record.awemeType === 'gallery' ? `图文 ${Math.max(1, this.record.assetCount)}P` : '视频')
            )
              .fontSize(10)
              .fontColor(themeTextSecondary(this.paperTheme, this.galleryThemeId, this.isDarkMode))
              .padding({ left: 6, right: 6, top: 2, bottom: 2 })
              .backgroundColor(themePillBg(this.paperTheme, this.galleryThemeId, this.isDarkMode, this.translucentCards))
              .borderRadius(6)

            if (!this.record.fileExists) {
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

        // Right Size Pill: gracefully glides & shrinks anchored to right edge while swiping left
        if (this.record.totalSizeBytes > 0) {
          Text(formatStorageBytes(this.record.totalSizeBytes))
            .fontSize(11)
            .fontWeight(FontWeight.Bold)
            .fontColor(themeAccentColor(this.galleryThemeId, this.isDarkMode))
            .padding({ left: 7, right: 7, top: 3, bottom: 3 })
            .backgroundColor(themeAccentSoftBg(this.galleryThemeId, this.isDarkMode))
            .borderRadius(8)
            .scale({
              x: 1.0 - 0.18 * Math.min(1, this.swipeProgress),
              y: 1.0 - 0.18 * Math.min(1, this.swipeProgress),
              centerX: '100%',
              centerY: '50%',
            })
        }

        // Emerging LiquidGlass Gradient Delete Capsule Pill
        if (!this.managing && this.swipeProgress > 0.02) {
          Row() {
            Text('清理')
              .fontSize(12)
              .fontWeight(FontWeight.Bold)
              .fontColor('#FFFFFF')
              .width(56)
              .height(32)
              .textAlign(TextAlign.Center)
              .linearGradient({
                angle: 135,
                colors: [['#DC2626', 0.0], ['#9F1D24', 1.0]],
              })
              .borderRadius(16)
              .border({ width: 0.8, color: '#4DFFFFFF' })
              .shadow({ radius: 8, color: '#30B91C1C', offsetY: 2 })
              .scale({
                x: 0.72 + 0.28 * Math.min(1, this.swipeProgress),
                y: 0.72 + 0.28 * Math.min(1, this.swipeProgress),
              })
              .opacity(Math.min(1, this.swipeProgress * 1.25))
              .onClick(() => {
                HapticHelper.light();
                this.snapTo(0);
                this.openedRowId = '';
                this.onRequestDelete();
              })
          }
          .width(Math.round(62 * Math.min(1.06, this.swipeProgress)))
          .justifyContent(FlexAlign.End)
          .clip(true)
        }
      }
      .width('100%')
      .padding(10)
      .translate({ x: this.elasticShiftX })

      if (this.swipeProgress > 0.04) {
        Row()
          .width('100%')
          .height(0.8)
          .backgroundColor('#DC2626')
          .opacity(Math.min(0.32, this.swipeProgress * 0.32))
      }
    }
    .width('100%')
    .backgroundColor(
      this.swipeProgress > 0.06
        ? (this.isDarkMode ? '#CC281418' : (this.translucentCards ? '#80FDF6F5' : '#FDF8F7'))
        : themeCardSurface(this.galleryThemeId, this.isDarkMode, this.translucentCards)
    )
    .border({
      width: 0.8,
      color: themeCardRim(this.galleryThemeId, this.isDarkMode, this.translucentCards),
    })
    .borderRadius(14)
    .clip(true)
    .onClick(() => {
      if (this.swipeProgress > 0.1) {
        this.snapTo(0);
        if (this.openedRowId === this.record.awemeId) {
          this.openedRowId = '';
        }
      } else if (this.openedRowId.length > 0) {
        this.openedRowId = '';
      } else {
        this.onTapRow();
      }
    })
    .gesture(
      PanGesture({ direction: PanDirection.Horizontal, distance: 10 })
        .onActionStart(() => {
          if (this.managing) {
            return;
          }
          this.dragStartProgress = this.swipeProgress;
          this.armHapticFired = this.swipeProgress >= 0.5;
          if (this.openedRowId.length > 0 && this.openedRowId !== this.record.awemeId) {
            this.openedRowId = '';
          }
        })
        .onActionUpdate((e: GestureEvent) => {
          if (this.managing) {
            return;
          }
          const raw = this.dragStartProgress - e.offsetX / 72;
          if (raw < 0) {
            this.swipeProgress = 0;
            this.elasticShiftX = Math.min(12, Math.max(0, -raw * 16));
          } else if (raw > 1) {
            this.swipeProgress = 1;
            this.elasticShiftX = Math.max(-12, Math.min(0, -(raw - 1) * 16));
          } else {
            this.swipeProgress = raw;
            this.elasticShiftX = 0;
            if (!this.armHapticFired && raw >= 0.48) {
              this.armHapticFired = true;
              HapticHelper.medium();
            }
          }
        })
        .onActionEnd((e: GestureEvent) => {
          if (this.managing) {
            return;
          }
          const shouldOpen = this.swipeProgress > 0.42 || e.velocityX < -380;
          if (shouldOpen) {
            this.openedRowId = this.record.awemeId;
            this.snapTo(1);
          } else {
            if (this.openedRowId === this.record.awemeId) {
              this.openedRowId = '';
            }
            this.snapTo(0);
          }
        })
    )
  }
}

/**
 * Storage & Local Cache Manager sheet (accessible from Settings -> 画廊与存储).
 * Upgraded with @Watch memoized filtering, non-occluding SwipeableStorageRow, GlassCheckbox,
 * GlassReelCounter, GlassConfirmModal, and always-enabled Spring edge effect.
 */
@Component
export struct StorageManageSheet {
  @StorageProp('bottomSafeHeight') bottomSafeHeight: number = 24;
  @StorageProp('isDarkMode') isDarkMode: boolean = false;
  @StorageProp('paperThemeActive') paperTheme: boolean = false;
  @StorageProp('galleryThemeId') galleryThemeId: string = 'sky';
  @StorageProp('translucentCards') translucentCards: boolean = false;

  @Prop summary: StorageSummary = new StorageSummary();
  @Prop @Watch('recomputeFiltered') records: DownloadHistoryRecord[] = [];
  @Prop uncachedWorkCount: number = 0;
  @Prop backgroundCaching: boolean = false;

  @State @Watch('recomputeFiltered') filterIdx: number = 0;
  @State @Watch('recomputeFiltered') searchKeyword: string = '';
  @State cachedFiltered: DownloadHistoryRecord[] = [];
  @State selectedIds: string[] = [];
  @State managing: boolean = false;
  @State openedRowId: string = '';
  @State localConfirmReq: GlassConfirmRequest | null = null;

  onClose: () => void = () => {};
  onRefresh: () => void = () => {};
  onOpenViewer: (rec: DownloadHistoryRecord) => void = (_r: DownloadHistoryRecord) => {};
  onDeleteRecords: (ids: string[], deleteFiles: boolean) => void = (_ids: string[], _del: boolean) => {};
  onClearCommentsCache: () => void = () => {};
  onCacheAllOffline: () => void = () => {};
  onRequestConfirm: (req: GlassConfirmRequest) => void = (_r: GlassConfirmRequest) => {};

  aboutToAppear(): void {
    this.recomputeFiltered();
  }

  recomputeFiltered(): void {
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
    this.cachedFiltered = out;
  }

  private dismissKeyboardAndSwipes(): void {
    if (this.openedRowId.length > 0) {
      this.openedRowId = '';
    }
    try {
      this.getUIContext().getFocusController().clearFocus();
    } catch (_e) {}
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
    HapticHelper.light();
    const list = this.cachedFiltered;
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
    const req = new GlassConfirmRequest();
    req.title = '清理本地缓存？';
    req.message = `${label}。已存入系统相册的照片和视频完全不受影响。`;
    req.dangerMode = true;
    req.secondaryLabel = '仅删除缓存记录';
    req.primaryLabel = '同时删除沙箱源文件';
    req.cancelLabel = '取消';
    req.onSecondary = () => {
      this.selectedIds = this.selectedIds.filter((x: string) => ids.indexOf(x) < 0);
      this.onDeleteRecords(ids, false);
    };
    req.onPrimary = () => {
      this.selectedIds = this.selectedIds.filter((x: string) => ids.indexOf(x) < 0);
      this.onDeleteRecords(ids, true);
    };
    this.localConfirmReq = req;
  }

  private segmentWeight(part: number): number {
    const total = Math.max(1, this.summary.totalBytes);
    const ratio = Math.round((part / total) * 100);
    return Math.max(part > 0 ? 4 : 0, ratio);
  }

  build() {
    Stack() {
    Column({ space: 11 }) {
      // Header
      Row({ space: 8 }) {
        Column({ space: 2 }) {
          Row({ space: 6 }) {
            Text('存储与本地缓存')
              .fontSize(18)
              .fontWeight(FontWeight.Bold)
              .fontColor(themeTextPrimary(this.paperTheme, this.galleryThemeId, this.isDarkMode))

            Row() {
              GlassReelCounter({
                value: this.summary.cachedWorks,
                suffix: '离线',
                fontSizeVp: 11,
                textColor: themeAccentColor(this.galleryThemeId, this.isDarkMode),
                animateOnMount: false,
              })
            }
            .padding({ left: 7, right: 7, top: 1, bottom: 1 })
            .backgroundColor(themeAccentSoftBg(this.galleryThemeId, this.isDarkMode))
            .borderRadius(9)
          }

          Text(`共占用 ${formatStorageBytes(this.summary.totalBytes)} · 左滑单条可快速清理`)
            .fontSize(11.5)
            .fontColor(themeTextSecondary(this.paperTheme, this.galleryThemeId, this.isDarkMode))
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.arrow_clockwise'))
            .fontSize(14)
            .fontColor([themeTextSecondary(this.paperTheme, this.galleryThemeId, this.isDarkMode)])
        }
        .width(32)
        .height(32)
        .backgroundColor(themePillBg(this.paperTheme, this.galleryThemeId, this.isDarkMode, this.translucentCards))
        .onClick(() => {
          HapticHelper.light();
          this.onRefresh();
        })

        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.xmark'))
            .fontSize(14)
            .fontColor([themeTextSecondary(this.paperTheme, this.galleryThemeId, this.isDarkMode)])
        }
        .width(32)
        .height(32)
        .backgroundColor(themePillBg(this.paperTheme, this.galleryThemeId, this.isDarkMode, this.translucentCards))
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
              .backgroundColor(themePillBg(this.paperTheme, this.galleryThemeId, this.isDarkMode, this.translucentCards))
          } else {
            if (this.summary.videoBytes > 0) {
              Column()
                .layoutWeight(this.segmentWeight(this.summary.videoBytes))
                .height(8)
                .borderRadius(4)
                .backgroundColor(themeAccentColor(this.galleryThemeId, this.isDarkMode))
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
            Circle().width(7).height(7).fill(themeAccentColor(this.galleryThemeId, this.isDarkMode))
            Text(`视频 ${formatStorageBytes(this.summary.videoBytes)}`)
              .fontSize(11)
              .fontColor(themeTextSecondary(this.paperTheme, this.galleryThemeId, this.isDarkMode))
          }
          Row({ space: 4 }) {
            Circle().width(7).height(7).fill('#10B981')
            Text(`图文 ${formatStorageBytes(this.summary.galleryBytes)}`)
              .fontSize(11)
              .fontColor(themeTextSecondary(this.paperTheme, this.galleryThemeId, this.isDarkMode))
          }
          Row({ space: 4 }) {
            Circle().width(7).height(7).fill('#F59E0B')
            Text(`封面/评论 ${formatStorageBytes(this.summary.coverBytes + this.summary.commentCacheBytes)}`)
              .fontSize(11)
              .fontColor(themeTextSecondary(this.paperTheme, this.galleryThemeId, this.isDarkMode))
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
              .backgroundColor(themeAccentColor(this.galleryThemeId, this.isDarkMode))
              .borderRadius(17)
              .enabled(!this.backgroundCaching)
              .onClick(() => {
                HapticHelper.light();
                this.onCacheAllOffline();
              })
          }

          Button(`清理评论缓存 (${formatStorageBytes(this.summary.commentCacheBytes)})`)
            .layoutWeight(1)
            .height(34)
            .fontSize(11.5)
            .fontColor(themeTextPrimary(this.paperTheme, this.galleryThemeId, this.isDarkMode))
            .backgroundColor(themePillBg(this.paperTheme, this.galleryThemeId, this.isDarkMode, this.translucentCards))
            .borderRadius(17)
            .enabled(this.summary.commentCacheBytes > 0)
            .onClick(() => {
              HapticHelper.light();
              this.onClearCommentsCache();
            })
        }
        .width('100%')
      }
      .width('100%')
      .padding(12)
      .backgroundColor(themeCardSurface(this.galleryThemeId, this.isDarkMode, this.translucentCards))
      .border({ width: 0.85, color: themeCardRim(this.galleryThemeId, this.isDarkMode, this.translucentCards) })
      .borderRadius(16)

      // Search & Filter Bar
      Row({ space: 6 }) {
        ForEach([0, 1, 2, 3], (idx: number) => {
          Button({ type: ButtonType.Capsule }) {
            Text(STORAGE_LABELS[idx])
              .fontSize(11.5)
              .fontWeight(this.filterIdx === idx ? FontWeight.Medium : FontWeight.Normal)
              .fontColor(
                this.filterIdx === idx
                  ? Color.White
                  : themeTextSecondary(this.paperTheme, this.galleryThemeId, this.isDarkMode)
              )
              .padding({ left: 10, right: 10 })
          }
          .height(28)
          .backgroundColor(
            this.filterIdx === idx
              ? themeAccentColor(this.galleryThemeId, this.isDarkMode)
              : themeCardSurface(this.galleryThemeId, this.isDarkMode, this.translucentCards)
          )
          .border({
            width: this.filterIdx !== idx ? 0.75 : 0,
            color: themeCardRim(this.galleryThemeId, this.isDarkMode, this.translucentCards),
          })
          .onClick(() => {
            HapticHelper.tick();
            this.openedRowId = '';
            this.filterIdx = idx;
          })
        }, (idx: number) => `stf_${idx}`)

        Blank()

        Button({ type: ButtonType.Capsule }) {
          Text(this.managing ? '完成' : '多选')
            .fontSize(11.5)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.managing ? Color.White : themeAccentColor(this.galleryThemeId, this.isDarkMode))
            .padding({ left: 12, right: 12 })
        }
        .height(28)
        .backgroundColor(
          this.managing
            ? themeAccentColor(this.galleryThemeId, this.isDarkMode)
            : themeAccentSoftBg(this.galleryThemeId, this.isDarkMode)
        )
        .onClick(() => {
          HapticHelper.light();
          this.openedRowId = '';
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
            .fontColor(themeAccentColor(this.galleryThemeId, this.isDarkMode))
          Button('全选')
            .height(26)
            .fontSize(11)
            .fontColor(themeTextPrimary(this.paperTheme, this.galleryThemeId, this.isDarkMode))
            .backgroundColor(themePillBg(this.paperTheme, this.galleryThemeId, this.isDarkMode, this.translucentCards))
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
        .backgroundColor(themeCardSurface(this.galleryThemeId, this.isDarkMode, this.translucentCards))
        .borderRadius(12)
        .border({ width: 1, color: themeAccentColor(this.galleryThemeId, this.isDarkMode) })
      }

      // Search Input
      Row({ space: 6 }) {
        SymbolGlyph($r('sys.symbol.magnifyingglass'))
          .fontSize(13)
          .fontColor([themeTextTertiary(this.paperTheme, this.galleryThemeId, this.isDarkMode)])
        TextInput({ placeholder: '按标题或作者查找本地文件…', text: this.searchKeyword })
          .layoutWeight(1)
          .height(32)
          .fontSize(12)
          .fontColor(themeTextPrimary(this.paperTheme, this.galleryThemeId, this.isDarkMode))
          .placeholderColor(themeTextTertiary(this.paperTheme, this.galleryThemeId, this.isDarkMode))
          .backgroundColor(Color.Transparent)
          .padding(0)
          .onChange((v: string) => {
            this.searchKeyword = v;
          })
        if (this.searchKeyword.length > 0) {
          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.xmark_circle_fill'))
              .fontSize(15)
              .fontColor([themeTextTertiary(this.paperTheme, this.galleryThemeId, this.isDarkMode)])
          }
          .width(22)
          .height(22)
          .backgroundColor(Color.Transparent)
          .onClick(() => {
            this.searchKeyword = '';
          })
        }
      }
      .width('100%')
      .height(34)
      .padding({ left: 10, right: 10 })
      .backgroundColor(themeInputBg(this.paperTheme, this.galleryThemeId, this.isDarkMode, this.translucentCards))
      .borderRadius(17)

      // Cached Works List (Memoized + Non-occluding SwipeableStorageRow + Spring alwaysEnabled!)
      if (this.cachedFiltered.length === 0) {
        Column({ space: 6 }) {
          SymbolGlyph($r('sys.symbol.folder'))
            .fontSize(24)
            .fontColor([themeTextTertiary(this.paperTheme, this.galleryThemeId, this.isDarkMode)])
          Text('暂无匹配的缓存记录')
            .fontSize(13)
            .fontColor(themeTextSecondary(this.paperTheme, this.galleryThemeId, this.isDarkMode))
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else {
        List({ space: 8 }) {
          ForEach(this.cachedFiltered, (r: DownloadHistoryRecord) => {
            ListItem() {
              SwipeableStorageRow({
                record: r,
                managing: this.managing,
                selected: this.isSelected(r.awemeId),
                openedRowId: $openedRowId,
                onTapRow: () => {
                  if (this.managing) {
                    HapticHelper.light();
                    this.toggleSelected(r.awemeId);
                  } else {
                    this.onClose();
                    this.onOpenViewer(r);
                  }
                },
                onToggleSelect: () => {
                  this.toggleSelected(r.awemeId);
                },
                onRequestDelete: () => {
                  this.confirmDelete([r.awemeId], `即将清理「${(r.title || r.awemeId).slice(0, 24)}」`);
                },
              })
            }
          }, (r: DownloadHistoryRecord) =>
            `strec_${r.awemeId}_${r.totalSizeBytes}_${r.fileExists ? 1 : 0}_${this.managing ? 1 : 0}_${this.isSelected(r.awemeId) ? 1 : 0}`)

          ListItem() {
            Column().width('100%').height(Math.max(16, this.bottomSafeHeight + 12))
          }
        }
        .width('100%')
        .layoutWeight(1)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
        .onScrollStart(() => {
          this.dismissKeyboardAndSwipes();
        })
      }
    }
    .width('100%')
    .height('100%')
    .padding({ left: 16, right: 16, top: 14, bottom: 0 })

      if (this.localConfirmReq !== null) {
        GlassConfirmModal({
          request: this.localConfirmReq,
          onDismiss: () => {
            this.localConfirmReq = null;
          },
        })
          .zIndex(20)
      }
    }
    .width('100%')
    .height('100%')
  }
}
