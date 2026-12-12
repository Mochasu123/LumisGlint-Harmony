import { AuthorProfile, AwemeWork } from '../model/DouyinModels';
import { HapticHelper } from '../utils/HapticHelper';
import { formatCompactCount } from '../utils/JsonHelper';
import { SpringTouchCard } from './SpringPaperEffects';
import {
  getVisualSurface,
  themeAccentColor,
  themeAccentSoftBg,
  themeCardRim,
  themeCardShadow,
  themeCardSurface,
  themeInputBg,
  themeOnShaderInk,
  themeOnShaderSubInk,
  themeTextPrimary,
  themeTextSecondary,
  themeTextTertiary,
} from '../utils/ThemeAndSpring';

@Component
export struct AuthorProfileSheet {
  @StorageProp('topSafeHeight') topSafeHeight: number = 38;
  @StorageProp('bottomSafeHeight') bottomSafeHeight: number = 24;
  @StorageProp('isDarkMode') isDarkMode: boolean = false;
  @StorageProp('paperThemeActive') paperTheme: boolean = false;
  @StorageProp('galleryThemeId') galleryThemeId: string = 'sky';
  @StorageProp('translucentCards') translucentCards: boolean = false;

  @Prop profile: AuthorProfile | null = null;
  @Prop fallbackName: string = '';
  @Prop fallbackAvatar: string = '';
  @Prop works: AwemeWork[] = [];
  @Prop loading: boolean = false;
  @Prop hasMore: boolean = false;
  @Prop errorMsg: string = '';

  onClose: () => void = () => {};
  onOpenWork: (work: AwemeWork) => void = (_w: AwemeWork) => {};
  onAddWorksToWorkspace: (works: AwemeWork[]) => void = (_list: AwemeWork[]) => {};
  onLoadMore: () => void = () => {};
  onRetry: () => void = () => {};

  private badgeLabel(w: AwemeWork): string {
    if (w.isLivePhoto) {
      return `实况 ${w.assets.length}P`;
    }
    if (w.mediaType === 'gallery') {
      return `图文 ${w.assets.length}P`;
    }
    return '视频';
  }

  build() {
    Stack() {
      Column({ space: 12 }) {
      // Top Navigation Row floating directly over root full-screen 60fps OpenGL ES 3.0 Living Shader
      Row({ space: 10 }) {
        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.xmark'))
            .fontSize(15)
            .fontColor([getVisualSurface(this.galleryThemeId, this.isDarkMode).headerInk])
        }
        .width(34)
        .height(34)
        .backgroundColor(getVisualSurface(this.galleryThemeId, this.isDarkMode).headerPillBg)
        .border({ width: 0.8, color: getVisualSurface(this.galleryThemeId, this.isDarkMode).headerPillBorder })
        .onClick(() => {
          HapticHelper.light();
          this.onClose();
        })

        Text(this.profile?.nickname || this.fallbackName || '作者主页')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(getVisualSurface(this.galleryThemeId, this.isDarkMode).headerInk)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)

        if (this.works.length > 0) {
          Button('全部导入')
            .height(32)
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(getVisualSurface(this.galleryThemeId, this.isDarkMode).headerInk)
            .backgroundColor(getVisualSurface(this.galleryThemeId, this.isDarkMode).headerPillBg)
            .border({ width: 0.8, color: getVisualSurface(this.galleryThemeId, this.isDarkMode).headerPillBorder })
            .borderRadius(16)
            .padding({ left: 12, right: 12 })
            .onClick(() => {
              HapticHelper.light();
              this.onAddWorksToWorkspace(this.works);
            })
        }
      }
      .width('100%')

      // Author Hero Info Card
      Column({ space: 10 }) {
        Row({ space: 12 }) {
          if (this.profile?.avatarUrl || this.fallbackAvatar) {
            Image(this.profile?.avatarUrl || this.fallbackAvatar)
              .width(56)
              .height(56)
              .borderRadius(28)
              .objectFit(ImageFit.Cover)
              .backgroundColor(themeInputBg(this.paperTheme, this.galleryThemeId, this.isDarkMode, this.translucentCards))
          } else {
            SymbolGlyph($r('sys.symbol.person_crop_circle_fill_1'))
              .fontSize(54)
              .fontColor([themeTextTertiary(this.paperTheme, this.galleryThemeId, this.isDarkMode)])
          }

          Column({ space: 4 }) {
            Text(this.profile?.nickname || this.fallbackName || '未知作者')
              .fontSize(17)
              .fontWeight(FontWeight.Bold)
              .fontColor(themeTextPrimary(this.paperTheme, this.galleryThemeId, this.isDarkMode))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })

            if (this.profile?.uniqueId) {
              Text(`抖音号 ${this.profile.uniqueId}`)
                .fontSize(11)
                .fontColor(themeTextSecondary(this.paperTheme))
            }
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')

        if (this.profile?.signature) {
          Text(this.profile.signature)
            .fontSize(12)
            .lineHeight(17)
            .fontColor(themeTextSecondary(this.paperTheme))
            .maxLines(3)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
        }

        if (this.profile) {
          Row({ space: 8 }) {
            Column({ space: 2 }) {
              Text(formatCompactCount(this.profile.followerCount))
                .fontSize(15)
                .fontWeight(FontWeight.Bold)
                .fontColor(themeTextPrimary(this.paperTheme))
              Text('粉丝').fontSize(11).fontColor(themeTextSecondary(this.paperTheme))
            }
            .layoutWeight(1)

            Column({ space: 2 }) {
              Text(formatCompactCount(this.profile.totalFavorited))
                .fontSize(15)
                .fontWeight(FontWeight.Bold)
                .fontColor(themeTextPrimary(this.paperTheme))
              Text('获赞').fontSize(11).fontColor(themeTextSecondary(this.paperTheme))
            }
            .layoutWeight(1)

            Column({ space: 2 }) {
              Text(formatCompactCount(this.profile.awemeCount))
                .fontSize(15)
                .fontWeight(FontWeight.Bold)
                .fontColor(themeTextPrimary(this.paperTheme))
              Text('作品').fontSize(11).fontColor(themeTextSecondary(this.paperTheme))
            }
            .layoutWeight(1)
          }
          .width('100%')
          .padding({ top: 4 })
        }
      }
      .width('100%')
      .padding(14)
      .backgroundColor(themeCardSurface(this.galleryThemeId, this.isDarkMode, this.translucentCards))
      .border({ width: 0.85, color: themeCardRim(this.galleryThemeId, this.isDarkMode, this.translucentCards) })
      .shadow({ radius: 10, color: themeCardShadow(this.isDarkMode, this.paperTheme, this.galleryThemeId), offsetY: 2 })
      .borderRadius(20)

      // Author Works Grid
      if (this.loading && this.works.length === 0) {
        Column({ space: 10 }) {
          LoadingProgress().width(28).height(28).color(themeOnShaderInk(this.galleryThemeId, this.isDarkMode))
          Text('加载中…').fontSize(13).fontColor(themeOnShaderSubInk(this.galleryThemeId, this.isDarkMode))
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else if (this.works.length === 0) {
        Column({ space: 12 }) {
          Text(this.errorMsg || '暂无公开作品')
            .fontSize(13)
            .fontColor(themeOnShaderSubInk(this.galleryThemeId, this.isDarkMode))
            .textAlign(TextAlign.Center)
            .padding({ left: 24, right: 24 })
          if (this.errorMsg.length > 0) {
            Button('重新加载')
              .height(34)
              .fontSize(13)
              .fontColor(Color.White)
              .backgroundColor(themeAccentColor(this.galleryThemeId, this.isDarkMode))
              .borderRadius(17)
              .padding({ left: 18, right: 18 })
              .onClick(() => {
                this.onRetry();
              })
          }
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else {
        Grid() {
          ForEach(this.works, (w: AwemeWork) => {
            GridItem() {
              SpringTouchCard() {
                Column() {
                  Stack({ alignContent: Alignment.TopEnd }) {
                    Image(w.coverUrl)
                      .autoResize(true)
                      .width('100%')
                      .aspectRatio(0.75)
                      .objectFit(ImageFit.Cover)
                      .backgroundColor(themeInputBg(this.paperTheme))
                      .draggable(false)

                    Text(this.badgeLabel(w))
                      .fontSize(10)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(Color.White)
                      .padding({ left: 7, right: 7, top: 3, bottom: 3 })
                      .backgroundColor(w.isLivePhoto ? 'rgba(245,158,11,0.92)' : 'rgba(17,24,39,0.72)')
                      .borderRadius(10)
                      .margin(8)

                    Column() {
                      Blank()
                      Row() {
                        Row({ space: 3 }) {
                          SymbolGlyph($r('sys.symbol.heart'))
                            .fontSize(10)
                            .fontColor([Color.White])
                          Text(formatCompactCount(w.likeCount))
                            .fontSize(10)
                            .fontColor(Color.White)
                        }
                        Blank()
                        if (w.commentCount > 0) {
                          Row({ space: 3 }) {
                            SymbolGlyph($r('sys.symbol.message'))
                              .fontSize(10)
                              .fontColor([Color.White])
                            Text(formatCompactCount(w.commentCount))
                              .fontSize(10)
                              .fontColor(Color.White)
                          }
                        }
                      }
                      .width('100%')
                      .padding({ left: 8, right: 8, top: 6, bottom: 6 })
                      .backgroundColor('rgba(0,0,0,0.48)')
                    }
                    .width('100%')
                    .aspectRatio(0.75)
                  }
                  .onClick(() => {
                    this.onOpenWork(w);
                  })

                  Column({ space: 4 }) {
                    Text(w.title || '无标题')
                      .fontSize(12)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(themeTextPrimary(this.paperTheme))
                      .maxLines(2)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                      .onClick(() => {
                        this.onOpenWork(w);
                      })
                  }
                  .padding(8)
                  .width('100%')
                  .alignItems(HorizontalAlign.Start)
                }
                .width('100%')
                .backgroundColor(themeCardSurface(this.galleryThemeId, this.isDarkMode, this.translucentCards))
                .border({ width: 0.8, color: themeCardRim(this.galleryThemeId, this.isDarkMode, this.translucentCards) })
                .shadow({ radius: 8, color: themeCardShadow(this.isDarkMode, this.paperTheme, this.galleryThemeId), offsetY: 2 })
                .borderRadius(16)
                .clip(true)
              }
            }
          }, (w: AwemeWork) => w.awemeId)

          if (this.hasMore) {
            GridItem() {
              Row() {
                Button(this.loading ? '加载中…' : '加载更多')
                  .height(38)
                  .fontSize(13)
                  .fontColor($r('app.color.accent'))
                  .backgroundColor($r('app.color.accent_soft'))
                  .borderRadius(19)
                  .padding({ left: 24, right: 24 })
                  .enabled(!this.loading)
                  .onClick(() => {
                    this.onLoadMore();
                  })
              }
              .width('100%')
              .justifyContent(FlexAlign.Center)
              .padding({ top: 6, bottom: 12 })
            }
            .columnStart(0)
            .columnEnd(1)
          }

          GridItem() {
            Column().width('100%').height(this.bottomSafeHeight + 24)
          }
          .columnStart(0)
          .columnEnd(1)
        }
        .columnsTemplate('1fr 1fr')
        .columnsGap(10)
        .rowsGap(10)
        .width('100%')
        .layoutWeight(1)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
      }
      }
      .width('100%')
      .height('100%')
      .padding({ left: 16, right: 16, top: this.topSafeHeight + 8, bottom: 0 })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Color.Transparent)
  }
}
