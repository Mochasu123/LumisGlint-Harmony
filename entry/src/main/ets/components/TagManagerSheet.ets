import { HdsColorPicker, HdsColorPickerTabType } from '@kit.UIDesignKit';
import { AwemeWork, GalleryTag } from '../model/DouyinModels';
import { HapticHelper } from '../utils/HapticHelper';
import {
  SPRING_POP_IN,
  TAG_COLOR_PRESETS,
  TagPresetColor,
  normalizeTagHex,
  tagBorderRim,
  tagReadableText,
  tagSoftBg,
  tagSolidFg,
  themeAccentColor,
  themeCardRim,
  themeCardSurface,
  themeInputBg,
  themePillBg,
  themeTextPrimary,
  themeTextSecondary,
  themeTextTertiary,
} from '../utils/ThemeAndSpring';

/**
 * iOS-inspired Gallery Tag Manager & Quick-Tagger Sheet:
 * - Fast 1-tap selection from 8 calibrated iOS semantic color dots
 * - Full-spectrum custom color control powered by HarmonyOS API 26 native `HdsColorPicker`
 *   (Grid / Spectrum / Sliders + synced Favorite Colors)
 * - Works cleanly in 3 modes:
 *   1) Single work tagging (`targetWork !== null`)
 *   2) Batch tagging (`batchCount > 0`)
 *   3) Pure tag library management (`targetWork === null && batchCount === 0`)
 */
@Component
export struct TagManagerSheet {
  @StorageProp('bottomSafeHeight') bottomSafeHeight: number = 24;
  @StorageProp('isDarkMode') isDarkMode: boolean = false;
  @StorageProp('paperThemeActive') paperTheme: boolean = false;
  @StorageProp('galleryThemeId') galleryThemeId: string = 'sky';
  @StorageProp('translucentCards') translucentCards: boolean = false;

  @Prop tags: GalleryTag[] = [];
  @Prop favoriteColors: string[] = [];
  @Prop targetWork: AwemeWork | null = null;
  @Prop batchCount: number = 0;

  @State draftName: string = '';
  @State draftColor: string = '#0A59F7';
  @State editingTagId: string = '';
  @State creatorOpen: boolean = false;
  @State batchSelectedTagIds: string[] = [];
  @State workTagIdsLocal: string[] = [];

  onClose: () => void = () => {};
  onCreateOrUpdateTag: (tag: GalleryTag) => void = (_t: GalleryTag) => {};
  onDeleteTag: (tagId: string) => void = (_id: string) => {};
  onToggleWorkTag: (workId: string, tagId: string) => void = (_w: string, _t: string) => {};
  onApplyBatchTags: (tagIds: string[]) => void = (_ids: string[]) => {};
  onFavoriteColorsChange: (colors: string[]) => void = (_c: string[]) => {};

  aboutToAppear(): void {
    if (this.targetWork && Array.isArray(this.targetWork.tagIds)) {
      this.workTagIdsLocal = this.targetWork.tagIds.slice();
    }
    if (this.tags.length === 0) {
      this.creatorOpen = true;
    }
  }

  private isTagActive(tagId: string): boolean {
    if (this.targetWork) {
      return this.workTagIdsLocal.indexOf(tagId) >= 0;
    }
    if (this.batchCount > 0) {
      return this.batchSelectedTagIds.indexOf(tagId) >= 0;
    }
    return false;
  }

  private handleTapTag(tag: GalleryTag): void {
    HapticHelper.light();
    if (this.targetWork) {
      const next: string[] = [];
      let removed = false;
      for (let i = 0; i < this.workTagIdsLocal.length; i++) {
        if (this.workTagIdsLocal[i] === tag.id) {
          removed = true;
        } else {
          next.push(this.workTagIdsLocal[i]);
        }
      }
      if (!removed) {
        next.push(tag.id);
      }
      this.workTagIdsLocal = next;
      this.onToggleWorkTag(this.targetWork.awemeId, tag.id);
      return;
    }
    if (this.batchCount > 0) {
      const next: string[] = [];
      let removed = false;
      for (let i = 0; i < this.batchSelectedTagIds.length; i++) {
        if (this.batchSelectedTagIds[i] === tag.id) {
          removed = true;
        } else {
          next.push(this.batchSelectedTagIds[i]);
        }
      }
      if (!removed) {
        next.push(tag.id);
      }
      this.batchSelectedTagIds = next;
      return;
    }
    this.startEditingTag(tag);
  }

  private startNewTag(): void {
    this.editingTagId = '';
    this.draftName = '';
    const presetIdx = this.tags.length % TAG_COLOR_PRESETS.length;
    this.draftColor = TAG_COLOR_PRESETS[presetIdx].hex;
    this.getUIContext().animateTo({ curve: SPRING_POP_IN }, () => {
      this.creatorOpen = true;
    });
  }

  private startEditingTag(tag: GalleryTag): void {
    this.editingTagId = tag.id;
    this.draftName = tag.name;
    this.draftColor = normalizeTagHex(tag.color);
    this.getUIContext().animateTo({ curve: SPRING_POP_IN }, () => {
      this.creatorOpen = true;
    });
  }

  private commitDraftTag(): void {
    const cleanName = this.draftName.trim();
    if (!cleanName) {
      return;
    }
    const tag = new GalleryTag();
    tag.id = this.editingTagId || `tag_${Date.now()}_${Math.floor(Math.random() * 1000)}`;
    tag.name = cleanName.slice(0, 14);
    tag.color = normalizeTagHex(this.draftColor);
    tag.createdAt = Date.now();
    tag.sortOrder = this.tags.length;
    const isNew = !this.editingTagId;
    this.onCreateOrUpdateTag(tag);

    // If creating a new tag while tagging a work, auto-attach it right away for 1-step delight
    if (isNew && this.targetWork) {
      if (this.workTagIdsLocal.indexOf(tag.id) < 0) {
        this.workTagIdsLocal = this.workTagIdsLocal.concat([tag.id]);
      }
      this.onToggleWorkTag(this.targetWork.awemeId, tag.id);
    } else if (isNew && this.batchCount > 0) {
      if (this.batchSelectedTagIds.indexOf(tag.id) < 0) {
        this.batchSelectedTagIds = this.batchSelectedTagIds.concat([tag.id]);
      }
    }

    this.draftName = '';
    this.editingTagId = '';
    this.getUIContext().animateTo({ curve: SPRING_POP_IN }, () => {
      this.creatorOpen = false;
    });
  }

  private headerTitle(): string {
    if (this.targetWork) {
      return '为作品贴标签';
    }
    if (this.batchCount > 0) {
      return `批量贴标签 (${this.batchCount} 项)`;
    }
    return '画廊标签管理';
  }

  private headerSubtitle(): string {
    if (this.targetWork) {
      return this.targetWork.title || `@${this.targetWork.authorName || '抖音作品'}`;
    }
    if (this.batchCount > 0) {
      return '选中标签后将添加到所选作品';
    }
    return '点按标签可修改名称或色彩，支持自由取色';
  }

  private presetColorMatches(hex: string): boolean {
    return normalizeTagHex(this.draftColor) === normalizeTagHex(hex);
  }

  build() {
    Column({ space: 14 }) {
      // Header
      Row({ space: 10 }) {
        Column({ space: 2 }) {
          Text(this.headerTitle())
            .fontSize(17)
            .fontWeight(FontWeight.Bold)
            .fontColor(themeTextPrimary(this.paperTheme))
          Text(this.headerSubtitle())
            .fontSize(12)
            .fontColor(themeTextTertiary(this.paperTheme))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        if (!this.creatorOpen) {
          Button({ type: ButtonType.Capsule }) {
            Row({ space: 4 }) {
              SymbolGlyph($r('sys.symbol.plus'))
                .fontSize(12)
                .fontColor([Color.White])
              Text('新建')
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor(Color.White)
            }
            .padding({ left: 12, right: 12 })
          }
          .height(32)
          .backgroundColor($r('app.color.accent'))
          .onClick(() => {
            this.startNewTag();
          })
        }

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

      // Existing Tags Grid / Flow List
      if (this.tags.length > 0) {
        Scroll() {
          Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start }) {
            ForEach(this.tags, (tag: GalleryTag) => {
              Row({ space: 6 }) {
                Circle()
                  .width(9)
                  .height(9)
                  .fill(this.isTagActive(tag.id) ? tagSolidFg(tag.color) : tag.color)

                Text(tag.name)
                  .fontSize(13)
                  .fontWeight(this.isTagActive(tag.id) ? FontWeight.Medium : FontWeight.Normal)
                  .fontColor(
                    this.isTagActive(tag.id)
                      ? tagSolidFg(tag.color)
                      : tagReadableText(tag.color, this.isDarkMode)
                  )
                  .maxLines(1)

                if (this.isTagActive(tag.id)) {
                  SymbolGlyph($r('sys.symbol.checkmark'))
                    .fontSize(12)
                    .fontColor([tagSolidFg(tag.color)])
                }

                // Inline edit icon in pure manage mode or subtle edit button
                if (!this.targetWork && this.batchCount === 0) {
                  SymbolGlyph($r('sys.symbol.square_and_pencil'))
                    .fontSize(12)
                    .fontColor([tagReadableText(tag.color, this.isDarkMode)])
                    .opacity(0.72)
                }
              }
              .height(34)
              .padding({ left: 11, right: 11 })
              .margin({ right: 8, bottom: 8 })
              .borderRadius(17)
              .backgroundColor(
                this.isTagActive(tag.id)
                  ? tag.color
                  : tagSoftBg(tag.color, this.isDarkMode)
              )
              .border({
                width: 1,
                color: this.isTagActive(tag.id) ? tag.color : tagBorderRim(tag.color, this.isDarkMode),
              })
              .onClick(() => {
                this.handleTapTag(tag);
              })
              .gesture(
                LongPressGesture({ duration: 380 })
                  .onAction(() => {
                    this.startEditingTag(tag);
                  })
              )
            }, (tag: GalleryTag) => `tm_${tag.id}_${tag.name}_${tag.color}_${this.isTagActive(tag.id) ? 1 : 0}`)
          }
          .width('100%')
        }
        .width('100%')
        .constraintSize({ maxHeight: 168 })
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
      } else if (!this.creatorOpen) {
        Text('还没有创建任何画廊标签，点右上角「新建」开始整理吧')
          .fontSize(12)
          .fontColor(themeTextTertiary(this.paperTheme))
          .width('100%')
          .padding({ top: 10, bottom: 10 })
      }

      // Create / Edit Tag Editor with iOS Preset Dots + HarmonyOS 7 Native HdsColorPicker
      if (this.creatorOpen) {
        Column({ space: 12 }) {
          Row({ space: 8 }) {
            Text(this.editingTagId ? '编辑标签' : '新建彩色标签')
              .fontSize(13)
              .fontWeight(FontWeight.Bold)
              .fontColor(themeTextPrimary(this.paperTheme))
              .layoutWeight(1)

            // Live Tag Preview Pill
            Row({ space: 5 }) {
              Circle().width(8).height(8).fill(this.draftColor)
              Text(this.draftName.trim() || '预览标签')
                .fontSize(11)
                .fontWeight(FontWeight.Medium)
                .fontColor(tagReadableText(this.draftColor, this.isDarkMode))
                .maxLines(1)
            }
            .padding({ left: 9, right: 10, top: 4, bottom: 4 })
            .backgroundColor(tagSoftBg(this.draftColor, this.isDarkMode))
            .border({ width: 1, color: tagBorderRim(this.draftColor, this.isDarkMode) })
            .borderRadius(12)
          }
          .width('100%')

          TextInput({
            placeholder: '输入标签名（如：壁纸、穿搭、剪辑素材）',
            text: this.draftName,
          })
            .width('100%')
            .height(40)
            .fontSize(13)
            .maxLength(14)
            .fontColor(themeTextPrimary(this.paperTheme))
            .placeholderColor(themeTextTertiary(this.paperTheme))
            .backgroundColor(themeInputBg(this.paperTheme))
            .borderRadius(12)
            .onChange((val: string) => {
              this.draftName = val;
            })

          // iOS Semantic Color Dots + HarmonyOS API 26 Native Full-Spectrum HdsColorPicker
          Column({ space: 8 }) {
            Row() {
              Text('色彩控制')
                .fontSize(11)
                .fontColor(themeTextSecondary(this.paperTheme))
              Blank()
              Text(`${normalizeTagHex(this.draftColor)} · 右侧可自由调色`)
                .fontSize(10.5)
                .fontColor(themeTextTertiary(this.paperTheme))
            }
            .width('100%')

            Row({ space: 6 }) {
              ForEach(TAG_COLOR_PRESETS, (preset: TagPresetColor) => {
                Stack({ alignContent: Alignment.Center }) {
                  Circle()
                    .width(24)
                    .height(24)
                    .fill(preset.hex)
                    .scale({
                      x: this.presetColorMatches(preset.hex) ? 1.12 : 1.0,
                      y: this.presetColorMatches(preset.hex) ? 1.12 : 1.0,
                    })
                    .animation({ curve: SPRING_POP_IN })

                  if (this.presetColorMatches(preset.hex)) {
                    SymbolGlyph($r('sys.symbol.checkmark'))
                      .fontSize(11)
                      .fontColor([tagSolidFg(preset.hex)])
                  }
                }
                .width(26)
                .height(26)
                .onClick(() => {
                  HapticHelper.tick();
                  this.draftColor = preset.hex;
                })
              }, (preset: TagPresetColor) => `cp_${preset.hex}`)

              Blank()

              // Official HarmonyOS 7 API 26 Native Color Picker (Grid / Spectrum / Sliders + Favorites)
              HdsColorPicker({
                initialColor: this.draftColor,
                initialFavoriteColors: this.favoriteColors,
                options: {
                  circleRadius: 12,
                  tabs: [
                    HdsColorPickerTabType.GRID,
                    HdsColorPickerTabType.SPECTRUM,
                    HdsColorPickerTabType.SLIDERS,
                  ],
                },
                onColorSelected: (selectedColor: string) => {
                  if (selectedColor && selectedColor.trim().length > 0) {
                    this.draftColor = normalizeTagHex(selectedColor);
                  }
                },
                onFavoriteColorsUpdate: (favoritesList: Array<string>) => {
                  this.onFavoriteColorsChange(favoritesList);
                },
              })
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)
          }
          .width('100%')

          Row({ space: 8 }) {
            if (this.editingTagId) {
              Button('删除标签')
                .height(36)
                .fontSize(12)
                .fontColor($r('app.color.danger_text'))
                .backgroundColor($r('app.color.danger_bg'))
                .borderRadius(18)
                .padding({ left: 14, right: 14 })
                .onClick(() => {
                  const delId = this.editingTagId;
                  this.editingTagId = '';
                  this.draftName = '';
                  this.creatorOpen = false;
                  this.onDeleteTag(delId);
                })
            }

            Blank()

            Button('取消')
              .height(36)
              .fontSize(12)
              .fontColor(themeTextSecondary(this.paperTheme))
              .backgroundColor(themePillBg(this.paperTheme))
              .borderRadius(18)
              .padding({ left: 14, right: 14 })
              .onClick(() => {
                this.editingTagId = '';
                this.draftName = '';
                this.getUIContext().animateTo({ curve: SPRING_POP_IN }, () => {
                  this.creatorOpen = false;
                });
              })

            Button(this.editingTagId ? '保存修改' : '创建标签')
              .height(36)
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(tagSolidFg(this.draftColor))
              .backgroundColor(this.draftColor)
              .borderRadius(18)
              .padding({ left: 18, right: 18 })
              .enabled(this.draftName.trim().length > 0)
              .onClick(() => {
                this.commitDraftTag();
              })
          }
          .width('100%')
        }
        .width('100%')
        .padding(12)
        .backgroundColor(themeCardSurface(this.galleryThemeId, this.isDarkMode, this.translucentCards))
        .border({ width: 0.85, color: themeCardRim(this.galleryThemeId, this.isDarkMode, this.translucentCards) })
        .borderRadius(16)
      }

      // Batch Mode Confirm Button
      if (this.batchCount > 0) {
        Button(`应用所选 ${this.batchSelectedTagIds.length} 个标签到 ${this.batchCount} 项作品`)
          .width('100%')
          .height(42)
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor(Color.White)
          .backgroundColor(themeAccentColor(this.galleryThemeId, this.isDarkMode))
          .borderRadius(21)
          .enabled(this.batchSelectedTagIds.length > 0)
          .onClick(() => {
            this.onApplyBatchTags(this.batchSelectedTagIds.slice());
            this.onClose();
          })
      } else if (this.targetWork) {
        Text('提示：点按标签即可实时贴上/取消，长按可修改名称或颜色')
          .fontSize(11)
          .fontColor(themeTextTertiary(this.paperTheme))
          .width('100%')
      }
    }
    .width('100%')
    .padding({
      left: 16,
      right: 16,
      top: 12,
      bottom: Math.max(24, this.bottomSafeHeight + 16),
    })
  }
}
