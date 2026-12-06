import {
  ConfigurationConstant,
  ShareExtensionAbility,
  UIExtensionContentSession,
  Want,
} from '@kit.AbilityKit';
import { systemShare } from '@kit.ShareKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const LOG_DOMAIN = 0x0000;
const LOG_TAG = 'ShareAbility';

export default class ShareAbility extends ShareExtensionAbility {
  private loadSavedThemeMode(): string {
    try {
      const target = `${this.context.filesDir}/app_prefs.json`;
      if (!fs.accessSync(target)) {
        return 'system';
      }
      const raw = fs.readTextSync(target);
      const obj = JSON.parse(raw) as Record<string, Object>;
      const mode = typeof obj['themeMode'] === 'string' ? (obj['themeMode'] as string) : 'system';
      if (mode === 'light' || mode === 'dark') {
        return mode;
      }
    } catch {
      // default to system
    }
    return 'system';
  }

  private resolveDarkMode(): boolean {
    const mode = this.loadSavedThemeMode();
    let target = ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET;
    if (mode === 'light') {
      target = ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT;
    } else if (mode === 'dark') {
      target = ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
    }
    try {
      this.context.getApplicationContext().setColorMode(target);
    } catch {
      // ignore if unsupported in extension context
    }
    if (mode === 'dark') {
      return true;
    }
    if (mode === 'light') {
      return false;
    }
    return this.context.config?.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
  }

  private extractFallbackText(want: Want): string {
    const parts: string[] = [];
    if (want.parameters) {
      const raw = want.parameters['sharedText'];
      if (typeof raw === 'string' && raw.trim().length > 0) {
        parts.push(raw.trim());
      }
    }
    if (want.uri && (want.uri.startsWith('http://') || want.uri.startsWith('https://'))) {
      parts.push(want.uri.trim());
    }
    return parts.join('\n');
  }

  private openReceiverPage(session: UIExtensionContentSession, sharedText: string): void {
    const storage = new LocalStorage();
    storage.setOrCreate('shareSession', session);
    storage.setOrCreate('sharedText', sharedText);
    storage.setOrCreate('isDarkMode', this.resolveDarkMode());
    try {
      session.loadContent('pages/ShareReceiver', storage);
    } catch (err) {
      hilog.error(LOG_DOMAIN, LOG_TAG, 'loadContent failed: %{public}s', String(err));
      void session.terminateSelfWithResult({
        resultCode: systemShare.ShareAbilityResultCode.CLOSE,
      });
    }
  }

  onSessionCreate(want: Want, session: UIExtensionContentSession): void {
    hilog.info(LOG_DOMAIN, LOG_TAG, 'onSessionCreate action=%{public}s', want.action ?? '');
    const fallback = this.extractFallbackText(want);
    try {
      systemShare.getSharedData(want).then((data: systemShare.SharedData) => {
        const parts: string[] = [];
        const records = data.getRecords();
        for (let i = 0; i < records.length; i++) {
          const rec = records[i];
          if (rec.content && rec.content.trim().length > 0) {
            parts.push(rec.content.trim());
          }
          if (rec.uri && (rec.uri.startsWith('http://') || rec.uri.startsWith('https://'))) {
            parts.push(rec.uri.trim());
          }
          if (rec.description && rec.description.trim().length > 0) {
            parts.push(rec.description.trim());
          }
          if (rec.title && rec.title.trim().length > 0 && rec.title.indexOf('http') >= 0) {
            parts.push(rec.title.trim());
          }
        }
        const merged = parts.length > 0 ? parts.join('\n') : fallback;
        hilog.info(LOG_DOMAIN, LOG_TAG, 'extracted shared text len=%{public}d', merged.length);
        this.openReceiverPage(session, merged);
      }).catch((err: Object) => {
        hilog.warn(LOG_DOMAIN, LOG_TAG, 'getSharedData failed: %{public}s', String(err));
        this.openReceiverPage(session, fallback);
      });
    } catch (err) {
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'getSharedData threw: %{public}s', String(err));
      this.openReceiverPage(session, fallback);
    }
  }

  onSessionDestroy(_session: UIExtensionContentSession): void {
    hilog.info(LOG_DOMAIN, LOG_TAG, 'onSessionDestroy');
  }
}
