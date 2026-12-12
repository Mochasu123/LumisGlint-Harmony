import { vibrator } from '@kit.SensorServiceKit';

/**
 * Four-tier HarmonyOS linear-motor tactile feedback engine (ported from LumiLedger).
 * Requires normal permission `ohos.permission.VIBRATE` in module.json5.
 */
export class HapticHelper {
  static enabled: boolean = true;
  private static lastTickMs: number = 0;

  private static fire(effectId: string, intensity: number): void {
    if (!HapticHelper.enabled) {
      return;
    }
    try {
      vibrator.startVibration(
        { type: 'preset', effectId: effectId, count: 1, intensity: intensity },
        { usage: 'touch' }
      ).catch(() => {});
    } catch (_e) {}
  }

  /** Ultra-crisp detent tick for tab lens switches, filmstrip scrubbing, header collapse (28ms throttle). */
  static tick(): void {
    const now = Date.now();
    if (now - HapticHelper.lastTickMs < 28) {
      return;
    }
    HapticHelper.lastTickMs = now;
    HapticHelper.fire('haptic.clock.timer', 55);
  }

  /** Light tactile tap for checkboxes, favorites, toggles, pills, and sheet dismiss settle. */
  static light(): void {
    HapticHelper.fire('haptic.effect.soft', 68);
  }

  /** Medium mechanical snap for double-tap hearts, 2x long-press, swipe-delete arming, confirm modal pop. */
  static medium(): void {
    HapticHelper.fire('haptic.effect.sharp', 82);
  }

  /** Firm confirmation thud for slide-to-confirm lock-in and destructive deletions. */
  static heavy(): void {
    HapticHelper.fire('haptic.effect.hard', 95);
  }
}
