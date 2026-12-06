import { pasteboard } from '@kit.BasicServicesKit';
import { AccountStatus, AppPreferences, ThemeMode, ToastKind, ViewerTheme } from '../model/DouyinModels';
import {
  PAPER_BORDER,
  SPRING_POP_IN,
  themeCardBg,
  themeCardShadow,
  themeDividerColor,
  themeInputBg,
  themePillBg,
  themeTextPrimary,
  themeTextSecondary,
  themeTextTertiary,
} from '../utils/ThemeAndSpring';

@Component
export struct SettingsView {
  @StorageProp('topSafeHeight') topSafeHeight: number = 38;
  @StorageProp('bottomSafeHeight') bottomSafeHeight: number = 24;
  @StorageProp('isDarkMode') isDarkMode: boolean = false;
  @StorageProp('paperThemeActive') paperTheme: boolean = false;

  @Prop accountStatus: AccountStatus = new AccountStatus();
  @Prop preferences: AppPreferences = new AppPreferences();
  @Prop checkingAccount: boolean = false;
  @Prop savedCookiePreview: string = '';

  @State cookieInput: string = '';
  @State cookieSectionExpanded: boolean = false;

  scrollScroller: Scroller = new Scroller();

  onApplyCookieString: (raw: string) => void = (_c: string) => {};
  onCheckAccount: () => void = () => {};
  onClearCookies: () => void = () => {};
  onUpdatePrefs: (prefs: AppPreferences) => void = (_p: AppPreferences) => {};
  onThemeModeChange: (mode: ThemeMode) => void = (_m: ThemeMode) => {};
  onClearWorkspaceCache: () => void = () => {};
  onClearSavedMarks: () => void = () => {};
  onCacheAllOffline: () => void = () => {};
  onShowToast: (kind: ToastKind, msg: string) => void = (_k: ToastKind, _m: string) => {};
  @Prop uncachedWorkCount: number = 0;
  @Prop backgroundCaching: boolean = false;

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
    mutator(next);
    this.onUpdatePrefs(next);
  }

  private confirmClearSavedMarks(): void {
    this.getUIContext().showAlertDialog({
      title: '清除入库记录？',
      message: '将忘记所有作品「已存入相册」的标记，之后可重新保存。相册里已保存的照片和视频不会被删除。',
      autoCancel: true,
      alignment: DialogAlignment.Bottom,
      offset: { dx: 0, dy: -20 },
      primaryButton: {
        value: '取消',
        action: () => {
        },
      },
      secondaryButton: {
        value: '清除',
        fontColor: $r('app.color.danger_text'),
        action: () => {
          this.onClearSavedMarks();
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

  build() {
    Scroll(this.scrollScroller) {
      Column({ space: 12 }) {
        Text('设置')
          .fontSize(22)
          .fontWeight(FontWeight.Bold)
          .fontColor(themeTextPrimary(this.paperTheme))
          .width('100%')

        // Semantic Status Banner + Cookie Import Card
        Column({ space: 12 }) {
          // Status Banner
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

            Column({ space: 3 }) {
              Text(this.checkingAccount ? '正在验证 Cookie…' : this.accountStatus.statusTitle)
                .fontSize(14)
                .fontWeight(FontWeight.Bold)
                .fontColor($r('app.color.text_primary'))

              Text(
                this.checkingAccount
                  ? '正在检测接口连通性'
                  : this.accountStatus.statusDetail
              )
                .fontSize(12)
                .lineHeight(17)
                .fontColor($r('app.color.text_secondary'))

              Text(
                `已解析 ${this.accountStatus.cookieCount} 项凭证 · 核心字段 ${this.accountStatus.essentialPresent}/4`
              )
                .fontSize(11)
                .fontColor($r('app.color.text_tertiary'))
                .padding({ top: 2 })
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
            // Cookie Input Area
            Stack({ alignContent: Alignment.TopEnd }) {
              TextArea({
                placeholder: '粘贴 Cookie 或 .cookies.json',
                text: this.cookieInput,
              })
                .height(104)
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
                    .fontColor([$r('app.color.text_tertiary')])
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
                .height(36)
                .fontColor($r('app.color.text_primary'))
                .iconColor($r('app.color.accent'))
                .backgroundColor($r('app.color.pill_bg'))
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
                  .height(36)
                  .fontSize(12)
                  .fontColor($r('app.color.accent'))
                  .backgroundColor($r('app.color.accent_soft'))
                  .borderRadius(18)
                  .enabled(!this.checkingAccount)
                  .onClick(() => {
                    this.onCheckAccount();
                  })

                Button('清除')
                  .height(36)
                  .fontSize(12)
                  .fontColor($r('app.color.danger_text'))
                  .backgroundColor($r('app.color.danger_bg'))
                  .borderRadius(18)
                  .enabled(!this.checkingAccount)
                  .onClick(() => {
                    this.cookieInput = '';
                    this.onClearCookies();
                  })
              }

              Button(this.checkingAccount ? '验证中…' : '保存并验证')
                .height(36)
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor(Color.White)
                .backgroundColor($r('app.color.accent'))
                .borderRadius(18)
                .padding({ left: 16, right: 16 })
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
        .border({ width: this.paperTheme ? 0.75 : 0, color: PAPER_BORDER })
        .shadow({ radius: 10, color: themeCardShadow(this.isDarkMode, this.paperTheme), offsetY: 2 })

        // Preferences Card
        Column({ space: 12 }) {
          Text('外观与偏好')
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .fontColor(themeTextPrimary(this.paperTheme))
            .width('100%')

          Row() {
            Text('深浅外观')
              .fontSize(13)
              .fontColor(themeTextPrimary(this.paperTheme))
              .layoutWeight(1)

            Row({ space: 6 }) {
              ForEach([
                ['system', '跟随系统'],
                ['light', '浅色'],
                ['dark', '深色'],
              ], (pair: string[]) => {
                Button(pair[1])
                  .height(28)
                  .fontSize(11)
                  .fontColor(this.preferences.themeMode === pair[0] ? Color.White : themeTextSecondary(this.paperTheme))
                  .backgroundColor(this.preferences.themeMode === pair[0] ? $r('app.color.accent') : themePillBg(this.paperTheme))
                  .borderRadius(10)
                  .padding({ left: 10, right: 10 })
                  .onClick(() => {
                    const nextMode = pair[0] as ThemeMode;
                    this.updatePref((p: AppPreferences) => {
                      p.themeMode = nextMode;
                    });
                    this.onThemeModeChange(nextMode);
                  })
              })
            }
          }
          .width('100%')

          Divider().color(themeDividerColor(this.paperTheme))

          Row({ space: 10 }) {
            Column({ space: 3 }) {
              Row({ space: 6 }) {
                Text('棉纸暖白画册光')
                  .fontSize(13)
                  .fontColor(themeTextPrimary(this.paperTheme))

                Row({ space: 3 }) {
                  Circle().width(9).height(9).fill('#F7F2E8').stroke('rgba(158,134,107,0.45)').strokeWidth(0.8)
                  Circle().width(9).height(9).fill('#F0D1B4')
                  Circle().width(9).height(9).fill('#CDDEDC')
                }
                .padding({ left: 5, right: 5, top: 3, bottom: 3 })
                .backgroundColor(themePillBg(this.paperTheme))
                .borderRadius(8)
              }
              Text(
                this.paperTheme
                  ? '已启用 · 象牙棉纸底色与杏青双角漫射微光'
                  : (this.isDarkMode
                    ? '开启后切至浅色棉纸画册光影（深色模式自动静默）'
                    : '可选画册质感：象牙棉纸底色、杏青双角微光与宣纸卡片')
              )
                .fontSize(11)
                .fontColor(themeTextTertiary(this.paperTheme))
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)

            Toggle({
              type: ToggleType.Switch,
              isOn: this.preferences.paperGlow,
            })
              .selectedColor($r('app.color.accent'))
              .onChange((isOn: boolean) => {
                if (isOn === this.preferences.paperGlow) {
                  return;
                }
                const needLightSwitch = isOn && this.isDarkMode;
                this.updatePref((p: AppPreferences) => {
                  p.paperGlow = isOn;
                  if (needLightSwitch) {
                    p.themeMode = 'light';
                  }
                });
                if (needLightSwitch) {
                  this.onThemeModeChange('light');
                  this.onShowToast('success', '已切换至棉纸暖白画册光');
                }
              })
          }
          .width('100%')

          Divider().color(themeDividerColor(this.paperTheme))

          Row() {
            Column({ space: 2 }) {
              Text('大图背景')
                .fontSize(13)
                .fontColor(themeTextPrimary(this.paperTheme))
              Text('查看图片/视频时的画布底色')
                .fontSize(11)
                .fontColor(themeTextTertiary(this.paperTheme))
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)

            Row({ space: 6 }) {
              ForEach([
                ['auto', '跟随'],
                ['dark', '黑色'],
                ['light', '白色'],
              ], (pair: string[]) => {
                Button(pair[1])
                  .height(28)
                  .fontSize(11)
                  .fontColor(this.preferences.viewerTheme === pair[0] ? Color.White : themeTextSecondary(this.paperTheme))
                  .backgroundColor(this.preferences.viewerTheme === pair[0] ? $r('app.color.accent') : themePillBg(this.paperTheme))
                  .borderRadius(10)
                  .padding({ left: 10, right: 10 })
                  .onClick(() => {
                    const nextTheme = pair[0] as ViewerTheme;
                    this.updatePref((p: AppPreferences) => {
                      p.viewerTheme = nextTheme;
                    });
                  })
              })
            }
          }
          .width('100%')

          Divider().color(themeDividerColor(this.paperTheme))

          Row() {
            Column({ space: 2 }) {
              Text('实况图自动循环播放')
                .fontSize(13)
                .fontColor($r('app.color.text_primary'))
              Text('关闭后需长按实况图播放')
                .fontSize(11)
                .fontColor($r('app.color.text_tertiary'))
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)

            Toggle({
              type: ToggleType.Switch,
              isOn: this.preferences.liveAutoLoop,
            })
              .selectedColor($r('app.color.accent'))
              .onChange((isOn: boolean) => {
                this.updatePref((p: AppPreferences) => {
                  p.liveAutoLoop = isOn;
                });
              })
          }
          .width('100%')

          Divider().color($r('app.color.divider'))

          Row() {
            Column({ space: 2 }) {
              Text('粘贴后自动解析')
                .fontSize(13)
                .fontColor($r('app.color.text_primary'))
              Text('剪贴板含链接时，点「粘贴」一步完成解析')
                .fontSize(11)
                .fontColor($r('app.color.text_tertiary'))
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)

            Toggle({
              type: ToggleType.Switch,
              isOn: this.preferences.autoParseOnPaste,
            })
              .selectedColor($r('app.color.accent'))
              .onChange((isOn: boolean) => {
                this.updatePref((p: AppPreferences) => {
                  p.autoParseOnPaste = isOn;
                });
              })
          }
          .width('100%')

          Divider().color($r('app.color.divider'))

          Row() {
            Column({ space: 2 }) {
              Text('单链接解析后自动预览')
                .fontSize(13)
                .fontColor($r('app.color.text_primary'))
              Text('解析单个作品完成后直接打开大图/视频')
                .fontSize(11)
                .fontColor($r('app.color.text_tertiary'))
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)

            Toggle({
              type: ToggleType.Switch,
              isOn: this.preferences.autoOpenAfterSingleParse,
            })
              .selectedColor($r('app.color.accent'))
              .onChange((isOn: boolean) => {
                this.updatePref((p: AppPreferences) => {
                  p.autoOpenAfterSingleParse = isOn;
                });
              })
          }
          .width('100%')

          Divider().color($r('app.color.divider'))

          Row() {
            Column({ space: 2 }) {
              Text('解析后自动缓存到本地')
                .fontSize(13)
                .fontColor($r('app.color.text_primary'))
              Text('永久保留在本地画廊，彻底消除抖音链接过期')
                .fontSize(11)
                .fontColor($r('app.color.text_tertiary'))
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)

            Toggle({
              type: ToggleType.Switch,
              isOn: this.preferences.autoCacheLocal,
            })
              .selectedColor($r('app.color.accent'))
              .onChange((isOn: boolean) => {
                this.updatePref((p: AppPreferences) => {
                  p.autoCacheLocal = isOn;
                });
              })
          }
          .width('100%')

          Divider().color($r('app.color.divider'))

          Row() {
            Text('图文自动下载背景音乐')
              .fontSize(13)
              .fontColor($r('app.color.text_primary'))
              .layoutWeight(1)

            Toggle({
              type: ToggleType.Switch,
              isOn: this.preferences.downloadGalleryMusic,
            })
              .selectedColor($r('app.color.accent'))
              .onChange((isOn: boolean) => {
                this.updatePref((p: AppPreferences) => {
                  p.downloadGalleryMusic = isOn;
                });
              })
          }
          .width('100%')

          Divider().color($r('app.color.divider'))

          Row() {
            Text('博主主页/合集单次解析上限')
              .fontSize(13)
              .fontColor($r('app.color.text_primary'))
              .layoutWeight(1)

            Row({ space: 6 }) {
              ForEach([15, 30, 60], (cap: number) => {
                Button(`${cap}`)
                  .height(28)
                  .fontSize(12)
                  .fontColor(this.preferences.creatorMaxItems === cap ? Color.White : $r('app.color.text_secondary'))
                  .backgroundColor(this.preferences.creatorMaxItems === cap ? $r('app.color.accent') : $r('app.color.pill_bg'))
                  .borderRadius(10)
                  .onClick(() => {
                    this.updatePref((p: AppPreferences) => {
                      p.creatorMaxItems = cap;
                    });
                  })
              })
            }
          }
          .width('100%')

          Divider().color($r('app.color.divider'))

          if (this.uncachedWorkCount > 0 || this.backgroundCaching) {
            Button(
              this.backgroundCaching
                ? '正在后台离线缓存画廊作品…'
                : `一键离线缓存全部未下载作品 (${this.uncachedWorkCount})`
            )
              .height(38)
              .fontSize(12)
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

          Row({ space: 8 }) {
            Button('清除入库记录')
              .height(36)
              .fontSize(12)
              .fontColor($r('app.color.danger_text'))
              .backgroundColor($r('app.color.danger_bg'))
              .borderRadius(18)
              .layoutWeight(1)
              .onClick(() => {
                this.confirmClearSavedMarks();
              })

            Button('清空解析工作台')
              .height(36)
              .fontSize(12)
              .fontColor(themeTextSecondary(this.paperTheme))
              .backgroundColor(themePillBg(this.paperTheme))
              .borderRadius(18)
              .layoutWeight(1)
              .onClick(() => {
                this.onClearWorkspaceCache();
              })
          }
          .width('100%')

          Text('「清除入库记录」只会忘记哪些照片/视频已存过相册，不会删除相册里的文件。')
            .fontSize(11)
            .fontColor(themeTextTertiary(this.paperTheme))
            .width('100%')
        }
        .width('100%')
        .padding(14)
        .backgroundColor(themeCardBg(this.paperTheme))
        .borderRadius(20)
        .border({ width: this.paperTheme ? 0.75 : 0, color: PAPER_BORDER })
        .shadow({ radius: 10, color: themeCardShadow(this.isDarkMode, this.paperTheme), offsetY: 2 })
      }
      .padding({ left: 16, right: 16, top: this.topSafeHeight + 8, bottom: this.bottomSafeHeight + 100 })
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
    .backgroundColor(this.paperTheme ? Color.Transparent : $r('app.color.page_bg'))
  }
}
