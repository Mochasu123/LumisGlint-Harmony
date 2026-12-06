import { curves } from '@kit.ArkUI';

/**
 * Shared visual tokens for the optional "棉纸暖白 (Paper)" gallery theme
 * and native 120Hz underdamped spring physics presets (RenderService-backed, 0% idle CPU).
 */

// ---------------------------------------------------------------- "棉纸暖白 (Paper)" Palette
// Faithful to the cotton-rag paper + apricot/mist-teal diffused ambient light palette.
export const PAPER_BG_BASE: string = '#F7F2E8';
export const PAPER_BG_TOP: string = '#FAF6EE';
export const PAPER_BG_BOTTOM: string = '#F2EBDD';
export const PAPER_CARD_BG: string = 'rgba(255, 252, 246, 0.86)';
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

export function themeCardBg(paper: boolean): ResourceColor {
  return paper ? PAPER_CARD_BG : $r('app.color.card_bg');
}

export function themeInputBg(paper: boolean): ResourceColor {
  return paper ? PAPER_INPUT_BG : $r('app.color.input_bg');
}

export function themePillBg(paper: boolean): ResourceColor {
  return paper ? PAPER_PILL_BG : $r('app.color.pill_bg');
}

export function themeDividerColor(paper: boolean): ResourceColor {
  return paper ? PAPER_DIVIDER : $r('app.color.divider');
}

export function themeTextPrimary(paper: boolean): ResourceColor {
  return paper ? PAPER_TEXT_PRIMARY : $r('app.color.text_primary');
}

export function themeTextSecondary(paper: boolean): ResourceColor {
  return paper ? PAPER_TEXT_SECONDARY : $r('app.color.text_secondary');
}

export function themeTextTertiary(paper: boolean): ResourceColor {
  return paper ? PAPER_TEXT_TERTIARY : $r('app.color.text_tertiary');
}

export function themeCardShadow(isDark: boolean, paper: boolean): string {
  if (isDark) {
    return 'rgba(0,0,0,0.32)';
  }
  return paper ? PAPER_SHADOW : 'rgba(15,23,42,0.04)';
}

// ---------------------------------------------------------------- Underdamped Spring Physics
// Native C++ 120Hz curves following Hooke's law F = -k(x - target) - c·v with asymmetric damping:
// buoyant underdamped enter/release (slight natural overshoot), near-critical smooth exit.

/** Quick tactile compression when finger presses down onto a card or floating button. */
export const SPRING_CARD_PRESS: ICurve = curves.interpolatingSpring(0, 1, 360, 32);

/** Signature underdamped elastic rebound on finger release (initial impulse + gentle overshoot). */
export const SPRING_CARD_RELEASE: ICurve = curves.interpolatingSpring(2.0, 1, 235, 16.5);

/** Buoyant underdamped pop for badges, chips, search bar, and floating banners. */
export const SPRING_POP_IN: ICurve = curves.springMotion(0.32, 0.72);

/** Asymmetric enter spring for sheets & full-screen modals (light natural overshoot). */
export const SPRING_SHEET_ENTER: ICurve = curves.springMotion(0.38, 0.78);

/** Asymmetric exit spring (near-critical damping: clean, crisp settle with zero wobble). */
export const SPRING_SHEET_EXIT: ICurve = curves.springMotion(0.26, 0.96);

/** Tactile micro-bounce for category filter chips & pills. */
export const SPRING_CHIP_BOUNCE: ICurve = curves.springMotion(0.28, 0.68);

/** Smooth elastic reveal for cold-start splash handoff. */
export const SPRING_SPLASH_REVEAL: ICurve = curves.springMotion(0.46, 0.84);

/** Asymmetric modal/viewer transition: gentle spring-in + crisp damped exit. */
export function springModalTransition(): TransitionEffect {
  return TransitionEffect.asymmetric(
    TransitionEffect.OPACITY
      .combine(TransitionEffect.scale({ x: 0.92, y: 0.92 }))
      .combine(TransitionEffect.translate({ y: 14 }))
      .animation({ curve: SPRING_SHEET_ENTER }),
    TransitionEffect.OPACITY
      .combine(TransitionEffect.scale({ x: 0.96, y: 0.96 }))
      .animation({ curve: SPRING_SHEET_EXIT })
  );
}

/** Asymmetric bottom-up sheet transition (e.g. Author Profile, Select Sheet). */
export function springSheetSlideUpTransition(): TransitionEffect {
  return TransitionEffect.asymmetric(
    TransitionEffect.move(TransitionEdge.BOTTOM)
      .combine(TransitionEffect.OPACITY)
      .animation({ curve: SPRING_SHEET_ENTER }),
    TransitionEffect.move(TransitionEdge.BOTTOM)
      .combine(TransitionEffect.OPACITY)
      .animation({ curve: SPRING_SHEET_EXIT })
  );
}

/** Asymmetric top toast banner transition with gentle underdamped bounce-in. */
export function springToastTransition(): TransitionEffect {
  return TransitionEffect.asymmetric(
    TransitionEffect.OPACITY
      .combine(TransitionEffect.translate({ y: -24 }))
      .combine(TransitionEffect.scale({ x: 0.92, y: 0.92 }))
      .animation({ curve: SPRING_POP_IN }),
    TransitionEffect.OPACITY
      .combine(TransitionEffect.translate({ y: -14 }))
      .animation({ curve: SPRING_SHEET_EXIT })
  );
}

/** Asymmetric toolbar/searchbar reveal transition. */
export function springToolbarTransition(): TransitionEffect {
  return TransitionEffect.asymmetric(
    TransitionEffect.OPACITY
      .combine(TransitionEffect.translate({ y: -10 }))
      .combine(TransitionEffect.scale({ x: 0.97, y: 0.97 }))
      .animation({ curve: SPRING_POP_IN }),
    TransitionEffect.OPACITY
      .combine(TransitionEffect.translate({ y: -6 }))
      .animation({ curve: SPRING_SHEET_EXIT })
  );
}

/** Asymmetric floating badge / pause indicator pop transition. */
export function springBadgeTransition(): TransitionEffect {
  return TransitionEffect.asymmetric(
    TransitionEffect.OPACITY
      .combine(TransitionEffect.scale({ x: 0.70, y: 0.70 }))
      .animation({ curve: SPRING_POP_IN }),
    TransitionEffect.OPACITY
      .combine(TransitionEffect.scale({ x: 0.86, y: 0.86 }))
      .animation({ curve: SPRING_SHEET_EXIT })
  );
}
