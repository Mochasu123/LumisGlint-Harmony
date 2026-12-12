import { pasteboard } from '@kit.BasicServicesKit';
import {
  AccountStatus,
  AppPreferences,
  GalleryAmbientTheme,
  MotionSpringStyle,
  StorageSummary,
  ThemeMode,
  ToastKind,
  ViewerTheme,
} from '../model/DouyinModels';
import { HapticHelper } from '../utils/HapticHelper';
import {
  GALLERY_AMBIENT_THEMES,
  GalleryAmbientPalette,
  SPRING_POP_IN,
  getVisualSurface,
  isImmersiveGlassSupported,
  themeAccentColor,
  themeAccentSoftBg,
  themeCardRim,
  themeCardShadow,
  themeCardSurface,
  themeDividerColor,
  themeInputBg,
  themeOnShaderSubInk,
  themePillBg,
  themeTextPrimary,
  themeTextSecondary,
  themeTextTertiary,
} from '../utils/ThemeAndSpring';
import { GlassCheckbox, GlassConfirmRequest } from './GlassMotionKit';
import { LiquidGlassSegmentBar, SettingsIconBadge, ThemeStyleCard } from './LiquidGlassControls';

const THEME_MODES: ThemeMode[] = ['system', 'light', 'dark'];
const VIEWER_THEMES: ViewerTheme[] = ['auto', 'shader', 'dark', 'light'];
const MOTION_STYLES: MotionSpringStyle[] = ['bouncy', 'linear'];
const CREATOR_CAPS: number[] = [15, 30, 60];
const THEME_PHASES: number[] = [0.3, 1.4, 2.5, 3.6, 4.7, 5.8];

@Component
export struct SettingsView {
  @StorageProp('topSafeHeight') topSafeHeight: number = 38;
  @StorageProp('bottomSafeHeight') bottomSafeHeight: number = 24;
  @StorageProp('isDarkMode') isDarkMode: boolean = false;
  @StorageProp('paperThemeActive') paperTheme: boolean = false;
  @StorageProp('galleryThemeId') galleryThemeId: string = 'sky';
  @StorageProp('translucentCards') translucentCards: boolean = false;

  @Prop accountStatus: AccountStatus = new AccountStatus();
  @Prop preferences: AppPreferences = new AppPreferences();
  @Prop checkingAccount: boolean = false;
  @Prop savedCookiePreview: string = '';
  @Prop uncachedWorkCount: number = 0;
  @Prop backgroundCaching: boolean = false;
  @Prop storageSummary: StorageSummary = new StorageSummary();
  @Prop tagCount: number = 0;
  @Prop isActiveTab: boolean = false;

  @State cookieInput: string = '';
  @State cookieSectionExpanded: boolean = false;

  scrollScroller: Scroller = new Scroller();

  onClose: () => void = () => {};
  onApplyCookieString: (raw: string) => void = (_c: string) => {};
  onCheckAccount: () => void = () => {};
  onClearCookies: () => void = () => {};
  onUpdatePrefs: (prefs: AppPreferences) => void = (_p: AppPreferences) => {};
  onThemeModeChange: (mode: ThemeMode) => void = (_m: ThemeMode) => {};
  onOpenStorageManager: () => void = () => {};
  onOpenTagManager: () => void = () => {};
  onClearCommentsCache: () => void = () => {};
  onClearWorkspaceCache: () => void = () => {};
  onClearSavedMarks: () => void = () => {};
  onCacheAllOffline: () => void = () => {};
  onShowToast: (kind: ToastKind, msg: string) => void = (_k: ToastKind, _m: string) => {};
  onRequestConfirm: (req: GlassConfirmRequest) => void = (_r: GlassConfirmRequest) => {};

  aboutToAppear(): void {
    if (this.savedCookiePreview && !this.cookieInput) {
      this.cookieInput = this.savedCookiePreview;
    }
  }

  private updatePref(mutator: (p: AppPreferences) => void): void {
    const next = new AppPreferences();
    next.downloadGalleryMusic = this.preferences.downloadGalleryMusic;
    next.includeCommentReplies = this.preferences.includeCommentReplies;
    next.creatorMaxItems = this.preferences.creatorMaxItems;
    next.autoDownloadAfterParse = this.preferences.autoDownloadAfterParse;
    next.themeMode = this.preferences.themeMode;
    next.autoParseOnPaste = this.preferences.autoParseOnPaste;
    next.viewerTheme = this.preferences.viewerTheme;
    next.liveAutoLoop = this.preferences.liveAutoLoop;
    next.autoOpenAfterSingleParse = this.preferences.autoOpenAfterSingleParse;
    next.autoCacheLocal = this.preferences.autoCacheLocal;
    next.paperGlow = this.preferences.paperGlow;
    next.galleryTheme = this.preferences.galleryTheme;
    next.motionStyle = this.preferences.motionStyle;
    next.galleryCompactGrid = this.preferences.galleryCompactGrid;
    next.galleryViewMode = this.preferences.galleryViewMode;
    next.favoriteTagColors = this.preferences.favoriteTagColors.slice();
    next.hapticFeedback = this.preferences.hapticFeedback;
    next.translucentCards = this.preferences.translucentCards;
    next.hidePasteCapsule = this.preferences.hidePasteCapsule;
    mutator(next);
    this.onUpdatePrefs(next);
  }

  private motionStyleIndex(): number {
    return this.preferences.motionStyle === 'linear' ? 1 : 0;
  }

  private selectGalleryAmbientTheme(pal: GalleryAmbientPalette): void {
    const isAmbient = pal.id !== 'sky';
    this.updatePref((p: AppPreferences) => {
      p.galleryTheme = pal.id as GalleryAmbientTheme;
      p.paperGlow = isAmbient;
    });
    this.onShowToast('success', `已切换 · ${pal.title}`);
  }

  private toggleTranslucentCards(): void {
    const nextVal = !this.preferences.translucentCards;
    HapticHelper.light();
    this.updatePref((p: AppPreferences) => {
      p.translucentCards = nextVal;
    });
    this.onShowToast('success', nextVal ? '已开启透明玻璃卡片' : '已切换为经典实底卡片');
  }

  private toggleHapticFeedback(): void {
    const nextVal = !this.preferences.hapticFeedback;
    HapticHelper.enabled = nextVal;
    if (nextVal) {
      HapticHelper.light();
    }
    this.updatePref((p: AppPreferences) => {
      p.hapticFeedback = nextVal;
    });
  }

  private formatBytes(bytes: number): string {
    if (!(bytes > 0)) {
      return '0 MB';
    }
    if (bytes >= 1024 * 1024 * 1024) {
      return `${(bytes / (1024 * 1024 * 1024)).toFixed(2)} GB`;
    }
    if (bytes >= 1024 * 1024) {
      return `${(bytes / (1024 * 1024)).toFixed(1)} MB`;
    }
    return `${Math.max(1, Math.round(bytes / 1024))} KB`;
  }

  private themeModeIndex(): number {
    const i = THEME_MODES.indexOf(this.preferences.themeMode);
    return i >= 0 ? i : 0;
  }

  private viewerThemeIndex(): number {
    const i = VIEWER_THEMES.indexOf(this.preferences.viewerTheme);
    return i >= 0 ? i : 0;
  }

  private confirmClearSavedMarks(): void {
    const req = new GlassConfirmRequest();
    req.title = '清除已入相册标记？';
    req.message = '仅重置「已存入相册」状态以便重新保存，系统相册中的照片和视频完全不受影响。';
    req.dangerMode = false;
    req.requireSlide = true;
    req.slideLabel = '右滑确认清除标记';
    req.cancelLabel = '取消';
    req.onPrimary = () => {
      this.onClearSavedMarks();
    };
    this.onRequestConfirm(req);
  }

  private confirmClearWorkspace(): void {
    const req = new GlassConfirmRequest();
    req.title = '清空画廊工作台列表？';
    req.message = '将移除画廊中的所有作品索引（不会删除已存入系统相册的文件）。此操作不可撤销。';
    req.dangerMode = true;
    req.requireSlide = true;
    req.slideLabel = '右滑确认清空列表';
    req.cancelLabel = '取消';
    req.onPrimary = () => {
      this.onClearWorkspaceCache();
    };
    this.onRequestConfirm(req);
  }

  private isCookieEditorExpanded(): boolean {
    return !this.accountStatus.verified || this.cookieSectionExpanded;
  }

  private statusBgColor(): Resource {
    if (this.checkingAccount) {
      return $r('app.color.accent_soft');
    }
    if (this.accountStatus.verified) {
      return $r('app.color.success_bg');
    }
    if (this.accountStatus.needsCaptcha || !this.accountStatus.hasCookie) {
      return $r('app.color.warn_bg');
    }
    return $r('app.color.danger_bg');
  }

  private statusAccentColor(): Resource {
    if (this.checkingAccount) {
      return $r('app.color.accent');
    }
    if (this.accountStatus.verified) {
      return $r('app.color.success_text');
    }
    if (this.accountStatus.needsCaptcha || !this.accountStatus.hasCookie) {
      return $r('app.color.warn_text');
    }
    return $r('app.color.danger_text');
  }

  @Builder
  sectionLabel(title: string) {
    Text(title)
      .fontSize(12)
      .fontWeight(FontWeight.Medium)
      .fontColor(themeOnShaderSubInk(this.galleryThemeId, this.isDarkMode))
      .width('100%')
      .padding({ left: 6, top: 4 })
  }

  @Builder
  toggleRow(
    icon: Resource,
    iconTint: string,
    title: string,
    subtitle: string,
    checked: boolean,
    onToggle: (isOn: boolean) => void
  ) {
    Row({ space: 11 }) {
      SettingsIconBadge({ symbolRes: icon, tintHex: iconTint })

      Column({ space: 2 }) {
        Text(title)
          .fontSize(13.5)
          .fontWeight(FontWeight.Medium)
          .fontColor(themeTextPrimary(this.paperTheme, this.galleryThemeId, this.isDarkMode))
        if (subtitle) {
          Text(subtitle)
            .fontSize(11)
            .fontColor(themeTextTertiary(this.paperTheme, this.galleryThemeId, this.isDarkMode))
            .maxLines(2)
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Toggle({ type: ToggleType.Switch, isOn: checked })
        .selectedColor(themeAccentColor(this.galleryThemeId, this.isDarkMode))
        .onChange((isOn: boolean) => {
          HapticHelper.light();
          onToggle(isOn);
        })
    }
    .width('100%')
  }

  @Builder
  glassCheckRow(
    icon: Resource,
    iconTint: string,
    title: string,
    subtitle: string,
    checked: boolean,
    onTap: () => void
  ) {
    // HitTestMode.Block on outer Row prevents double-toggle with inner GlassCheckbox!
    Row({ space: 11 }) {
      SettingsIconBadge({ symbolRes: icon, tintHex: iconTint })

      Column({ space: 2 }) {
        Text(title)
          .fontSize(13.5)
          .fontWeight(FontWeight.Medium)
          .fontColor(themeTextPrimary(this.paperTheme, this.galleryThemeId, this.isDarkMode))
        if (subtitle) {
          Text(subtitle)
            .fontSize(11)
            .fontColor(themeTextTertiary(this.paperTheme, this.galleryThemeId, this.isDarkMode))
            .maxLines(2)
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Column() {
        GlassCheckbox({
          checked: checked,
          boxSize: 22,
          activeColor: themeAccentColor(this.galleryThemeId, this.isDarkMode),
          idleBorderColor: getVisualSurface(this.galleryThemeId, this.isDarkMode).textTertiary,
          delayToggleMs: 0,
        })
      }
      .hitTestBehavior(HitTestMode.None)
    }
    .width('100%')
    .padding({ top: 2, bottom: 2 })
    .hitTestBehavior(HitTestMode.Block)
    .onClick(() => {
      onTap();
    })
  }

  @Builder
  navRow(
    icon: Resource,
    iconTint: string,
    title: string,
    subtitle: string,
    trailing: string,
    onTap: () => void
  ) {
    Row({ space: 11 }) {
      SettingsIconBadge({ symbolRes: icon, tintHex: iconTint })

      Column({ space: 2 }) {
        Text(title)
          .fontSize(13.5)
          .fontWeight(FontWeight.Medium)
          .fontColor(themeTextPrimary(this.paperTheme, this.galleryThemeId, this.isDarkMode))
        if (subtitle) {
          Text(subtitle)
            .fontSize(11)
            .fontColor(themeTextTertiary(this.paperTheme, this.galleryThemeId, this.isDarkMode))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      if (trailing) {
        Text(trailing)
          .fontSize(12)
          .fontColor(themeTextSecondary(this.paperTheme, this.galleryThemeId, this.isDarkMode))
      }

      SymbolGlyph($r('sys.symbol.chevron_right'))
        .fontSize(13)
        .fontColor([themeTextTertiary(this.paperTheme, this.galleryThemeId, this.isDarkMode)])
    }
    .width('100%')
    .padding({ top: 2, bottom: 2 })
    .onClick(() => {
      HapticHelper.light();
      onTap();
    })
  }

  build() {
    Column({ space: 0 }) {
      // Transparent Floating Top Navigation Bar directly over the Full-Screen 60fps OpenGL ES 3.0 Living Shader
      Row({ space: 10 }) {
        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.chevron_left'))
            .fontSize(15)
            .fontColor([getVisualSurface(this.galleryThemeId, this.isDarkMode).headerInk])
        }
        .width(34)
        .height(34)
        .backgroundColor(getVisualSurface(this.galleryThemeId, this.isDarkMode).headerPillBg)
        .border({
          width: 0.8,
          color: getVisualSurface(this.galleryThemeId, this.isDarkMode).headerPillBorder,
        })
        .onClick(() => {
          HapticHelper.light();
          this.onClose();
        })

        Text('设置')
          .fontSize(21)
          .fontWeight(FontWeight.Bold)
          .fontColor(getVisualSurface(this.galleryThemeId, this.isDarkMode).headerInk)
          .layoutWeight(1)

        Text('Lumis 2.5 · GLES')
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor(getVisualSurface(this.galleryThemeId, this.isDarkMode).headerInk)
          .padding({ left: 9, right: 9, top: 4, bottom: 4 })
          .backgroundColor(getVisualSurface(this.galleryThemeId, this.isDarkMode).headerPillBg)
          .border({
            width: 0.75,
            color: getVisualSurface(this.galleryThemeId, this.isDarkMode).headerPillBorder,
          })
          .borderRadius(12)
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: this.topSafeHeight + 8, bottom: 8 })
      .backgroundColor(Color.Transparent)

      Scroll(this.scrollScroller) {
        Column({ space: 12 }) {
          // 1) Compact Account & Cookie Card
          Column({ space: 12 }) {
            Row({ space: 10 }) {
              if (this.checkingAccount) {
                LoadingProgress()
                  .width(22)
                  .height(22)
                  .color(themeAccentColor(this.galleryThemeId, this.isDarkMode))
              } else {
                SymbolGlyph(
                  this.accountStatus.verified
                    ? $r('sys.symbol.checkmark_circle_fill')
                    : (this.accountStatus.needsCaptcha || !this.accountStatus.hasCookie
                      ? $r('sys.symbol.exclamationmark_triangle_fill')
                      : $r('sys.symbol.xmark_circle_fill'))
                )
                  .fontSize(22)
                  .fontColor([this.statusAccentColor()])
              }

              Column({ space: 2 }) {
                Text(this.checkingAccount ? '正在验证 Cookie…' : this.accountStatus.statusTitle)
                  .fontSize(14)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(themeTextPrimary(this.paperTheme, this.galleryThemeId, this.isDarkMode))

                Text(
                  this.checkingAccount
                    ? '正在检测抖音签名通道'
                    : (this.accountStatus.nickname
                      ? `${this.accountStatus.nickname} · 核心凭证 ${this.accountStatus.essentialPresent}/4`
                      : this.accountStatus.statusDetail)
                )
                  .fontSize(11.5)
                  .lineHeight(16)
                  .fontColor(themeTextSecondary(this.paperTheme, this.galleryThemeId, this.isDarkMode))
                  .maxLines(2)
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)

              if (this.accountStatus.verified && !this.checkingAccount) {
                Text(this.cookieSectionExpanded ? '收起' : '管理')
                  .fontSize(11)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.success_text'))
                  .padding({ left: 10, right: 10, top: 5, bottom: 5 })
                  .backgroundColor('rgba(5,150,105,0.14)')
                  .borderRadius(12)
              }
            }
            .width('100%')
            .padding(12)
            .backgroundColor(this.statusBgColor())
            .borderRadius(14)
            .onClick(() => {
              if (this.accountStatus.verified && !this.checkingAccount) {
                HapticHelper.tick();
                this.getUIContext().animateTo({ curve: SPRING_POP_IN }, () => {
                  this.cookieSectionExpanded = !this.cookieSectionExpanded;
                });
              }
            })

            if (this.isCookieEditorExpanded()) {
              Stack({ alignContent: Alignment.TopEnd }) {
                TextArea({
                  placeholder: '粘贴电脑端或浏览器复制的抖音 Cookie / .cookies.json',
                  text: this.cookieInput,
                })
                  .height(96)
                  .fontSize(12)
                  .fontColor(themeTextPrimary(this.paperTheme, this.galleryThemeId, this.isDarkMode))
                  .placeholderColor(themeTextTertiary(this.paperTheme, this.galleryThemeId, this.isDarkMode))
                  .backgroundColor(themeInputBg(this.paperTheme, this.galleryThemeId, this.isDarkMode, this.translucentCards))
                  .borderRadius(14)
                  .padding({ left: 12, right: 34, top: 10, bottom: 10 })
                  .onChange((val: string) => {
                    this.cookieInput = val;
                  })

                if (this.cookieInput.length > 0) {
                  Button({ type: ButtonType.Circle }) {
                    SymbolGlyph($r('sys.symbol.xmark_circle_fill'))
                      .fontSize(18)
                      .fontColor([themeTextTertiary(this.paperTheme, this.galleryThemeId, this.isDarkMode)])
                  }
                  .width(28)
                  .height(28)
                  .backgroundColor(Color.Transparent)
                  .margin({ top: 6, right: 6 })
                  .onClick(() => {
                    this.cookieInput = '';
                  })
                }
              }
              .width('100%')

              Row({ space: 8 }) {
                PasteButton({
                  icon: PasteIconStyle.LINES,
                  text: PasteDescription.PASTE,
                  buttonType: ButtonType.Capsule,
                })
                  .height(34)
                  .fontColor(themeTextPrimary(this.paperTheme, this.galleryThemeId, this.isDarkMode))
                  .iconColor(themeAccentColor(this.galleryThemeId, this.isDarkMode))
                  .backgroundColor(themePillBg(this.paperTheme, this.galleryThemeId, this.isDarkMode, this.translucentCards))
                  .onClick((_ev: ClickEvent, result: PasteButtonOnClickResult) => {
                    if (result === PasteButtonOnClickResult.SUCCESS) {
                      const sysPb = pasteboard.getSystemPasteboard();
                      sysPb.getData().then((data: pasteboard.PasteData) => {
                        const txt = data.getPrimaryText();
                        if (txt && txt.trim()) {
                          this.cookieInput = txt.trim();
                          this.onShowToast('success', '已粘贴 Cookie，请点击「保存并验证」');
                        } else {
                          this.onShowToast('warning', '剪贴板为空');
                        }
                      }).catch(() => {
                        this.onShowToast('error', '读取剪贴板失败');
                      });
                    }
                  })

                Blank()

                if (this.accountStatus.hasCookie) {
                  Button('重测')
                    .height(34)
                    .fontSize(12)
                    .fontColor(themeAccentColor(this.galleryThemeId, this.isDarkMode))
                    .backgroundColor(themeAccentSoftBg(this.galleryThemeId, this.isDarkMode))
                    .borderRadius(17)
                    .enabled(!this.checkingAccount)
                    .onClick(() => {
                      this.onCheckAccount();
                    })

                  Button('清除')
                    .height(34)
                    .fontSize(12)
                    .fontColor($r('app.color.danger_text'))
                    .backgroundColor($r('app.color.danger_bg'))
                    .borderRadius(17)
                    .enabled(!this.checkingAccount)
                    .onClick(() => {
                      this.cookieInput = '';
                      this.onClearCookies();
                    })
                }

                Button(this.checkingAccount ? '验证中…' : '保存并验证')
                  .height(34)
                  .fontSize(12)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(Color.White)
                  .backgroundColor(themeAccentColor(this.galleryThemeId, this.isDarkMode))
                  .borderRadius(17)
                  .padding({ left: 15, right: 15 })
                  .enabled(!this.checkingAccount && this.cookieInput.trim().length > 0)
                  .onClick(() => {
                    HapticHelper.light();
                    this.cookieSectionExpanded = false;
                    this.onApplyCookieString(this.cookieInput.trim());
                  })
              }
              .width('100%')
            }
          }
          .width('100%')
          .padding(14)
          .backgroundColor(themeCardSurface(this.galleryThemeId, this.isDarkMode, this.translucentCards))
          .borderRadius(20)
          .border({ width: 0.85, color: themeCardRim(this.galleryThemeId, this.isDarkMode, this.translucentCards) })
          .shadow({ radius: 10, color: themeCardShadow(this.isDarkMode, this.paperTheme, this.galleryThemeId), offsetY: 2 })

          // 2) Section: Appearance, Living Shaders & Tactile Physics
          this.sectionLabel('外观与光影')
          Column({ space: 12 }) {
            // 6-Style Live 60fps OpenGL ES 3.0 Shader Theme Grid (works in BOTH Light and Dark mode!)
            Column({ space: 8 }) {
              Row({ space: 10 }) {
                SettingsIconBadge({ symbolRes: $r('sys.symbol.paintpalette_fill'), tintHex: '#F97316' })
                Column({ space: 1 }) {
                  Text('实时光影主题')
                    .fontSize(13.5)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(themeTextPrimary(this.paperTheme, this.galleryThemeId, this.isDarkMode))
                  Text('原生 OpenGL ES 3.0 实时流动，深浅双模自适应')
                    .fontSize(11)
                    .fontColor(themeTextTertiary(this.paperTheme, this.galleryThemeId, this.isDarkMode))
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start)
              }
              .width('100%')

              ForEach([0, 2, 4], (rowStart: number) => {
                Row({ space: 10 }) {
                  ForEach(GALLERY_AMBIENT_THEMES.slice(rowStart, rowStart + 2), (pal: GalleryAmbientPalette, colIdx: number) => {
                    ThemeStyleCard({
                      themeId: pal.id,
                      title: pal.title,
                      subtitle: pal.subtitle,
                      selected: this.preferences.galleryTheme === pal.id,
                      accentDotA: pal.dotA,
                      accentDotB: pal.dotB,
                      accentDotC: pal.dotC,
                      phaseOffset: THEME_PHASES[rowStart + colIdx] ?? 0.5,
                      paused: !this.isActiveTab,
                      onPick: () => {
                        this.selectGalleryAmbientTheme(pal);
                      },
                    })
                  }, (pal: GalleryAmbientPalette) => `gtheme_${pal.id}_${this.preferences.galleryTheme === pal.id ? 1 : 0}_${this.isDarkMode ? 'd' : 'l'}`)
                }
                .width('100%')
              }, (rowStart: number) => `gtheme_row_${rowStart}`)
            }
            .width('100%')

            Divider().color(themeDividerColor(this.paperTheme, this.galleryThemeId, this.isDarkMode))

            // Light / Dark / System Segmented Lens
            Column({ space: 7 }) {
              Row({ space: 10 }) {
                SettingsIconBadge({ symbolRes: $r('sys.symbol.sun_max_fill'), tintHex: '#0A59F7' })
                Text('深浅外观')
                  .fontSize(13.5)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(themeTextPrimary(this.paperTheme, this.galleryThemeId, this.isDarkMode))
                  .layoutWeight(1)
              }
              .width('100%')

              LiquidGlassSegmentBar({
                labels: ['跟随系统', '浅色', '深色'],
                activeIndex: this.themeModeIndex(),
                continuousIndex: this.themeModeIndex(),
                barHeight: 34,
                onSelect: (idx: number) => {
                  const nextMode = THEME_MODES[idx] || 'system';
                  this.updatePref((p: AppPreferences) => {
                    p.themeMode = nextMode;
                  });
                  this.onThemeModeChange(nextMode);
                },
              })
            }
            .width('100%')

            Divider().color(themeDividerColor(this.paperTheme, this.galleryThemeId, this.isDarkMode))

            // Dual Solid / Translucent Crystal Glass Cards Switch (GlassCheckbox + HitTestMode.Block!)
            this.glassCheckRow(
              $r('sys.symbol.drop_fill'),
              '#14B8A6',
              '透明玻璃卡片',
              '晶透磨砂卡片透出底层流光，120Hz 丝滑滚动',
              this.preferences.translucentCards,
              () => {
                this.toggleTranslucentCards();
              }
            )

            Divider().color(themeDividerColor(this.paperTheme, this.galleryThemeId, this.isDarkMode))

            // 4-Tier Linear Motor Haptic Feedback Switch
            this.glassCheckRow(
              $r('sys.symbol.waveform'),
              '#EC4899',
              '线性马达触感反馈',
              '切页、勾选、收藏与滑动确认触发四档微震',
              this.preferences.hapticFeedback,
              () => {
                this.toggleHapticFeedback();
              }
            )

            Divider().color(themeDividerColor(this.paperTheme, this.galleryThemeId, this.isDarkMode))

            // Animation Physics Feel: Bouncy Spring vs Linear Spring
            Column({ space: 7 }) {
              Row({ space: 10 }) {
                SettingsIconBadge({ symbolRes: $r('sys.symbol.fast_forward'), tintHex: '#0EA5E9' })
                Column({ space: 1 }) {
                  Text('交互弹簧物理')
                    .fontSize(13.5)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(themeTextPrimary(this.paperTheme, this.galleryThemeId, this.isDarkMode))
                  Text(
                    this.preferences.motionStyle === 'linear'
                      ? '线性弹簧：临界阻尼顺滑直达，无多余回弹晃动'
                      : '灵动轻弹：欠阻尼弹性微回弹，轻盈跟手'
                  )
                    .fontSize(11)
                    .fontColor(themeTextTertiary(this.paperTheme, this.galleryThemeId, this.isDarkMode))
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start)
              }
              .width('100%')

              LiquidGlassSegmentBar({
                labels: ['灵动轻弹', '线性弹簧'],
                activeIndex: this.motionStyleIndex(),
                continuousIndex: this.motionStyleIndex(),
                barHeight: 34,
                onSelect: (idx: number) => {
                  const nextStyle = MOTION_STYLES[idx] || 'bouncy';
                  this.updatePref((p: AppPreferences) => {
                    p.motionStyle = nextStyle;
                  });
                },
              })
            }
            .width('100%')

            Divider().color(themeDividerColor(this.paperTheme, this.galleryThemeId, this.isDarkMode))

            // Viewer Canvas Background
            Column({ space: 7 }) {
              Row({ space: 10 }) {
                SettingsIconBadge({ symbolRes: $r('sys.symbol.picture_fill'), tintHex: '#6366F1' })
                Column({ space: 1 }) {
                  Text('大图查看画布')
                    .fontSize(13.5)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(themeTextPrimary(this.paperTheme, this.galleryThemeId, this.isDarkMode))
                  Text('查看高清图集与视频时的背景底色')
                    .fontSize(11)
                    .fontColor(themeTextTertiary(this.paperTheme, this.galleryThemeId, this.isDarkMode))
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start)
              }
              .width('100%')

              LiquidGlassSegmentBar({
                labels: ['跟随外观', '流光背景', '纯黑影院', '纯白留白'],
                activeIndex: this.viewerThemeIndex(),
                continuousIndex: this.viewerThemeIndex(),
                barHeight: 34,
                onSelect: (idx: number) => {
                  const nextTheme = VIEWER_THEMES[idx] || 'auto';
                  this.updatePref((p: AppPreferences) => {
                    p.viewerTheme = nextTheme;
                  });
                },
              })
            }
            .width('100%')

            Divider().color(themeDividerColor(this.paperTheme, this.galleryThemeId, this.isDarkMode))

            this.toggleRow(
              $r('sys.symbol.livephoto'),
              '#F59E0B',
              '实况图自动循环播放',
              '在查看器与漫游中自动播放实况动图（默认静音）',
              this.preferences.liveAutoLoop,
              (isOn: boolean) => {
                this.updatePref((p: AppPreferences) => {
                  p.liveAutoLoop = isOn;
                });
              }
            )
          }
          .width('100%')
          .padding(14)
          .backgroundColor(themeCardSurface(this.galleryThemeId, this.isDarkMode, this.translucentCards))
          .borderRadius(20)
          .border({ width: 0.85, color: themeCardRim(this.galleryThemeId, this.isDarkMode, this.translucentCards) })
          .shadow({ radius: 10, color: themeCardShadow(this.isDarkMode, this.paperTheme, this.galleryThemeId), offsetY: 2 })

          // 3) Section: Capture & Parsing
          this.sectionLabel('采集与解析')
          Column({ space: 12 }) {
            this.toggleRow(
              $r('sys.symbol.text_clipboard_fill'),
              '#06B6D4',
              '粘贴后一步自动解析',
              '剪贴板检测到抖音链接时，点「粘贴」立即解析入库',
              this.preferences.autoParseOnPaste,
              (isOn: boolean) => {
                this.updatePref((p: AppPreferences) => {
                  p.autoParseOnPaste = isOn;
                });
              }
            )

            Divider().color(themeDividerColor(this.paperTheme, this.galleryThemeId, this.isDarkMode))

            this.toggleRow(
              $r('sys.symbol.eye'),
              '#8B5CF6',
              '单链接解析后自动预览',
              '解析单个作品完成后立即打开查看器',
              this.preferences.autoOpenAfterSingleParse,
              (isOn: boolean) => {
                this.updatePref((p: AppPreferences) => {
                  p.autoOpenAfterSingleParse = isOn;
                });
              }
            )

            Divider().color(themeDividerColor(this.paperTheme, this.galleryThemeId, this.isDarkMode))

            this.toggleRow(
              $r('sys.symbol.arrow_down_circle'),
              '#10B981',
              '解析后自动离线缓存到本地',
              '永久保存在本地画廊，彻底消除抖音链接过期并实现秒享',
              this.preferences.autoCacheLocal,
              (isOn: boolean) => {
                this.updatePref((p: AppPreferences) => {
                  p.autoCacheLocal = isOn;
                });
              }
            )

            Divider().color(themeDividerColor(this.paperTheme, this.galleryThemeId, this.isDarkMode))

            this.toggleRow(
              $r('sys.symbol.music_fill'),
              '#EC4899',
              '图文自动下载背景音乐',
              '离线缓存图文作品时一并保留无损配乐 MP3',
              this.preferences.downloadGalleryMusic,
              (isOn: boolean) => {
                this.updatePref((p: AppPreferences) => {
                  p.downloadGalleryMusic = isOn;
                });
              }
            )

            Divider().color(themeDividerColor(this.paperTheme, this.galleryThemeId, this.isDarkMode))

            Row({ space: 10 }) {
              SettingsIconBadge({ symbolRes: $r('sys.symbol.person_2_fill'), tintHex: '#3B82F6' })

              Column({ space: 1 }) {
                Text('主页 / 合集单次上限')
                  .fontSize(13.5)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(themeTextPrimary(this.paperTheme, this.galleryThemeId, this.isDarkMode))
                Text('控制单次批量拉取作品数，保护账号安全')
                  .fontSize(11)
                  .fontColor(themeTextTertiary(this.paperTheme, this.galleryThemeId, this.isDarkMode))
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)

              Row({ space: 5 }) {
                ForEach(CREATOR_CAPS, (cap: number) => {
                  Button(`${cap}`)
                    .height(28)
                    .fontSize(11.5)
                    .fontWeight(this.preferences.creatorMaxItems === cap ? FontWeight.Medium : FontWeight.Normal)
                    .fontColor(
                      this.preferences.creatorMaxItems === cap
                        ? Color.White
                        : themeTextSecondary(this.paperTheme, this.galleryThemeId, this.isDarkMode)
                    )
                    .backgroundColor(
                      this.preferences.creatorMaxItems === cap
                        ? themeAccentColor(this.galleryThemeId, this.isDarkMode)
                        : themePillBg(this.paperTheme, this.galleryThemeId, this.isDarkMode, this.translucentCards)
                    )
                    .borderRadius(10)
                    .padding({ left: 10, right: 10 })
                    .onClick(() => {
                      HapticHelper.tick();
                      this.updatePref((p: AppPreferences) => {
                        p.creatorMaxItems = cap;
                      });
                    })
                })
              }
            }
            .width('100%')
          }
          .width('100%')
          .padding(14)
          .backgroundColor(themeCardSurface(this.galleryThemeId, this.isDarkMode, this.translucentCards))
          .borderRadius(20)
          .border({ width: 0.85, color: themeCardRim(this.galleryThemeId, this.isDarkMode, this.translucentCards) })
          .shadow({ radius: 10, color: themeCardShadow(this.isDarkMode, this.paperTheme, this.galleryThemeId), offsetY: 2 })

          // 4) Section: Library, Tags & Storage
          this.sectionLabel('画廊与存储')
          Column({ space: 12 }) {
            this.navRow(
              $r('sys.symbol.folder_fill'),
              '#0EA5E9',
              '本地缓存与文件管理',
              `${this.storageSummary.cachedWorks}/${this.storageSummary.totalWorks} 项已离线 · 支持左滑清理源文件`,
              this.formatBytes(this.storageSummary.totalBytes),
              () => {
                this.onOpenStorageManager();
              }
            )

            Divider().color(themeDividerColor(this.paperTheme, this.galleryThemeId, this.isDarkMode))

            this.navRow(
              $r('sys.symbol.bookmark_fill'),
              '#8B5CF6',
              '画廊彩色标签管理',
              '自定义标签名称、iOS 预设色点与全色谱调色',
              `${this.tagCount} 个`,
              () => {
                this.onOpenTagManager();
              }
            )

            Divider().color(themeDividerColor(this.paperTheme, this.galleryThemeId, this.isDarkMode))

            this.toggleRow(
              $r('sys.symbol.eye_slash'),
              '#F97316',
              '隐藏首页右下角粘贴框',
              '隐藏画廊右下角悬浮粘贴解析按钮，画面更纯粹',
              this.preferences.hidePasteCapsule,
              (isOn: boolean) => {
                this.updatePref((p: AppPreferences) => {
                  p.hidePasteCapsule = isOn;
                });
              }
            )

            if (this.uncachedWorkCount > 0 || this.backgroundCaching) {
              Divider().color(themeDividerColor(this.paperTheme, this.galleryThemeId, this.isDarkMode))

              Button(
                this.backgroundCaching
                  ? '正在后台离线缓存画廊作品…'
                  : `一键离线缓存剩余 ${this.uncachedWorkCount} 个未下载作品`
              )
                .height(38)
                .fontSize(12.5)
                .fontWeight(FontWeight.Medium)
                .fontColor(Color.White)
                .backgroundColor(themeAccentColor(this.galleryThemeId, this.isDarkMode))
                .borderRadius(19)
                .width('100%')
                .enabled(!this.backgroundCaching)
                .onClick(() => {
                  HapticHelper.light();
                  this.onCacheAllOffline();
                })
            }
          }
          .width('100%')
          .padding(14)
          .backgroundColor(themeCardSurface(this.galleryThemeId, this.isDarkMode, this.translucentCards))
          .borderRadius(20)
          .border({ width: 0.85, color: themeCardRim(this.galleryThemeId, this.isDarkMode, this.translucentCards) })
          .shadow({ radius: 10, color: themeCardShadow(this.isDarkMode, this.paperTheme, this.galleryThemeId), offsetY: 2 })

          // 5) Section: Maintenance & Danger Zone (Protected by GlassSlideToConfirm!)
          this.sectionLabel('维护与重置')
          Column({ space: 10 }) {
            Row({ space: 8 }) {
              Button('清理评论缓存')
                .height(36)
                .fontSize(12)
                .fontColor(themeTextPrimary(this.paperTheme, this.galleryThemeId, this.isDarkMode))
                .backgroundColor(themePillBg(this.paperTheme, this.galleryThemeId, this.isDarkMode, this.translucentCards))
                .borderRadius(18)
                .layoutWeight(1)
                .onClick(() => {
                  HapticHelper.light();
                  this.onClearCommentsCache();
                })

              Button('清除入相册标记')
                .height(36)
                .fontSize(12)
                .fontColor($r('app.color.warn_text'))
                .backgroundColor($r('app.color.warn_bg'))
                .borderRadius(18)
                .layoutWeight(1)
                .onClick(() => {
                  this.confirmClearSavedMarks();
                })
            }
            .width('100%')

            Button('清空画廊工作台列表')
              .height(36)
              .fontSize(12)
              .fontColor($r('app.color.danger_text'))
              .backgroundColor($r('app.color.danger_bg'))
              .borderRadius(18)
              .width('100%')
              .onClick(() => {
                this.confirmClearWorkspace();
              })

            Text(
              `渲染引擎：OpenGL ES 3.0 独立线程 · ${isImmersiveGlassSupported() ? 'API 26 液态光感已开启' : '标准合成'} · 清理操作不影响系统相册`
            )
              .fontSize(10.5)
              .lineHeight(15)
              .fontColor(themeTextTertiary(this.paperTheme, this.galleryThemeId, this.isDarkMode))
              .width('100%')
              .padding({ top: 2 })
          }
          .width('100%')
          .padding(14)
          .backgroundColor(themeCardSurface(this.galleryThemeId, this.isDarkMode, this.translucentCards))
          .borderRadius(20)
          .border({ width: 0.85, color: themeCardRim(this.galleryThemeId, this.isDarkMode, this.translucentCards) })
          .shadow({ radius: 10, color: themeCardShadow(this.isDarkMode, this.paperTheme, this.galleryThemeId), offsetY: 2 })
        }
        .padding({ left: 16, right: 16, top: 8, bottom: this.bottomSafeHeight + 28 })
      }
      .width('100%')
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Color.Transparent)
  }
}
