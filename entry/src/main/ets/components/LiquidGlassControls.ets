import {
  activeLensGlideCurve,
  themeBorderColor,
  themeCardBg,
  themeTextPrimary,
  themeTextSecondary,
} from '../utils/ThemeAndSpring';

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
  // Subtle counter-parallax makes pages feel layered in 3D space instead of glued flat slabs
  m.parallaxX = -position * 14;
  return m;
}

/**
 * Liquid Glass Traveling Lens Segmented Control (inspired by Liquid Glass UI's "Travel" lens,
 * powered 100% natively by HarmonyOS API 26 `ImmersiveMaterial` + 120Hz RenderService springs).
 *
 * `continuousIndex` accepts fractional values during finger swipe (`index - offset / width`)
 * so the luminous glass lens glides smoothly in real time under the user's thumb and stretches
 * slightly mid-flight.
 */
@Component
export struct LiquidGlassSegmentBar {
  @StorageProp('isDarkMode') isDarkMode: boolean = false;
  @StorageProp('paperThemeActive') paperTheme: boolean = false;
  @StorageProp('galleryThemeId') galleryThemeId: string = 'sky';
  @StorageProp('motionStyle') motionStyle: string = 'bouncy';

  @Prop labels: string[] = [];
  @Prop counts: number[] = [];
  @Prop activeIndex: number = 0;
  @Prop continuousIndex: number = 0;
  @Prop darkOverlay: boolean = false;
  @Prop barHeight: number = 36;

  @State private trackWidth: number = 0;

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

  private lensOffsetX(): number {
    return 3 + this.clampedProgress() * this.slotWidth();
  }

  private lensStretchX(): number {
    const prog = this.clampedProgress();
    const frac = Math.abs(prog - Math.round(prog));
    // Subtle liquid droplet stretch at mid-travel (peaks at frac=0.5 -> +7% width)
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
      // Sliding Luminous Glass Lens (high contrast across Light / Paper / Dark / DarkOverlay)
      if (this.slotWidth() > 0) {
        Column()
          .width(this.slotWidth())
          .height(this.barHeight - 6)
          .borderRadius((this.barHeight - 6) / 2)
          .backgroundColor(
            this.darkOverlay
              ? 'rgba(255,255,255,0.22)'
              : (this.isDarkMode
                ? '#2E303A'
                : (this.paperTheme ? '#FFFDF9' : '#FFFFFF'))
          )
          .border({
            width: 0.6,
            color: this.darkOverlay
              ? 'rgba(255,255,255,0.28)'
              : (this.isDarkMode ? 'rgba(255,255,255,0.14)' : 'rgba(15,23,42,0.06)'),
          })
          .shadow({
            radius: this.darkOverlay ? 6 : 8,
            color: this.darkOverlay
              ? 'rgba(0,0,0,0.28)'
              : (this.isDarkMode ? 'rgba(0,0,0,0.42)' : 'rgba(15,23,42,0.10)'),
            offsetY: 2,
          })
          .translate({ x: this.lensOffsetX() })
          .scale({ x: this.lensStretchX(), y: 1.0 })
          .animation({ curve: activeLensGlideCurve(this.motionStyle) })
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
                    ? (this.isDarkMode ? Color.White : $r('app.color.accent'))
                    : (this.isDarkMode ? '#A1A1AA' : themeTextSecondary(this.paperTheme)))
              )
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .layoutWeight(1)
          .height(this.barHeight)
          .justifyContent(FlexAlign.Center)
          .alignItems(VerticalAlign.Center)
          .onClick(() => {
            this.onSelect(idx);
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
        : (this.isDarkMode
          ? 'rgba(255,255,255,0.08)'
          : (this.paperTheme ? 'rgba(138,108,74,0.09)' : 'rgba(15,23,42,0.06)'))
    )
    .border({
      width: this.darkOverlay ? 0.5 : (this.paperTheme ? 0.6 : 0),
      color: this.darkOverlay ? 'rgba(255,255,255,0.14)' : themeBorderColor(this.paperTheme),
    })
    .onAreaChange((_oldA: Area, newA: Area) => {
      const w = Number(newA.width);
      if (w > 20) {
        this.trackWidth = w;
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
 * Visual theme card thumbnail used inside Settings -> Appearance.
 */
@Component
export struct ThemeStyleCard {
  @Prop title: string = '';
  @Prop subtitle: string = '';
  @Prop selected: boolean = false;
  @Prop bgTop: string = '#FFFFFF';
  @Prop bgBottom: string = '#F1F3F5';
  @Prop accentDotA: string = '#0A59F7';
  @Prop accentDotB: string = '#93C5FD';
  @Prop paperTheme: boolean = false;

  onPick: () => void = () => {};

  build() {
    Column({ space: 6 }) {
      Stack({ alignContent: Alignment.BottomEnd }) {
        Column()
          .width('100%')
          .height(52)
          .borderRadius(10)
          .linearGradient({
            direction: GradientDirection.RightBottom,
            colors: [[this.bgTop, 0.0], [this.bgBottom, 1.0]],
          })
          .border({
            width: this.selected ? 1.5 : 0.75,
            color: this.selected ? $r('app.color.accent') : themeBorderColor(this.paperTheme),
          })

        Row({ space: 4 }) {
          Circle().width(10).height(10).fill(this.accentDotA)
          Circle().width(10).height(10).fill(this.accentDotB)
        }
        .margin(6)
      }
      .width('100%')

      Row({ space: 4 }) {
        Text(this.title)
          .fontSize(12)
          .fontWeight(this.selected ? FontWeight.Bold : FontWeight.Medium)
          .fontColor(this.selected ? $r('app.color.accent') : themeTextPrimary(this.paperTheme))
          .maxLines(1)
          .layoutWeight(1)
        if (this.selected) {
          SymbolGlyph($r('sys.symbol.checkmark_circle_fill'))
            .fontSize(14)
            .fontColor([$r('app.color.accent')])
        }
      }
      .width('100%')

      Text(this.subtitle)
        .fontSize(10)
        .fontColor(themeTextSecondary(this.paperTheme))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
    }
    .layoutWeight(1)
    .padding(8)
    .borderRadius(14)
    .backgroundColor(this.selected ? $r('app.color.accent_soft') : themeCardBg(this.paperTheme))
    .border({
      width: this.selected ? 1.2 : (this.paperTheme ? 0.75 : 0.5),
      color: this.selected ? $r('app.color.accent') : themeBorderColor(this.paperTheme),
    })
    .onClick(() => {
      this.onPick();
    })
  }
}
