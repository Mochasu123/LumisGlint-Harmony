import { fileIo as fs, fileUri } from '@kit.CoreFileKit';
import { common } from '@kit.AbilityKit';
import { media } from '@kit.MediaKit';
import { MovingPhotoView, MovingPhotoViewController, photoAccessHelper } from '@kit.MediaLibraryKit';
import { AwemeWork, MediaAssetItem } from '../model/DouyinModels';
import { MediaDownloadService } from '../service/MediaDownloadService';
import { formatCompactCount } from '../utils/JsonHelper';

@Component
export struct MediaViewerSheet {
  @StorageProp('topSafeHeight') topSafeHeight: number = 38;
  @StorageProp('bottomSafeHeight') bottomSafeHeight: number = 24;
  @StorageProp('isDarkMode') isDarkMode: boolean = false;

  @Prop @Watch('onWorkUpdated') work: AwemeWork = new AwemeWork();
  @Prop busySavingGallery: boolean = false;
  @Prop busyExportingMusic: boolean = false;
  @Prop cacheDir: string = '';

  @State slideIndex: number = 0;
  @State chromeVisible: boolean = true;
  @State zoomScale: number = 1.0;
  @State baseScale: number = 1.0;

  @State activeMovingPhoto: photoAccessHelper.MovingPhoto | undefined = undefined;
  @State loadedLiveSlideIdx: number = -1;
  @State loadingLiveSlideIdx: number = -1;
  @State livePlaying: boolean = false;
  @State liveMuted: boolean = false;

  @State showSelectSheet: boolean = false;
  @State selectedSlideIndices: number[] = [];

  @State bgmPlaying: boolean = false;
  @State bgmLoading: boolean = false;
  @State filmstripEdgeOffset: number = 140;

  private swiperController: SwiperController = new SwiperController();
  private thumbScroller: Scroller = new Scroller();
  private videoController: VideoController = new VideoController();
  private movingPhotoController: MovingPhotoViewController = new MovingPhotoViewController();
  private bgmPlayer: media.AVPlayer | null = null;
  private bgmFd: number = -1;
  private liveReqSeq: number = 0;
  private livePrepTimerId: number = -1;
  private isDraggingFilmstrip: boolean = false;

  onClose: () => void = () => {};
  onSaveSelectedToGallery: (
    context: common.UIAbilityContext,
    work: AwemeWork,
    indices: number[]
  ) => void = (_c: common.UIAbilityContext, _w: AwemeWork, _idx: number[]) => {};
  onEnsureSlideCached: (work: AwemeWork, slideIndex: number) => Promise<boolean> = async () => false;
  onEnsureMusicCached: (work: AwemeWork) => Promise<string> = async () => '';
  onExportMusic: (context: common.UIAbilityContext, work: AwemeWork) => void = () => {};
  onOpenComments: (work: AwemeWork) => void = (_w: AwemeWork) => {};
  onOpenAuthor: (work: AwemeWork) => void = (_w: AwemeWork) => {};

  aboutToAppear(): void {
    this.prepareSlideIfLive(this.slideIndex);
  }

  aboutToDisappear(): void {
    if (this.livePrepTimerId >= 0) {
      clearTimeout(this.livePrepTimerId);
      this.livePrepTimerId = -1;
    }
    this.releaseBgmPlayer();
  }

  onWorkUpdated(): void {
    this.slideIndex = 0;
    this.zoomScale = 1.0;
    this.isDraggingFilmstrip = false;
    this.prepareSlideIfLive(this.slideIndex);
  }

  private releaseBgmPlayer(): void {
    this.bgmPlaying = false;
    if (this.bgmPlayer) {
      const player = this.bgmPlayer;
      this.bgmPlayer = null;
      try {
        void player.stop().catch(() => {});
      } catch {
        // ignore
      }
      try {
        void player.release().catch(() => {});
      } catch {
        // ignore
      }
    }
    if (this.bgmFd >= 0) {
      try {
        fs.closeSync(this.bgmFd);
      } catch {
        // ignore
      }
      this.bgmFd = -1;
    }
  }

  private async toggleBgmPlayback(): Promise<void> {
    if (this.bgmLoading) {
      return;
    }
    if (this.bgmPlayer && this.bgmPlaying) {
      try {
        await this.bgmPlayer.pause();
        this.bgmPlaying = false;
      } catch {
        this.releaseBgmPlayer();
      }
      return;
    }
    if (this.bgmPlayer && !this.bgmPlaying) {
      try {
        await this.bgmPlayer.play();
        this.bgmPlaying = true;
        return;
      } catch {
        this.releaseBgmPlayer();
      }
    }

    this.bgmLoading = true;
    try {
      const musicPath = await this.onEnsureMusicCached(this.work);
      if (!musicPath) {
        return;
      }
      this.releaseBgmPlayer();
      const file = fs.openSync(musicPath, fs.OpenMode.READ_ONLY);
      this.bgmFd = file.fd;
      const stat = fs.statSync(musicPath);
      const player = await media.createAVPlayer();
      this.bgmPlayer = player;
      player.on('stateChange', (state: media.AVPlayerState) => {
        if (state === 'initialized') {
          void player.prepare();
        } else if (state === 'prepared') {
          player.loop = true;
          void player.play();
          this.bgmPlaying = true;
          this.bgmLoading = false;
        } else if (state === 'completed') {
          this.bgmPlaying = false;
        } else if (state === 'error' || state === 'released') {
          this.bgmPlaying = false;
          this.bgmLoading = false;
        }
      });
      player.fdSrc = { fd: file.fd, offset: 0, length: stat.size };
    } catch {
      this.bgmLoading = false;
      this.releaseBgmPlayer();
    }
  }

  private resolveVideoSrc(asset: MediaAssetItem): string {
    if (asset.localVideoPath) {
      return fileUri.getUriFromPath(asset.localVideoPath);
    }
    if (asset.videoUrls.length > 0) {
      return asset.videoUrls[0];
    }
    return '';
  }

  private resolveImageSrc(asset: MediaAssetItem): string {
    if (asset.localImagePath) {
      return fileUri.getUriFromPath(asset.localImagePath);
    }
    if (asset.imageUrls.length > 0) {
      return asset.imageUrls[0];
    }
    return asset.thumbUrl || this.work.coverUrl;
  }

  private resolveThumbSrc(asset: MediaAssetItem): string {
    if (asset.localImagePath) {
      return fileUri.getUriFromPath(asset.localImagePath);
    }
    if (asset.thumbUrl) {
      return asset.thumbUrl;
    }
    if (asset.imageUrls.length > 0) {
      return asset.imageUrls[asset.imageUrls.length - 1];
    }
    return this.work.coverUrl;
  }

  private currentSlideAsset(): MediaAssetItem | null {
    if (this.work.assets.length === 0) {
      return null;
    }
    const idx = Math.max(0, Math.min(this.slideIndex, this.work.assets.length - 1));
    return this.work.assets[idx];
  }

  private savedSlidesCount(): number {
    let cnt = 0;
    for (let i = 0; i < this.work.assets.length; i++) {
      if (this.isSlideSaved(i)) {
        cnt += 1;
      }
    }
    return cnt;
  }

  private isSlideSaved(idx: number): boolean {
    if (idx < 0 || idx >= this.work.assets.length) {
      return false;
    }
    if (this.work.assets[idx].savedToGallery) {
      return true;
    }
    return Array.isArray(this.work.savedAssetIndices) && this.work.savedAssetIndices.indexOf(idx) >= 0;
  }

  private prepareSlideIfLive(idx: number): void {
    if (this.livePrepTimerId >= 0) {
      clearTimeout(this.livePrepTimerId);
      this.livePrepTimerId = -1;
    }
    if (idx < 0 || idx >= this.work.assets.length) {
      return;
    }
    const asset = this.work.assets[idx];
    if (asset.kind !== 'live_photo') {
      this.activeMovingPhoto = undefined;
      this.loadedLiveSlideIdx = -1;
      this.livePlaying = false;
      return;
    }
    if (this.loadedLiveSlideIdx === idx && this.activeMovingPhoto !== undefined) {
      return;
    }
    const targetIdx = idx;
    this.livePrepTimerId = setTimeout(() => {
      this.livePrepTimerId = -1;
      if (this.slideIndex === targetIdx) {
        void this.loadMovingPhotoForSlide(targetIdx);
      }
    }, 220);
  }

  private async loadMovingPhotoForSlide(idx: number): Promise<void> {
    this.liveReqSeq += 1;
    const seq = this.liveReqSeq;
    this.loadingLiveSlideIdx = idx;
    this.activeMovingPhoto = undefined;
    this.loadedLiveSlideIdx = -1;
    this.livePlaying = false;

    try {
      const asset = this.work.assets[idx];
      let hasLocal = false;
      try {
        hasLocal = asset.localImagePath.length > 0 && fs.accessSync(asset.localImagePath);
      } catch {
        hasLocal = false;
      }
      if (!hasLocal) {
        await this.onEnsureSlideCached(this.work, idx);
      }
      if (seq !== this.liveReqSeq || this.slideIndex !== idx) {
        return;
      }
      const updatedAsset = this.work.assets[idx];
      if (!updatedAsset.localImagePath || !this.cacheDir) {
        return;
      }
      const pair = MediaDownloadService.getInstance().extractLiveSlideForViewer(
        updatedAsset.localImagePath,
        updatedAsset.localVideoPath,
        this.cacheDir,
        `${this.work.awemeId}_${idx}`
      );
      if (!pair[0] || !pair[1]) {
        return;
      }
      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const mp = await photoAccessHelper.MediaAssetManager.loadMovingPhoto(
        ctx,
        fileUri.getUriFromPath(pair[0]),
        fileUri.getUriFromPath(pair[1])
      );
      if (seq === this.liveReqSeq && this.slideIndex === idx) {
        this.activeMovingPhoto = mp;
        this.loadedLiveSlideIdx = idx;
      }
    } catch {
      // keep static still fallback
    } finally {
      if (this.loadingLiveSlideIdx === idx) {
        this.loadingLiveSlideIdx = -1;
      }
    }
  }

  private toggleChrome(): void {
    this.getUIContext().animateTo({ duration: 200, curve: Curve.EaseInOut }, () => {
      this.chromeVisible = !this.chromeVisible;
    });
  }

  private openSelectSheet(): void {
    const next: number[] = [];
    for (let i = 0; i < this.work.assets.length; i++) {
      if (!this.isSlideSaved(i)) {
        next.push(i);
      }
    }
    this.selectedSlideIndices = next;
    this.showSelectSheet = true;
  }

  private toggleSlideSelect(idx: number): void {
    const next: number[] = [];
    let removed = false;
    for (let i = 0; i < this.selectedSlideIndices.length; i++) {
      if (this.selectedSlideIndices[i] === idx) {
        removed = true;
      } else {
        next.push(this.selectedSlideIndices[i]);
      }
    }
    if (!removed) {
      next.push(idx);
    }
    next.sort((a: number, b: number) => a - b);
    this.selectedSlideIndices = next;
  }

  private selectAllSlides(): void {
    if (this.selectedSlideIndices.length === this.work.assets.length) {
      this.selectedSlideIndices = [];
    } else {
      const all: number[] = [];
      for (let i = 0; i < this.work.assets.length; i++) {
        all.push(i);
      }
      this.selectedSlideIndices = all;
    }
  }

  private hasGalleryMusic(): boolean {
    return this.work.mediaType === 'gallery' &&
      ((this.work.musicUrls?.length ?? 0) > 0 || (this.work.localMusicPath?.length ?? 0) > 0);
  }

  private useLightSurface(): boolean {
    return !this.isDarkMode && this.chromeVisible && this.work.mediaType !== 'video';
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      // Full-bleed Media Canvas
      if (this.work.mediaType === 'video' && this.work.assets.length > 0) {
        Video({
          src: this.resolveVideoSrc(this.work.assets[0]),
          previewUri: this.work.coverUrl,
          controller: this.videoController,
        })
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Contain)
          .controls(true)
          .autoPlay(true)
          .loop(true)
      } else if (this.work.assets.length > 0) {
        Swiper(this.swiperController) {
          ForEach(this.work.assets, (asset: MediaAssetItem, idx: number) => {
            Stack({ alignContent: Alignment.Center }) {
              if (
                asset.kind === 'live_photo' &&
                this.loadedLiveSlideIdx === idx &&
                this.activeMovingPhoto !== undefined
              ) {
                MovingPhotoView({
                  movingPhoto: this.activeMovingPhoto,
                  controller: this.movingPhotoController,
                })
                  .width('100%')
                  .height('100%')
                  .objectFit(ImageFit.Contain)
                  .muted(this.liveMuted)
                  .onStart(() => {
                    this.livePlaying = true;
                  })
                  .onStop(() => {
                    this.livePlaying = false;
                  })
                  .onFinish(() => {
                    this.livePlaying = false;
                  })
                  .onClick(() => {
                    this.toggleChrome();
                  })
              } else {
                Image(this.resolveImageSrc(asset))
                  .alt(idx === 0 ? (this.work.coverUrl || asset.thumbUrl) : (asset.thumbUrl || this.work.coverUrl))
                  .width('100%')
                  .height('100%')
                  .objectFit(ImageFit.Contain)
                  .draggable(false)
                  .scale({ x: this.zoomScale, y: this.zoomScale })
                  .gesture(
                    GestureGroup(
                      GestureMode.Parallel,
                      PinchGesture({ fingers: 2 })
                        .onActionStart(() => {
                          this.baseScale = this.zoomScale;
                        })
                        .onActionUpdate((event: GestureEvent) => {
                          const next = this.baseScale * event.scale;
                          this.zoomScale = Math.max(1.0, Math.min(4.0, next));
                        }),
                      TapGesture({ count: 2 })
                        .onAction(() => {
                          this.zoomScale = this.zoomScale > 1.05 ? 1.0 : 2.2;
                        }),
                      TapGesture({ count: 1 })
                        .onAction(() => {
                          this.toggleChrome();
                        })
                    )
                  )
              }
            }
            .width('100%')
            .height('100%')
          }, (asset: MediaAssetItem, idx: number) => `${this.work.awemeId}_${idx}_${asset.kind}`)
        }
        .width('100%')
        .height('100%')
        .cachedCount(1)
        .duration(200)
        .indicator(false)
        .loop(false)
        .onAnimationStart((_index: number, targetIndex: number) => {
          this.slideIndex = targetIndex;
          this.zoomScale = 1.0;
          if (!this.isDraggingFilmstrip) {
            this.thumbScroller.scrollToIndex(targetIndex, true, ScrollAlign.CENTER);
          }
        })
        .onChange((index: number) => {
          this.slideIndex = index;
          this.zoomScale = 1.0;
          if (!this.isDraggingFilmstrip) {
            this.thumbScroller.scrollToIndex(index, true, ScrollAlign.CENTER);
          }
          this.prepareSlideIfLive(index);
        })
      } else {
        Text('暂无可预览媒体')
          .fontSize(14)
          .fontColor(this.useLightSurface() ? '#6B7280' : '#9CA3AF')
      }

      // iOS-style Full-Screen Chrome Overlay (Flex Column avoids position/markAnchor clipping)
      if (this.chromeVisible) {
        Column() {
          // Top iOS Translucent Chrome
          Column({ space: 6 }) {
            Row({ space: 10 }) {
              Button({ type: ButtonType.Circle }) {
                SymbolGlyph($r('sys.symbol.xmark'))
                  .fontSize(15)
                  .fontColor([this.useLightSurface() ? '#111827' : Color.White])
              }
              .width(36)
              .height(36)
              .backgroundColor(this.useLightSurface() ? 'rgba(15,23,42,0.08)' : 'rgba(255,255,255,0.16)')
              .onClick(() => {
                this.onClose();
              })

              // Clickable Author Pill -> opens AuthorProfileSheet
              Row({ space: 6 }) {
                if (this.work.authorAvatarUrl) {
                  Image(this.work.authorAvatarUrl)
                    .width(24)
                    .height(24)
                    .borderRadius(12)
                    .objectFit(ImageFit.Cover)
                    .draggable(false)
                } else {
                  SymbolGlyph($r('sys.symbol.person_crop_circle_fill_1'))
                    .fontSize(22)
                    .fontColor([this.useLightSurface() ? '#4B5563' : '#E5E7EB'])
                }
                Text(this.work.authorName || '作者主页')
                  .fontSize(13)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.useLightSurface() ? '#111827' : Color.White)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .constraintSize({ maxWidth: 130 })
                SymbolGlyph($r('sys.symbol.chevron_right'))
                  .fontSize(12)
                  .fontColor([this.useLightSurface() ? '#6B7280' : '#D1D5DB'])
              }
              .height(34)
              .padding({ left: 6, right: 10 })
              .backgroundColor(this.useLightSurface() ? 'rgba(15,23,42,0.08)' : 'rgba(255,255,255,0.14)')
              .borderRadius(17)
              .onClick(() => {
                this.onOpenAuthor(this.work);
              })

              Blank()

              if (this.work.mediaType === 'gallery' && this.work.assets.length > 1) {
                Text(`${this.slideIndex + 1}/${this.work.assets.length}`)
                  .fontSize(12)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.useLightSurface() ? '#111827' : Color.White)
                  .padding({ left: 10, right: 10, top: 6, bottom: 6 })
                  .backgroundColor(this.useLightSurface() ? 'rgba(15,23,42,0.08)' : 'rgba(255,255,255,0.14)')
                  .borderRadius(14)
              }

              Button({ type: ButtonType.Capsule }) {
                Row({ space: 4 }) {
                  SymbolGlyph($r('sys.symbol.message'))
                    .fontSize(13)
                    .fontColor([this.useLightSurface() ? '#111827' : Color.White])
                  Text(this.work.commentCount > 0 ? formatCompactCount(this.work.commentCount) : '评论')
                    .fontSize(12)
                    .fontColor(this.useLightSurface() ? '#111827' : Color.White)
                }
                .padding({ left: 10, right: 10 })
              }
              .height(34)
              .backgroundColor(this.useLightSurface() ? 'rgba(15,23,42,0.08)' : 'rgba(255,255,255,0.16)')
              .onClick(() => {
                this.onOpenComments(this.work);
              })
            }
            .width('100%')

            if (this.work.title) {
              Text(this.work.title)
                .fontSize(12)
                .fontColor(this.useLightSurface() ? '#4B5563' : '#D1D5DB')
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .width('100%')
            }
          }
          .width('100%')
          .padding({ left: 14, right: 14, top: this.topSafeHeight + 8, bottom: 10 })
          .backgroundColor(this.useLightSurface() ? 'rgba(255,255,255,0.90)' : 'rgba(16,18,24,0.68)')
          .backgroundBlurStyle(BlurStyle.COMPONENT_THIN)
          .border({
            width: { bottom: this.useLightSurface() ? 0.5 : 0 },
            color: 'rgba(15,23,42,0.08)',
          })
          .hitTestBehavior(HitTestMode.Default)

          // iOS-style top-left Live Photo badge (tap to play/stop or long press anywhere on MovingPhoto)
          if (this.currentSlideAsset()?.kind === 'live_photo') {
            Row({ space: 6 }) {
              Row({ space: 5 }) {
                if (this.loadingLiveSlideIdx === this.slideIndex) {
                  LoadingProgress()
                    .width(14)
                    .height(14)
                    .color(this.useLightSurface() ? '#111827' : Color.White)
                } else {
                  SymbolGlyph($r('sys.symbol.circle_circle'))
                    .fontSize(14)
                    .fontColor([
                      this.livePlaying ? '#F59E0B' : (this.useLightSurface() ? '#111827' : Color.White)
                    ])
                }
                Text('实况')
                  .fontSize(12)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(
                    this.livePlaying ? '#F59E0B' : (this.useLightSurface() ? '#111827' : Color.White)
                  )
              }
              .height(30)
              .padding({ left: 10, right: 10 })
              .backgroundColor(this.useLightSurface() ? 'rgba(255,255,255,0.88)' : 'rgba(28,28,30,0.62)')
              .backgroundBlurStyle(BlurStyle.COMPONENT_THIN)
              .borderRadius(15)
              .hitTestBehavior(HitTestMode.Default)
              .onClick(() => {
                if (this.loadedLiveSlideIdx === this.slideIndex && this.activeMovingPhoto !== undefined) {
                  if (this.livePlaying) {
                    this.movingPhotoController.stopPlayback();
                    this.livePlaying = false;
                  } else {
                    this.movingPhotoController.startPlayback();
                  }
                } else {
                  void this.loadMovingPhotoForSlide(this.slideIndex);
                }
              })

              Button({ type: ButtonType.Circle }) {
                SymbolGlyph(
                  this.liveMuted ? $r('sys.symbol.speaker_slash_fill') : $r('sys.symbol.speaker_wave_2_fill')
                )
                  .fontSize(13)
                  .fontColor([this.useLightSurface() ? '#111827' : Color.White])
              }
              .width(30)
              .height(30)
              .backgroundColor(this.useLightSurface() ? 'rgba(255,255,255,0.88)' : 'rgba(28,28,30,0.62)')
              .backgroundBlurStyle(BlurStyle.COMPONENT_THIN)
              .hitTestBehavior(HitTestMode.Default)
              .onClick(() => {
                this.liveMuted = !this.liveMuted;
              })
            }
            .width('100%')
            .padding({ left: 16, top: 10 })
            .hitTestBehavior(HitTestMode.Transparent)
          }

          Blank()
            .layoutWeight(1)
            .hitTestBehavior(HitTestMode.None)

          // Bottom iOS Translucent Toolbar (BGM pill + filmstrip + single/selective Gallery Save)
          Column({ space: 10 }) {
            if (this.hasGalleryMusic()) {
              Row({ space: 10 }) {
                SymbolGlyph($r('sys.symbol.waveform_circle'))
                  .fontSize(20)
                  .fontColor([
                    this.bgmPlaying ? '#0A59F7' : (this.useLightSurface() ? '#374151' : '#E5E7EB')
                  ])

                Text(this.work.musicTitle || '图文配乐')
                  .fontSize(12)
                  .fontColor(this.useLightSurface() ? '#111827' : Color.White)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .layoutWeight(1)

                Button({ type: ButtonType.Circle }) {
                  if (this.bgmLoading) {
                    LoadingProgress()
                      .width(14)
                      .height(14)
                      .color(this.useLightSurface() ? '#111827' : Color.White)
                  } else {
                    SymbolGlyph(this.bgmPlaying ? $r('sys.symbol.playpause_fill') : $r('sys.symbol.play_fill'))
                      .fontSize(13)
                      .fontColor([this.useLightSurface() ? '#111827' : Color.White])
                  }
                }
                .width(30)
                .height(30)
                .backgroundColor(this.useLightSurface() ? 'rgba(15,23,42,0.08)' : 'rgba(255,255,255,0.18)')
                .onClick(() => {
                  void this.toggleBgmPlayback();
                })

                Button({ type: ButtonType.Capsule }) {
                  Row({ space: 4 }) {
                    SymbolGlyph($r('sys.symbol.square_and_arrow_down'))
                      .fontSize(12)
                      .fontColor([this.useLightSurface() ? '#111827' : Color.White])
                    Text(this.busyExportingMusic ? '导出中' : '导出 MP3')
                      .fontSize(11)
                      .fontColor(this.useLightSurface() ? '#111827' : Color.White)
                  }
                  .padding({ left: 10, right: 10 })
                }
                .height(30)
                .backgroundColor(this.useLightSurface() ? 'rgba(15,23,42,0.08)' : 'rgba(255,255,255,0.18)')
                .enabled(!this.busyExportingMusic)
                .onClick(() => {
                  const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
                  this.onExportMusic(ctx, this.work);
                })
              }
              .width('100%')
              .padding({ left: 12, right: 8, top: 6, bottom: 6 })
              .backgroundColor(this.useLightSurface() ? 'rgba(15,23,42,0.06)' : 'rgba(255,255,255,0.12)')
              .borderRadius(16)
            }

            // Filmstrip Scrubber (iOS style: centered thumb bar with immediate drag scrub)
            if (this.work.assets.length > 1) {
              List({ space: 6, scroller: this.thumbScroller }) {
                ForEach(this.work.assets, (asset: MediaAssetItem, idx: number) => {
                  ListItem() {
                    Stack({ alignContent: Alignment.BottomEnd }) {
                      Image(this.resolveThumbSrc(asset))
                        .width(44)
                        .height(44)
                        .sourceSize({ width: 120, height: 120 })
                        .interpolation(ImageInterpolation.Low)
                        .syncLoad(asset.localImagePath.length > 0)
                        .objectFit(ImageFit.Cover)
                        .draggable(false)
                        .borderRadius(8)
                        .border({
                          width: idx === this.slideIndex ? 2 : 0,
                          color: this.useLightSurface() ? '#0A59F7' : Color.White,
                        })
                        .opacity(idx === this.slideIndex ? 1.0 : 0.62)
                        .scale({
                          x: idx === this.slideIndex ? 1.08 : 0.9,
                          y: idx === this.slideIndex ? 1.08 : 0.9,
                        })
                        .animation({ duration: 120, curve: Curve.EaseOut })
                        .onClick(() => {
                          this.isDraggingFilmstrip = false;
                          this.slideIndex = idx;
                          this.zoomScale = 1.0;
                          this.swiperController.changeIndex(idx, false);
                          this.thumbScroller.scrollToIndex(idx, true, ScrollAlign.CENTER);
                          this.prepareSlideIfLive(idx);
                        })

                      if (this.isSlideSaved(idx)) {
                        SymbolGlyph($r('sys.symbol.checkmark_circle_fill'))
                          .fontSize(13)
                          .fontColor(['#10B981'])
                          .margin(2)
                      }
                    }
                    .width(44)
                    .height(48)
                  }
                }, (asset: MediaAssetItem, idx: number) => `thumb_${this.work.awemeId}_${idx}_${this.isSlideSaved(idx)}`)
              }
              .listDirection(Axis.Horizontal)
              .scrollBar(BarState.Off)
              .cachedCount(8)
              .edgeEffect(EdgeEffect.Spring)
              .contentStartOffset(this.filmstripEdgeOffset)
              .contentEndOffset(this.filmstripEdgeOffset)
              .width('100%')
              .height(50)
              .onAreaChange((_oldVal: Area, newVal: Area) => {
                const w = Number(newVal.width);
                if (w > 48) {
                  this.filmstripEdgeOffset = Math.max(0, Math.floor(w / 2 - 22));
                }
              })
              .onTouch((ev: TouchEvent) => {
                if (ev.type === TouchType.Down) {
                  this.isDraggingFilmstrip = true;
                }
              })
              .onScrollIndex((_start: number, _end: number, center: number) => {
                if (
                  this.isDraggingFilmstrip &&
                  center >= 0 &&
                  center < this.work.assets.length &&
                  center !== this.slideIndex
                ) {
                  this.slideIndex = center;
                  this.zoomScale = 1.0;
                  this.swiperController.changeIndex(center, false);
                }
              })
              .onScrollStop(() => {
                if (this.isDraggingFilmstrip) {
                  this.isDraggingFilmstrip = false;
                  this.prepareSlideIfLive(this.slideIndex);
                }
              })
            }

            // Action Row: Save Current Slide + Multi-Select Sheet
            Row({ space: 10 }) {
              if (this.work.assets.length > 1) {
                Button({ type: ButtonType.Capsule }) {
                  Row({ space: 6 }) {
                    SymbolGlyph($r('sys.symbol.square_grid_2x2'))
                      .fontSize(14)
                      .fontColor([this.useLightSurface() ? '#111827' : Color.White])
                    Text(`选存 (${this.savedSlidesCount()}/${this.work.assets.length})`)
                      .fontSize(13)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(this.useLightSurface() ? '#111827' : Color.White)
                  }
                  .padding({ left: 16, right: 16 })
                }
                .height(42)
                .backgroundColor(this.useLightSurface() ? 'rgba(15,23,42,0.08)' : 'rgba(255,255,255,0.18)')
                .enabled(!this.busySavingGallery)
                .onClick(() => {
                  this.openSelectSheet();
                })
              }

              Row() {
                SaveButton({
                  icon: SaveIconStyle.FULL_FILLED,
                  text: SaveDescription.SAVE_TO_GALLERY,
                  buttonType: ButtonType.Capsule,
                })
                  .height(42)
                  .backgroundColor('#0A59F7')
                  .fontColor(Color.White)
                  .iconColor(Color.White)
                  .enabled(!this.busySavingGallery)
                  .onClick((_event: ClickEvent, result: SaveButtonOnClickResult) => {
                    if (result === SaveButtonOnClickResult.SUCCESS && this.work.assets.length > 0) {
                      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
                      const targetIdx = this.work.mediaType === 'video' ? 0 : this.slideIndex;
                      this.onSaveSelectedToGallery(ctx, this.work, [targetIdx]);
                    }
                  })
              }
              .layoutWeight(1)
              .justifyContent(FlexAlign.Center)

              if (this.work.assets.length > 1) {
                Text(this.isSlideSaved(this.slideIndex) ? '本页已存' : `第 ${this.slideIndex + 1} 张`)
                  .fontSize(11)
                  .fontColor(
                    this.isSlideSaved(this.slideIndex)
                      ? '#10B981'
                      : (this.useLightSurface() ? '#4B5563' : '#D1D5DB')
                  )
              }
            }
            .width('100%')
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 10, bottom: Math.max(20, this.bottomSafeHeight + 12) })
          .backgroundColor(this.useLightSurface() ? 'rgba(255,255,255,0.92)' : 'rgba(16,18,24,0.74)')
          .backgroundBlurStyle(BlurStyle.COMPONENT_THIN)
          .border({
            width: { top: this.useLightSurface() ? 0.5 : 0 },
            color: 'rgba(15,23,42,0.08)',
          })
          .hitTestBehavior(HitTestMode.Default)
        }
        .width('100%')
        .height('100%')
        .hitTestBehavior(HitTestMode.Transparent)
      }

      // Selective Multi-Save Sheet Overlay
      if (this.showSelectSheet) {
        Column({ space: 12 }) {
          Row() {
            Text(`选择要存入相册的图片 (${this.selectedSlideIndices.length}/${this.work.assets.length})`)
              .fontSize(15)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.text_primary'))
              .layoutWeight(1)

            Button(this.selectedSlideIndices.length === this.work.assets.length ? '取消全选' : '全选')
              .height(30)
              .fontSize(12)
              .fontColor($r('app.color.accent'))
              .backgroundColor($r('app.color.accent_soft'))
              .borderRadius(15)
              .margin({ right: 8 })
              .onClick(() => {
                this.selectAllSlides();
              })

            Button({ type: ButtonType.Circle }) {
              SymbolGlyph($r('sys.symbol.xmark'))
                .fontSize(14)
                .fontColor([$r('app.color.text_primary')])
            }
            .width(30)
            .height(30)
            .backgroundColor($r('app.color.pill_bg'))
            .onClick(() => {
              this.showSelectSheet = false;
            })
          }
          .width('100%')

          Grid() {
            ForEach(this.work.assets, (asset: MediaAssetItem, idx: number) => {
              GridItem() {
                Stack({ alignContent: Alignment.TopEnd }) {
                  Image(this.resolveThumbSrc(asset))
                    .width('100%')
                    .aspectRatio(0.85)
                    .sourceSize({ width: 240, height: 240 })
                    .interpolation(ImageInterpolation.Low)
                    .objectFit(ImageFit.Cover)
                    .draggable(false)
                    .borderRadius(10)
                    .border({
                      width: this.selectedSlideIndices.indexOf(idx) >= 0 ? 2 : 0,
                      color: '#0A59F7',
                    })

                  Row({ space: 4 }) {
                    if (this.isSlideSaved(idx)) {
                      Text('已存')
                        .fontSize(9)
                        .fontColor(Color.White)
                        .padding({ left: 5, right: 5, top: 2, bottom: 2 })
                        .backgroundColor('rgba(5,150,105,0.88)')
                        .borderRadius(6)
                    }
                    Blank()
                    SymbolGlyph(
                      this.selectedSlideIndices.indexOf(idx) >= 0
                        ? $r('sys.symbol.checkmark_circle_fill')
                        : $r('sys.symbol.checkmark_circle')
                    )
                      .fontSize(20)
                      .fontColor([
                        this.selectedSlideIndices.indexOf(idx) >= 0 ? '#0A59F7' : 'rgba(255,255,255,0.85)'
                      ])
                  }
                  .width('100%')
                  .padding(6)
                }
                .onClick(() => {
                  this.toggleSlideSelect(idx);
                })
              }
            }, (asset: MediaAssetItem, idx: number) => `sel_${this.work.awemeId}_${idx}_${this.selectedSlideIndices.indexOf(idx) >= 0}`)
          }
          .columnsTemplate('1fr 1fr 1fr')
          .columnsGap(8)
          .rowsGap(8)
          .width('100%')
          .layoutWeight(1)

          Row() {
            SaveButton({
              icon: SaveIconStyle.FULL_FILLED,
              text: SaveDescription.SAVE_TO_GALLERY,
              buttonType: ButtonType.Capsule,
            })
              .height(44)
              .backgroundColor('#0A59F7')
              .fontColor(Color.White)
              .iconColor(Color.White)
              .enabled(this.selectedSlideIndices.length > 0 && !this.busySavingGallery)
              .onClick((_event: ClickEvent, result: SaveButtonOnClickResult) => {
                if (result === SaveButtonOnClickResult.SUCCESS && this.selectedSlideIndices.length > 0) {
                  const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
                  const picks = this.selectedSlideIndices.slice();
                  this.showSelectSheet = false;
                  this.onSaveSelectedToGallery(ctx, this.work, picks);
                }
              })
          }
          .width('100%')
          .justifyContent(FlexAlign.Center)
        }
        .width('100%')
        .height('100%')
        .padding({
          left: 16,
          right: 16,
          top: this.topSafeHeight + 14,
          bottom: Math.max(20, this.bottomSafeHeight + 14),
        })
        .backgroundColor($r('app.color.page_bg'))
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.useLightSurface() ? '#FFFFFF' : '#000000')
  }
}
