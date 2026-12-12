import { curves } from '@kit.ArkUI';
import { ToastKind } from '../model/DouyinModels';
import { HapticHelper } from '../utils/HapticHelper';
import {
  getVisualSurface,
  themeCardRim,
  themeCardSurface,
} from '../utils/ThemeAndSpring';

/**
 * =========================================================================
 * 1. GlassToastBus & GlassToasterOverlay (Hardware Frosted Spring Toast + 4s Undo)
 * =========================================================================
 */
export class GlassToastBus {
  private static listener: ((
    kind: ToastKind,
    msg: string,
    actionLabel: string,
    onAction: (() => void) | null
  ) => void) | null = null;

  static bind(
    fn: (kind: ToastKind, msg: string, actionLabel: string, onAction: (() => void) | null) => void
  ): void {
    GlassToastBus.listener = fn;
  }

  static show(kind: ToastKind, msg: string): void {
    if (GlassToastBus.listener !== null) {
      GlassToastBus.listener(kind, msg, '', null);
    }
  }

  static showWithAction(
    kind: ToastKind,
    msg: string,
    actionLabel: string,
    onAction: () => void
  ): void {
    if (GlassToastBus.listener !== null) {
      GlassToastBus.listener(kind, msg, actionLabel, onAction);
    }
  }
}

@Component
export struct GlassToasterOverlay {
  @StorageProp('topSafeHeight') topSafeHeight: number = 38;
  @StorageProp('isDarkMode') isDarkMode: boolean = false;
  @StorageProp('galleryThemeId') galleryThemeId: string = 'sky';

  @Prop @Watch('onTriggerChanged') triggerSeq: number = 0;
  @Prop message: string = '';
  @Prop kind: ToastKind = 'info';
  @Prop actionLabel: string = '';
  @Prop forceDarkSurface: boolean = false;

  onActionTap: () => void = () => {};

  @State visible: boolean = false;
  @State offsetY: number = -52;
  @State scaleVal: number = 0.86;
  @State alphaVal: number = 0;

  private hideTimer: number = -1;

  aboutToDisappear(): void {
    this.clearHideTimer();
  }

  private clearHideTimer(): void {
    if (this.hideTimer !== -1) {
      clearTimeout(this.hideTimer);
      this.hideTimer = -1;
    }
  }

  onTriggerChanged(): void {
    if (this.triggerSeq <= 0 || this.message.length === 0) {
      return;
    }
    this.clearHideTimer();
    this.visible = true;
    this.offsetY = -46;
    this.scaleVal = 0.86;
    this.alphaVal = 0;

    try {
      this.getUIContext().animateTo({ curve: curves.interpolatingSpring(6, 1, 235, 16) }, () => {
        this.offsetY = 0;
        this.scaleVal = 1.0;
        this.alphaVal = 1.0;
      });
    } catch (_e) {
      this.offsetY = 0;
      this.scaleVal = 1.0;
      this.alphaVal = 1.0;
    }

    const stayMs = this.actionLabel.length > 0 ? 4200 : 2200;
    this.hideTimer = setTimeout(() => {
      this.dismiss();
    }, stayMs);
  }

  private dismiss(): void {
    this.clearHideTimer();
    try {
      this.getUIContext().animateTo({
        duration: 210,
        curve: Curve.EaseIn,
        onFinish: () => {
          this.visible = false;
        },
      }, () => {
        this.offsetY = -34;
        this.scaleVal = 0.90;
        this.alphaVal = 0;
      });
    } catch (_e) {
      this.visible = false;
    }
  }

  private useDarkStyle(): boolean {
    return this.isDarkMode || this.forceDarkSurface;
  }

  private iconSymbol(): Resource {
    if (this.kind === 'success') {
      return $r('sys.symbol.checkmark_circle_fill');
    }
    if (this.kind === 'error') {
      return $r('sys.symbol.xmark_circle_fill');
    }
    if (this.kind === 'warning') {
      return $r('sys.symbol.exclamationmark_triangle_fill');
    }
    return $r('sys.symbol.info_circle_fill');
  }

  private iconTint(): string {
    const dark = this.useDarkStyle();
    if (this.kind === 'success') {
      return dark ? '#34D399' : '#059669';
    }
    if (this.kind === 'error') {
      return dark ? '#F87171' : '#DC2626';
    }
    if (this.kind === 'warning') {
      return dark ? '#FBBF24' : '#D97706';
    }
    return getVisualSurface(this.galleryThemeId, this.isDarkMode).accent;
  }

  build() {
    Column() {
      if (this.visible && this.message.length > 0) {
        Row({ space: 8 }) {
          SymbolGlyph(this.iconSymbol())
            .fontSize(16)
            .fontColor([this.iconTint()])

          Text(this.message)
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.useDarkStyle() ? '#F8FAFC' : '#0F172A')
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .constraintSize({ maxWidth: this.actionLabel.length > 0 ? 196 : 264 })

          if (this.actionLabel.length > 0) {
            Text(this.actionLabel)
              .fontSize(12)
              .fontWeight(FontWeight.Bold)
              .fontColor('#FFFFFF')
              .backgroundColor(getVisualSurface(this.galleryThemeId, this.isDarkMode).accent)
              .padding({ left: 11, right: 11, top: 4.5, bottom: 4.5 })
              .borderRadius(12)
              .onClick(() => {
                HapticHelper.light();
                this.dismiss();
                this.onActionTap();
              })
          }
        }
        .padding({ left: 14, right: this.actionLabel.length > 0 ? 10 : 16, top: 10, bottom: 10 })
        .backgroundColor(this.useDarkStyle() ? '#CC1B202C' : '#E8FFFFFF')
        .backgroundBlurStyle(BlurStyle.Thin)
        .borderRadius(22)
        .border({
          width: 0.9,
          color: this.useDarkStyle() ? '#38FFFFFF' : '#EBFFFFFF',
        })
        .shadow({
          radius: 22,
          color: this.useDarkStyle() ? '#50000000' : '#240F172A',
          offsetY: 7,
        })
        .margin({ top: this.topSafeHeight + 8, left: 16, right: 16 })
        .translate({ y: this.offsetY })
        .scale({ x: this.scaleVal, y: this.scaleVal })
        .opacity(this.alphaVal)
        .onClick(() => {
          this.dismiss();
        })
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Center)
    .hitTestBehavior(HitTestMode.None)
  }
}

/**
 * =========================================================================
 * 2. GlassSwapText (Staggered per-character de-blur + lift reveal, blur=0 at rest)
 * =========================================================================
 */
@Component
struct GlassLetterCell {
  @Prop ch: string = '';
  @Prop idx: number = 0;
  @Prop fontSizeVp: number = 14;
  @Prop textColor: ResourceColor = '#111827';
  @Prop isBold: boolean = true;

  @State alpha: number = 0;
  @State blurRadius: number = 5;
  @State offsetY: number = 5;

  aboutToAppear(): void {
    const delayMs = Math.min(this.idx * 16, 180);
    try {
      this.getUIContext().animateTo({
        duration: 270,
        delay: delayMs,
        curve: Curve.EaseOut,
      }, () => {
        this.alpha = 1;
        this.blurRadius = 0;
        this.offsetY = 0;
      });
    } catch (_e) {
      this.alpha = 1;
      this.blurRadius = 0;
      this.offsetY = 0;
    }
  }

  build() {
    Text(this.ch)
      .fontSize(this.fontSizeVp)
      .fontWeight(this.isBold ? FontWeight.Bold : FontWeight.Medium)
      .fontColor(this.textColor)
      .opacity(this.alpha)
      .blur(this.blurRadius)
      .translate({ y: this.offsetY })
  }
}

@Component
export struct GlassSwapText {
  @Prop @Watch('onTextChanged') text: string = '';
  @Prop fontSizeVp: number = 14;
  @Prop textColor: ResourceColor = '#111827';
  @Prop isBold: boolean = true;

  @State swapGen: number = 0;
  private lastText: string = '';

  aboutToAppear(): void {
    this.lastText = this.text;
  }

  onTextChanged(): void {
    if (this.text !== this.lastText) {
      this.lastText = this.text;
      this.swapGen += 1;
    }
  }

  private getChars(): string[] {
    const arr: string[] = [];
    for (let i = 0; i < this.text.length; i++) {
      arr.push(this.text.charAt(i));
    }
    return arr;
  }

  build() {
    Row() {
      ForEach(this.getChars(), (ch: string, i: number) => {
        GlassLetterCell({
          ch: ch,
          idx: i,
          fontSizeVp: this.fontSizeVp,
          textColor: this.textColor,
          isBold: this.isBold,
        })
      }, (ch: string, i: number) => `${this.swapGen}_${i}_${ch}`)
    }
    .alignItems(VerticalAlign.Center)
  }
}

/**
 * =========================================================================
 * 3. GlassReelCounter (3D Cylindrical Drum Integer Counter, 0% Idle CPU)
 * =========================================================================
 */
const STEP_DUR: number = 125;
const STAGGER_MS: number = 80;
const SIDE_SCALE: number = 0.7;
const SIDE_OFFSET_EM: number = 0.52;
const SIDE_OPACITY: number = 0.17;
const CENTER_SCALE: number = 0.9;
const ANTIC_DUR: number = 95;
const ANTIC_SCALE: number = 0.94;
const ANTIC_LIFT_EM: number = 0.125;
const LAND_DUR: number = 700;
const LAND_PEAK: number = 1.03;
const STEP_RAD: number = (50 * Math.PI) / 180;
const ENTER_MS: number = 115;
const FADE_END: number = 1.8;
const LAND_AT: number = 0.6;
const ARRIVE_AT: number = 0.29;
const CLEAR_MS: number = 190;

function reelSmoothStep(x: number): number {
  const c = Math.max(0, Math.min(1, x));
  return c * c * (3 - 2 * c);
}

function reelCubicBezierAt(a: number, b: number, t: number): number {
  return 3 * a * t * (1 - t) * (1 - t) + 3 * b * t * t * (1 - t) + t * t * t;
}

function reelEase(x: number): number {
  if (x <= 0) {
    return 0;
  }
  if (x >= 1) {
    return 1;
  }
  let lo = 0;
  let hi = 1;
  let t = x;
  for (let i = 0; i < 16; i++) {
    if (reelCubicBezierAt(0.35, 0.43, t) < x) {
      lo = t;
    } else {
      hi = t;
    }
    t = (lo + hi) / 2;
  }
  return reelCubicBezierAt(-0.02, 1.0, t);
}

function reelDampedWave(s: number): number {
  if (s >= 1) {
    return 0;
  }
  return Math.exp(-3 * s) * Math.cos(3 * Math.PI * s) * (1 - s);
}

function computeReelWaveTrough(): number {
  let low = 0;
  for (let i = 1; i < 300; i++) {
    const w = reelDampedWave(i / 300);
    if (w < low) {
      low = w;
    }
  }
  return -low;
}

const REEL_WAVE_TROUGH: number = computeReelWaveTrough();

class DrumLook {
  angle: number = 0;
  scale: number = 1;
  back: number = 1;

  constructor(angle: number, scale: number, back: number) {
    this.angle = angle;
    this.scale = scale;
    this.back = back;
  }
}

class LandState {
  scale: number = 1;
  lift: number = 0;
  opacity: number = 1;
  arrive: number = 0;

  constructor(scale: number, lift: number, opacity: number, arrive: number) {
    this.scale = scale;
    this.lift = lift;
    this.opacity = opacity;
    this.arrive = arrive;
  }
}

class ReelSlot {
  isDigit: boolean = false;
  char: string = '';
  digit: number = 0;
  pos: number = 0;
  from: number = 0;
  total: number = 0;
  dir: number = 1;
  start: number = 0;
  carried: boolean = false;
  landAt: number = -1;
  landFrom: DrumLook | null = null;
  done: boolean = true;
}

@Component
export struct GlassReelCounter {
  @Prop @Watch('onValueChanged') value: number = 0;
  @Prop @Watch('onStyleChanged') suffix: string = '';
  @Prop fontSizeVp: number = 13;
  @Prop @Watch('onStyleChanged') textColor: string = '#111827';
  @Prop animateOnMount: boolean = false;

  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings);
  private canvasReady: boolean = false;
  private slots: ReelSlot[] = [];
  private prevValue: number = 0;
  private prevText: string = '';
  private rafTimer: number = -1;
  private hasInitialized: boolean = false;

  aboutToDisappear(): void {
    this.stopTimer();
  }

  private stopTimer(): void {
    if (this.rafTimer !== -1) {
      clearInterval(this.rafTimer);
      this.rafTimer = -1;
    }
  }

  private startTimer(): void {
    if (this.rafTimer !== -1) {
      return;
    }
    this.rafTimer = setInterval(() => {
      const running = this.tickAndDraw(Date.now());
      if (!running) {
        this.stopTimer();
      }
    }, 16);
  }

  onValueChanged(): void {
    if (!this.canvasReady) {
      return;
    }
    this.setupTransition(Math.max(0, Math.round(this.value)), false);
  }

  onStyleChanged(): void {
    if (!this.canvasReady) {
      return;
    }
    this.tickAndDraw(Date.now());
  }

  private formatInt(v: number): string {
    return `${Math.max(0, Math.round(v))}`;
  }

  private estimatedWidthVp(): number {
    const digits = this.formatInt(this.value).length;
    const digitW = this.fontSizeVp * 0.64;
    const suffixW = this.suffix.length * this.fontSizeVp * 0.85;
    return Math.max(12, Math.ceil(digits * digitW + suffixW + 4));
  }

  private buildSlots(text: string): ReelSlot[] {
    const list: ReelSlot[] = [];
    for (let i = 0; i < text.length; i++) {
      const ch = text.charAt(i);
      const slot = new ReelSlot();
      slot.char = ch;
      if (ch >= '0' && ch <= '9') {
        slot.isDigit = true;
        slot.digit = parseInt(ch, 10);
        slot.pos = slot.digit;
        slot.from = slot.digit;
      } else {
        slot.isDigit = false;
      }
      slot.done = true;
      list.push(slot);
    }
    return list;
  }

  private getDigitSlots(list: ReelSlot[]): ReelSlot[] {
    const out: ReelSlot[] = [];
    for (let i = 0; i < list.length; i++) {
      if (list[i].isDigit) {
        out.push(list[i]);
      }
    }
    return out;
  }

  private setupTransition(nextVal: number, isMount: boolean): void {
    const formatted = this.formatInt(nextVal);
    if (!isMount && this.hasInitialized && formatted === this.prevText) {
      this.prevValue = nextVal;
      return;
    }

    this.stopTimer();
    const oldDigitSlots = this.getDigitSlots(this.slots);
    const nextSlots = this.buildSlots(formatted);
    const nextDigitSlots = this.getDigitSlots(nextSlots);

    const dir: number = (!isMount && nextVal < this.prevValue) ? -1 : 1;
    const now = Date.now();
    let anyMoving = false;

    if (isMount && !this.animateOnMount) {
      this.slots = nextSlots;
      this.prevText = formatted;
      this.prevValue = nextVal;
      this.hasInitialized = true;
      this.tickAndDraw(now);
      return;
    }

    for (let i = 0; i < nextDigitSlots.length; i++) {
      const c = nextDigitSlots[i];
      const fromEnd = nextDigitSlots.length - 1 - i;
      const oldIdx = oldDigitSlots.length - 1 - fromEnd;
      const was = (!isMount && oldIdx >= 0) ? oldDigitSlots[oldIdx] : null;

      if (was !== null && !was.done && was.digit === c.digit && was.start <= now) {
        c.from = was.from;
        c.pos = was.pos;
        c.total = was.total;
        c.dir = was.dir;
        c.start = was.start;
        c.carried = was.carried;
        c.landAt = was.landAt;
        c.landFrom = was.landFrom;
        c.done = false;
        anyMoving = true;
        continue;
      }

      c.carried = was !== null && !was.done;
      if (isMount) {
        const rollSteps = c.digit === 0 ? 0 : Math.min(c.digit, 4);
        c.from = ((c.digit - rollSteps) % 10 + 10) % 10;
        c.dir = 1;
        c.total = rollSteps;
      } else {
        c.from = c.carried && was !== null
          ? (((was.pos % 10) + 10) % 10)
          : (was !== null ? was.digit : 0);
        c.dir = dir;
        let diff = (((c.digit - c.from) * dir) % 10 + 10) % 10;
        if (c.carried && diff > 9.5) {
          c.dir = 0 - dir;
          diff = 10 - diff;
        }
        c.total = diff;
      }

      c.pos = c.from;
      c.start = c.carried ? now : (now + i * STAGGER_MS);
      c.done = !c.carried && c.total === 0;
      if (!c.done) {
        anyMoving = true;
      }
    }

    this.slots = nextSlots;
    this.prevText = formatted;
    this.prevValue = nextVal;
    this.hasInitialized = true;

    this.tickAndDraw(now);
    if (anyMoving) {
      this.startTimer();
    }
  }

  private computeLook(dist: number, middle: number): DrumLook {
    const angle = Math.min(dist * STEP_RAD, Math.PI / 2);
    const face = (Math.cos(angle) - Math.cos(STEP_RAD)) / (1 - Math.cos(STEP_RAD));
    const scale = SIDE_SCALE + (middle - SIDE_SCALE) * face;
    const back = dist <= 1
      ? (1 + (SIDE_OPACITY - 1) * dist)
      : (SIDE_OPACITY * (1 - (dist - 1) / (FADE_END - 1)));
    return new DrumLook(angle, scale, Math.max(0, back));
  }

  private tickAndDraw(now: number): boolean {
    const ctx = this.ctx;
    const w = ctx.width;
    const h = ctx.height;
    if (w <= 0 || h <= 0) {
      return false;
    }

    ctx.clearRect(0, 0, w, h);

    const em = this.fontSizeVp;
    const offset = SIDE_OFFSET_EM * em;
    const anticLift = ANTIC_LIFT_EM * em;
    const radius = offset / Math.sin(STEP_RAD);
    const cy = h / 2;
    const digitW = em * 0.62;
    const fontStr = 'bold ' + Math.round(em).toString() + 'vp sans-serif';

    ctx.font = fontStr;
    ctx.textBaseline = 'middle';

    let totalW = this.slots.length * digitW;
    if (this.suffix.length > 0) {
      totalW += ctx.measureText(this.suffix).width + 2;
    }
    let x = Math.max(1, (w - totalW) / 2);
    let stillRunning = false;

    for (let i = 0; i < this.slots.length; i++) {
      const slot = this.slots[i];
      const cx = x + digitW / 2;
      x += digitW;

      if (slot.done) {
        ctx.save();
        ctx.fillStyle = this.textColor;
        ctx.textAlign = 'center';
        ctx.fillText(slot.digit.toString(), cx, cy);
        ctx.restore();
        continue;
      }

      const local = now - slot.start;
      if (local <= 0) {
        stillRunning = true;
        ctx.save();
        ctx.fillStyle = this.textColor;
        ctx.textAlign = 'center';
        ctx.fillText(Math.round(slot.from).toString(), cx, cy);
        ctx.restore();
        continue;
      }

      const share = slot.total > 0 ? local / (slot.total * STEP_DUR) : 1;
      const progress = slot.carried ? Math.min(1, share) : reelEase(share);
      const left = slot.total * (1 - progress);
      const pos = slot.from + slot.dir * (slot.total - left);
      slot.pos = pos;

      const enter = slot.carried ? 1 : Math.min(1, local / ENTER_MS);
      if (slot.landAt < 0 && left < LAND_AT) {
        slot.landAt = now;
      }

      const since = slot.landAt < 0 ? -1 : (now - slot.landAt);
      if (since >= ANTIC_DUR + LAND_DUR) {
        slot.pos = slot.digit;
        slot.done = true;
        ctx.save();
        ctx.fillStyle = this.textColor;
        ctx.textAlign = 'center';
        ctx.fillText(slot.digit.toString(), cx, cy);
        ctx.restore();
        continue;
      }

      stillRunning = true;
      const middle = 1 + (CENTER_SCALE - 1) * enter;
      let spread = enter;
      let land: LandState | null = null;

      if (since >= 0) {
        if (slot.landFrom === null) {
          slot.landFrom = this.computeLook(left, middle);
        }
        const arrive = 1 - reelSmoothStep(since / (ANTIC_DUR + LAND_DUR * ARRIVE_AT));
        if (since < ANTIC_DUR) {
          const a = reelSmoothStep(since / ANTIC_DUR);
          land = new LandState(
            slot.landFrom.scale + (ANTIC_SCALE - slot.landFrom.scale) * a,
            -anticLift * a,
            slot.landFrom.back + (1 - slot.landFrom.back) * a,
            arrive
          );
        } else {
          const sp = since - ANTIC_DUR;
          const sn = sp / LAND_DUR;
          const wv = reelDampedWave(sn);
          const sc = sn < (1 / 6)
            ? (1 + (ANTIC_SCALE - 1) * wv)
            : (1 - ((LAND_PEAK - 1) * wv) / REEL_WAVE_TROUGH);
          land = new LandState(sc, -anticLift * wv, 1, arrive);
          spread = 1 - Math.min(1, sp / CLEAR_MS);
        }
      }

      ctx.save();
      ctx.beginPath();
      ctx.rect(cx - digitW * 0.85, 0, digitW * 1.7, h);
      ctx.clip();

      for (let d = 0; d < 10; d++) {
        let p = (((d - pos) % 10) + 10) % 10;
        if (p > 5) {
          p -= 10;
        }
        const dist = Math.abs(p);
        if (dist >= FADE_END && !(land !== null && d === slot.digit)) {
          continue;
        }
        const lk = this.computeLook(Math.min(dist, FADE_END), middle);
        let y = (p < 0 ? 1 : -1) * radius * Math.sin(lk.angle);
        const away = Math.max(0, Math.min(1, (dist - 0.3) / 0.5));
        let alpha = lk.back * (1 - (1 - spread) * away);
        let scale = lk.scale;

        if (land !== null && d === slot.digit) {
          y = y * land.arrive + land.lift;
          scale = land.scale;
          alpha = land.opacity;
        }

        if (alpha <= 0.01) {
          continue;
        }

        ctx.save();
        ctx.translate(cx, cy + y);
        ctx.scale(scale, scale);
        ctx.globalAlpha = Math.max(0, Math.min(1, alpha));
        ctx.fillStyle = this.textColor;
        ctx.textAlign = 'center';
        ctx.fillText(d.toString(), 0, 0);
        ctx.restore();
      }
      ctx.restore();
    }

    if (this.suffix.length > 0) {
      ctx.save();
      ctx.fillStyle = this.textColor;
      ctx.textAlign = 'left';
      ctx.fillText(this.suffix, x + 1, cy);
      ctx.restore();
    }

    return stillRunning;
  }

  build() {
    Canvas(this.ctx)
      .width(this.estimatedWidthVp())
      .height(Math.round(this.fontSizeVp * 1.48))
      .onReady(() => {
        this.canvasReady = true;
        this.setupTransition(Math.max(0, Math.round(this.value)), true);
      })
  }
}

/**
 * =========================================================================
 * 4. GlassCheckbox (Swell glass cap + 36%/64% two-segment Canvas hand-drawn tick)
 * =========================================================================
 */
function cubicBezierDraw(t: number): number {
  if (t <= 0) {
    return 0;
  }
  if (t >= 1) {
    return 1;
  }
  return t < 0.5
    ? 4 * t * t * t
    : 1 - Math.pow(-2 * t + 2, 3) / 2;
}

@Component
export struct GlassCheckbox {
  @StorageProp('isDarkMode') isDarkMode: boolean = false;

  @Prop @Watch('onCheckedChanged') checked: boolean = false;
  @Prop boxSize: number = 22;
  @Prop activeColor: string = '#0A59F7';
  @Prop idleBorderColor: string = '#9CA3AF';
  @Prop idleFillColor: string = '';
  @Prop delayToggleMs: number = 0;

  onToggle: () => void = () => {};

  @State visualChecked: boolean = false;
  @State capScale: number = 1.0;

  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings);
  private ready: boolean = false;
  private drawProgress: number = 0;
  private animTimer: number = -1;
  private swellTimer: number = -1;
  private toggleTimer: number = -1;
  private animStart: number = 0;
  private animFrom: number = 0;
  private animTo: number = 0;

  aboutToAppear(): void {
    this.visualChecked = this.checked;
    this.drawProgress = this.checked ? 1 : 0;
  }

  aboutToDisappear(): void {
    this.stopTimer();
    if (this.swellTimer !== -1) {
      clearTimeout(this.swellTimer);
      this.swellTimer = -1;
    }
    if (this.toggleTimer !== -1) {
      clearTimeout(this.toggleTimer);
      this.toggleTimer = -1;
    }
  }

  private stopTimer(): void {
    if (this.animTimer !== -1) {
      clearInterval(this.animTimer);
      this.animTimer = -1;
    }
  }

  onCheckedChanged(): void {
    if (this.visualChecked !== this.checked) {
      this.visualChecked = this.checked;
      this.playCapSwell();
      this.startStrokeAnim(this.checked ? 1 : 0);
    }
  }

  private handleTap(): void {
    HapticHelper.light();
    if (this.delayToggleMs > 0) {
      if (this.toggleTimer !== -1) {
        return;
      }
      this.visualChecked = !this.visualChecked;
      this.playCapSwell();
      this.startStrokeAnim(this.visualChecked ? 1 : 0);
      this.toggleTimer = setTimeout(() => {
        this.toggleTimer = -1;
        this.onToggle();
      }, this.delayToggleMs);
    } else {
      this.onToggle();
    }
  }

  private playCapSwell(): void {
    try {
      this.getUIContext().animateTo({ duration: 90, curve: Curve.EaseOut }, () => {
        this.capScale = 1.18;
      });
      if (this.swellTimer !== -1) {
        clearTimeout(this.swellTimer);
      }
      this.swellTimer = setTimeout(() => {
        this.swellTimer = -1;
        try {
          this.getUIContext().animateTo({ curve: curves.interpolatingSpring(5, 1, 240, 15) }, () => {
            this.capScale = 1.0;
          });
        } catch (_e) {
          this.capScale = 1.0;
        }
      }, 95);
    } catch (_e) {
      this.capScale = 1.0;
    }
  }

  private startStrokeAnim(target: number): void {
    this.stopTimer();
    this.animFrom = this.drawProgress;
    this.animTo = target;
    this.animStart = Date.now() + (target > 0.5 ? 70 : 0);
    const dur = target > 0.5 ? 340 : 170;

    this.animTimer = setInterval(() => {
      const elapsed = Date.now() - this.animStart;
      if (elapsed < 0) {
        this.paintCheck();
        return;
      }
      const t = Math.min(1, elapsed / dur);
      const eased = cubicBezierDraw(t);
      this.drawProgress = this.animFrom + (this.animTo - this.animFrom) * eased;
      this.paintCheck();
      if (t >= 1) {
        this.drawProgress = this.animTo;
        this.paintCheck();
        this.stopTimer();
      }
    }, 16);
  }

  private paintCheck(): void {
    if (!this.ready) {
      return;
    }
    const ctx = this.ctx;
    const w = ctx.width;
    const h = ctx.height;
    if (w <= 0 || h <= 0) {
      return;
    }
    ctx.clearRect(0, 0, w, h);
    if (this.drawProgress <= 0.01) {
      return;
    }

    const x0 = w * 0.23;
    const y0 = h * 0.52;
    const x1 = w * 0.43;
    const y1 = h * 0.72;
    const x2 = w * 0.78;
    const y2 = h * 0.30;

    const p = Math.max(0, Math.min(1, this.drawProgress));
    ctx.save();
    ctx.strokeStyle = '#FFFFFF';
    ctx.lineWidth = Math.max(2.1, w * 0.115);
    ctx.lineCap = 'round';
    ctx.lineJoin = 'round';
    ctx.beginPath();
    ctx.moveTo(x0, y0);

    if (p <= 0.36) {
      const k = p / 0.36;
      ctx.lineTo(x0 + (x1 - x0) * k, y0 + (y1 - y0) * k);
    } else {
      ctx.lineTo(x1, y1);
      const k = (p - 0.36) / 0.64;
      ctx.lineTo(x1 + (x2 - x1) * k, y1 + (y2 - y1) * k);
    }
    ctx.stroke();
    ctx.restore();
  }

  private resolvedIdleFill(): string {
    if (this.idleFillColor.length > 0) {
      return this.idleFillColor;
    }
    return this.isDarkMode ? '#CC1E2430' : '#F2FFFFFF';
  }

  build() {
    Stack() {
      Column()
        .width(this.boxSize)
        .height(this.boxSize)
        .borderRadius(Math.round(this.boxSize * 0.32))
        .backgroundColor(this.visualChecked ? this.activeColor : this.resolvedIdleFill())
        .border({
          width: this.visualChecked ? 1 : 1.7,
          color: this.visualChecked ? this.activeColor : this.idleBorderColor,
        })
        .shadow({
          radius: this.visualChecked ? 7 : 4,
          color: this.visualChecked ? '#360F172A' : '#180F172A',
          offsetY: 1.5,
        })

      // Specular glass glint along top edge
      Column()
        .width(Math.max(8, this.boxSize - 6))
        .height(2.5)
        .borderRadius(1.5)
        .backgroundColor('#52FFFFFF')
        .margin({ bottom: Math.max(8, this.boxSize - 7) })

      Canvas(this.ctx)
        .width(this.boxSize)
        .height(this.boxSize)
        .onReady(() => {
          this.ready = true;
          this.drawProgress = this.visualChecked ? 1 : 0;
          this.paintCheck();
        })
    }
    .width(this.boxSize + 4)
    .height(this.boxSize + 4)
    .scale({ x: this.capScale, y: this.capScale })
    .onClick(() => {
      this.handleTap();
    })
  }
}

/**
 * =========================================================================
 * 5. GlassSlideToConfirm (Damped Frosted Thumb Track for High-Risk Actions)
 * =========================================================================
 */
@Component
export struct GlassSlideToConfirm {
  @StorageProp('isDarkMode') isDarkMode: boolean = false;

  @Prop label: string = '右滑确认';
  @Prop accentColor: string = '#DC2626';
  @Prop disabled: boolean = false;

  onConfirm: () => void = () => {};

  @State trackWidth: number = 260;
  @State thumbX: number = 0;
  @State isDragging: boolean = false;
  @State confirmed: boolean = false;

  private readonly thumbSize: number = 42;
  private readonly trackPad: number = 4;
  private confirmTimer: number = -1;

  aboutToDisappear(): void {
    if (this.confirmTimer !== -1) {
      clearTimeout(this.confirmTimer);
      this.confirmTimer = -1;
    }
  }

  private getMaxTravel(): number {
    return Math.max(1, this.trackWidth - this.thumbSize - this.trackPad * 2);
  }

  private getProgress(): number {
    return Math.max(0, Math.min(1, this.thumbX / this.getMaxTravel()));
  }

  private snapThumb(target: number, isDone: boolean): void {
    try {
      this.getUIContext().animateTo({
        curve: curves.interpolatingSpring(4, 1, 225, 16),
      }, () => {
        this.thumbX = target;
        this.isDragging = false;
        this.confirmed = isDone;
      });
    } catch (_e) {
      this.thumbX = target;
      this.isDragging = false;
      this.confirmed = isDone;
    }
  }

  build() {
    Stack({ alignContent: Alignment.Start }) {
      // Progressive fill trail behind glass thumb
      Row()
        .width(Math.max(
          this.thumbSize + this.trackPad * 2,
          Math.min(this.trackWidth, this.thumbX + this.thumbSize + this.trackPad * 2)
        ))
        .height('100%')
        .borderRadius(25)
        .backgroundColor(this.accentColor)
        .opacity(0.16 + 0.72 * this.getProgress())

      // Center Label fading smoothly as thumb approaches
      Row() {
        Text(this.confirmed ? '已确认' : this.label)
          .fontSize(13.5)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.confirmed ? '#FFFFFF' : this.accentColor)
          .opacity(this.confirmed ? 1.0 : Math.max(0.15, 1.0 - this.getProgress() * 1.35))
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)

      // Draggable Frosted Glass Thumb
      Stack() {
        Column()
          .width(this.thumbSize)
          .height(this.thumbSize)
          .borderRadius(this.thumbSize / 2)
          .backgroundColor(this.isDarkMode ? '#272935' : '#FFFFFF')
          .border({ width: 1.4, color: this.confirmed ? '#FFFFFF' : (this.isDarkMode ? '#44FFFFFF' : '#E2E8F0') })
          .shadow({
            radius: this.isDragging ? 14 : 8,
            color: '#2A0F172A',
            offsetY: this.isDragging ? 4 : 2,
          })

        SymbolGlyph(this.confirmed ? $r('sys.symbol.checkmark') : $r('sys.symbol.chevron_right'))
          .fontSize(this.confirmed ? 16 : 18)
          .fontColor([this.accentColor])
      }
      .margin({ left: this.trackPad + this.thumbX })
      .scale({ x: this.isDragging ? 1.07 : 1.0, y: this.isDragging ? 1.07 : 1.0 })
      .gesture(
        PanGesture({ direction: PanDirection.Horizontal, distance: 4 })
          .onActionStart(() => {
            if (this.disabled || this.confirmed) {
              return;
            }
            this.isDragging = true;
            HapticHelper.tick();
          })
          .onActionUpdate((event: GestureEvent) => {
            if (this.disabled || this.confirmed) {
              return;
            }
            const maxT = this.getMaxTravel();
            if (event.offsetX < 0) {
              this.thumbX = Math.max(-10, event.offsetX * 0.22);
            } else if (event.offsetX > maxT) {
              this.thumbX = Math.min(maxT + 8, maxT + (event.offsetX - maxT) * 0.16);
            } else {
              this.thumbX = event.offsetX;
            }
          })
          .onActionEnd(() => {
            if (this.disabled || this.confirmed) {
              return;
            }
            if (this.getProgress() >= 0.78) {
              HapticHelper.heavy();
              this.snapThumb(this.getMaxTravel(), true);
              if (this.confirmTimer !== -1) {
                clearTimeout(this.confirmTimer);
              }
              this.confirmTimer = setTimeout(() => {
                this.confirmTimer = -1;
                this.onConfirm();
              }, 220);
            } else {
              this.snapThumb(0, false);
            }
          })
      )
    }
    .width('100%')
    .height(50)
    .borderRadius(25)
    .backgroundColor(this.isDarkMode ? '#2B1518' : '#FEF2F2')
    .border({ width: 1, color: this.isDarkMode ? '#52EF4444' : '#FECACA' })
    .opacity(this.disabled ? 0.45 : 1.0)
    .onAreaChange((_oldVal: Area, newVal: Area) => {
      const w = Number(newVal.width);
      if (w > 80) {
        this.trackWidth = w;
      }
    })
  }
}

/**
 * =========================================================================
 * 6. GlassConfirmModal (Spring Bottom Glass Sheet with Pull-to-Dismiss & Optional Slide Track)
 * =========================================================================
 */
export class GlassConfirmRequest {
  title: string = '';
  message: string = '';
  dangerMode: boolean = true;
  requireSlide: boolean = false;
  slideLabel: string = '右滑确认';
  primaryLabel: string = '确认';
  secondaryLabel: string = '';
  cancelLabel: string = '取消';
  onPrimary: () => void = () => {};
  onSecondary: () => void = () => {};
}

@Component
export struct GlassConfirmModal {
  @StorageProp('bottomSafeHeight') bottomSafeHeight: number = 24;
  @StorageProp('isDarkMode') isDarkMode: boolean = false;
  @StorageProp('galleryThemeId') galleryThemeId: string = 'sky';

  @Prop request: GlassConfirmRequest = new GlassConfirmRequest();
  onDismiss: () => void = () => {};

  @State backdropAlpha: number = 0;
  @State cardOffsetY: number = 96;
  @State cardScale: number = 0.94;
  @State cardAlpha: number = 0;
  @State dragY: number = 0;

  aboutToAppear(): void {
    HapticHelper.medium();
    try {
      this.getUIContext().animateTo({ duration: 190, curve: Curve.EaseOut }, () => {
        this.backdropAlpha = 1;
      });
      this.getUIContext().animateTo({ curve: curves.interpolatingSpring(5, 1, 225, 15.5) }, () => {
        this.cardOffsetY = 0;
        this.cardScale = 1.0;
        this.cardAlpha = 1;
      });
    } catch (_e) {
      this.backdropAlpha = 1;
      this.cardOffsetY = 0;
      this.cardScale = 1.0;
      this.cardAlpha = 1;
    }
  }

  private dismissAnimated(cb: () => void): void {
    try {
      this.getUIContext().animateTo({
        duration: 165,
        curve: Curve.EaseIn,
        onFinish: () => {
          cb();
        },
      }, () => {
        this.backdropAlpha = 0;
        this.cardOffsetY = 84;
        this.cardScale = 0.95;
        this.cardAlpha = 0;
      });
    } catch (_e) {
      cb();
    }
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#660F172A')
        .opacity(Math.max(0, this.backdropAlpha * (1 - this.dragY / 260)))
        .onClick(() => {
          this.dismissAnimated(() => {
            this.onDismiss();
          });
        })

      Column({ space: 14 }) {
        // Pull-to-dismiss handle + header gesture zone
        Column({ space: 12 }) {
          Column()
            .width(38)
            .height(4)
            .borderRadius(2)
            .backgroundColor(this.isDarkMode ? '#4B5563' : '#CBD5E1')

          Row({ space: 11 }) {
            Stack() {
              Column()
                .width(42)
                .height(42)
                .borderRadius(14)
                .backgroundColor(
                  this.request.dangerMode
                    ? (this.isDarkMode ? '#3B1517' : '#FEE2E2')
                    : getVisualSurface(this.galleryThemeId, this.isDarkMode).accentSoft
                )
              SymbolGlyph(
                this.request.dangerMode
                  ? $r('sys.symbol.trash_fill')
                  : $r('sys.symbol.exclamationmark_triangle_fill')
              )
                .fontSize(20)
                .fontColor([
                  this.request.dangerMode
                    ? (this.isDarkMode ? '#F87171' : '#DC2626')
                    : getVisualSurface(this.galleryThemeId, this.isDarkMode).accent
                ])
            }

            Column({ space: 3 }) {
              Text(this.request.title)
                .fontSize(16.5)
                .fontWeight(FontWeight.Bold)
                .fontColor(getVisualSurface(this.galleryThemeId, this.isDarkMode).textPrimary)
              if (this.request.message.length > 0) {
                Text(this.request.message)
                  .fontSize(12.5)
                  .lineHeight(18)
                  .fontColor(getVisualSurface(this.galleryThemeId, this.isDarkMode).textSecondary)
              }
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
          }
          .width('100%')
        }
        .width('100%')
        .gesture(
          PanGesture({ direction: PanDirection.Vertical, distance: 6 })
            .onActionUpdate((e: GestureEvent) => {
              if (e.offsetY > 0) {
                this.dragY = e.offsetY;
              } else {
                this.dragY = Math.max(-14, e.offsetY * 0.16);
              }
            })
            .onActionEnd((e: GestureEvent) => {
              if (this.dragY > 74 || e.velocityY > 520) {
                HapticHelper.light();
                this.dismissAnimated(() => {
                  this.onDismiss();
                });
              } else {
                try {
                  this.getUIContext().animateTo({ curve: curves.interpolatingSpring(4, 1, 225, 16) }, () => {
                    this.dragY = 0;
                  });
                } catch (_err) {
                  this.dragY = 0;
                }
              }
            })
        )

        if (this.request.requireSlide) {
          GlassSlideToConfirm({
            label: this.request.slideLabel || '右滑确认操作',
            accentColor: this.request.dangerMode ? '#DC2626' : getVisualSurface(this.galleryThemeId, this.isDarkMode).accent,
            onConfirm: () => {
              this.dismissAnimated(() => {
                this.onDismiss();
                this.request.onPrimary();
              });
            },
          })

          Button(this.request.cancelLabel || '取消', { type: ButtonType.Normal })
            .width('100%')
            .height(42)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(getVisualSurface(this.galleryThemeId, this.isDarkMode).textSecondary)
            .backgroundColor(getVisualSurface(this.galleryThemeId, this.isDarkMode).pillBg)
            .borderRadius(14)
            .onClick(() => {
              this.dismissAnimated(() => {
                this.onDismiss();
              });
            })
        } else if (this.request.secondaryLabel.length > 0) {
          Column({ space: 8 }) {
            Button(this.request.secondaryLabel, { type: ButtonType.Normal })
              .width('100%')
              .height(44)
              .fontSize(14.5)
              .fontWeight(FontWeight.Medium)
              .fontColor(getVisualSurface(this.galleryThemeId, this.isDarkMode).textPrimary)
              .backgroundColor(getVisualSurface(this.galleryThemeId, this.isDarkMode).pillBg)
              .borderRadius(14)
              .onClick(() => {
                HapticHelper.light();
                this.dismissAnimated(() => {
                  this.onDismiss();
                  this.request.onSecondary();
                });
              })

            Button(this.request.primaryLabel, { type: ButtonType.Normal })
              .width('100%')
              .height(44)
              .fontSize(14.5)
              .fontWeight(FontWeight.Bold)
              .fontColor('#FFFFFF')
              .backgroundColor(
                this.request.dangerMode
                  ? '#DC2626'
                  : getVisualSurface(this.galleryThemeId, this.isDarkMode).accent
              )
              .borderRadius(14)
              .onClick(() => {
                HapticHelper.heavy();
                this.dismissAnimated(() => {
                  this.onDismiss();
                  this.request.onPrimary();
                });
              })

            Button(this.request.cancelLabel || '取消', { type: ButtonType.Normal })
              .width('100%')
              .height(40)
              .fontSize(13.5)
              .fontColor(getVisualSurface(this.galleryThemeId, this.isDarkMode).textTertiary)
              .backgroundColor(Color.Transparent)
              .borderRadius(14)
              .onClick(() => {
                this.dismissAnimated(() => {
                  this.onDismiss();
                });
              })
          }
          .width('100%')
        } else {
          Row({ space: 10 }) {
            Button(this.request.cancelLabel || '取消', { type: ButtonType.Normal })
              .layoutWeight(1)
              .height(44)
              .fontSize(14.5)
              .fontWeight(FontWeight.Medium)
              .fontColor(getVisualSurface(this.galleryThemeId, this.isDarkMode).textSecondary)
              .backgroundColor(getVisualSurface(this.galleryThemeId, this.isDarkMode).pillBg)
              .borderRadius(14)
              .onClick(() => {
                this.dismissAnimated(() => {
                  this.onDismiss();
                });
              })

            Button(this.request.primaryLabel, { type: ButtonType.Normal })
              .layoutWeight(1.3)
              .height(44)
              .fontSize(14.5)
              .fontWeight(FontWeight.Bold)
              .fontColor('#FFFFFF')
              .backgroundColor(
                this.request.dangerMode
                  ? '#DC2626'
                  : getVisualSurface(this.galleryThemeId, this.isDarkMode).accent
              )
              .borderRadius(14)
              .onClick(() => {
                HapticHelper.heavy();
                this.dismissAnimated(() => {
                  this.onDismiss();
                  this.request.onPrimary();
                });
              })
          }
          .width('100%')
        }
      }
      .width('94%')
      .margin({ bottom: Math.max(16, this.bottomSafeHeight + 10) })
      .padding({ left: 18, right: 18, top: 12, bottom: 16 })
      .backgroundColor(this.isDarkMode ? '#EA1B1F29' : '#F2FFFFFF')
      .backgroundBlurStyle(BlurStyle.Regular)
      .borderRadius(26)
      .border({
        width: 0.9,
        color: this.isDarkMode ? '#2BFFFFFF' : '#E5FFFFFF',
      })
      .shadow({ radius: 28, color: '#320F172A', offsetY: 10 })
      .translate({ y: this.cardOffsetY + this.dragY })
      .scale({ x: this.cardScale, y: this.cardScale })
      .opacity(this.cardAlpha)
    }
    .width('100%')
    .height('100%')
  }
}

/**
 * =========================================================================
 * 7. GalleryGlassSearchBar (LiquidGlass Droplet Budding & Melting Search Pill)
 * =========================================================================
 */
@Component
export struct GalleryGlassSearchBar {
  @StorageProp('isDarkMode') isDarkMode: boolean = false;
  @StorageProp('galleryThemeId') galleryThemeId: string = 'sky';
  @StorageProp('translucentCards') translucentCards: boolean = false;

  @Link searchText: string;
  @Link quickFacet: string; // 'all' | 'cached' | 'has_comment'
  @Prop placeholderText: string = '搜索标题 / 作者 / 标签 / ID';

  onSearchTextChange: (val: string) => void = (_v: string) => {};
  onFacetChange: (facet: string) => void = (_f: string) => {};

  @State isFocused: boolean = false;
  @State arriveScale: number = 0.96;
  @State arriveAlpha: number = 0;

  private shouldShowDroplets(): boolean {
    return !this.isFocused && this.searchText.length === 0;
  }

  aboutToAppear(): void {
    try {
      this.getUIContext().animateTo({ curve: curves.interpolatingSpring(4, 1, 225, 17) }, () => {
        this.arriveScale = 1.0;
        this.arriveAlpha = 1.0;
      });
    } catch (_e) {
      this.arriveScale = 1.0;
      this.arriveAlpha = 1.0;
    }
  }

  private toggleDroplet(target: string): void {
    HapticHelper.light();
    const next = this.quickFacet === target ? 'all' : target;
    try {
      this.getUIContext().animateTo({ curve: curves.interpolatingSpring(5, 1, 240, 17) }, () => {
        this.quickFacet = next;
      });
    } catch (_e) {
      this.quickFacet = next;
    }
    this.onFacetChange(next);
  }

  private setFocusSmooth(focused: boolean): void {
    try {
      this.getUIContext().animateTo({ curve: curves.interpolatingSpring(4, 1, 235, 18) }, () => {
        this.isFocused = focused;
      });
    } catch (_e) {
      this.isFocused = focused;
    }
  }

  private clearSearch(): void {
    HapticHelper.tick();
    try {
      this.getUIContext().animateTo({ curve: curves.interpolatingSpring(4, 1, 235, 18) }, () => {
        this.searchText = '';
      });
    } catch (_e) {
      this.searchText = '';
    }
    this.onSearchTextChange('');
  }

  build() {
    Row({ space: this.shouldShowDroplets() ? 7 : 0 }) {
      // Main Frosted Glass Search Pill
      Row({ space: 7 }) {
        SymbolGlyph($r('sys.symbol.magnifyingglass'))
          .fontSize(14)
          .fontColor([
            this.isFocused
              ? getVisualSurface(this.galleryThemeId, this.isDarkMode).accent
              : getVisualSurface(this.galleryThemeId, this.isDarkMode).textTertiary
          ])
          .scale({ x: this.isFocused ? 1.08 : 1.0, y: this.isFocused ? 1.08 : 1.0 })

        // Active facet badge merges inside the search pill when focused/typing
        if (!this.shouldShowDroplets() && this.quickFacet !== 'all') {
          Text(this.quickFacet === 'cached' ? '已缓存 ×' : '有评论 ×')
            .fontSize(10.5)
            .fontWeight(FontWeight.Bold)
            .fontColor(getVisualSurface(this.galleryThemeId, this.isDarkMode).accent)
            .backgroundColor(getVisualSurface(this.galleryThemeId, this.isDarkMode).accentSoft)
            .padding({ left: 7, right: 7, top: 2.5, bottom: 2.5 })
            .borderRadius(9)
            .onClick(() => {
              this.toggleDroplet(this.quickFacet);
            })
        }

        TextInput({ placeholder: this.placeholderText, text: this.searchText })
          .layoutWeight(1)
          .height(34)
          .fontSize(13)
          .fontColor(getVisualSurface(this.galleryThemeId, this.isDarkMode).textPrimary)
          .placeholderColor(getVisualSurface(this.galleryThemeId, this.isDarkMode).textTertiary)
          .backgroundColor(Color.Transparent)
          .padding(0)
          .onEditChange((isEditing: boolean) => {
            this.setFocusSmooth(isEditing);
          })
          .onChange((val: string) => {
            if ((val.length > 0) !== (this.searchText.length > 0)) {
              try {
                this.getUIContext().animateTo({ curve: curves.interpolatingSpring(5, 1, 240, 17) }, () => {
                  this.searchText = val;
                });
              } catch (_e) {
                this.searchText = val;
              }
            } else {
              this.searchText = val;
            }
            this.onSearchTextChange(val);
          })

        if (this.searchText.length > 0) {
          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.xmark'))
              .fontSize(11)
              .fontColor([getVisualSurface(this.galleryThemeId, this.isDarkMode).textSecondary])
          }
          .width(22)
          .height(22)
          .backgroundColor(getVisualSurface(this.galleryThemeId, this.isDarkMode).pillBg)
          .onClick(() => {
            this.clearSearch();
          })
        }
      }
      .layoutWeight(1)
      .height(38)
      .padding({ left: 12, right: 9 })
      .backgroundColor(
        this.isFocused
          ? getVisualSurface(this.galleryThemeId, this.isDarkMode).bgCardSolid
          : themeCardSurface(this.galleryThemeId, this.isDarkMode, this.translucentCards)
      )
      .borderRadius(19)
      .border({
        width: this.isFocused ? 1.3 : 0.85,
        color: this.isFocused
          ? getVisualSurface(this.galleryThemeId, this.isDarkMode).accent
          : themeCardRim(this.galleryThemeId, this.isDarkMode, this.translucentCards),
      })
      .shadow({
        radius: this.isFocused ? 14 : 6,
        color: getVisualSurface(this.galleryThemeId, this.isDarkMode).shadow,
        offsetY: this.isFocused ? 3 : 1.5,
      })

      // Trailing Liquid Glass Filter Droplets (bud out when idle, melt smoothly back when focused/typing)
      Row({ space: 6 }) {
        Text('离线')
          .fontSize(11.5)
          .fontWeight(this.quickFacet === 'cached' ? FontWeight.Bold : FontWeight.Medium)
          .fontColor(
            this.quickFacet === 'cached'
              ? '#FFFFFF'
              : (this.isDarkMode ? '#34D399' : '#059669')
          )
          .width(48)
          .height(36)
          .textAlign(TextAlign.Center)
          .backgroundColor(
            this.quickFacet === 'cached'
              ? (this.isDarkMode ? '#10B981' : '#059669')
              : themeCardSurface(this.galleryThemeId, this.isDarkMode, this.translucentCards)
          )
          .borderRadius(18)
          .border({
            width: 0.85,
            color: this.quickFacet === 'cached'
              ? (this.isDarkMode ? '#10B981' : '#059669')
              : themeCardRim(this.galleryThemeId, this.isDarkMode, this.translucentCards),
          })
          .onClick(() => {
            this.toggleDroplet('cached');
          })

        Text('热评')
          .fontSize(11.5)
          .fontWeight(this.quickFacet === 'has_comment' ? FontWeight.Bold : FontWeight.Medium)
          .fontColor(
            this.quickFacet === 'has_comment'
              ? '#FFFFFF'
              : getVisualSurface(this.galleryThemeId, this.isDarkMode).accent
          )
          .width(48)
          .height(36)
          .textAlign(TextAlign.Center)
          .backgroundColor(
            this.quickFacet === 'has_comment'
              ? getVisualSurface(this.galleryThemeId, this.isDarkMode).accent
              : themeCardSurface(this.galleryThemeId, this.isDarkMode, this.translucentCards)
          )
          .borderRadius(18)
          .border({
            width: 0.85,
            color: this.quickFacet === 'has_comment'
              ? getVisualSurface(this.galleryThemeId, this.isDarkMode).accent
              : themeCardRim(this.galleryThemeId, this.isDarkMode, this.translucentCards),
          })
          .onClick(() => {
            this.toggleDroplet('has_comment');
          })
      }
      .width(this.shouldShowDroplets() ? 102 : 0)
      .opacity(this.shouldShowDroplets() ? 1.0 : 0.0)
      .scale({
        x: this.shouldShowDroplets() ? 1.0 : 0.55,
        y: this.shouldShowDroplets() ? 1.0 : 0.55,
      })
      .clip(true)
    }
    .width('100%')
    .scale({ x: this.arriveScale, y: this.arriveScale })
    .opacity(this.arriveAlpha)
  }
}
