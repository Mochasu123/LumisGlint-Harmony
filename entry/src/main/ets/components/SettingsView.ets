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
import {
  GALLERY_AMBIENT_THEMES,
  GalleryAmbientPalette,
  SPRING_POP_IN,
  isImmersiveGlassSupported,
  themeBorderColor,
  themeCardBg,
  themeCardShadow,
  themeDividerColor,
  themeInputBg,
  themePillBg,
  themeTextPrimary,
  themeTextSecondary,
  themeTextTertiary,
} from '../utils/ThemeAndSpring';
import { LiquidGlassSegmentBar, SettingsIconBadge, ThemeStyleCard } from './LiquidGlassControls';

const THEME_MODES: ThemeMode[] = ['system', 'light', 'dark'];
const VIEWER_THEMES: ViewerTheme[] = ['auto', 'dark', 'light'];
const MOTION_STYLES: MotionSpringStyle[] = ['bouncy', 'linear'];
const CREATOR_CAPS: number[] = [15, 30, 60];

@Component
export struct SettingsView {
  @StorageProp('topSafeHeight') topSafeHeight: number = 38;
  @StorageProp('bottomSafeHeight') bottomSafeHeight: number = 24;
  @StorageProp('isDarkMode') isDarkMode: boolean = false;
  @StorageProp('paperThemeActive') paperTheme: boolean = false;
  @StorageProp('galleryThemeId') galleryThemeId: string = 'sky';

  @Prop accountStatus: AccountStatus = new AccountStatus();
  @Prop preferences: AppPreferences = new AppPreferences();
  @Prop checkingAccount: boolean = false;
  @Prop savedCookiePreview: string = '';
  @Prop uncachedWorkCount: number = 0;
  @Prop backgroundCaching: boolean = false;
  @Prop storageSummary: StorageSummary = new StorageSummary();
  @Prop tagCount: number = 0;

  @State cookieInput: string = '';
  @State cookieSectionExpanded: boolean = false;

  scrollScroller: Scroller = new Scroller();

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
    next.favoriteTagColors = this.preferences.favoriteTagColors.slice();
    next.hapticFeedback = this.preferences.hapticFeedback;
    mutator(next);
    this.onUpdatePrefs(next);
  }

  private motionStyleIndex(): number {
    return this.preferences.motionStyle === 'linear' ? 1 : 0;
  }

  private selectGalleryAmbientTheme(pal: GalleryAmbientPalette): void {
    const isAmbient = pal.id !== 'sky';
    const needLight = isAmbient && this.isDarkMode;
    this.updatePref((p: AppPreferences) => {
      p.galleryTheme = pal.id as GalleryAmbientTheme;
      p.paperGlow = isAmbient;
      if (needLight) {
        p.themeMode = 'light';
      }
    });
    if (needLight) {
      this.onThemeModeChange('light');
      this.onShowToast('success', `已切至浅色「${pal.title}」画册光`);
    }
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
    this.getUIContext().showAlertDialog({
      title: '清除已入相册标记？',
      message: '仅重置「已存入相册」状态以便重新保存，系统相册中的照片和视频不会被删除。',
      autoCancel: true,
      alignment: DialogAlignment.Bottom,
      offset: { dx: 0, dy: -20 },
      primaryButton: {
        value: '取消',
        action: () => {},
      },
      secondaryButton: {
        value: '清除标记',
        fontColor: $r('app.color.danger_text'),
        action: () => {
          this.onClearSavedMarks();
        },
      },
    });
  }

  private confirmClearWorkspace(): void {
    this.getUIContext().showAlertDialog({
      title: '清空画廊索引？',
      message: '将移除画廊列表中的所有作品条目（不会删除已保存到系统相册的照片和视频）。此操作不可撤销。',
      autoCancel: true,
      alignment: DialogAlignment.Bottom,
      offset: { dx: 0, dy: -20 },
      primaryButton: {
        value: '取消',
        action: () => {},
      },
      secondaryButton: {
        value: '确认清空',
        fontColor: $r('app.color.danger_text'),
        action: () => {
          this.onClearWorkspaceCache();
        },
      },
    });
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
      .fontColor(themeTextTertiary(this.paperTheme))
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
          .fontColor(themeTextPrimary(this.paperTheme))
        if (subtitle) {
          Text(subtitle)
            .fontSize(11)
            .fontColor(themeTextTertiary(this.paperTheme))
            .maxLines(2)
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Toggle({ type: ToggleType.Switch, isOn: checked })
        .selectedColor($r('app.color.accent'))
        .onChange((isOn: boolean) => {
          onToggle(isOn);
        })
    }
    .width('100%')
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
          .fontColor(themeTextPrimary(this.paperTheme))
        if (subtitle) {
          Text(subtitle)
            .fontSize(11)
            .fontColor(themeTextTertiary(this.paperTheme))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      if (trailing) {
        Text(trailing)
          .fontSize(12)
          .fontColor(themeTextSecondary(this.paperTheme))
      }

      SymbolGlyph($r('sys.symbol.chevron_right'))
        .fontSize(13)
        .fontColor([themeTextTertiary(this.paperTheme)])
    }
    .width('100%')
    .padding({ top: 2, bottom: 2 })
    .onClick(() => {
      onTap();
    })
  }

  build() {
    Scroll(this.scrollScroller) {
      Column({ space: 12 }) {
        // Page Header
        Row() {
          Text('设置')
            .fontSize(22)
            .fontWeight(FontWeight.Bold)
            .fontColor(themeTextPrimary(this.paperTheme))
            .layoutWeight(1)

          Text('Lumis 2.0')
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor(themeTextTertiary(this.paperTheme))
            .padding({ left: 8, right: 8, top: 3, bottom: 3 })
            .backgroundColor(themePillBg(this.paperTheme))
            .borderRadius(10)
        }
        .width('100%')

        // 1) Compact Account & Cookie Card
        Column({ space: 12 }) {
          Row({ space: 10 }) {
            if (this.checkingAccount) {
              LoadingProgress()
                .width(22)
                .height(22)
                .color($r('app.color.accent'))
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
                .fontColor(themeTextPrimary(this.paperTheme))

              Text(
                this.checkingAccount
                  ? '正在检测抖音签名通道'
                  : (this.accountStatus.nickname
                    ? `${this.accountStatus.nickname} · 核心凭证 ${this.accountStatus.essentialPresent}/4`
                    : this.accountStatus.statusDetail)
              )
                .fontSize(11.5)
                .lineHeight(16)
                .fontColor(themeTextSecondary(this.paperTheme))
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
                .fontColor(themeTextPrimary(this.paperTheme))
                .placeholderColor(themeTextTertiary(this.paperTheme))
                .backgroundColor(themeInputBg(this.paperTheme))
                .borderRadius(14)
                .padding({ left: 12, right: 34, top: 10, bottom: 10 })
                .onChange((val: string) => {
                  this.cookieInput = val;
                })

              if (this.cookieInput.length > 0) {
                Button({ type: ButtonType.Circle }) {
                  SymbolGlyph($r('sys.symbol.xmark_circle_fill'))
                    .fontSize(18)
                    .fontColor([themeTextTertiary(this.paperTheme)])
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
                .fontColor(themeTextPrimary(this.paperTheme))
                .iconColor($r('app.color.accent'))
                .backgroundColor(themePillBg(this.paperTheme))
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
                  .fontColor($r('app.color.accent'))
                  .backgroundColor($r('app.color.accent_soft'))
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
                .backgroundColor($r('app.color.accent'))
                .borderRadius(17)
                .padding({ left: 15, right: 15 })
                .enabled(!this.checkingAccount && this.cookieInput.trim().length > 0)
                .onClick(() => {
                  this.cookieSectionExpanded = false;
                  this.onApplyCookieString(this.cookieInput.trim());
                })
            }
            .width('100%')
          }
        }
        .width('100%')
        .padding(14)
        .backgroundColor(themeCardBg(this.paperTheme))
        .borderRadius(20)
        .border({ width: this.paperTheme ? 0.75 : 0, color: themeBorderColor(this.paperTheme) })
        .shadow({ radius: 10, color: themeCardShadow(this.isDarkMode, this.paperTheme), offsetY: 2 })

        // 2) Section: Appearance & Visual Style
        this.sectionLabel('外观与光影')
        Column({ space: 12 }) {
          // Light / Dark / System Segmented Lens
          Column({ space: 7 }) {
            Row({ space: 10 }) {
              SettingsIconBadge({ symbolRes: $r('sys.symbol.sun_max_fill'), tintHex: '#0A59F7' })
              Text('深浅外观')
                .fontSize(13.5)
                .fontWeight(FontWeight.Medium)
                .fontColor(themeTextPrimary(this.paperTheme))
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

          Divider().color(themeDividerColor(this.paperTheme))

          // 6-Style Curated Album Ambient Light Palette Grid
          Column({ space: 8 }) {
            Row({ space: 10 }) {
              SettingsIconBadge({ symbolRes: $r('sys.symbol.paintpalette_fill'), tintHex: '#F97316' })
              Column({ space: 1 }) {
                Text('画册光影质感')
                  .fontSize(13.5)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(themeTextPrimary(this.paperTheme))
                Text(this.isDarkMode ? '深色模式保持纯黑画布 · 点选任一画册即切至浅色' : '6 款原生 GPU 零耗电画册光影，覆盖全应用底光')
                  .fontSize(11)
                  .fontColor(themeTextTertiary(this.paperTheme))
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
            }
            .width('100%')

            // 3 rows x 2 columns curated ambient style cards
            ForEach([0, 2, 4], (rowStart: number) => {
              Row({ space: 10 }) {
                ForEach(GALLERY_AMBIENT_THEMES.slice(rowStart, rowStart + 2), (pal: GalleryAmbientPalette) => {
                  ThemeStyleCard({
                    title: pal.title,
                    subtitle: pal.subtitle,
                    selected: this.preferences.galleryTheme === pal.id,
                    bgTop: pal.bgTop,
                    bgBottom: pal.bgBottom,
                    accentDotA: pal.dotA,
                    accentDotB: pal.dotB,
                    paperTheme: this.paperTheme,
                    onPick: () => {
                      this.selectGalleryAmbientTheme(pal);
                    },
                  })
                }, (pal: GalleryAmbientPalette) => `gtheme_${pal.id}_${this.preferences.galleryTheme === pal.id ? 1 : 0}_${this.galleryThemeId}`)
              }
              .width('100%')
            }, (rowStart: number) => `gtheme_row_${rowStart}`)
          }
          .width('100%')

          Divider().color(themeDividerColor(this.paperTheme))

          // Animation Physics Feel: Bouncy Spring vs Linear Spring
          Column({ space: 7 }) {
            Row({ space: 10 }) {
              SettingsIconBadge({ symbolRes: $r('sys.symbol.fast_forward'), tintHex: '#0EA5E9' })
              Column({ space: 1 }) {
                Text('交互弹簧物理')
                  .fontSize(13.5)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(themeTextPrimary(this.paperTheme))
                Text(
                  this.preferences.motionStyle === 'linear'
                    ? '线性弹簧：临界阻尼顺滑直达，无多余回弹晃动'
                    : '灵动轻弹：欠阻尼弹性微回弹，轻盈跟手'
                )
                  .fontSize(11)
                  .fontColor(themeTextTertiary(this.paperTheme))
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

          Divider().color(themeDividerColor(this.paperTheme))

          // Viewer Canvas Background
          Column({ space: 7 }) {
            Row({ space: 10 }) {
              SettingsIconBadge({ symbolRes: $r('sys.symbol.picture_fill'), tintHex: '#6366F1' })
              Column({ space: 1 }) {
                Text('大图查看画布')
                  .fontSize(13.5)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(themeTextPrimary(this.paperTheme))
                Text('查看高清图集与视频时的背景底色')
                  .fontSize(11)
                  .fontColor(themeTextTertiary(this.paperTheme))
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
            }
            .width('100%')

            LiquidGlassSegmentBar({
              labels: ['跟随外观', '纯黑影院', '纯白留白'],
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

          Divider().color(themeDividerColor(this.paperTheme))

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
        .backgroundColor(themeCardBg(this.paperTheme))
        .borderRadius(20)
        .border({ width: this.paperTheme ? 0.75 : 0, color: themeBorderColor(this.paperTheme) })
        .shadow({ radius: 10, color: themeCardShadow(this.isDarkMode, this.paperTheme), offsetY: 2 })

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

          Divider().color(themeDividerColor(this.paperTheme))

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

          Divider().color(themeDividerColor(this.paperTheme))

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

          Divider().color(themeDividerColor(this.paperTheme))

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

          Divider().color(themeDividerColor(this.paperTheme))

          Row({ space: 10 }) {
            SettingsIconBadge({ symbolRes: $r('sys.symbol.person_2_fill'), tintHex: '#3B82F6' })

            Column({ space: 1 }) {
              Text('主页 / 合集单次上限')
                .fontSize(13.5)
                .fontWeight(FontWeight.Medium)
                .fontColor(themeTextPrimary(this.paperTheme))
              Text('控制单次批量拉取作品数，保护账号安全')
                .fontSize(11)
                .fontColor(themeTextTertiary(this.paperTheme))
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)

            Row({ space: 5 }) {
              ForEach(CREATOR_CAPS, (cap: number) => {
                Button(`${cap}`)
                  .height(28)
                  .fontSize(11.5)
                  .fontWeight(this.preferences.creatorMaxItems === cap ? FontWeight.Medium : FontWeight.Normal)
                  .fontColor(this.preferences.creatorMaxItems === cap ? Color.White : themeTextSecondary(this.paperTheme))
                  .backgroundColor(this.preferences.creatorMaxItems === cap ? $r('app.color.accent') : themePillBg(this.paperTheme))
                  .borderRadius(10)
                  .padding({ left: 10, right: 10 })
                  .onClick(() => {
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
        .backgroundColor(themeCardBg(this.paperTheme))
        .borderRadius(20)
        .border({ width: this.paperTheme ? 0.75 : 0, color: themeBorderColor(this.paperTheme) })
        .shadow({ radius: 10, color: themeCardShadow(this.isDarkMode, this.paperTheme), offsetY: 2 })

        // 4) Section: Library, Tags & Storage (Replaces Retired History Tab!)
        this.sectionLabel('画廊与存储')
        Column({ space: 12 }) {
          this.navRow(
            $r('sys.symbol.folder_fill'),
            '#0EA5E9',
            '本地缓存与文件管理',
            `${this.storageSummary.cachedWorks}/${this.storageSummary.totalWorks} 项已离线 · 支持按空间清理源文件`,
            this.formatBytes(this.storageSummary.totalBytes),
            () => {
              this.onOpenStorageManager();
            }
          )

          Divider().color(themeDividerColor(this.paperTheme))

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

          if (this.uncachedWorkCount > 0 || this.backgroundCaching) {
            Divider().color(themeDividerColor(this.paperTheme))

            Button(
              this.backgroundCaching
                ? '正在后台离线缓存画廊作品…'
                : `一键离线缓存剩余 ${this.uncachedWorkCount} 个未下载作品`
            )
              .height(38)
              .fontSize(12.5)
              .fontWeight(FontWeight.Medium)
              .fontColor(Color.White)
              .backgroundColor($r('app.color.accent'))
              .borderRadius(19)
              .width('100%')
              .enabled(!this.backgroundCaching)
              .onClick(() => {
                this.onCacheAllOffline();
              })
          }
        }
        .width('100%')
        .padding(14)
        .backgroundColor(themeCardBg(this.paperTheme))
        .borderRadius(20)
        .border({ width: this.paperTheme ? 0.75 : 0, color: themeBorderColor(this.paperTheme) })
        .shadow({ radius: 10, color: themeCardShadow(this.isDarkMode, this.paperTheme), offsetY: 2 })

        // 5) Section: Maintenance & Danger Zone
        this.sectionLabel('维护与重置')
        Column({ space: 10 }) {
          Row({ space: 8 }) {
            Button('清理评论缓存')
              .height(36)
              .fontSize(12)
              .fontColor(themeTextPrimary(this.paperTheme))
              .backgroundColor(themePillBg(this.paperTheme))
              .borderRadius(18)
              .layoutWeight(1)
              .onClick(() => {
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
            `设备沉浸光感：${isImmersiveGlassSupported() ? '已开启原生 API 26 液态光感引擎' : '标准渲染模式'} · 以上清理操作均不会删除系统相册内已保存的文件。`
          )
            .fontSize(10.5)
            .lineHeight(15)
            .fontColor(themeTextTertiary(this.paperTheme))
            .width('100%')
            .padding({ top: 2 })
        }
        .width('100%')
        .padding(14)
        .backgroundColor(themeCardBg(this.paperTheme))
        .borderRadius(20)
        .border({ width: this.paperTheme ? 0.75 : 0, color: themeBorderColor(this.paperTheme) })
        .shadow({ radius: 10, color: themeCardShadow(this.isDarkMode, this.paperTheme), offsetY: 2 })
      }
      .padding({ left: 16, right: 16, top: this.topSafeHeight + 8, bottom: this.bottomSafeHeight + 104 })
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
    .backgroundColor(this.paperTheme ? Color.Transparent : $r('app.color.page_bg'))
  }
}
