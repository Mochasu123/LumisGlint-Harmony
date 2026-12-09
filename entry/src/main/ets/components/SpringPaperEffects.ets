import {
  GalleryAmbientPalette,
  activeCardPressCurve,
  activeCardReleaseCurve,
  getAmbientPalette,
} from '../utils/ThemeAndSpring';

/**
 * Static native Gallery Ambient Light backdrop supporting all curated light palettes
 * (棉纸暖白 / 雾霭青瓷 / 晚樱柔粉 / 暮林松影 / 月光石板).
 * Rendered via native GPU gradients with 0% idle CPU/battery overhead.
 */
@Component
export struct PaperAmbientBackdrop {
  @StorageProp('galleryThemeId') galleryThemeId: string = 'paper';
  @State private glowRadius: number = 340;

  private palette(): GalleryAmbientPalette {
    return getAmbientPalette(this.galleryThemeId);
  }

  build() {
    Stack() {
      // Base vertical paper/mineral tone
      Column()
        .width('100%')
        .height('100%')
        .linearGradient({
          direction: GradientDirection.Bottom,
          colors: [
            [this.palette().bgTop, 0.0],
            [this.palette().bgBase, 0.52],
            [this.palette().bgBottom, 1.0],
          ],
        })

      // Top-left diffused window light bloom
      Column()
        .width('100%')
        .height('100%')
        .radialGradient({
          center: ['14%', '11%'],
          radius: Math.round(this.glowRadius * 1.05),
          colors: [
            [this.palette().glowA, 0.0],
            [this.palette().glowAMid, 0.44],
            ['rgba(255, 255, 255, 0.0)', 1.0],
          ],
        })

      // Bottom-right secondary counter-balance ambient bloom
      Column()
        .width('100%')
        .height('100%')
        .radialGradient({
          center: ['88%', '76%'],
          radius: Math.round(this.glowRadius * 1.02),
          colors: [
            [this.palette().glowB, 0.0],
            [this.palette().glowBMid, 0.46],
            ['rgba(255, 255, 255, 0.0)', 1.0],
          ],
        })

      // Upper-right subtle highlight sheen
      Column()
        .width('100%')
        .height('100%')
        .radialGradient({
          center: ['90%', '26%'],
          radius: Math.round(this.glowRadius * 0.72),
          colors: [
            [this.palette().glowC, 0.0],
            ['rgba(255, 255, 255, 0.0)', 1.0],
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
 * Spring 3D touch container for gallery cards:
 * - Respects user's MotionSpringStyle ('bouncy' underdamped rebound vs 'linear' crisp critically-damped settle).
 * - Scroll guard: releases cleanly if finger drifts > 14vp so Grid/Swiper scrolling never sticks.
 */
@Component
export struct SpringTouchCard {
  @StorageProp('motionStyle') motionStyle: string = 'bouncy';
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

    this.getUIContext().animateTo({ curve: activeCardPressCurve(this.motionStyle) }, () => {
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
    this.getUIContext().animateTo({ curve: activeCardReleaseCurve(this.motionStyle) }, () => {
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
