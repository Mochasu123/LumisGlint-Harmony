import {
  PAPER_BG_BASE,
  PAPER_BG_BOTTOM,
  PAPER_BG_TOP,
  SPRING_CARD_PRESS,
  SPRING_CARD_RELEASE,
} from '../utils/ThemeAndSpring';

/**
 * Static native "棉纸暖白 (Paper)" ambient backdrop:
 * Cotton-rag ivory base (#F7F2E8) + top-left apricot diffused light (#F0D1B4)
 * + bottom-right misty celadon glow (#CDDEDC) + soft warm sand bloom (#E4D5C0).
 * Rendered via native GPU gradients with 0% idle CPU/battery overhead.
 */
@Component
export struct PaperAmbientBackdrop {
  @State private glowRadius: number = 340;

  build() {
    Stack() {
      // Base cotton-rag paper vertical tone
      Column()
        .width('100%')
        .height('100%')
        .linearGradient({
          direction: GradientDirection.Bottom,
          colors: [
            [PAPER_BG_TOP, 0.0],
            [PAPER_BG_BASE, 0.52],
            [PAPER_BG_BOTTOM, 1.0],
          ],
        })

      // Top-left warm apricot diffused window light (#F0D1B4)
      Column()
        .width('100%')
        .height('100%')
        .radialGradient({
          center: ['14%', '11%'],
          radius: Math.round(this.glowRadius * 1.05),
          colors: [
            ['rgba(240, 209, 180, 0.54)', 0.0],
            ['rgba(240, 209, 180, 0.22)', 0.44],
            ['rgba(240, 209, 180, 0.0)', 1.0],
          ],
        })

      // Bottom-right misty celadon-teal ambient balance (#CDDEDC)
      Column()
        .width('100%')
        .height('100%')
        .radialGradient({
          center: ['88%', '76%'],
          radius: Math.round(this.glowRadius * 1.02),
          colors: [
            ['rgba(205, 222, 220, 0.58)', 0.0],
            ['rgba(205, 222, 220, 0.22)', 0.46],
            ['rgba(205, 222, 220, 0.0)', 1.0],
          ],
        })

      // Upper-right subtle warm linen highlight (#E4D5C0)
      Column()
        .width('100%')
        .height('100%')
        .radialGradient({
          center: ['90%', '26%'],
          radius: Math.round(this.glowRadius * 0.72),
          colors: [
            ['rgba(228, 213, 192, 0.34)', 0.0],
            ['rgba(228, 213, 192, 0.0)', 1.0],
          ],
        })
    }
    .width('100%')
    .height('100%')
    .hitTestBehavior(HitTestMode.None)
    .onAreaChange((_oldArea: Area, newArea: Area) => {
      const nw = Number(newArea.width);
      if (nw > 120) {
        this.glowRadius = Math.max(260, Math.round(nw * 0.92));
      }
    })
  }
}

/**
 * Underdamped 3D spring touch container for gallery cards:
 * - Press: responsive tactile dip + subtle 3D micro-tilt toward thumb (perspective 900).
 * - Scroll guard: releases cleanly if finger drifts > 14vp so Grid/Swiper scrolling never sticks.
 * - Release: native 120Hz underdamped spring rebound (slight elastic overshoot + smooth settle).
 * - Rest: 0% CPU/GPU idle usage, zero competing clickEffect/CSS transitions.
 */
@Component
export struct SpringTouchCard {
  @BuilderParam content: () => void = this.defaultContent;

  @State private cardScale: number = 1.0;
  @State private liftY: number = 0;
  @State private tiltAxisX: number = 1;
  @State private tiltAxisY: number = 0;
  @State private tiltAngle: number = 0;

  private cardW: number = 160;
  private cardH: number = 220;
  private downX: number = 0;
  private downY: number = 0;
  private pressed: boolean = false;

  @Builder
  defaultContent() {
  }

  private applyPressAt(localX: number, localY: number): void {
    const w = Math.max(40, this.cardW);
    const h = Math.max(40, this.cardH);
    const nx = Math.max(-0.5, Math.min(0.5, localX / w - 0.5));
    const ny = Math.max(-0.5, Math.min(0.5, localY / h - 0.5));
    const rx = -ny * 5.0;
    const ry = nx * 5.8;
    const mag = Math.sqrt(rx * rx + ry * ry);

    this.getUIContext().animateTo({ curve: SPRING_CARD_PRESS }, () => {
      this.cardScale = 0.958;
      this.liftY = 2.5;
      if (mag > 0.12) {
        this.tiltAxisX = rx / mag;
        this.tiltAxisY = ry / mag;
        this.tiltAngle = mag;
      } else {
        this.tiltAngle = 0;
      }
    });
  }

  private releaseSpring(): void {
    if (!this.pressed) {
      return;
    }
    this.pressed = false;
    this.getUIContext().animateTo({ curve: SPRING_CARD_RELEASE }, () => {
      this.cardScale = 1.0;
      this.liftY = 0;
      this.tiltAngle = 0;
    });
  }

  build() {
    Column() {
      this.content()
    }
    .width('100%')
    .scale({ x: this.cardScale, y: this.cardScale })
    .translate({ y: this.liftY })
    .rotate({
      x: this.tiltAxisX,
      y: this.tiltAxisY,
      z: 0,
      angle: this.tiltAngle,
      perspective: 900,
    })
    .onAreaChange((_oldArea: Area, newArea: Area) => {
      const nw = Number(newArea.width);
      const nh = Number(newArea.height);
      if (nw > 20 && nh > 20) {
        this.cardW = nw;
        this.cardH = nh;
      }
    })
    .onTouch((event: TouchEvent) => {
      if (!event.touches || event.touches.length === 0) {
        if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
          this.releaseSpring();
        }
        return;
      }
      const pt = event.touches[0];
      if (event.type === TouchType.Down) {
        this.pressed = true;
        this.downX = pt.x;
        this.downY = pt.y;
        this.applyPressAt(pt.x, pt.y);
      } else if (event.type === TouchType.Move) {
        if (!this.pressed) {
          return;
        }
        const dx = pt.x - this.downX;
        const dy = pt.y - this.downY;
        if (dx * dx + dy * dy > 196) {
          // Finger began scrolling or swiping: immediately spring back cleanly
          this.releaseSpring();
        }
      } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.releaseSpring();
      }
    })
  }
}
