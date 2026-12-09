import { curves, uiMaterial } from '@kit.ArkUI';
import { GalleryAmbientTheme, MotionSpringStyle, ToastKind } from '../model/DouyinModels';

/**
 * Shared visual tokens for LumisGlint 2.0:
 * - 6 curated Gallery Ambient Light palettes (Sky, Paper, Celadon, Blossom, Sage, Slate)
 * - Native API 26 HarmonyOS 7 Immersive Liquid Glass material presets
 * - 120Hz Bouncy (underdamped) & Linear Spring (critically-damped) physics curves
 * - iOS-inspired adaptive color math for Gallery Tags
 */

export interface GalleryAmbientPalette {
  id: GalleryAmbientTheme;
  title: string;
  subtitle: string;
  bgTop: string;
  bgBase: string;
  bgBottom: string;
  glowA: string;
  glowAMid: string;
  glowB: string;
  glowBMid: string;
  glowC: string;
  dotA: string;
  dotB: string;
  cardBg: string;
  inputBg: string;
  pillBg: string;
  border: string;
  divider: string;
  shadow: string;
  textPrimary: string;
  textSecondary: string;
  textTertiary: string;
  dockMask: string;
  glassTint: string;
  sheetTint: string;
}

export const GALLERY_AMBIENT_THEMES: GalleryAmbientPalette[] = [
  {
    id: 'sky',
    title: '晴空纯净',
    subtitle: '雾蓝液态玻璃',
    bgTop: '#FFFFFF',
    bgBase: '#F1F3F5',
    bgBottom: '#EAEFF5',
    glowA: 'rgba(147, 197, 253, 0.0)',
    glowAMid: 'rgba(147, 197, 253, 0.0)',
    glowB: 'rgba(191, 219, 254, 0.0)',
    glowBMid: 'rgba(191, 219, 254, 0.0)',
    glowC: 'rgba(224, 231, 255, 0.0)',
    dotA: '#0A59F7',
    dotB: '#93C5FD',
    cardBg: '#FFFFFF',
    inputBg: '#F1F3F5',
    pillBg: '#EBECEF',
    border: 'rgba(15, 23, 42, 0.08)',
    divider: 'rgba(15, 23, 42, 0.07)',
    shadow: 'rgba(15, 23, 42, 0.04)',
    textPrimary: '#111827',
    textSecondary: '#4B5563',
    textTertiary: '#9CA3AF',
    dockMask: '#CCF1F3F5',
    glassTint: '',
    sheetTint: '',
  },
  {
    id: 'paper',
    title: '棉纸暖白',
    subtitle: '杏青双角宣纸光',
    bgTop: '#FAF6EE',
    bgBase: '#F7F2E8',
    bgBottom: '#F2EBDD',
    glowA: 'rgba(240, 209, 180, 0.54)',
    glowAMid: 'rgba(240, 209, 180, 0.22)',
    glowB: 'rgba(205, 222, 220, 0.58)',
    glowBMid: 'rgba(205, 222, 220, 0.22)',
    glowC: 'rgba(228, 213, 192, 0.34)',
    dotA: '#F0D1B4',
    dotB: '#CDDEDC',
    cardBg: 'rgba(255, 252, 246, 0.88)',
    inputBg: 'rgba(235, 224, 206, 0.46)',
    pillBg: 'rgba(232, 221, 203, 0.62)',
    border: 'rgba(158, 134, 107, 0.22)',
    divider: 'rgba(158, 134, 107, 0.16)',
    shadow: 'rgba(120, 96, 68, 0.09)',
    textPrimary: '#24201C',
    textSecondary: '#575049',
    textTertiary: '#847B70',
    dockMask: '#CCF7F2E8',
    glassTint: 'rgba(255, 250, 240, 0.36)',
    sheetTint: 'rgba(250, 245, 236, 0.62)',
  },
  {
    id: 'celadon',
    title: '雾霭青瓷',
    subtitle: '宋瓷冰青冷玉光',
    bgTop: '#F3F8F7',
    bgBase: '#ECF4F2',
    bgBottom: '#E3EEEC',
    glowA: 'rgba(182, 226, 220, 0.56)',
    glowAMid: 'rgba(182, 226, 220, 0.22)',
    glowB: 'rgba(202, 224, 245, 0.54)',
    glowBMid: 'rgba(202, 224, 245, 0.20)',
    glowC: 'rgba(216, 238, 231, 0.36)',
    dotA: '#99D5CE',
    dotB: '#BFDBFE',
    cardBg: 'rgba(252, 255, 254, 0.88)',
    inputBg: 'rgba(210, 228, 225, 0.44)',
    pillBg: 'rgba(206, 226, 223, 0.58)',
    border: 'rgba(84, 132, 126, 0.20)',
    divider: 'rgba(84, 132, 126, 0.15)',
    shadow: 'rgba(42, 92, 86, 0.08)',
    textPrimary: '#182826',
    textSecondary: '#465D5A',
    textTertiary: '#738B88',
    dockMask: '#CCECF4F2',
    glassTint: 'rgba(242, 250, 248, 0.36)',
    sheetTint: 'rgba(238, 247, 245, 0.62)',
  },
  {
    id: 'blossom',
    title: '晚樱柔粉',
    subtitle: '暮樱丝绸香槟霞',
    bgTop: '#FCF5F7',
    bgBase: '#F9EFF2',
    bgBottom: '#F4E6EB',
    glowA: 'rgba(246, 200, 216, 0.54)',
    glowAMid: 'rgba(246, 200, 216, 0.21)',
    glowB: 'rgba(244, 225, 198, 0.56)',
    glowBMid: 'rgba(244, 225, 198, 0.22)',
    glowC: 'rgba(235, 212, 236, 0.36)',
    dotA: '#F4A6C1',
    dotB: '#F2D2A9',
    cardBg: 'rgba(255, 252, 253, 0.88)',
    inputBg: 'rgba(238, 218, 225, 0.44)',
    pillBg: 'rgba(238, 216, 224, 0.58)',
    border: 'rgba(172, 114, 134, 0.20)',
    divider: 'rgba(172, 114, 134, 0.15)',
    shadow: 'rgba(132, 74, 96, 0.08)',
    textPrimary: '#2B1D22',
    textSecondary: '#614B53',
    textTertiary: '#917A82',
    dockMask: '#CCF9EFF2',
    glassTint: 'rgba(255, 246, 249, 0.36)',
    sheetTint: 'rgba(252, 242, 245, 0.62)',
  },
  {
    id: 'sage',
    title: '暮林松影',
    subtitle: '晨雾苔绿麦穗光',
    bgTop: '#F4F7F2',
    bgBase: '#EEF3EC',
    bgBottom: '#E6EDE3',
    glowA: 'rgba(202, 228, 197, 0.56)',
    glowAMid: 'rgba(202, 228, 197, 0.22)',
    glowB: 'rgba(236, 225, 192, 0.56)',
    glowBMid: 'rgba(236, 225, 192, 0.22)',
    glowC: 'rgba(212, 230, 220, 0.36)',
    dotA: '#9EC998',
    dotB: '#E2D09B',
    cardBg: 'rgba(252, 255, 251, 0.88)',
    inputBg: 'rgba(218, 229, 215, 0.46)',
    pillBg: 'rgba(214, 227, 211, 0.60)',
    border: 'rgba(98, 128, 96, 0.20)',
    divider: 'rgba(98, 128, 96, 0.15)',
    shadow: 'rgba(62, 92, 60, 0.08)',
    textPrimary: '#1D281F',
    textSecondary: '#4B5D4E',
    textTertiary: '#788B7B',
    dockMask: '#CCEEF3EC',
    glassTint: 'rgba(244, 250, 242, 0.36)',
    sheetTint: 'rgba(240, 247, 238, 0.62)',
  },
  {
    id: 'slate',
    title: '月光石板',
    subtitle: '北欧银蓝美术馆',
    bgTop: '#F3F6FB',
    bgBase: '#EDF2F8',
    bgBottom: '#E5ECF5',
    glowA: 'rgba(194, 219, 250, 0.58)',
    glowAMid: 'rgba(194, 219, 250, 0.22)',
    glowB: 'rgba(216, 208, 246, 0.54)',
    glowBMid: 'rgba(216, 208, 246, 0.20)',
    glowC: 'rgba(214, 228, 244, 0.36)',
    dotA: '#93B9F4',
    dotB: '#C4B5FD',
    cardBg: 'rgba(252, 254, 255, 0.88)',
    inputBg: 'rgba(215, 224, 238, 0.46)',
    pillBg: 'rgba(212, 222, 238, 0.60)',
    border: 'rgba(94, 116, 152, 0.20)',
    divider: 'rgba(94, 116, 152, 0.15)',
    shadow: 'rgba(54, 74, 108, 0.08)',
    textPrimary: '#192231',
    textSecondary: '#48556B',
    textTertiary: '#78869C',
    dockMask: '#CCEDF2F8',
    glassTint: 'rgba(243, 247, 253, 0.36)',
    sheetTint: 'rgba(239, 244, 252, 0.62)',
  },
];

export function getAmbientPalette(themeId?: string): GalleryAmbientPalette {
  const raw = themeId || (AppStorage.get<string>('galleryThemeId') ?? 'sky');
  for (let i = 0; i < GALLERY_AMBIENT_THEMES.length; i++) {
    if (GALLERY_AMBIENT_THEMES[i].id === raw) {
      return GALLERY_AMBIENT_THEMES[i];
    }
  }
  return GALLERY_AMBIENT_THEMES[1]; // paper fallback
}

// Legacy exports kept intact for backward compatibility across components
export const PAPER_BG_BASE: string = '#F7F2E8';
export const PAPER_BG_TOP: string = '#FAF6EE';
export const PAPER_BG_BOTTOM: string = '#F2EBDD';
export const PAPER_CARD_BG: string = 'rgba(255, 252, 246, 0.88)';
export const PAPER_CARD_SOLID: string = '#FDFBF5';
export const PAPER_INPUT_BG: string = 'rgba(235, 224, 206, 0.46)';
export const PAPER_PILL_BG: string = 'rgba(232, 221, 203, 0.62)';
export const PAPER_BORDER: string = 'rgba(158, 134, 107, 0.22)';
export const PAPER_DIVIDER: string = 'rgba(158, 134, 107, 0.16)';
export const PAPER_SHADOW: string = 'rgba(120, 96, 68, 0.09)';
export const PAPER_SHADOW_FLOAT: string = 'rgba(110, 84, 56, 0.14)';
export const PAPER_TEXT_PRIMARY: string = '#24201C';
export const PAPER_TEXT_SECONDARY: string = '#575049';
export const PAPER_TEXT_TERTIARY: string = '#847B70';
export const PAPER_DOCK_MASK: string = '#CCF7F2E8';
export const PAPER_CAPSULE_BG: string = 'rgba(255, 251, 244, 0.90)';

export function themeBaseBg(paper: boolean): ResourceColor {
  return paper ? getAmbientPalette().bgBase : $r('app.color.page_bg');
}

export function themeDockMask(paper: boolean): string {
  return paper ? getAmbientPalette().dockMask : '#CCF1F3F5';
}

export function themeBorderColor(paper: boolean): string {
  return paper ? getAmbientPalette().border : 'rgba(15,23,42,0.08)';
}

export function themeCardBg(paper: boolean): ResourceColor {
  return paper ? getAmbientPalette().cardBg : $r('app.color.card_bg');
}

export function themeInputBg(paper: boolean): ResourceColor {
  return paper ? getAmbientPalette().inputBg : $r('app.color.input_bg');
}

export function themePillBg(paper: boolean): ResourceColor {
  return paper ? getAmbientPalette().pillBg : $r('app.color.pill_bg');
}

export function themeDividerColor(paper: boolean): ResourceColor {
  return paper ? getAmbientPalette().divider : $r('app.color.divider');
}

export function themeTextPrimary(paper: boolean): ResourceColor {
  return paper ? getAmbientPalette().textPrimary : $r('app.color.text_primary');
}

export function themeTextSecondary(paper: boolean): ResourceColor {
  return paper ? getAmbientPalette().textSecondary : $r('app.color.text_secondary');
}

export function themeTextTertiary(paper: boolean): ResourceColor {
  return paper ? getAmbientPalette().textTertiary : $r('app.color.text_tertiary');
}

export function themeCardShadow(isDark: boolean, paper: boolean): string {
  if (isDark) {
    return 'rgba(0,0,0,0.32)';
  }
  return paper ? getAmbientPalette().shadow : 'rgba(15,23,42,0.04)';
}

// ---------------------------------------------------------------- Native API 26 Liquid Glass Materials
// Important API 26 rule: do NOT layer opaque backgroundColor or trailing shadow() over systemMaterial,
// otherwise the RenderService refractive filter and specular edges get occluded.

let cachedImmersiveSupport: boolean | null = null;

export function isImmersiveGlassSupported(): boolean {
  if (cachedImmersiveSupport !== null) {
    return cachedImmersiveSupport;
  }
  try {
    cachedImmersiveSupport = uiMaterial.isImmersiveMaterialSupported();
  } catch {
    cachedImmersiveSupport = false;
  }
  return cachedImmersiveSupport;
}

/** Translucent floating pill / dock / capsule with real refraction, elastic press, and specular light. */
export function glassFloatingCapsule(
  interactive: boolean = true,
  paperTheme: boolean = false,
  colorInvert: boolean = false
): uiMaterial.ImmersiveMaterial {
  const tint = paperTheme ? (getAmbientPalette().glassTint || 'rgba(255, 250, 240, 0.36)') : undefined;
  return new uiMaterial.ImmersiveMaterial({
    style: uiMaterial.ImmersiveStyle.THIN,
    materialColor: tint,
    colorInvert: colorInvert,
    applyShadow: true,
    interactive: interactive,
    lightEffect: interactive ? { color: Color.White } : null,
  });
}

/** Ultra-thin optical glass lens for dark media overlays (Roam action rail, badges, lens sliders). */
export function glassUltraThinLens(
  interactive: boolean = true,
  colorInvert: boolean = false,
  tint?: ResourceColor
): uiMaterial.ImmersiveMaterial {
  return new uiMaterial.ImmersiveMaterial({
    style: uiMaterial.ImmersiveStyle.ULTRA_THIN,
    materialColor: tint,
    colorInvert: colorInvert,
    applyShadow: true,
    interactive: interactive,
    lightEffect: interactive ? { color: Color.White } : null,
  });
}

/** Thick frosted glass surface for bindSheet drawers (Manual Input, Tag Sheet, Roam Comments, Storage). */
export function glassSheetSurface(paperTheme: boolean = false): uiMaterial.ImmersiveMaterial {
  const tint = paperTheme ? (getAmbientPalette().sheetTint || 'rgba(250, 245, 236, 0.62)') : undefined;
  return new uiMaterial.ImmersiveMaterial({
    style: uiMaterial.ImmersiveStyle.THICK,
    materialColor: tint,
    applyShadow: true,
    interactive: false,
  });
}

/** Translucent semantic glass toast so background colors softly refract beneath the notification. */
export function glassToastSurface(kind: ToastKind): uiMaterial.ImmersiveMaterial {
  let tint = 'rgba(24, 30, 42, 0.78)';
  if (kind === 'success') {
    tint = 'rgba(6, 95, 70, 0.78)';
  } else if (kind === 'error') {
    tint = 'rgba(153, 27, 27, 0.80)';
  } else if (kind === 'warning') {
    tint = 'rgba(146, 64, 14, 0.80)';
  }
  return new uiMaterial.ImmersiveMaterial({
    style: uiMaterial.ImmersiveStyle.THIN,
    materialColor: tint,
    applyShadow: true,
    interactive: true,
    lightEffect: { color: Color.White },
  });
}

// ---------------------------------------------------------------- iOS-Inspired Adaptive Tag Colors

export interface TagPresetColor {
  name: string;
  hex: string;
}

export const TAG_COLOR_PRESETS: TagPresetColor[] = [
  { name: '绯红', hex: '#EF4444' },
  { name: '暖橘', hex: '#F97316' },
  { name: '琥珀', hex: '#EAB308' },
  { name: '松绿', hex: '#10B981' },
  { name: '天青', hex: '#06B6D4' },
  { name: '钴蓝', hex: '#0A59F7' },
  { name: '鸢尾', hex: '#8B5CF6' },
  { name: '暖灰', hex: '#64748B' },
];

function parseHexRgb(hex: string): [number, number, number] {
  const clean = (hex || '').trim().replace(/^#/, '');
  if (clean.length === 8) {
    // HarmonyOS HdsColorPicker may return #AARRGGBB
    const r = parseInt(clean.slice(2, 4), 16);
    const g = parseInt(clean.slice(4, 6), 16);
    const b = parseInt(clean.slice(6, 8), 16);
    if (!isNaN(r) && !isNaN(g) && !isNaN(b)) {
      return [r, g, b];
    }
  }
  if (clean.length === 6) {
    const r = parseInt(clean.slice(0, 2), 16);
    const g = parseInt(clean.slice(2, 4), 16);
    const b = parseInt(clean.slice(4, 6), 16);
    if (!isNaN(r) && !isNaN(g) && !isNaN(b)) {
      return [r, g, b];
    }
  }
  if (clean.length === 3) {
    const r = parseInt(clean[0] + clean[0], 16);
    const g = parseInt(clean[1] + clean[1], 16);
    const b = parseInt(clean[2] + clean[2], 16);
    if (!isNaN(r) && !isNaN(g) && !isNaN(b)) {
      return [r, g, b];
    }
  }
  return [10, 89, 247];
}

export function normalizeTagHex(raw: string): string {
  const rgb = parseHexRgb(raw);
  const h = (n: number): string => Math.max(0, Math.min(255, Math.round(n))).toString(16).padStart(2, '0').toUpperCase();
  return `#${h(rgb[0])}${h(rgb[1])}${h(rgb[2])}`;
}

export function tagSoftBg(hex: string, isDark: boolean): string {
  const rgb = parseHexRgb(hex);
  return `rgba(${rgb[0]},${rgb[1]},${rgb[2]},${isDark ? 0.24 : 0.13})`;
}

export function tagBorderRim(hex: string, isDark: boolean): string {
  const rgb = parseHexRgb(hex);
  return `rgba(${rgb[0]},${rgb[1]},${rgb[2]},${isDark ? 0.45 : 0.28})`;
}

/** Ensures readable tinted label color across Light, Dark, and Paper surfaces even for very bright/dark picks. */
export function tagReadableText(hex: string, isDark: boolean): string {
  const rgb = parseHexRgb(hex);
  const lum = (0.299 * rgb[0] + 0.587 * rgb[1] + 0.114 * rgb[2]) / 255;
  if (isDark) {
    if (lum < 0.48) {
      const lift = (v: number): number => Math.min(255, Math.round(v + (255 - v) * 0.48));
      return `rgb(${lift(rgb[0])},${lift(rgb[1])},${lift(rgb[2])})`;
    }
    return `rgb(${rgb[0]},${rgb[1]},${rgb[2]})`;
  }
  if (lum > 0.68) {
    const dim = (v: number): number => Math.max(0, Math.round(v * 0.62));
    return `rgb(${dim(rgb[0])},${dim(rgb[1])},${dim(rgb[2])})`;
  }
  return `rgb(${rgb[0]},${rgb[1]},${rgb[2]})`;
}

/** High-contrast foreground (white or charcoal) for solid-filled color tags. */
export function tagSolidFg(hex: string): string {
  const rgb = parseHexRgb(hex);
  const lum = (0.299 * rgb[0] + 0.587 * rgb[1] + 0.114 * rgb[2]) / 255;
  return lum > 0.68 ? '#18181B' : '#FFFFFF';
}

// ---------------------------------------------------------------- 120Hz Spring Physics Presets
// Supports both Bouncy (underdamped spring) and Linear Spring (critically-damped crisp linear settle).

/** Quick tactile compression when finger presses down onto a card or floating button. */
export const SPRING_CARD_PRESS: ICurve = curves.interpolatingSpring(0, 1, 360, 32);
export const LINEAR_CARD_PRESS: ICurve = curves.interpolatingSpring(0, 1, 440, 42);

/** Signature underdamped elastic rebound vs critically-damped linear spring settle. */
export const SPRING_CARD_RELEASE: ICurve = curves.interpolatingSpring(2.0, 1, 235, 16.5);
export const LINEAR_CARD_RELEASE: ICurve = curves.interpolatingSpring(0, 1, 340, 37);

/** Horizontal Swiper curve: Bouncy vs Linear Spring (crisp zero-overshoot glide). */
export const SPRING_SWIPE_PAGE: ICurve = curves.interpolatingSpring(0, 1, 245, 27);
export const LINEAR_SWIPE_PAGE: ICurve = curves.interpolatingSpring(0, 1, 360, 38);

/** Vertical Douyin feed flick curve: Bouncy vs Linear Spring. */
export const SPRING_SWIPE_FEED: ICurve = curves.interpolatingSpring(0, 1, 255, 28);
export const LINEAR_SWIPE_FEED: ICurve = curves.interpolatingSpring(0, 1, 380, 39);

/** Fluid traveling lens curve for segmented glass pills & indicator sliders. */
export const SPRING_LENS_GLIDE: ICurve = curves.responsiveSpringMotion(0.28, 0.86);
export const LINEAR_LENS_GLIDE: ICurve = curves.responsiveSpringMotion(0.20, 1.0);

/** Playful underdamped burst for double-tap favorite heart animation. */
export const SPRING_HEART_BURST: ICurve = curves.springMotion(0.32, 0.58);

/** Crisp snap-back for pull-to-dismiss viewer gestures. */
export const SPRING_DISMISS_BACK: ICurve = curves.responsiveSpringMotion(0.24, 0.90);

/** Buoyant underdamped pop vs linear spring pop for badges, chips, search bar. */
export const SPRING_POP_IN: ICurve = curves.springMotion(0.26, 0.76);
export const LINEAR_POP_IN: ICurve = curves.responsiveSpringMotion(0.18, 1.0);

/** Fast crisp enter spring for sheets & full-screen modals (snappy <220ms feel, never sluggish). */
export const SPRING_SHEET_ENTER: ICurve = curves.springMotion(0.26, 0.84);
export const LINEAR_SHEET_ENTER: ICurve = curves.responsiveSpringMotion(0.20, 1.0);

/** Crisp damped exit spring (clean, instant settle with zero wobble). */
export const SPRING_SHEET_EXIT: ICurve = curves.springMotion(0.20, 0.96);
export const LINEAR_SHEET_EXIT: ICurve = curves.responsiveSpringMotion(0.17, 1.0);

/** Tactile micro-bounce for category filter chips & pills. */
export const SPRING_CHIP_BOUNCE: ICurve = curves.springMotion(0.26, 0.70);

/** Smooth elastic reveal for cold-start splash handoff. */
export const SPRING_SPLASH_REVEAL: ICurve = curves.springMotion(0.42, 0.86);

export function isLinearMotion(style?: string): boolean {
  const s = style || (AppStorage.get<string>('motionStyle') ?? 'bouncy');
  return s === 'linear';
}

export function activeCardPressCurve(style?: MotionSpringStyle | string): ICurve {
  return isLinearMotion(style) ? LINEAR_CARD_PRESS : SPRING_CARD_PRESS;
}

export function activeCardReleaseCurve(style?: MotionSpringStyle | string): ICurve {
  return isLinearMotion(style) ? LINEAR_CARD_RELEASE : SPRING_CARD_RELEASE;
}

export function activeSwipePageCurve(style?: MotionSpringStyle | string): ICurve {
  return isLinearMotion(style) ? LINEAR_SWIPE_PAGE : SPRING_SWIPE_PAGE;
}

export function activeSwipeFeedCurve(style?: MotionSpringStyle | string): ICurve {
  return isLinearMotion(style) ? LINEAR_SWIPE_FEED : SPRING_SWIPE_FEED;
}

export function activeLensGlideCurve(style?: MotionSpringStyle | string): ICurve {
  return isLinearMotion(style) ? LINEAR_LENS_GLIDE : SPRING_LENS_GLIDE;
}

export function activePopCurve(style?: MotionSpringStyle | string): ICurve {
  return isLinearMotion(style) ? LINEAR_POP_IN : SPRING_POP_IN;
}

export function activeSheetEnterCurve(style?: MotionSpringStyle | string): ICurve {
  return isLinearMotion(style) ? LINEAR_SHEET_ENTER : SPRING_SHEET_ENTER;
}

export function activeSheetExitCurve(style?: MotionSpringStyle | string): ICurve {
  return isLinearMotion(style) ? LINEAR_SHEET_EXIT : SPRING_SHEET_EXIT;
}

/** Fast modal/viewer transition: snappy float-in (~180ms) + crisp exit; respects linear spring mode. */
export function springModalTransition(style?: MotionSpringStyle | string): TransitionEffect {
  const linear = isLinearMotion(style);
  return TransitionEffect.asymmetric(
    TransitionEffect.OPACITY
      .combine(TransitionEffect.scale({ x: linear ? 0.96 : 0.94, y: linear ? 0.96 : 0.94 }))
      .animation({ curve: linear ? LINEAR_SHEET_ENTER : SPRING_SHEET_ENTER }),
    TransitionEffect.OPACITY
      .combine(TransitionEffect.scale({ x: 0.97, y: 0.97 }))
      .animation({ curve: linear ? LINEAR_SHEET_EXIT : SPRING_SHEET_EXIT })
  );
}

/** Bottom-up sheet transition (Author Profile, Roam Comments, Select Sheet); respects linear spring mode. */
export function springSheetSlideUpTransition(style?: MotionSpringStyle | string): TransitionEffect {
  const linear = isLinearMotion(style);
  return TransitionEffect.asymmetric(
    TransitionEffect.move(TransitionEdge.BOTTOM)
      .combine(TransitionEffect.OPACITY)
      .animation({ curve: linear ? LINEAR_SHEET_ENTER : SPRING_SHEET_ENTER }),
    TransitionEffect.move(TransitionEdge.BOTTOM)
      .combine(TransitionEffect.OPACITY)
      .animation({ curve: linear ? LINEAR_SHEET_EXIT : SPRING_SHEET_EXIT })
  );
}

/** Top toast banner transition. */
export function springToastTransition(style?: MotionSpringStyle | string): TransitionEffect {
  const linear = isLinearMotion(style);
  return TransitionEffect.asymmetric(
    TransitionEffect.OPACITY
      .combine(TransitionEffect.translate({ y: -20 }))
      .combine(TransitionEffect.scale({ x: linear ? 0.96 : 0.92, y: linear ? 0.96 : 0.92 }))
      .animation({ curve: linear ? LINEAR_POP_IN : SPRING_POP_IN }),
    TransitionEffect.OPACITY
      .combine(TransitionEffect.translate({ y: -12 }))
      .animation({ curve: linear ? LINEAR_SHEET_EXIT : SPRING_SHEET_EXIT })
  );
}

/** Toolbar/searchbar reveal transition. */
export function springToolbarTransition(style?: MotionSpringStyle | string): TransitionEffect {
  const linear = isLinearMotion(style);
  return TransitionEffect.asymmetric(
    TransitionEffect.OPACITY
      .combine(TransitionEffect.translate({ y: -8 }))
      .combine(TransitionEffect.scale({ x: 0.98, y: 0.98 }))
      .animation({ curve: linear ? LINEAR_POP_IN : SPRING_POP_IN }),
    TransitionEffect.OPACITY
      .combine(TransitionEffect.translate({ y: -6 }))
      .animation({ curve: linear ? LINEAR_SHEET_EXIT : SPRING_SHEET_EXIT })
  );
}

/** Floating badge / pause indicator pop transition. */
export function springBadgeTransition(style?: MotionSpringStyle | string): TransitionEffect {
  const linear = isLinearMotion(style);
  return TransitionEffect.asymmetric(
    TransitionEffect.OPACITY
      .combine(TransitionEffect.scale({ x: linear ? 0.85 : 0.74, y: linear ? 0.85 : 0.74 }))
      .animation({ curve: linear ? LINEAR_POP_IN : SPRING_POP_IN }),
    TransitionEffect.OPACITY
      .combine(TransitionEffect.scale({ x: 0.88, y: 0.88 }))
      .animation({ curve: linear ? LINEAR_SHEET_EXIT : SPRING_SHEET_EXIT })
  );
}
