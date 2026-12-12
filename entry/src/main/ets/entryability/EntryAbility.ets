/*
 * Copyright (c) 2026 Huawei Device Co., Ltd.
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 */

import { AbilityConstant, Configuration, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import { fileIo as fs } from '@kit.CoreFileKit';
import { systemShare } from '@kit.ShareKit';
import { StorageService } from '../service/StorageService';
import { HapticHelper } from '../utils/HapticHelper';
import { themeHeaderIsDark } from '../utils/ThemeAndSpring';

const DOMAIN = 0x0000;

export default class EntryAbility extends UIAbility {
  private mainWindow: window.Window | null = null;

  private loadSavedThemePrefs(): [string, string, string, boolean, boolean] {
    try {
      const target = `${this.context.filesDir}/app_prefs.json`;
      if (!fs.accessSync(target)) {
        return ['system', 'sky', 'bouncy', false, true];
      }
      const raw = fs.readTextSync(target);
      const obj = JSON.parse(raw) as Record<string, Object>;
      const modeRaw = typeof obj['themeMode'] === 'string' ? (obj['themeMode'] as string) : 'system';
      const mode = (modeRaw === 'light' || modeRaw === 'dark') ? modeRaw : 'system';
      const gtRaw = typeof obj['galleryTheme'] === 'string' ? (obj['galleryTheme'] as string) : '';
      let galleryTheme = 'sky';
      if (
        gtRaw === 'sky' ||
        gtRaw === 'paper' ||
        gtRaw === 'celadon' ||
        gtRaw === 'blossom' ||
        gtRaw === 'sage' ||
        gtRaw === 'slate'
      ) {
        galleryTheme = gtRaw;
      } else if (obj['paperGlow'] === true) {
        galleryTheme = 'paper';
      }
      const motionRaw = typeof obj['motionStyle'] === 'string' ? (obj['motionStyle'] as string) : 'bouncy';
      const motionStyle = motionRaw === 'linear' ? 'linear' : 'bouncy';
      const translucentCards = obj['translucentCards'] === true;
      const hapticFeedback = obj['hapticFeedback'] !== false;
      return [mode, galleryTheme, motionStyle, translucentCards, hapticFeedback];
    } catch {
      // default to system
    }
    return ['system', 'sky', 'bouncy', false, true];
  }

  private applyAppColorMode(themeMode: string): void {
    let target = ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET;
    if (themeMode === 'light') {
      target = ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT;
    } else if (themeMode === 'dark') {
      target = ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
    }
    try {
      this.context.getApplicationContext().setColorMode(target);
    } catch (err) {
      hilog.error(DOMAIN, 'testTag', 'Failed to set colorMode. Cause: %{public}s', JSON.stringify(err));
    }
  }

  private syncThemeFromColorMode(colorMode: ConfigurationConstant.ColorMode | undefined): void {
    const isDark = colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
    AppStorage.setOrCreate('isDarkMode', isDark);
    const prefTheme = AppStorage.get<string>('galleryThemePref') ?? 'sky';
    const hasAmbient = prefTheme !== 'sky';
    AppStorage.setOrCreate('paperGlowPref', hasAmbient);
    AppStorage.setOrCreate('paperThemeActive', hasAmbient);
    // Keep chosen living-shader theme active in BOTH Light and Dark modes!
    AppStorage.setOrCreate('galleryThemeId', prefTheme);
    if (this.mainWindow) {
      try {
        const useWhiteHeader = isDark || themeHeaderIsDark(prefTheme, isDark);
        void this.mainWindow.setWindowSystemBarProperties({
          statusBarColor: '#00000000',
          statusBarContentColor: useWhiteHeader ? '#FFFFFF' : '#1A130D',
          navigationBarColor: '#00000000',
          navigationBarContentColor: isDark ? '#FFFFFF' : '#111827',
        });
      } catch {
        // ignore if window already destroyed
      }
    }
  }

  private publishSharedText(text: string): void {
    const clean = text.trim();
    if (!clean) {
      return;
    }
    const prevTick = AppStorage.get<number>('pendingSharedTick') ?? 0;
    AppStorage.setOrCreate('pendingSharedText', clean);
    AppStorage.setOrCreate('pendingSharedTick', prevTick + 1);
    hilog.info(DOMAIN, 'testTag', 'Received shared text len=%{public}d', clean.length);
  }

  private handleIncomingShareWant(want: Want | undefined): void {
    if (!want) {
      return;
    }
    if (want.parameters && want.parameters['fromSharePanel'] === true) {
      const openTab = typeof want.parameters['openTab'] === 'number'
        ? (want.parameters['openTab'] as number)
        : -1;
      const errMsg = typeof want.parameters['shareErrorMsg'] === 'string'
        ? (want.parameters['shareErrorMsg'] as string)
        : '';
      if (openTab >= 0) {
        AppStorage.setOrCreate('pendingShareOpenTab', openTab);
      }
      if (errMsg.trim().length > 0) {
        AppStorage.setOrCreate('pendingShareErrorMsg', errMsg.trim());
      }
      const prevTick = AppStorage.get<number>('pendingSharedTick') ?? 0;
      AppStorage.setOrCreate('pendingSharedTick', prevTick + 1);
      hilog.info(DOMAIN, 'testTag', 'Launched from ShareAbility openTab=%{public}d', openTab);
      return;
    }
    if (want.action !== 'ohos.want.action.sendData') {
      return;
    }
    try {
      systemShare.getSharedData(want).then((data: systemShare.SharedData) => {
        const parts: string[] = [];
        const records = data.getRecords();
        for (let i = 0; i < records.length; i++) {
          const rec = records[i];
          if (rec.content && rec.content.trim()) {
            parts.push(rec.content.trim());
          }
          if (rec.uri && (rec.uri.startsWith('http://') || rec.uri.startsWith('https://'))) {
            parts.push(rec.uri.trim());
          }
        }
        if (parts.length > 0) {
          this.publishSharedText(parts.join('\n'));
        }
      }).catch((err: Object) => {
        hilog.warn(DOMAIN, 'testTag', 'getSharedData failed: %{public}s', String(err));
        if (want.uri && (want.uri.startsWith('http://') || want.uri.startsWith('https://'))) {
          this.publishSharedText(want.uri);
        }
      });
    } catch {
      if (want.uri && (want.uri.startsWith('http://') || want.uri.startsWith('https://'))) {
        this.publishSharedText(want.uri);
      }
    }
  }

  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    const saved = this.loadSavedThemePrefs();
    AppStorage.setOrCreate('galleryThemePref', saved[1]);
    AppStorage.setOrCreate('paperGlowPref', saved[1] !== 'sky');
    AppStorage.setOrCreate('motionStyle', saved[2]);
    AppStorage.setOrCreate('translucentCards', saved[3]);
    HapticHelper.enabled = saved[4];
    this.applyAppColorMode(saved[0]);
    this.syncThemeFromColorMode(this.context.config?.colorMode);
    this.handleIncomingShareWant(want);
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onCreate');
  }

  onNewWant(want: Want, _launchParam: AbilityConstant.LaunchParam): void {
    this.handleIncomingShareWant(want);
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onNewWant');
  }

  onConfigurationUpdate(newConfig: Configuration): void {
    this.syncThemeFromColorMode(newConfig?.colorMode);
  }

  onDestroy(): void {
    this.mainWindow = null;
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onDestroy');
  }

  private updateAvoidAreas(win: window.Window): void {
    try {
      const sysArea = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
      const navArea = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
      const topPx = sysArea?.topRect?.height ?? 0;
      const bottomPx = navArea?.bottomRect?.height ?? 0;
      let topVp = 38;
      let bottomVp = 24;
      try {
        const uiCtx = win.getUIContext();
        topVp = Math.round(uiCtx.px2vp(topPx));
        bottomVp = Math.round(uiCtx.px2vp(bottomPx));
      } catch (_uiErr) {
        if (topPx > 0) {
          topVp = Math.round(topPx / 3.25);
        }
        if (bottomPx > 0) {
          bottomVp = Math.round(bottomPx / 3.25);
        }
      }
      AppStorage.setOrCreate('topSafeHeight', topVp);
      AppStorage.setOrCreate('bottomSafeHeight', bottomVp);
    } catch (err) {
      hilog.error(DOMAIN, 'testTag', 'Failed to update avoid areas. Cause: %{public}s', JSON.stringify(err));
    }
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    // Main window is created, set main page for this ability
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onWindowStageCreate');
    AppStorage.setOrCreate('topSafeHeight', 38);
    AppStorage.setOrCreate('bottomSafeHeight', 24);
    this.syncThemeFromColorMode(this.context.config?.colorMode);

    let mainWindow: window.Window | null = null;
    try {
      mainWindow = windowStage.getMainWindowSync();
      this.mainWindow = mainWindow;
      void mainWindow.setWindowLayoutFullScreen(true);
      this.syncThemeFromColorMode(this.context.config?.colorMode);
    } catch (err) {
      hilog.error(DOMAIN, 'testTag', 'Failed to configure main window. Cause: %{public}s', JSON.stringify(err));
    }

    windowStage.loadContent('pages/Index', (err) => {
      if (err.code) {
        hilog.error(DOMAIN, 'testTag', 'Failed to load the content. Cause: %{public}s', JSON.stringify(err));
        return;
      }
      hilog.info(DOMAIN, 'testTag', 'Succeeded in loading the content.');
      if (mainWindow) {
        this.updateAvoidAreas(mainWindow);
        try {
          mainWindow.on('avoidAreaChange', () => {
            if (mainWindow) {
              this.updateAvoidAreas(mainWindow);
            }
          });
        } catch (listenErr) {
          hilog.error(DOMAIN, 'testTag', 'Failed to subscribe avoidAreaChange. Cause: %{public}s', JSON.stringify(listenErr));
        }
      }
    });
  }

  onWindowStageDestroy(): void {
    this.mainWindow = null;
    // Main window is destroyed, release UI related resources
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onWindowStageDestroy');
  }

  onForeground(): void {
    this.syncThemeFromColorMode(this.context.config?.colorMode);
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onForeground');
  }

  onBackground(): void {
    // Persist debounced workspace/history snapshots before the process may be frozen.
    StorageService.getInstance().flushPending();
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onBackground');
  }
}
