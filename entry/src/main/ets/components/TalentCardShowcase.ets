import { common } from '@kit.AbilityKit';
import { curves, SymbolGlyphModifier } from '@kit.ArkUI';
import { systemDateTime } from '@kit.BasicServicesKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { image } from '@kit.ImageKit';
import { media } from '@kit.MediaKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import glintShader from 'libglintshader.so';
import { AwemeWork, GalleryTag, MediaAssetItem } from '../model/DouyinModels';
import { HapticHelper } from '../utils/HapticHelper';
import { formatCompactCount } from '../utils/JsonHelper';
import { gridCoverUrl, isDouyinVideoUrlExpired } from '../utils/MediaUrls';
import {
  TalentFoilPalette,
  activeSwipePageCurve,
  getTalentFoilPalette,
  getVisualSurface,
  themeAccentColor,
} from '../utils/ThemeAndSpring';
import { GlassCheckbox, GlassReelCounter } from './GlassMotionKit';
import { galleryThemeToShaderCode } from './LivingShaderBackdrop';

const TALENT_VIDEO_UA =
  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/139.0.0.0 Safari/537.36';

let gShuffleCounter: number = 1;

/**
 * High-entropy true Fisher-Yates shuffle seeded with nanosecond clock + Math.random + monotonic salt.
 * Guarantees a genuinely different order on every open (avoiding repeating `avoidFirstId` when N > 1).
 */
export function trueRandomShuffleWorks(items: AwemeWork[], avoidFirstId: string = ''): AwemeWork[] {
  const arr = items.slice();
  if (arr.length <= 1) {
    return arr;
  }
  gShuffleCounter += 1;
  let nanoSeed = Date.now();
  try {
    nanoSeed = Number(systemDateTime.getTime(true) % 2147483647);
  } catch (_e) {
    nanoSeed = Date.now();
  }
  let s1 = ((nanoSeed ^ (gShuffleCounter * 2654435761) ^ Math.floor(Math.random() * 0x7fffffff)) >>> 0) || 0x9e3779b9;
  let s2 = (((Date.now() * 1664525) ^ Math.floor(Math.random() * 0x7fffffff)) >>> 0) || 0x85ebca6b;

  const nextRand = (): number => {
    s1 ^= (s1 << 13) >>> 0;
    s1 ^= (s1 >>> 17) >>> 0;
    s1 ^= (s1 << 5) >>> 0;
    s2 = ((s2 * 1664525 + 1013904223) >>> 0);
    const mixed = ((s1 ^ s2) >>> 0) / 4294967296;
    return (mixed + Math.random()) * 0.5;
  };

  for (let i = arr.length - 1; i > 0; i--) {
    const j = Math.floor(nextRand() * (i + 1));
    const tmp = arr[i];
    arr[i] = arr[j];
    arr[j] = tmp;
  }

  if (avoidFirstId && arr.length > 1 && arr[0].awemeId === avoidFirstId) {
    const swapIdx = 1 + Math.floor(nextRand() * (arr.length - 1));
    const tmp = arr[0];
    arr[0] = arr[swapIdx];
    arr[swapIdx] = tmp;
  }
  return arr;
}

class TalentSurfaceController extends XComponentController {
  onCreatedCb: (sid: string) => void = () => {};
  onChangedCb: (sid: string, rect: SurfaceRect) => void = () => {};
  onDestroyedCb: (sid: string) => void = () => {};

  onSurfaceCreated(surfaceId: string): void {
    this.onCreatedCb(surfaceId);
  }

  onSurfaceChanged(surfaceId: string, rect: SurfaceRect): void {
    this.onChangedCb(surfaceId, rect);
  }

  onSurfaceDestroyed(surfaceId: string): void {
    this.onDestroyedCb(surfaceId);
  }
}

/**
 * Reactive Neighbor Peek Card (@Component with @Prop guarantees ArkUI V1 updates cover immediately on every swipe!)
 */
@Component
struct TalentPeekCard {
  @StorageProp('isDarkMode') isDarkMode: boolean = false;
  @StorageProp('galleryThemeId') galleryThemeId: string = 'sky';

  @Prop coverSrc: string = '';
  @Prop cardW: number = 300;
  @Prop cardH: number = 480;
  @Prop side: number = 1; // -1 left, +1 right
  @Prop dragX: number = 0;

  private foil(): TalentFoilPalette {
    return getTalentFoilPalette(this.galleryThemeId, this.isDarkMode);
  }

  private pullTowardCenter(): number {
    const prog = Math.max(-1.2, Math.min(1.2, this.dragX / Math.max(180, this.cardW)));
    return Math.max(0, Math.min(1, this.side < 0 ? prog : -prog));
  }

  build() {
    Stack() {
      Image(this.coverSrc)
        .width('100%')
        .height('100%')
        .objectFit(ImageFit.Cover)
        .autoResize(true)
        .draggable(false)
        .borderRadius(21)
        .clip(true)
        .backgroundColor('#14161D')
    }
    .width(this.cardW)
    .height(this.cardH)
    .padding(2.6)
    .borderRadius(24)
    .linearGradient({
      angle: 135,
      colors: [
        [this.foil().rimStart, 0.0],
        [this.foil().rimMid, 0.5],
        [this.foil().rimEnd, 1.0],
      ],
    })
    .scale({
      x: 0.89 + 0.08 * this.pullTowardCenter(),
      y: 0.89 + 0.08 * this.pullTowardCenter(),
    })
    .translate({
      x: this.side * (this.cardW * 0.94) + this.dragX * 0.86,
      y: 16 * (1 - this.pullTowardCenter()),
    })
    .rotate({
      x: 0,
      y: 1,
      z: 0,
      angle: -this.side * 15 * (1 - this.pullTowardCenter()),
      perspective: 950,
    })
    .opacity(0.72 + 0.25 * this.pullTowardCenter())
    .hitTestBehavior(HitTestMode.None)
  }
}

/**
 * Reactive Hero Wanxiangqi Talent Card (@Component with @Prop guarantees 100% reactive ArkUI V1 updates!)
 * Uses XComponentType.TEXTURE for video playback so 3D rotateY, borderRadius, clip(true), and snapshots
 * all composite seamlessly on GPU with ZERO black screen!
 */
@Component
struct TalentHeroCard {
  @StorageProp('isDarkMode') isDarkMode: boolean = false;
  @StorageProp('galleryThemeId') galleryThemeId: string = 'sky';

  @Prop workId: string = '';
  @Prop title: string = '';
  @Prop authorName: string = '';
  @Prop coverSrc: string = '';
  @Prop isVideo: boolean = false;
  @Prop hasAudio: boolean = false;
  @Prop favorited: boolean = false;
  @Prop likeCount: number = 0;
  @Prop commentCount: number = 0;
  @Prop badgeLabel: string = '';
  @Prop savedCount: number = 0;
  @Prop totalAssetCount: number = 1;
  @Prop downloaded: boolean = false;
  @Prop tagColors: string[] = [];
  @Prop batchMode: boolean = false;
  @Prop selected: boolean = false;
  @Prop isActive: boolean = true;

  @Prop cardW: number = 300;
  @Prop cardH: number = 480;
  @Prop dragX: number = 0;
  @Prop enterOffsetX: number = 0;
  @Prop enterScale: number = 1.0;
  @Prop enterOpacity: number = 1.0;
  @Prop sheenX: number = -320;
  @Prop sheenOpacity: number = 0;
  @Prop muted: boolean = false;
  @Prop videoFirstFrame: boolean = false;
  @Prop videoNaturalW: number = 9;
  @Prop videoNaturalH: number = 16;

  videoController: TalentSurfaceController = new TalentSurfaceController();
  onTapCard: () => void = () => {};
  onToggleFavorite: () => void = () => {};
  onToggleMute: () => void = () => {};
  onShareWork: (ctx: common.UIAbilityContext) => void = () => {};
  onJumpToRoam: () => void = () => {};
  onOpenAuthor: () => void = () => {};
  onFilterAuthor: () => void = () => {};
  onOpenComments: () => void = () => {};
  onOpenTag: () => void = () => {};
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

  private foil(): TalentFoilPalette {
    return getTalentFoilPalette(this.galleryThemeId, this.isDarkMode);
  }

  private dragProgress(): number {
    return Math.max(-1.25, Math.min(1.25, this.dragX / Math.max(180, this.cardW)));
  }

  private heroScale(): number {
    const dragDrop = Math.min(0.075, Math.abs(this.dragProgress()) * 0.075);
    return (1.0 - dragDrop) * this.enterScale * this.wobbleScale;
  }

  private heroRotY(): number {
    const dragTilt = Math.max(-20, Math.min(20, this.dragProgress() * 19));
    return dragTilt + this.wobbleRotY;
  }

  /** Landscape videos fit cleanly centered inside the card; portrait videos fill full-bleed! */
  private videoBoxHeight(): number | string {
    if (this.videoNaturalW > this.videoNaturalH && this.videoNaturalW > 0) {
      const innerW = Math.max(160, this.cardW - 6);
      return Math.min(this.cardH - 6, Math.max(140, Math.round(innerW * (this.videoNaturalH / this.videoNaturalW))));
    }
    return '100%';
  }

  private triggerLongPressWobble(): void {
    if (Math.abs(this.dragX) > 10) {
      return;
    }
    HapticHelper.medium();
    for (let i = 0; i < this.wobbleTimers.length; i++) {
      clearTimeout(this.wobbleTimers[i]);
    }
    this.wobbleTimers = [];

    try {
      this.getUIContext().animateTo({ duration: 64, curve: Curve.EaseOut }, () => {
        this.wobbleScale = 0.945;
        this.wobbleRotY = -10;
        this.wobbleRotZ = -2.2;
      });
    } catch (_e) {}

    const t1 = setTimeout(() => {
      if (this.disposed) {
        return;
      }
      try {
        this.getUIContext().animateTo({ duration: 70, curve: Curve.EaseInOut }, () => {
          this.wobbleScale = 1.035;
          this.wobbleRotY = 10;
          this.wobbleRotZ = 2.0;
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
      if (!this.disposed && this.isActive) {
        this.menuOpen = true;
      }
    }, 210);

    this.wobbleTimers = [t1, t2, t3];
  }

  @Builder
  talentContextMenu() {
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
        symbolStartIcon: new SymbolGlyphModifier(this.favorited ? $r('sys.symbol.heart_fill') : $r('sys.symbol.heart')),
        content: this.favorited ? '取消收藏' : '加入收藏',
      })
        .onClick(() => {
          HapticHelper.light();
          this.onToggleFavorite();
        })

      if (this.authorName) {
        MenuItem({
          symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.person')),
          content: `只看 @${this.authorName}`,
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
        content: this.commentCount > 0 ? `查看评论 (${formatCompactCount(this.commentCount)})` : '查看评论',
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

      if (!this.downloaded) {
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
    Stack({ alignContent: Alignment.Top }) {
      Stack({ alignContent: Alignment.Bottom }) {
        // 1) Crisp Cover Artwork (always rendered cleanly underneath; acts as atmospheric backdrop for 16:9 videos too!)
        Stack({ alignContent: Alignment.Center }) {
          Image(this.coverSrc)
            .width('100%')
            .height('100%')
            .objectFit(ImageFit.Cover)
            .autoResize(true)
            .draggable(false)
            .backgroundColor('#12151E')

          // Subtle dark cinema veil behind landscape videos so 16:9 frame pops crisply
          if (this.isVideo && this.videoFirstFrame && this.videoNaturalW > this.videoNaturalH) {
            Column()
              .width('100%')
              .height('100%')
              .backgroundColor('rgba(8, 10, 16, 0.72)')
              .hitTestBehavior(HitTestMode.None)
          }

          // 2) GPU-Composited Video Texture Surface (XComponentType.TEXTURE supports rotateY, clip, borderRadius & snapshots!)
          if (this.isVideo && this.isActive) {
            XComponent({
              type: XComponentType.TEXTURE,
              controller: this.videoController,
            })
              .width('100%')
              .height(this.videoBoxHeight())
              .opacity(this.videoFirstFrame ? 1 : 0)
              .hitTestBehavior(HitTestMode.None)
          }
        }
        .width('100%')
        .height('100%')

        // 3) Pure GPU-Composited Sweeping Gold/Theme Holographic Foil Light Ribbon
        Column()
          .width('175%')
          .height('120%')
          .linearGradient({
            angle: 118,
            colors: [
              ['rgba(255,255,255,0)', 0.0],
              ['rgba(255,255,255,0)', 0.30],
              [this.foil().sheenEdge, 0.42],
              [this.foil().sheenCore, 0.48],
              ['rgba(255,255,255,0.78)', 0.505],
              [this.foil().sheenCore, 0.53],
              [this.foil().sheenEdge, 0.60],
              ['rgba(255,255,255,0)', 0.72],
              ['rgba(255,255,255,0)', 1.0],
            ],
          })
          .translate({ x: this.sheenX })
          .opacity(this.sheenOpacity)
          .hitTestBehavior(HitTestMode.None)

        // 4) Inner Specular Glass Bevel Ring
        Column()
          .width('100%')
          .height('100%')
          .borderRadius(21)
          .border({ width: 0.9, color: 'rgba(255, 255, 255, 0.30)' })
          .hitTestBehavior(HitTestMode.None)

        // 5) Top Overlay Row
        Column() {
          Row({ space: 6 }) {
            if (this.batchMode) {
              GlassCheckbox({
                checked: this.selected,
                boxSize: 22,
                activeColor: themeAccentColor(this.galleryThemeId, this.isDarkMode),
                idleBorderColor: '#DDFFFFFF',
                idleFillColor: '#77111827',
                onToggle: () => {
                  this.onTapCard();
                },
              })
            } else {
              Row() {
                SymbolGlyph(this.favorited ? $r('sys.symbol.heart_fill') : $r('sys.symbol.heart'))
                  .fontSize(15)
                  .fontColor([this.favorited ? '#FB7185' : '#F8FAFC'])
              }
              .width(34)
              .height(34)
              .borderRadius(17)
              .justifyContent(FlexAlign.Center)
              .backgroundColor('rgba(14, 18, 28, 0.54)')
              .border({ width: 0.8, color: 'rgba(255,255,255,0.28)' })
              .onClick(() => {
                HapticHelper.light();
                this.onToggleFavorite();
              })
            }

            Blank()

            if (this.hasAudio) {
              Row() {
                SymbolGlyph(
                  this.muted
                    ? $r('sys.symbol.speaker_slash_fill')
                    : $r('sys.symbol.speaker_wave_2_fill')
                )
                  .fontSize(12.5)
                  .fontColor([this.muted ? '#FCA5A5' : this.foil().sparkle])
              }
              .width(30)
              .height(30)
              .borderRadius(15)
              .justifyContent(FlexAlign.Center)
              .backgroundColor('rgba(14, 18, 28, 0.62)')
              .border({ width: 0.8, color: 'rgba(255,255,255,0.28)' })
              .onClick(() => {
                this.onToggleMute();
              })
            }

            Row({ space: 4 }) {
              SymbolGlyph($r('sys.symbol.star_fill'))
                .fontSize(9.5)
                .fontColor([this.foil().sparkle])
              Text(this.badgeLabel)
                .fontSize(11)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.foil().badgeInk)
                .maxLines(1)
            }
            .padding({ left: 10, right: 11, top: 5, bottom: 5 })
            .backgroundColor('rgba(14, 18, 28, 0.64)')
            .border({ width: 0.9, color: this.foil().rimStart })
            .borderRadius(14)

            if (this.savedCount > 0) {
              Row() {
                SymbolGlyph($r('sys.symbol.checkmark_circle_fill'))
                  .fontSize(14)
                  .fontColor(['#6EE7B7'])
              }
              .width(30)
              .height(30)
              .borderRadius(15)
              .justifyContent(FlexAlign.Center)
              .backgroundColor('rgba(14, 18, 28, 0.56)')
              .border({ width: 0.7, color: 'rgba(110, 231, 183, 0.45)' })
            }
          }
          .width('100%')
          .padding({ left: 12, right: 12, top: 12 })

          Blank()
        }
        .width('100%')
        .height('100%')

        // 6) Bottom Frosted Metadata Slab
        Column({ space: 8 }) {
          Row()
            .width(42)
            .height(2.2)
            .borderRadius(1.1)
            .linearGradient({
              angle: 90,
              colors: [
                [this.foil().rimStart, 0.0],
                [this.foil().rimMid, 0.6],
                ['rgba(255,255,255,0)', 1.0],
              ],
            })

          Text(this.title || '无标题')
            .fontSize(15)
            .lineHeight(20.5)
            .fontWeight(FontWeight.Bold)
            .fontColor('#FFFFFF')
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')

          Row({ space: 8 }) {
            Column({ space: 3 }) {
              Row({ space: 6 }) {
                Text(`@${this.authorName || '未知作者'}`)
                  .fontSize(12.5)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.foil().sparkle)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .constraintSize({ maxWidth: 136 })
                  .onClick(() => {
                    HapticHelper.light();
                    this.onOpenAuthor();
                  })

                if (this.tagColors.length > 0) {
                  Row({ space: 3 }) {
                    ForEach(this.tagColors, (c: string, ti: number) => {
                      Circle().width(7).height(7).fill(c).stroke(Color.White).strokeWidth(0.7)
                    }, (c: string, ti: number) => `tct_${this.workId}_${ti}_${c}`)
                  }
                  .onClick(() => {
                    this.onOpenTag();
                  })
                }
              }

              Row({ space: 10 }) {
                Row({ space: 3 }) {
                  SymbolGlyph($r('sys.symbol.heart_fill'))
                    .fontSize(10.5)
                    .fontColor(['rgba(255,255,255,0.78)'])
                  Text(formatCompactCount(this.likeCount))
                    .fontSize(11)
                    .fontColor('rgba(255,255,255,0.82)')
                }

                if (this.commentCount > 0) {
                  Row({ space: 3 }) {
                    SymbolGlyph($r('sys.symbol.message'))
                      .fontSize(10.5)
                      .fontColor(['rgba(255,255,255,0.78)'])
                    Text(formatCompactCount(this.commentCount))
                      .fontSize(11)
                      .fontColor('rgba(255,255,255,0.82)')
                  }
                  .onClick(() => {
                    HapticHelper.light();
                    this.onOpenComments();
                  })
                }
              }
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)

            Button({ type: ButtonType.Circle }) {
              SymbolGlyph($r('sys.symbol.play_round_rectangle_fill'))
                .fontSize(14)
                .fontColor([this.foil().sparkle])
            }
            .width(34)
            .height(34)
            .backgroundColor('rgba(255,255,255,0.16)')
            .border({ width: 0.75, color: 'rgba(255,255,255,0.28)' })
            .onClick(() => {
              HapticHelper.light();
              this.onJumpToRoam();
            })

            Button({ type: ButtonType.Circle }) {
              SymbolGlyph($r('sys.symbol.share'))
                .fontSize(14)
                .fontColor([Color.White])
            }
            .width(34)
            .height(34)
            .backgroundColor('rgba(255,255,255,0.16)')
            .border({ width: 0.75, color: 'rgba(255,255,255,0.28)' })
            .onClick(() => {
              HapticHelper.light();
              const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
              this.onShareWork(ctx);
            })
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
        }
        .width('100%')
        .padding({ left: 15, right: 15, top: 32, bottom: 15 })
        .alignItems(HorizontalAlign.Start)
        .linearGradient({
          direction: GradientDirection.Bottom,
          colors: [
            ['rgba(0,0,0,0)', 0.0],
            [this.foil().cardFooterBg, 0.56],
            ['rgba(10,12,18,0.92)', 1.0],
          ],
        })
      }
      .width('100%')
      .height('100%')
      .borderRadius(21)
      .clip(true)

      // Top-Center Golden Crest Accent Bar
      Row()
        .width(64)
        .height(3.2)
        .borderRadius(1.6)
        .backgroundColor(this.foil().rimHighlight)
        .margin({ top: -1 })
        .hitTestBehavior(HitTestMode.None)
    }
    .id('talent_hero_card_surface')
    .width(this.cardW)
    .height(this.cardH)
    .padding(3)
    .borderRadius(24)
    .linearGradient({
      angle: 135,
      colors: [
        [this.foil().rimStart, 0.0],
        [this.foil().rimHighlight, 0.25],
        [this.foil().rimMid, 0.52],
        [this.foil().rimEnd, 0.80],
        [this.foil().rimStart, 1.0],
      ],
    })
    .shadow({
      radius: 18,
      color: this.selected
        ? themeAccentColor(this.galleryThemeId, this.isDarkMode)
        : this.foil().auraGlow,
      offsetY: 8,
    })
    .scale({ x: this.heroScale(), y: this.heroScale() })
    .translate({
      x: this.dragX + this.enterOffsetX,
      y: Math.abs(this.dragProgress()) * 14,
    })
    .rotate({
      x: 0,
      y: 1,
      z: 0,
      angle: this.heroRotY(),
      perspective: 950,
    })
    .rotate({
      x: 0,
      y: 0,
      z: 1,
      angle: this.wobbleRotZ,
    })
    .opacity(this.enterOpacity)
    .bindContextMenu(this.menuOpen, this.talentContextMenu(), {
      onDisappear: () => {
        this.menuOpen = false;
      },
    })
    .gesture(
      GestureGroup(
        GestureMode.Exclusive,
        LongPressGesture({ duration: 350 })
          .onAction(() => {
            this.triggerLongPressWobble();
          }),
        TapGesture({ count: 1, distanceThreshold: 14 })
          .onAction(() => {
            if (Math.abs(this.dragX) < 8) {
              this.onTapCard();
            }
          })
      )
    )
  }
}

/**
 * Locked-120fps Wanxiangqi Holographic Talent Card Deck:
 * - Zero-stutter 3-slot reactive @Component stage (Prev peek · Active Hero · Next peek)
 * - Native C++17 OpenGL ES 3.0 Ice-Water Shatter & Flowing Water Dissolve on every swipe!
 * - Auto-play Video (XComponentType.TEXTURE -> zero black screen!) + Sound & Gallery BGM
 * - True Fisher-Yates random shuffle every time Talent Card opens or top shuffle icon is tapped
 */
@Component
export struct TalentCardDeckView {
  @StorageProp('bottomSafeHeight') bottomSafeHeight: number = 24;
  @StorageProp('isDarkMode') isDarkMode: boolean = false;
  @StorageProp('galleryThemeId') galleryThemeId: string = 'sky';
  @StorageProp('motionStyle') motionStyle: string = 'bouncy';

  @Prop @Watch('onInputChanged') works: AwemeWork[] = [];
  @Prop @Watch('onShuffleNonceChanged') shuffleNonce: number = 0;
  @Prop tags: GalleryTag[] = [];
  @Prop batchMode: boolean = false;
  @Prop selectedIds: string[] = [];
  @Prop @Watch('onActiveChanged') isActive: boolean = true;
  @Prop hidePasteCapsule: boolean = false;

  getSavedCount: (w: AwemeWork) => number = () => 0;
  getTotalAssets: (w: AwemeWork) => number = () => 1;
  onHydrateWork: (w: AwemeWork) => AwemeWork = (w: AwemeWork) => w;
  onRefreshWork: (w: AwemeWork) => Promise<AwemeWork | null> = async () => null;
  onTapWork: (w: AwemeWork) => void = () => {};
  onToggleFavorite: (w: AwemeWork) => void = () => {};
  onShareWork: (ctx: common.UIAbilityContext, w: AwemeWork) => void = () => {};
  onJumpToRoam: (w: AwemeWork) => void = () => {};
  onOpenAuthor: (w: AwemeWork) => void = () => {};
  onFilterAuthor: (w: AwemeWork) => void = () => {};
  onOpenComments: (w: AwemeWork) => void = () => {};
  onOpenTagForWork: (w: AwemeWork) => void = () => {};
  onCopyLink: (w: AwemeWork) => void = () => {};
  onDownloadWork: (w: AwemeWork) => void = () => {};
  onRemoveWork: (w: AwemeWork) => void = () => {};

  // Explicit reactive slot states (100% ArkUI V1 reactive!)
  @State private deckWorks: AwemeWork[] = [];
  @State private currentIndex: number = 0;
  @State private activeItem: AwemeWork | null = null;
  @State private prevCover: string = '';
  @State private nextCover: string = '';

  @State private dragX: number = 0;
  @State private isDragging: boolean = false;
  @State private enterOffsetX: number = 0;
  @State private enterScale: number = 1.0;
  @State private enterOpacity: number = 1.0;
  @State private ambientGlintX: number = -320;
  @State private ambientGlintAlpha: number = 0;

  @State private stageW: number = 360;
  @State private stageH: number = 540;

  @State private muted: boolean = false;
  @State private videoFirstFrame: boolean = false;
  @State private videoNaturalW: number = 9;
  @State private videoNaturalH: number = 16;

  private lastFirstId: string = '';
  private lastDeckSignature: string = '';
  private disposed: boolean = false;

  private shatterController: TalentSurfaceController = new TalentSurfaceController();
  private shatterSurfaceId: string = '';
  private cachedSnapWorkId: string = '';
  private cachedSnapBuf: ArrayBuffer | null = null;
  private cachedSnapW: number = 0;
  private cachedSnapH: number = 0;
  private snapCapturing: boolean = false;
  private snapTimerId: number = -1;

  private videoSurfaceController: TalentSurfaceController = new TalentSurfaceController();
  private videoSurfaceId: string = '';
  private videoPlayer: media.AVPlayer | null = null;
  private pendingVideoRelease: Promise<void> | null = null;
  private videoFd: number = -1;
  private videoLoadSeq: number = 0;
  private videoCandidateUrls: string[] = [];
  private videoUrlIdx: number = 0;
  private videoRefreshedOnce: boolean = false;

  private bgmPlayer: media.AVPlayer | null = null;
  private bgmFd: number = -1;
  private bgmLoadSeq: number = 0;
  private mediaDelayTimerId: number = -1;
  private glintTimerId: number = -1;

  aboutToAppear(): void {
    this.disposed = false;
    this.setupSurfaceControllers();
    this.performFreshShuffle();
    this.syncGlintLoop();
  }

  aboutToDisappear(): void {
    this.disposed = true;
    this.clearAllTimers();
    this.releaseVideoPlayer();
    this.releaseBgmPlayer();
    if (this.shatterSurfaceId.length > 0) {
      const sid = this.shatterSurfaceId;
      this.shatterSurfaceId = '';
      try {
        glintShader.detachSurface(sid);
      } catch (_e) {}
    }
    this.cachedSnapBuf = null;
  }

  private setupSurfaceControllers(): void {
    this.shatterController.onCreatedCb = (sid: string) => {
      if (this.disposed) {
        return;
      }
      this.shatterSurfaceId = sid;
      try {
        glintShader.attachShatterSurface(sid);
      } catch (_e) {}
    };
    this.shatterController.onChangedCb = (sid: string, rect: SurfaceRect) => {
      if (this.disposed) {
        return;
      }
      try {
        glintShader.resizeSurface(
          sid,
          Math.max(32, Math.round(rect.surfaceWidth)),
          Math.max(32, Math.round(rect.surfaceHeight))
        );
      } catch (_e) {}
    };
    this.shatterController.onDestroyedCb = (sid: string) => {
      if (this.shatterSurfaceId === sid) {
        this.shatterSurfaceId = '';
      }
      try {
        glintShader.detachSurface(sid);
      } catch (_e) {}
    };

    this.videoSurfaceController.onCreatedCb = (sid: string) => {
      if (this.disposed) {
        return;
      }
      this.videoSurfaceId = sid;
      if (this.activeItem && this.activeItem.mediaType === 'video' && this.isActive) {
        this.scheduleMediaForActiveCard(140);
      }
    };
    this.videoSurfaceController.onDestroyedCb = (sid: string) => {
      if (this.videoSurfaceId === sid) {
        this.videoSurfaceId = '';
      }
    };
  }

  private clearAllTimers(): void {
    if (this.mediaDelayTimerId >= 0) {
      clearTimeout(this.mediaDelayTimerId);
      this.mediaDelayTimerId = -1;
    }
    if (this.snapTimerId >= 0) {
      clearTimeout(this.snapTimerId);
      this.snapTimerId = -1;
    }
    if (this.glintTimerId >= 0) {
      clearInterval(this.glintTimerId);
      this.glintTimerId = -1;
    }
  }

  private syncSlots(): void {
    const n = this.deckWorks.length;
    if (n === 0) {
      this.activeItem = null;
      this.prevCover = '';
      this.nextCover = '';
      return;
    }
    const idx = Math.max(0, Math.min(n - 1, this.currentIndex));
    this.currentIndex = idx;
    this.activeItem = this.deckWorks[idx];
    this.prevCover = idx > 0 ? gridCoverUrl(this.deckWorks[idx - 1]) : '';
    this.nextCover = idx < n - 1 ? gridCoverUrl(this.deckWorks[idx + 1]) : '';
  }

  private worksSignature(list: AwemeWork[]): string {
    if (list.length === 0) {
      return '';
    }
    let sig = `${list.length}:`;
    const sampleStep = Math.max(1, Math.floor(list.length / 8));
    for (let i = 0; i < list.length; i += sampleStep) {
      sig += `${list[i].awemeId},`;
    }
    sig += list[list.length - 1].awemeId;
    return sig;
  }

  onInputChanged(): void {
    const sig = this.worksSignature(this.works);
    if (sig !== this.lastDeckSignature) {
      this.performFreshShuffle();
      return;
    }
    const map = new Map<string, AwemeWork>();
    for (let i = 0; i < this.works.length; i++) {
      map.set(this.works[i].awemeId, this.works[i]);
    }
    const updated: AwemeWork[] = [];
    for (let i = 0; i < this.deckWorks.length; i++) {
      const fresh = map.get(this.deckWorks[i].awemeId);
      if (fresh) {
        updated.push(fresh);
      }
    }
    this.deckWorks = updated;
    this.syncSlots();
  }

  onShuffleNonceChanged(): void {
    this.performFreshShuffle();
  }

  onActiveChanged(): void {
    this.syncGlintLoop();
    if (!this.isActive) {
      this.pauseOrStopActiveMedia();
    } else {
      this.scheduleMediaForActiveCard(180);
    }
  }

  private performFreshShuffle(): void {
    this.lastDeckSignature = this.worksSignature(this.works);
    this.releaseVideoPlayer();
    this.releaseBgmPlayer();
    const shuffled = trueRandomShuffleWorks(this.works, this.lastFirstId);
    if (shuffled.length > 0) {
      this.lastFirstId = shuffled[0].awemeId;
    }
    this.deckWorks = shuffled;
    this.currentIndex = 0;
    this.syncSlots();
    this.dragX = 0;
    this.enterOffsetX = 0;
    this.enterScale = 1.0;
    this.enterOpacity = 1.0;
    this.cachedSnapWorkId = '';
    this.cachedSnapBuf = null;
    if (this.isActive && shuffled.length > 0) {
      this.scheduleSnapshotCapture(220);
      this.scheduleMediaForActiveCard(280);
    }
  }

  private foil(): TalentFoilPalette {
    return getTalentFoilPalette(this.galleryThemeId, this.isDarkMode);
  }

  private cardWidthVp(): number {
    return Math.max(220, this.stageW - 76);
  }

  private cardHeightVp(): number {
    return Math.max(300, this.stageH - 22);
  }

  private dragProgress(): number {
    return Math.max(-1.25, Math.min(1.25, this.dragX / Math.max(180, this.cardWidthVp())));
  }

  private currentSheenX(): number {
    if (this.isDragging || Math.abs(this.dragX) > 2) {
      return this.dragProgress() * 240;
    }
    return this.ambientGlintX;
  }

  private currentSheenOpacity(): number {
    const absP = Math.abs(this.dragProgress());
    if (absP > 0.02) {
      return Math.min(0.84, 0.24 + Math.sin(Math.min(1, absP) * Math.PI) * 0.60);
    }
    return this.ambientGlintAlpha;
  }

  private syncGlintLoop(): void {
    if (this.glintTimerId >= 0) {
      clearInterval(this.glintTimerId);
      this.glintTimerId = -1;
    }
    if (!this.isActive || this.deckWorks.length === 0) {
      this.ambientGlintAlpha = 0;
      return;
    }
    this.glintTimerId = setInterval(() => {
      if (!this.disposed && this.isActive && !this.isDragging && this.deckWorks.length > 0) {
        this.runAmbientGlintOnce();
      }
    }, 3600);
  }

  private runAmbientGlintOnce(): void {
    this.ambientGlintX = -260;
    this.ambientGlintAlpha = 0.44;
    try {
      this.getUIContext().animateTo({
        duration: 960,
        curve: Curve.EaseInOut,
        onFinish: () => {
          this.ambientGlintAlpha = 0;
        },
      }, () => {
        this.ambientGlintX = 260;
      });
    } catch (_e) {
      this.ambientGlintAlpha = 0;
    }
  }

  // ---------------------------------------------------------------- Snapshot & GPU Ice-Water Shatter

  private scheduleSnapshotCapture(delayMs: number): void {
    if (this.snapTimerId >= 0) {
      clearTimeout(this.snapTimerId);
      this.snapTimerId = -1;
    }
    if (!this.activeItem || !this.isActive) {
      return;
    }
    const targetId = this.activeItem.awemeId;
    if (this.cachedSnapWorkId === targetId && this.cachedSnapBuf !== null) {
      return;
    }
    this.snapTimerId = setTimeout(() => {
      this.snapTimerId = -1;
      void this.captureHeroCardSnapshot(targetId);
    }, delayMs);
  }

  private async captureHeroCardSnapshot(workId: string): Promise<void> {
    if (this.disposed || this.snapCapturing || !workId) {
      return;
    }
    if (this.cachedSnapWorkId === workId && this.cachedSnapBuf !== null) {
      return;
    }
    this.snapCapturing = true;
    try {
      const pm = await this.getUIContext().getComponentSnapshot().get('talent_hero_card_surface', {
        scale: 0.34,
        waitUntilRenderFinished: false,
      });
      if (!pm || this.disposed) {
        if (pm) {
          void pm.release();
        }
        return;
      }
      const info = pm.getImageInfoSync();
      const w = info.size.width;
      const h = info.size.height;
      if (w > 8 && h > 8 && w <= 640 && h <= 1024) {
        const byteCount = w * h * 4;
        const buf = new ArrayBuffer(byteCount);
        pm.readPixelsToBufferSync(buf);
        if (info.pixelFormat === image.PixelMapFormat.BGRA_8888) {
          const bytes = new Uint8Array(buf);
          for (let i = 0; i < byteCount; i += 4) {
            const b = bytes[i];
            bytes[i] = bytes[i + 2];
            bytes[i + 2] = b;
          }
        }
        if (this.activeItem?.awemeId === workId) {
          this.cachedSnapWorkId = workId;
          this.cachedSnapBuf = buf;
          this.cachedSnapW = w;
          this.cachedSnapH = h;
        }
      }
      void pm.release();
    } catch (_e) {
      // procedural shatter fallback still renders cleanly
    } finally {
      this.snapCapturing = false;
    }
  }

  private fireGpuIceWaterShatter(dir: number, releaseDragX: number): void {
    if (!this.shatterSurfaceId) {
      return;
    }
    const sw = Math.max(200, this.stageW);
    const sh = Math.max(260, this.stageH);
    const cw = this.cardWidthVp();
    const ch = this.cardHeightVp();
    // Clamp release shift so the shattering ice-water streams ALWAYS start prominently on-screen!
    const clampedShift = Math.max(-cw * 0.22, Math.min(cw * 0.22, releaseDragX));
    const leftVp = (sw - cw) * 0.5 + clampedShift;
    const topVp = (sh - ch) * 0.5;
    const minX = leftVp / sw;
    const maxX = (leftVp + cw) / sw;
    const maxY = 1.0 - topVp / sh;
    const minY = 1.0 - (topVp + ch) / sh;

    const hasSnap = this.activeItem !== null &&
      this.cachedSnapWorkId === this.activeItem.awemeId &&
      this.cachedSnapBuf !== null;
    try {
      if (hasSnap && this.cachedSnapBuf !== null) {
        glintShader.triggerShatter(
          this.shatterSurfaceId,
          galleryThemeToShaderCode(this.galleryThemeId),
          dir,
          minX,
          minY,
          maxX,
          maxY,
          0.76,
          this.cachedSnapBuf,
          this.cachedSnapW,
          this.cachedSnapH
        );
      } else {
        glintShader.triggerShatter(
          this.shatterSurfaceId,
          galleryThemeToShaderCode(this.galleryThemeId),
          dir,
          minX,
          minY,
          maxX,
          maxY,
          0.70
        );
      }
    } catch (_e) {}
  }

  private commitCardTransition(delta: number, releaseDragX: number): void {
    const targetIdx = this.currentIndex + delta;
    if (targetIdx < 0 || targetIdx >= this.deckWorks.length) {
      this.snapBackDrag();
      return;
    }
    const dir: number = delta > 0 ? -1.0 : 1.0;
    HapticHelper.tick();

    // 1) Fire native 60fps GPU Ice-Water Shatter on the outgoing card!
    this.fireGpuIceWaterShatter(dir, releaseDragX);

    // 2) Stop outgoing media cleanly
    this.releaseVideoPlayer();
    this.releaseBgmPlayer();

    // 3) Advance index & reactively sync Hero + Left/Right Peek slots!
    this.currentIndex = targetIdx;
    this.syncSlots();
    this.dragX = 0;
    this.isDragging = false;
    this.cachedSnapWorkId = '';
    this.cachedSnapBuf = null;
    this.enterOffsetX = -dir * 52;
    this.enterScale = 0.90;
    this.enterOpacity = 0.35;

    try {
      this.getUIContext().animateTo({
        curve: activeSwipePageCurve(this.motionStyle),
      }, () => {
        this.enterOffsetX = 0;
        this.enterScale = 1.0;
        this.enterOpacity = 1.0;
      });
    } catch (_e) {
      this.enterOffsetX = 0;
      this.enterScale = 1.0;
      this.enterOpacity = 1.0;
    }

    this.scheduleSnapshotCapture(180);
    this.scheduleMediaForActiveCard(260);
  }

  private snapBackDrag(): void {
    this.isDragging = false;
    try {
      this.getUIContext().animateTo({
        curve: curves.interpolatingSpring(4, 1, 260, 22),
      }, () => {
        this.dragX = 0;
      });
    } catch (_e) {
      this.dragX = 0;
    }
  }

  private async stepCardWithButton(delta: number): Promise<void> {
    const targetIdx = this.currentIndex + delta;
    if (targetIdx < 0 || targetIdx >= this.deckWorks.length) {
      return;
    }
    if (this.activeItem && this.cachedSnapWorkId !== this.activeItem.awemeId) {
      await this.captureHeroCardSnapshot(this.activeItem.awemeId);
    }
    this.commitCardTransition(delta, 0);
  }

  // ---------------------------------------------------------------- Auto-Play Video (TEXTURE) & Gallery BGM

  private hasWorkMusic(w: AwemeWork): boolean {
    return w.mediaType === 'gallery' &&
      (w.hasMusic || (w.musicUrls?.length ?? 0) > 0 || (w.localMusicPath?.length ?? 0) > 0);
  }

  private scheduleMediaForActiveCard(delayMs: number): void {
    if (this.mediaDelayTimerId >= 0) {
      clearTimeout(this.mediaDelayTimerId);
      this.mediaDelayTimerId = -1;
    }
    if (!this.isActive || this.disposed || !this.activeItem) {
      return;
    }
    const targetId = this.activeItem.awemeId;
    this.mediaDelayTimerId = setTimeout(() => {
      this.mediaDelayTimerId = -1;
      if (this.disposed || !this.isActive || !this.activeItem || this.activeItem.awemeId !== targetId) {
        return;
      }
      const nowWork = this.activeItem;
      this.onHydrateWork(nowWork);
      if (nowWork.mediaType === 'video') {
        this.initVideoMetrics(nowWork);
        if (this.videoSurfaceId) {
          void this.startVideoPlaybackFor(nowWork);
        }
      } else if (this.hasWorkMusic(nowWork) && !this.muted) {
        void this.startBgmForWork(nowWork);
      }
    }, delayMs);
  }

  private pauseOrStopActiveMedia(): void {
    if (this.mediaDelayTimerId >= 0) {
      clearTimeout(this.mediaDelayTimerId);
      this.mediaDelayTimerId = -1;
    }
    this.releaseVideoPlayer();
    this.releaseBgmPlayer();
  }

  private toggleMute(): void {
    HapticHelper.tick();
    this.muted = !this.muted;
    if (this.videoPlayer) {
      try {
        this.videoPlayer.setVolume(this.muted ? 0.0 : 1.0);
      } catch (_e) {}
    }
    if (this.activeItem && this.activeItem.mediaType !== 'video' && this.hasWorkMusic(this.activeItem)) {
      if (this.muted) {
        this.releaseBgmPlayer();
      } else if (this.isActive) {
        void this.startBgmForWork(this.activeItem);
      }
    }
  }

  private initVideoMetrics(w: AwemeWork): void {
    this.videoFirstFrame = false;
    this.videoRefreshedOnce = false;
    this.videoUrlIdx = 0;
    this.videoCandidateUrls = [];
    if (w.assets.length > 0 && w.assets[0].width > 0 && w.assets[0].height > 0) {
      this.videoNaturalW = w.assets[0].width;
      this.videoNaturalH = w.assets[0].height;
      return;
    }
    const m = (w.resolution || '').match(/(\d+)\s*[xX×]\s*(\d+)/);
    if (m && m[1] && m[2]) {
      const rw = parseInt(m[1], 10);
      const rh = parseInt(m[2], 10);
      if (rw > 0 && rh > 0) {
        this.videoNaturalW = rw;
        this.videoNaturalH = rh;
        return;
      }
    }
    this.videoNaturalW = 9;
    this.videoNaturalH = 16;
  }

  private closeVideoFd(): void {
    if (this.videoFd >= 0) {
      try {
        fs.closeSync(this.videoFd);
      } catch (_e) {}
      this.videoFd = -1;
    }
  }

  private releaseVideoPlayer(): void {
    this.videoLoadSeq += 1;
    const p = this.videoPlayer;
    this.videoPlayer = null;
    this.videoFirstFrame = false;
    if (p) {
      this.pendingVideoRelease = p.release().catch(() => {}).then(() => {
        this.pendingVideoRelease = null;
      });
    }
    this.closeVideoFd();
  }

  private buildCandidateVideoUrls(asset: MediaAssetItem): string[] {
    const fresh: string[] = [];
    const fallback: string[] = [];
    for (let i = 0; i < asset.videoUrls.length; i++) {
      const u = asset.videoUrls[i];
      if (!u) {
        continue;
      }
      if (!isDouyinVideoUrlExpired(u)) {
        fresh.push(u);
      } else {
        fallback.push(u);
      }
    }
    return fresh.length > 0 ? fresh : fallback;
  }

  private async startVideoPlaybackFor(work: AwemeWork): Promise<void> {
    if (!this.videoSurfaceId || work.mediaType !== 'video' || !this.isActive || this.disposed) {
      return;
    }
    this.onHydrateWork(work);
    if (work.assets.length === 0) {
      return;
    }
    const asset = work.assets[0];
    let localPath = '';
    if (asset.localVideoPath) {
      try {
        if (fs.accessSync(asset.localVideoPath)) {
          localPath = asset.localVideoPath;
        }
      } catch (_e) {
        localPath = '';
      }
    }
    if (localPath) {
      await this.launchVideoPlayer(work, localPath, '');
      return;
    }

    let urls = this.buildCandidateVideoUrls(asset);
    const allExpired = urls.length > 0 && isDouyinVideoUrlExpired(urls[0]);
    if ((urls.length === 0 || allExpired) && !this.videoRefreshedOnce) {
      this.videoRefreshedOnce = true;
      const refreshed = await this.onRefreshWork(work);
      if (refreshed && refreshed.assets.length > 0) {
        urls = this.buildCandidateVideoUrls(refreshed.assets[0]);
      }
    }
    this.videoCandidateUrls = urls;
    this.videoUrlIdx = 0;
    if (urls.length === 0) {
      return;
    }
    await this.launchVideoPlayer(work, '', urls[0]);
  }

  private async launchVideoPlayer(work: AwemeWork, localPath: string, remoteUrl: string): Promise<void> {
    this.releaseVideoPlayer();
    const seq = this.videoLoadSeq;
    const workId = work.awemeId;
    if (this.pendingVideoRelease !== null) {
      await this.pendingVideoRelease;
      if (this.disposed || seq !== this.videoLoadSeq || this.activeItem?.awemeId !== workId || !this.isActive) {
        return;
      }
    }

    try {
      const player = await media.createAVPlayer();
      if (this.disposed || seq !== this.videoLoadSeq || this.activeItem?.awemeId !== workId || !this.videoSurfaceId || !this.isActive) {
        void player.release();
        return;
      }
      this.videoPlayer = player;

      player.on('videoSizeChange', (w: number, h: number) => {
        if (seq === this.videoLoadSeq && w > 0 && h > 0) {
          this.videoNaturalW = w;
          this.videoNaturalH = h;
          try {
            player.videoScaleType = w > h
              ? media.VideoScaleType.VIDEO_SCALE_TYPE_FIT
              : media.VideoScaleType.VIDEO_SCALE_TYPE_FIT_CROP;
          } catch (_e) {}
        }
      });
      player.on('startRenderFrame', () => {
        if (seq === this.videoLoadSeq) {
          this.videoFirstFrame = true;
        }
      });
      player.on('error', (err) => {
        if (seq !== this.videoLoadSeq) {
          return;
        }
        hilog.warn(0x0000, 'TalentCard', 'video error code=%{public}d', err.code);
        void this.handleVideoError(work);
      });
      player.on('stateChange', (state: media.AVPlayerState) => {
        if (seq !== this.videoLoadSeq) {
          return;
        }
        if (state === 'initialized') {
          try {
            player.surfaceId = this.videoSurfaceId;
            void player.prepare();
          } catch (_e) {
            void this.handleVideoError(work);
          }
        } else if (state === 'prepared') {
          try {
            player.videoScaleType = this.videoNaturalW > this.videoNaturalH
              ? media.VideoScaleType.VIDEO_SCALE_TYPE_FIT
              : media.VideoScaleType.VIDEO_SCALE_TYPE_FIT_CROP;
          } catch (_e) {}
          player.loop = true;
          try {
            player.setVolume(this.muted ? 0.0 : 1.0);
          } catch (_e) {}
          if (this.isActive && !this.disposed) {
            void player.play();
          }
        }
      });

      if (localPath) {
        const file = fs.openSync(localPath, fs.OpenMode.READ_ONLY);
        this.videoFd = file.fd;
        player.url = `fd://${file.fd}`;
      } else {
        const headers: Record<string, string> = {
          'User-Agent': TALENT_VIDEO_UA,
          'Referer': 'https://www.douyin.com/',
        };
        const mediaSource = media.createMediaSourceWithUrl(remoteUrl, headers);
        const strategy: media.PlaybackStrategy = { preferredBufferDuration: 5 };
        await player.setMediaSource(mediaSource, strategy);
      }
    } catch (_e) {
      if (seq === this.videoLoadSeq) {
        await this.handleVideoError(work);
      }
    }
  }

  private async handleVideoError(work: AwemeWork): Promise<void> {
    if (this.activeItem?.awemeId !== work.awemeId || !this.isActive || this.disposed) {
      return;
    }
    this.videoUrlIdx += 1;
    if (this.videoUrlIdx < this.videoCandidateUrls.length) {
      await this.launchVideoPlayer(work, '', this.videoCandidateUrls[this.videoUrlIdx]);
      return;
    }
    if (!this.videoRefreshedOnce) {
      this.videoRefreshedOnce = true;
      const refreshed = await this.onRefreshWork(work);
      if (refreshed && refreshed.assets.length > 0 && this.activeItem?.awemeId === work.awemeId) {
        this.videoCandidateUrls = this.buildCandidateVideoUrls(refreshed.assets[0]);
        this.videoUrlIdx = 0;
        if (this.videoCandidateUrls.length > 0) {
          await this.launchVideoPlayer(refreshed, '', this.videoCandidateUrls[0]);
        }
      }
    }
  }

  private closeBgmFd(): void {
    if (this.bgmFd >= 0) {
      try {
        fs.closeSync(this.bgmFd);
      } catch (_e) {}
      this.bgmFd = -1;
    }
  }

  private releaseBgmPlayer(): void {
    this.bgmLoadSeq += 1;
    const p = this.bgmPlayer;
    this.bgmPlayer = null;
    if (p) {
      try {
        void p.release();
      } catch (_e) {}
    }
    this.closeBgmFd();
  }

  private async startBgmForWork(work: AwemeWork): Promise<void> {
    this.releaseBgmPlayer();
    if (!this.isActive || this.muted || this.disposed) {
      return;
    }
    this.onHydrateWork(work);
    let localPath = '';
    if (work.localMusicPath.length > 0) {
      try {
        if (fs.accessSync(work.localMusicPath)) {
          localPath = work.localMusicPath;
        }
      } catch (_e) {
        localPath = '';
      }
    }
    const remoteUrl = work.musicUrls.length > 0 ? work.musicUrls[0] : '';
    if (!localPath && !remoteUrl) {
      return;
    }

    const seq = this.bgmLoadSeq;
    const workId = work.awemeId;
    try {
      const player = await media.createAVPlayer();
      if (this.disposed || seq !== this.bgmLoadSeq || this.activeItem?.awemeId !== workId || !this.isActive || this.muted) {
        void player.release();
        return;
      }
      this.bgmPlayer = player;
      player.on('error', () => {});
      player.on('stateChange', (state: media.AVPlayerState) => {
        if (seq !== this.bgmLoadSeq) {
          return;
        }
        if (state === 'initialized') {
          try {
            void player.prepare();
          } catch (_e) {}
        } else if (state === 'prepared') {
          player.loop = true;
          try {
            player.setVolume(this.muted ? 0.0 : 1.0);
          } catch (_e) {}
          if (this.isActive && !this.muted && !this.disposed) {
            void player.play();
          }
        }
      });

      if (localPath) {
        const file = fs.openSync(localPath, fs.OpenMode.READ_ONLY);
        this.bgmFd = file.fd;
        player.url = `fd://${file.fd}`;
      } else {
        const headers: Record<string, string> = {
          'User-Agent': TALENT_VIDEO_UA,
          'Referer': 'https://www.douyin.com/',
        };
        const ms = media.createMediaSourceWithUrl(remoteUrl, headers);
        await player.setMediaSource(ms, { preferredBufferDuration: 4 });
      }
    } catch (_e) {}
  }

  private badgeText(w: AwemeWork): string {
    const cnt = Math.max(1, this.getTotalAssets(w));
    if (w.isLivePhoto) {
      return `实况 ${cnt}P`;
    }
    if (w.mediaType === 'gallery') {
      return `图文 ${cnt}P`;
    }
    return w.durationText ? `视频 ${w.durationText}` : '视频';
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

  build() {
    Column({ space: 10 }) {
      // 3-Slot Reactive GPU Stage + Native OpenGL ES 3.0 Ice-Water Shatter Overlay
      Stack({ alignContent: Alignment.Center }) {
        if (this.prevCover.length > 0) {
          TalentPeekCard({
            coverSrc: this.prevCover,
            cardW: this.cardWidthVp(),
            cardH: this.cardHeightVp(),
            side: -1,
            dragX: this.dragX,
          })
        }

        if (this.nextCover.length > 0) {
          TalentPeekCard({
            coverSrc: this.nextCover,
            cardW: this.cardWidthVp(),
            cardH: this.cardHeightVp(),
            side: 1,
            dragX: this.dragX,
          })
        }

        if (this.activeItem !== null) {
          TalentHeroCard({
            workId: this.activeItem.awemeId,
            title: this.activeItem.title,
            authorName: this.activeItem.authorName,
            coverSrc: gridCoverUrl(this.activeItem),
            isVideo: this.activeItem.mediaType === 'video',
            hasAudio: this.activeItem.mediaType === 'video' || this.hasWorkMusic(this.activeItem),
            favorited: this.activeItem.favorited,
            likeCount: this.activeItem.likeCount,
            commentCount: this.activeItem.commentCount,
            badgeLabel: this.badgeText(this.activeItem),
            savedCount: this.getSavedCount(this.activeItem),
            totalAssetCount: this.getTotalAssets(this.activeItem),
            downloaded: this.activeItem.downloaded,
            tagColors: this.workTagColors(this.activeItem),
            batchMode: this.batchMode,
            selected: this.selectedIds.indexOf(this.activeItem.awemeId) >= 0,
            isActive: this.isActive,
            cardW: this.cardWidthVp(),
            cardH: this.cardHeightVp(),
            dragX: this.dragX,
            enterOffsetX: this.enterOffsetX,
            enterScale: this.enterScale,
            enterOpacity: this.enterOpacity,
            sheenX: this.currentSheenX(),
            sheenOpacity: this.currentSheenOpacity(),
            muted: this.muted,
            videoFirstFrame: this.videoFirstFrame,
            videoNaturalW: this.videoNaturalW,
            videoNaturalH: this.videoNaturalH,
            videoController: this.videoSurfaceController,
            onTapCard: () => {
              if (this.activeItem) {
                this.onTapWork(this.activeItem);
              }
            },
            onToggleFavorite: () => {
              if (this.activeItem) {
                this.onToggleFavorite(this.activeItem);
              }
            },
            onToggleMute: () => {
              this.toggleMute();
            },
            onShareWork: (ctx: common.UIAbilityContext) => {
              if (this.activeItem) {
                this.onShareWork(ctx, this.activeItem);
              }
            },
            onJumpToRoam: () => {
              if (this.activeItem) {
                this.onJumpToRoam(this.activeItem);
              }
            },
            onOpenAuthor: () => {
              if (this.activeItem) {
                this.onOpenAuthor(this.activeItem);
              }
            },
            onFilterAuthor: () => {
              if (this.activeItem) {
                this.onFilterAuthor(this.activeItem);
              }
            },
            onOpenComments: () => {
              if (this.activeItem) {
                this.onOpenComments(this.activeItem);
              }
            },
            onOpenTag: () => {
              if (this.activeItem) {
                this.onOpenTagForWork(this.activeItem);
              }
            },
            onCopyLink: () => {
              if (this.activeItem) {
                this.onCopyLink(this.activeItem);
              }
            },
            onDownloadWork: () => {
              if (this.activeItem) {
                this.onDownloadWork(this.activeItem);
              }
            },
            onRemoveWork: () => {
              if (this.activeItem) {
                this.onRemoveWork(this.activeItem);
              }
            },
          })
        }

        // Transparent Hardware GLES 3.0 Ice-Water Shatter & Flow Layer (0% CPU when idle!)
        XComponent({
          id: 'glint_ice_shatter_surface',
          type: XComponentType.TEXTURE,
          controller: this.shatterController,
        })
          .width('100%')
          .height('100%')
          .backgroundColor(Color.Transparent)
          .hitTestBehavior(HitTestMode.None)
      }
      .width('100%')
      .layoutWeight(1)
      .clip(false)
      .onAreaChange((_oldA: Area, newA: Area) => {
        const nw = Number(newA.width);
        const nh = Number(newA.height);
        if (nw > 120 && nh > 180) {
          this.stageW = nw;
          this.stageH = nh;
        }
      })
      .parallelGesture(
        PanGesture({ fingers: 1, direction: PanDirection.Horizontal, distance: 6 })
          .onActionStart(() => {
            this.isDragging = true;
            if (this.activeItem && this.cachedSnapWorkId !== this.activeItem.awemeId) {
              void this.captureHeroCardSnapshot(this.activeItem.awemeId);
            }
          })
          .onActionUpdate((ev: GestureEvent) => {
            if (!this.isDragging) {
              return;
            }
            const rawX = ev.offsetX;
            const atStart = this.currentIndex === 0 && rawX > 0;
            const atEnd = this.currentIndex >= this.deckWorks.length - 1 && rawX < 0;
            this.dragX = (atStart || atEnd) ? rawX * 0.28 : rawX;
          })
          .onActionEnd((ev: GestureEvent) => {
            if (!this.isDragging) {
              return;
            }
            const vx = ev.velocityX;
            const dx = this.dragX;
            const threshold = Math.min(82, this.cardWidthVp() * 0.24);
            if ((dx < -threshold || vx < -520) && this.currentIndex < this.deckWorks.length - 1) {
              this.commitCardTransition(1, dx);
            } else if ((dx > threshold || vx > 520) && this.currentIndex > 0) {
              this.commitCardTransition(-1, dx);
            } else {
              this.snapBackDrag();
            }
          })
          .onActionCancel(() => {
            this.snapBackDrag();
          })
      )

      // Clean 3-Part Deck Navigator Row ([<] [★ 1 / N] [>]) — ZERO overlap with right-hand Paste capsule!
      if (this.deckWorks.length > 0) {
        Row({ space: 10 }) {
          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.chevron_left'))
              .fontSize(13)
              .fontColor([getVisualSurface(this.galleryThemeId, this.isDarkMode).headerInk])
          }
          .width(34)
          .height(34)
          .backgroundColor(getVisualSurface(this.galleryThemeId, this.isDarkMode).headerPillBg)
          .border({
            width: 0.75,
            color: getVisualSurface(this.galleryThemeId, this.isDarkMode).headerPillBorder,
          })
          .opacity(this.currentIndex > 0 ? 1.0 : 0.35)
          .enabled(this.currentIndex > 0)
          .onClick(() => {
            void this.stepCardWithButton(-1);
          })

          Row({ space: 4 }) {
            SymbolGlyph($r('sys.symbol.star_fill'))
              .fontSize(9.5)
              .fontColor([this.foil().sparkle])

            GlassReelCounter({
              value: this.currentIndex + 1,
              fontSizeVp: 13.5,
              textColor: getVisualSurface(this.galleryThemeId, this.isDarkMode).headerInk,
              animateOnMount: false,
            })

            Text(`/ ${this.deckWorks.length}`)
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(getVisualSurface(this.galleryThemeId, this.isDarkMode).headerInkSub)
          }
          .height(34)
          .padding({ left: 11, right: 11 })
          .backgroundColor(getVisualSurface(this.galleryThemeId, this.isDarkMode).headerPillBg)
          .border({
            width: 0.8,
            color: getVisualSurface(this.galleryThemeId, this.isDarkMode).headerPillBorder,
          })
          .borderRadius(17)

          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.chevron_right'))
              .fontSize(13)
              .fontColor([getVisualSurface(this.galleryThemeId, this.isDarkMode).headerInk])
          }
          .width(34)
          .height(34)
          .backgroundColor(getVisualSurface(this.galleryThemeId, this.isDarkMode).headerPillBg)
          .border({
            width: 0.75,
            color: getVisualSurface(this.galleryThemeId, this.isDarkMode).headerPillBorder,
          })
          .opacity(this.currentIndex < this.deckWorks.length - 1 ? 1.0 : 0.35)
          .enabled(this.currentIndex < this.deckWorks.length - 1)
          .onClick(() => {
            void this.stepCardWithButton(1);
          })
        }
        .width('100%')
        .justifyContent(this.hidePasteCapsule ? FlexAlign.Center : FlexAlign.Start)
        .alignItems(VerticalAlign.Center)
        .padding({
          left: 16,
          right: this.hidePasteCapsule ? 16 : 162,
          bottom: (this.bottomSafeHeight > 0 ? this.bottomSafeHeight : 16) + 81,
        })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Color.Transparent)
  }
}
