import { HapticHelper } from '../utils/HapticHelper';
import {
  activeLensGlideCurve,
  getVisualSurface,
  themeAccentColor,
  themeAccentSoftBg,
  themeCardRim,
  themeCardSurface,
} from '../utils/ThemeAndSpring';
import { LivingShaderBackdrop } from './LivingShaderBackdrop';

/**
 * Computes smooth depth-parallax transforms for a horizontal Swiper page at normalized offset `pos`
 * (where `pos === 0` is centered, `-1` is fully left, `+1` is fully right).
 */
export class SwiperPageMotion {
  scale: number = 1.0;
  opacity: number = 1.0;
  parallaxX: number = 0;
}

export function computeDepthMotion(position: number): SwiperPageMotion {
  const m = new SwiperPageMotion();
  const absP = Math.min(1.0, Math.abs(position));
  m.scale = 1.0 - 0.042 * absP;
  m.opacity = 1.0 - 0.38 * absP;
  m.parallaxX = -position * 14;
  return m;
}

/**
 * Liquid Glass Traveling Lens Segmented Control:
 * - Zero-flash initial placement via onAreaChange snapping before first animation
 * - Underdamped spring lens glide with mid-flight liquid stretch (+7%)
 * - Optical lens text refraction (active label gently magnifies 1.05x)
 * - Linear-motor tick haptic on tap
 */
@Component
export struct LiquidGlassSegmentBar {
  @StorageProp('isDarkMode') isDarkMode: boolean = false;
  @StorageProp('paperThemeActive') paperTheme: boolean = false;
  @StorageProp('galleryThemeId') galleryThemeId: string = 'sky';
  @StorageProp('motionStyle') motionStyle: string = 'bouncy';
  @StorageProp('translucentCards') translucentCards: boolean = false;

  @Prop labels: string[] = [];
  @Prop counts: number[] = [];
  @Prop @Watch('onTargetChanged') activeIndex: number = 0;
  @Prop @Watch('onContinuousChanged') continuousIndex: number = 0;
  @Prop darkOverlay: boolean = false;
  @Prop barHeight: number = 36;

  @State private trackWidth: number = 0;
  @State private lensX: number = 3;
  @State private lensReady: boolean = false;

  onSelect: (index: number) => void = (_i: number) => {};

  private clampedProgress(): number {
    const maxIdx = Math.max(0, this.labels.length - 1);
    if (this.continuousIndex >= 0 && this.continuousIndex <= maxIdx) {
      return this.continuousIndex;
    }
    return Math.max(0, Math.min(maxIdx, this.activeIndex));
  }

  private slotWidth(): number {
    if (this.labels.length === 0 || this.trackWidth <= 8) {
      return 0;
    }
    return (this.trackWidth - 6) / this.labels.length;
  }

  private computeOffsetFor(prog: number): number {
    return 3 + prog * this.slotWidth();
  }

  onTargetChanged(): void {
    if (!this.lensReady) {
      return;
    }
    const dest = this.computeOffsetFor(this.clampedProgress());
    try {
      this.getUIContext().animateTo({ curve: activeLensGlideCurve(this.motionStyle) }, () => {
        this.lensX = dest;
      });
    } catch (_e) {
      this.lensX = dest;
    }
  }

  onContinuousChanged(): void {
    if (!this.lensReady) {
      return;
    }
    const prog = this.clampedProgress();
    const frac = Math.abs(prog - Math.round(prog));
    const dest = this.computeOffsetFor(prog);
    if (frac > 0.01) {
      // Live finger drag follows thumb directly without lag
      this.lensX = dest;
    } else {
      try {
        this.getUIContext().animateTo({ curve: activeLensGlideCurve(this.motionStyle) }, () => {
          this.lensX = dest;
        });
      } catch (_e) {
        this.lensX = dest;
      }
    }
  }

  private lensStretchX(): number {
    const prog = this.clampedProgress();
    const frac = Math.abs(prog - Math.round(prog));
    return 1.0 + Math.sin(frac * Math.PI) * 0.07;
  }

  private labelText(idx: number): string {
    const base = this.labels[idx] || '';
    if (idx < this.counts.length && this.counts[idx] > 0) {
      return `${base} ${this.counts[idx]}`;
    }
    return base;
  }

  build() {
    Stack({ alignContent: Alignment.Start }) {
      // Sliding Luminous Glass Lens (snaps cleanly on mount, springs smoothly on switch)
      if (this.slotWidth() > 0) {
        Column()
          .width(this.slotWidth())
          .height(this.barHeight - 6)
          .borderRadius((this.barHeight - 6) / 2)
          .backgroundColor(
            this.darkOverlay
              ? 'rgba(255,255,255,0.22)'
              : (this.isDarkMode
                ? '#2E3444'
                : getVisualSurface(this.galleryThemeId, this.isDarkMode).bgCardSolid)
          )
          .border({
            width: 0.7,
            color: this.darkOverlay
              ? 'rgba(255,255,255,0.28)'
              : (this.isDarkMode ? 'rgba(255,255,255,0.16)' : themeCardRim(this.galleryThemeId, false, this.translucentCards)),
          })
          .shadow({
            radius: this.darkOverlay ? 6 : 8,
            color: this.darkOverlay
              ? 'rgba(0,0,0,0.28)'
              : (this.isDarkMode ? 'rgba(0,0,0,0.42)' : 'rgba(15,23,42,0.10)'),
            offsetY: 2,
          })
          .translate({ x: this.lensX })
          .scale({ x: this.lensStretchX(), y: 1.0 })
      }

      Row() {
        ForEach(this.labels, (_lbl: string, idx: number) => {
          Row() {
            Text(this.labelText(idx))
              .fontSize(12.5)
              .fontWeight(this.activeIndex === idx ? FontWeight.Bold : FontWeight.Normal)
              .fontColor(
                this.darkOverlay
                  ? (this.activeIndex === idx ? Color.White : 'rgba(255,255,255,0.68)')
                  : (this.activeIndex === idx
                    ? (this.isDarkMode ? Color.White : themeAccentColor(this.galleryThemeId, this.isDarkMode))
                    : getVisualSurface(this.galleryThemeId, this.isDarkMode).textSecondary)
              )
              .scale({
                x: this.activeIndex === idx ? 1.05 : 1.0,
                y: this.activeIndex === idx ? 1.05 : 1.0,
              })
              .animation({ curve: activeLensGlideCurve(this.motionStyle) })
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .layoutWeight(1)
          .height(this.barHeight)
          .justifyContent(FlexAlign.Center)
          .alignItems(VerticalAlign.Center)
          .onClick(() => {
            if (idx !== this.activeIndex) {
              HapticHelper.tick();
              this.onSelect(idx);
            }
          })
        }, (_lbl: string, idx: number) => `lgseg_${idx}_${this.labels.length}`)
      }
      .width('100%')
      .height(this.barHeight)
    }
    .width('100%')
    .height(this.barHeight)
    .borderRadius(this.barHeight / 2)
    .backgroundColor(
      this.darkOverlay
        ? 'rgba(255,255,255,0.10)'
        : (this.translucentCards
          ? getVisualSurface(this.galleryThemeId, this.isDarkMode).pillBgGlass
          : getVisualSurface(this.galleryThemeId, this.isDarkMode).pillBg)
    )
    .border({
      width: this.darkOverlay ? 0.5 : (this.translucentCards ? 0.75 : 0.5),
      color: this.darkOverlay
        ? 'rgba(255,255,255,0.14)'
        : themeCardRim(this.galleryThemeId, this.isDarkMode, this.translucentCards),
    })
    .onAreaChange((_oldA: Area, newA: Area) => {
      const w = Number(newA.width);
      if (w > 20 && Math.abs(w - this.trackWidth) > 1) {
        this.trackWidth = w;
        // Direct non-animated snap prevents initial fly-in flicker from x=0!
        this.lensX = this.computeOffsetFor(this.clampedProgress());
        this.lensReady = true;
      }
    })
  }
}

/**
 * Compact reusable icon badge for Settings rows (iOS / HarmonyOS flagship grouped style).
 */
@Component
export struct SettingsIconBadge {
  @Prop symbolRes: Resource = $r('sys.symbol.gearshape');
  @Prop tintHex: string = '#0A59F7';

  build() {
    Column() {
      SymbolGlyph(this.symbolRes)
        .fontSize(15)
        .fontColor([Color.White])
    }
    .width(28)
    .height(28)
    .borderRadius(8)
    .backgroundColor(this.tintHex)
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .flexShrink(0)
  }
}

/**
 * Live 60fps OpenGL ES 3.0 Shader Theme Preview Card used inside Settings -> 外观与光影.
 * Runs concurrently via eglSwapInterval(0) and pauses cleanly when Settings tab is inactive.
 */
@Component
export struct ThemeStyleCard {
  @StorageProp('isDarkMode') isDarkMode: boolean = false;
  @StorageProp('galleryThemeId') activeThemeId: string = 'sky';
  @StorageProp('translucentCards') translucentCards: boolean = false;

  @Prop themeId: string = 'sky';
  @Prop title: string = '';
  @Prop subtitle: string = '';
  @Prop selected: boolean = false;
  @Prop accentDotA: string = '#0A59F7';
  @Prop accentDotB: string = '#60A5FA';
  @Prop accentDotC: string = '#DBEAFE';
  @Prop phaseOffset: number = 0.5;
  @Prop paused: boolean = false;

  onPick: () => void = () => {};

  build() {
    Column() {
      // Live 60fps Native OpenGL ES 3.0 Procedural Shader Thumbnail
      Stack({ alignContent: Alignment.TopEnd }) {
        Column() {
          LivingShaderBackdrop({
            themeId: this.themeId,
            isDark: this.isDarkMode,
            variant: 'preview',
            paused: this.paused,
            phaseOffset: this.phaseOffset,
          })
        }
        .width('100%')
        .height(62)

        if (this.selected) {
          Row() {
            SymbolGlyph($r('sys.symbol.checkmark'))
              .fontSize(10.5)
              .fontColor([Color.White])
          }
          .width(20)
          .height(20)
          .borderRadius(10)
          .justifyContent(FlexAlign.Center)
          .backgroundColor(themeAccentColor(this.themeId, this.isDarkMode))
          .border({ width: 1.5, color: Color.White })
          .margin({ top: 6, right: 6 })
        }
      }
      .width('100%')
      .height(62)
      .clip(true)
      .borderRadius({ topLeft: 13, topRight: 13 })

      Column({ space: 3 }) {
        Row({ space: 5 }) {
          Text(this.title)
            .fontSize(12.5)
            .fontWeight(this.selected ? FontWeight.Bold : FontWeight.Medium)
            .fontColor(
              this.selected
                ? themeAccentColor(this.activeThemeId, this.isDarkMode)
                : getVisualSurface(this.activeThemeId, this.isDarkMode).textPrimary
            )
            .maxLines(1)
            .layoutWeight(1)

          Row({ space: 3 }) {
            Circle().width(6.5).height(6.5).fill(this.accentDotA)
            Circle().width(6.5).height(6.5).fill(this.accentDotB)
            Circle().width(6.5).height(6.5).fill(this.accentDotC)
          }
        }
        .width('100%')

        Text(this.subtitle)
          .fontSize(10)
          .fontColor(getVisualSurface(this.activeThemeId, this.isDarkMode).textSecondary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
      }
      .width('100%')
      .padding({ left: 9, right: 9, top: 7, bottom: 8 })
      .backgroundColor(
        this.selected
          ? themeAccentSoftBg(this.activeThemeId, this.isDarkMode)
          : themeCardSurface(this.activeThemeId, this.isDarkMode, this.translucentCards)
      )
      .borderRadius({ bottomLeft: 13, bottomRight: 13 })
    }
    .layoutWeight(1)
    .borderRadius(14)
    .clip(true)
    .border({
      width: this.selected ? 1.8 : 0.85,
      color: this.selected
        ? themeAccentColor(this.activeThemeId, this.isDarkMode)
        : themeCardRim(this.activeThemeId, this.isDarkMode, this.translucentCards),
    })
    .shadow({
      radius: this.selected ? 10 : 4,
      color: getVisualSurface(this.activeThemeId, this.isDarkMode).shadow,
      offsetY: 2,
    })
    .onClick(() => {
      HapticHelper.light();
      this.onPick();
    })
  }
}
