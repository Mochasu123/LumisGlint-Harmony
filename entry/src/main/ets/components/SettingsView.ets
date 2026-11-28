import { pasteboard } from '@kit.BasicServicesKit';
import { AccountStatus, AppPreferences, ThemeMode, ToastKind } from '../model/DouyinModels';

@Component
export struct SettingsView {
  @StorageProp('topSafeHeight') topSafeHeight: number = 38;
  @StorageProp('bottomSafeHeight') bottomSafeHeight: number = 24;
  @StorageProp('isDarkMode') isDarkMode: boolean = false;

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
    mutator(next);
    this.onUpdatePrefs(next);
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
          .fontColor($r('app.color.text_primary'))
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
              this.cookieSectionExpanded = !this.cookieSectionExpanded;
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
                .fontColor($r('app.color.text_primary'))
                .placeholderColor($r('app.color.text_tertiary'))
                .backgroundColor($r('app.color.input_bg'))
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
        .backgroundColor($r('app.color.card_bg'))
        .borderRadius(20)
        .shadow({ radius: 10, color: this.isDarkMode ? 'rgba(0,0,0,0.3)' : 'rgba(15,23,42,0.04)', offsetY: 2 })

        // Preferences Card
        Column({ space: 12 }) {
          Text('外观与偏好')
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))
            .width('100%')

          Row() {
            Text('深浅外观')
              .fontSize(13)
              .fontColor($r('app.color.text_primary'))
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
                  .fontColor(this.preferences.themeMode === pair[0] ? Color.White : $r('app.color.text_secondary'))
                  .backgroundColor(this.preferences.themeMode === pair[0] ? $r('app.color.accent') : $r('app.color.pill_bg'))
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

          Button('清空解析工作台缓存')
            .height(36)
            .fontSize(12)
            .fontColor($r('app.color.text_secondary'))
            .backgroundColor($r('app.color.pill_bg'))
            .borderRadius(18)
            .width('100%')
            .onClick(() => {
              this.onClearWorkspaceCache();
            })
        }
        .width('100%')
        .padding(14)
        .backgroundColor($r('app.color.card_bg'))
        .borderRadius(20)
        .shadow({ radius: 10, color: this.isDarkMode ? 'rgba(0,0,0,0.3)' : 'rgba(15,23,42,0.04)', offsetY: 2 })
      }
      .padding({ left: 16, right: 16, top: this.topSafeHeight + 8, bottom: this.bottomSafeHeight + 100 })
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
    .backgroundColor($r('app.color.page_bg'))
  }
}
