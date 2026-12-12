import { fileIo as fs, fileUri } from '@kit.CoreFileKit';
import { common } from '@kit.AbilityKit';
import { media } from '@kit.MediaKit';
import { curves, LengthMetrics } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { MovingPhotoView, MovingPhotoViewController, photoAccessHelper } from '@kit.MediaLibraryKit';
import { AwemeWork, GalleryTag, MediaAssetItem, ViewerTheme } from '../model/DouyinModels';
import { MediaDownloadService } from '../service/MediaDownloadService';
import { ArrayDataSource } from '../utils/ArrayDataSource';
import { HapticHelper } from '../utils/HapticHelper';
import { formatCompactCount } from '../utils/JsonHelper';
import {
  cleanImageUrl,
  filmstripSourceSize,
  formatMediaTime,
  isDouyinVideoUrlExpired,
  thumbSourceSize,
  viewerSourceSize,
} from '../utils/MediaUrls';
import {
  SPRING_DISMISS_BACK,
  SPRING_HEART_BURST,
  activeSwipePageCurve,
  getVisualSurface,
  glassUltraThinLens,
  springBadgeTransition,
  springSheetSlideUpTransition,
  themeAccentColor,
  themeHeaderIsDark,
} from '../utils/ThemeAndSpring';

const MAX_ZOOM = 5.0;
const DOUBLE_TAP_ZOOM = 2.5;
const LIVE_CACHE_LIMIT = 4;
const VIDEO_UA =
  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/139.0.0.0 Safari/537.36';
const SPEED_STEPS: number[] = [1.0, 1.25, 1.5, 2.0];
const SPEED_ENUMS: media.PlaybackSpeed[] = [
  media.PlaybackSpeed.SPEED_FORWARD_1_00_X,
  media.PlaybackSpeed.SPEED_FORWARD_1_25_X,
  media.PlaybackSpeed.SPEED_FORWARD_1_50_X,
  media.PlaybackSpeed.SPEED_FORWARD_2_00_X,
];

class VideoSurfaceController extends XComponentController {
  private onCreatedCb: (surfaceId: string) => void;
  private onDestroyedCb: () => void;

  constructor(onCreated: (surfaceId: string) => void, onDestroyed: () => void) {
    super();
    this.onCreatedCb = onCreated;
    this.onDestroyedCb = onDestroyed;
  }

  onSurfaceCreated(surfaceId: string): void {
    this.onCreatedCb(surfaceId);
  }

  onSurfaceDestroyed(_surfaceId: string): void {
    this.onDestroyedCb();
  }
}

@Component
export struct MediaViewerSheet {
  @StorageProp('topSafeHeight') topSafeHeight: number = 38;
  @StorageProp('bottomSafeHeight') bottomSafeHeight: number = 24;
  @StorageProp('isDarkMode') isDarkMode: boolean = false;
  @StorageProp('galleryThemeId') galleryThemeId: string = 'sky';
  @StorageProp('motionStyle') motionStyle: string = 'bouncy';

  @Prop @Watch('onWorkUpdated') work: AwemeWork = new AwemeWork();
  @Prop allTags: GalleryTag[] = [];
  @Prop busySavingGallery: boolean = false;
  @Prop busySharing: boolean = false;
  @Prop busyExportingMusic: boolean = false;
  @Prop cacheDir: string = '';
  @Prop @Watch('onSavedTickChanged') savedUpdateTick: number = 0;
  @Prop viewerTheme: ViewerTheme = 'auto';
  @Prop liveAutoLoop: boolean = true;

  @State slideIndex: number = 0;
  @State chromeVisible: boolean = true;
  @State zoomScale: number = 1.0;
  @State panX: number = 0;
  @State panY: number = 0;
  @State dismissDragY: number = 0;
  @State dismissDragging: boolean = false;
  @State favPulseScale: number = 1.0;
  @State resaveUnlockedSlideIdx: number = -1;
  @State titleExpanded: boolean = false;

  // Live Photo states
  @State activeMovingPhoto: photoAccessHelper.MovingPhoto | undefined = undefined;
  @State loadedLiveSlideIdx: number = -1;
  @State loadingLiveSlideIdx: number = -1;
  @State livePlaying: boolean = false;
  @State liveMuted: boolean = true;

  // Video AVPlayer + XComponent states
  @State stageW: number = 360;
  @State stageH: number = 580;
  @State videoNaturalW: number = 9;
  @State videoNaturalH: number = 16;
  @State videoPlaying: boolean = false;
  @State videoBuffering: boolean = false;
  @State videoFirstFrame: boolean = false;
  @State videoMuted: boolean = false;
  @State videoCurrentMs: number = 0;
  @State videoDurationMs: number = 0;
  @State videoSpeedIdx: number = 0;
  @State videoStatusText: string = '';
  @State videoFailed: boolean = false;

  // Multi-select sheet
  @State showSelectSheet: boolean = false;
  @State selectedSlideIndices: number[] = [];

  // Gallery BGM
  @State bgmPlaying: boolean = false;
  @State bgmLoading: boolean = false;
  @State measuredDimsTick: number = 0;

  private swiperController: SwiperController = new SwiperController();
  private thumbScroller: Scroller = new Scroller();
  private movingPhotoController: MovingPhotoViewController = new MovingPhotoViewController();
  private videoSurfaceController: VideoSurfaceController = new VideoSurfaceController(
    (sid: string) => {
      this.onVideoSurfaceReady(sid);
    },
    () => {
      this.videoSurfaceId = '';
    }
  );
  private slideSource: ArrayDataSource<MediaAssetItem> = new ArrayDataSource<MediaAssetItem>();

  // Video playback internals
  private videoPlayer: media.AVPlayer | null = null;
  private videoFd: number = -1;
  private videoSurfaceId: string = '';
  private videoLoadSeq: number = 0;
  private videoUrlIdx: number = 0;
  private videoCandidateUrls: string[] = [];
  private videoRefreshedOnce: boolean = false;
  private videoTriedLocalFallback: boolean = false;
  private isSeekingVideo: boolean = false;

  // BGM playback internals
  private bgmPlayer: media.AVPlayer | null = null;
  private bgmFd: number = -1;
  private bgmPrepared: boolean = false;
  private bgmPendingPlay: boolean = false;
  private bgmTriedLocalFallback: boolean = false;
  private bgmPrewarmTimerId: number = -1;
  private filmstripSyncTimerId: number = -1;
  private pendingFilmstripIdx: number = -1;
  private lastFilmstripSyncMs: number = 0;

  // Live photo internals
  private liveReqSeq: number = 0;
  private livePrepTimerId: number = -1;
  private livePhotoCache: Map<number, photoAccessHelper.MovingPhoto> = new Map();
  private livePrefetching: Set<number> = new Set();
  private isDraggingFilmstrip: boolean = false;
  private lastWorkId: string = '';
  private lastAssetCount: number = 0;
  private baseScale: number = 1.0;
  private basePanX: number = 0;
  private basePanY: number = 0;
  private pinchCenterX: number = 180;
  private pinchCenterY: number = 290;
  private lastDragEndMs: number = 0;
  private measuredDims: Map<number, string> = new Map();

  onClose: () => void = () => {};
  onSaveSelectedToGallery: (
    context: common.UIAbilityContext,
    work: AwemeWork,
    indices: number[]
  ) => void = (_c: common.UIAbilityContext, _w: AwemeWork, _idx: number[]) => {};
  onShareSelectedAssets: (
    context: common.UIAbilityContext,
    work: AwemeWork,
    indices: number[]
  ) => void = (_c: common.UIAbilityContext, _w: AwemeWork, _idx: number[]) => {};
  onToggleFavorite: (work: AwemeWork) => void = (_w: AwemeWork) => {};
  onOpenTagSheet: (work: AwemeWork) => void = (_w: AwemeWork) => {};
  onEnsureSlideCached: (work: AwemeWork, slideIndex: number) => Promise<boolean> = async () => false;
  onEnsureMusicCached: (work: AwemeWork) => Promise<string> = async () => '';
  onRefreshWork: (work: AwemeWork) => Promise<AwemeWork | null> = async () => null;
  onExportMusic: (context: common.UIAbilityContext, work: AwemeWork) => void = () => {};
  onOpenComments: (work: AwemeWork) => void = (_w: AwemeWork) => {};
  onOpenAuthor: (work: AwemeWork) => void = (_w: AwemeWork) => {};

  aboutToAppear(): void {
    this.lastWorkId = this.work.awemeId;
    this.lastAssetCount = this.work.assets.length;
    this.liveMuted = this.liveAutoLoop;
    this.slideSource.setData(this.work.assets);
    this.initVideoMetricsFromWork(this.work);
    if (this.work.mediaType !== 'video') {
      // Defer heavy live-photo extraction slightly so the modal enter animation renders at 120fps immediately
      this.prepareSlideIfLive(this.slideIndex, 130);
      if (this.hasGalleryMusic()) {
        this.bgmPrewarmTimerId = setTimeout(() => {
          this.bgmPrewarmTimerId = -1;
          void this.prepareBgm(false);
        }, 420);
      }
    }
  }

  aboutToDisappear(): void {
    if (this.livePrepTimerId >= 0) {
      clearTimeout(this.livePrepTimerId);
      this.livePrepTimerId = -1;
    }
    if (this.filmstripSyncTimerId >= 0) {
      clearTimeout(this.filmstripSyncTimerId);
      this.filmstripSyncTimerId = -1;
    }
    if (this.bgmPrewarmTimerId >= 0) {
      clearTimeout(this.bgmPrewarmTimerId);
      this.bgmPrewarmTimerId = -1;
    }
    this.videoLoadSeq += 1;
    this.livePhotoCache.clear();
    this.releaseVideoPlayer();
    this.releaseBgmPlayer();
  }

  onWorkUpdated(): void {
    if (this.work.awemeId === this.lastWorkId) {
      if (this.work.assets.length !== this.lastAssetCount) {
        this.lastAssetCount = this.work.assets.length;
        this.slideSource.setData(this.work.assets);
      }
      return;
    }
    this.lastWorkId = this.work.awemeId;
    this.lastAssetCount = this.work.assets.length;
    this.slideIndex = 0;
    this.resetZoom(false);
    this.resaveUnlockedSlideIdx = -1;
    this.titleExpanded = false;
    this.isDraggingFilmstrip = false;
    this.livePhotoCache.clear();
    this.livePrefetching.clear();
    this.measuredDims.clear();
    this.measuredDimsTick = 0;
    this.releaseVideoPlayer();
    this.releaseBgmPlayer();
    this.slideSource.setData(this.work.assets);
    this.initVideoMetricsFromWork(this.work);
    if (this.work.mediaType === 'video') {
      if (this.videoSurfaceId) {
        void this.startVideoPlayback();
      }
    } else {
      this.prepareSlideIfLive(this.slideIndex);
    }
  }

  onSavedTickChanged(): void {
    this.resaveUnlockedSlideIdx = -1;
  }

  // ---------------------------------------------------------------- Video AVPlayer

  private initVideoMetricsFromWork(w: AwemeWork): void {
    this.videoPlaying = false;
    this.videoBuffering = false;
    this.videoFirstFrame = false;
    this.videoCurrentMs = 0;
    this.videoDurationMs = w.durationMs > 0 ? w.durationMs : 0;
    this.videoSpeedIdx = 0;
    this.videoStatusText = '';
    this.videoFailed = false;
    this.videoRefreshedOnce = false;
    this.videoTriedLocalFallback = false;
    this.videoUrlIdx = 0;
    this.videoCandidateUrls = [];

    if (w.assets.length > 0) {
      const a = w.assets[0];
      if (a.width > 0 && a.height > 0) {
        this.videoNaturalW = a.width;
        this.videoNaturalH = a.height;
      } else {
        this.parseResolutionHint(w.resolution);
      }
      if (a.durationMs > 0) {
        this.videoDurationMs = a.durationMs;
      }
    } else {
      this.parseResolutionHint(w.resolution);
    }
  }

  private parseResolutionHint(res: string): void {
    if (!res) {
      this.videoNaturalW = 9;
      this.videoNaturalH = 16;
      return;
    }
    const m = res.match(/(\d+)\s*[xX×]\s*(\d+)/);
    if (m && m[1] && m[2]) {
      const rw = parseInt(m[1], 10);
      const rh = parseInt(m[2], 10);
      if (rw > 0 && rh > 0) {
        this.videoNaturalW = rw;
        this.videoNaturalH = rh;
        return;
      }
    }
    this.videoNaturalW = 9;
    this.videoNaturalH = 16;
  }

  private videoFitSize(): [number, number] {
    const sw = Math.max(120, this.stageW);
    const sh = Math.max(120, this.stageH);
    const vw = this.videoNaturalW > 0 ? this.videoNaturalW : 9;
    const vh = this.videoNaturalH > 0 ? this.videoNaturalH : 16;
    const ratio = Math.min(sw / vw, sh / vh);
    return [Math.max(1, Math.round(vw * ratio)), Math.max(1, Math.round(vh * ratio))];
  }

  private onVideoSurfaceReady(surfaceId: string): void {
    this.videoSurfaceId = surfaceId;
    if (this.work.mediaType === 'video' && this.work.assets.length > 0) {
      void this.startVideoPlayback();
    }
  }

  private releaseVideoPlayer(): void {
    this.videoPlaying = false;
    if (this.videoPlayer) {
      const p = this.videoPlayer;
      this.videoPlayer = null;
      try {
        p.off('stateChange');
        p.off('error');
        p.off('timeUpdate');
        p.off('durationUpdate');
        p.off('videoSizeChange');
        p.off('startRenderFrame');
      } catch {
        // ignore
      }
      try {
        void p.release().catch(() => {});
      } catch {
        // ignore
      }
    }
    if (this.videoFd >= 0) {
      try {
        fs.closeSync(this.videoFd);
      } catch {
        // ignore
      }
      this.videoFd = -1;
    }
  }

  private localVideoExists(asset: MediaAssetItem): boolean {
    if (!asset.localVideoPath) {
      return false;
    }
    try {
      return fs.accessSync(asset.localVideoPath) && fs.statSync(asset.localVideoPath).size > 32;
    } catch {
      return false;
    }
  }

  private async startVideoPlayback(): Promise<void> {
    if (!this.videoSurfaceId || this.work.assets.length === 0) {
      return;
    }
    this.videoLoadSeq += 1;
    const seq = this.videoLoadSeq;
    this.videoFailed = false;
    this.videoFirstFrame = false;
    this.videoBuffering = true;

    const asset = this.work.assets[0];
    if (this.localVideoExists(asset)) {
      this.videoStatusText = '加载本地视频…';
      await this.launchVideoFromLocal(asset.localVideoPath, seq);
      return;
    }

    let urls = asset.videoUrls.filter((u: string) => !isDouyinVideoUrlExpired(u));
    // Douyin VOD links expire after ~2h. Refresh proactively instead of hitting 403.
    if (urls.length === 0 && !this.videoRefreshedOnce) {
      this.videoRefreshedOnce = true;
      this.videoStatusText = '视频链接已过期，正在刷新…';
      const refreshed = await this.onRefreshWork(this.work);
      if (seq !== this.videoLoadSeq) {
        return;
      }
      if (refreshed && refreshed.assets.length > 0 && refreshed.assets[0].videoUrls.length > 0) {
        urls = refreshed.assets[0].videoUrls.slice();
      }
    }

    if (urls.length === 0) {
      this.videoBuffering = false;
      this.videoFailed = true;
      this.videoStatusText = '未获取到可播放的视频地址';
      return;
    }

    this.videoCandidateUrls = urls;
    this.videoUrlIdx = 0;
    this.videoStatusText = '缓冲视频中…';
    await this.launchVideoFromRemote(urls[0], seq);
  }

  private attachVideoListeners(player: media.AVPlayer, seq: number, isRemote: boolean): void {
    player.on('stateChange', (state: media.AVPlayerState) => {
      if (this.videoPlayer !== player || seq !== this.videoLoadSeq) {
        return;
      }
      if (state === 'initialized') {
        if (this.videoSurfaceId) {
          player.surfaceId = this.videoSurfaceId;
        }
        void player.prepare().catch(() => {});
      } else if (state === 'prepared') {
        player.loop = true;
        if (this.videoMuted) {
          player.setVolume(0);
        }
        if (this.videoSpeedIdx > 0 && this.videoSpeedIdx < SPEED_ENUMS.length) {
          try {
            player.setSpeed(SPEED_ENUMS[this.videoSpeedIdx]);
          } catch {
            // ignore
          }
        }
        if (player.duration > 0) {
          this.videoDurationMs = player.duration;
        }
        void player.play().catch(() => {});
      } else if (state === 'playing') {
        this.videoPlaying = true;
        this.videoBuffering = false;
        this.videoFailed = false;
        this.videoStatusText = '';
      } else if (state === 'paused' || state === 'stopped') {
        this.videoPlaying = false;
      } else if (state === 'error') {
        this.videoPlaying = false;
        void this.handleVideoPlaybackError(seq, isRemote);
      }
    });

    player.on('startRenderFrame', () => {
      if (this.videoPlayer !== player || seq !== this.videoLoadSeq) {
        return;
      }
      this.videoFirstFrame = true;
      this.videoBuffering = false;
      this.videoStatusText = '';
    });

    player.on('videoSizeChange', (w: number, h: number) => {
      if (this.videoPlayer !== player || seq !== this.videoLoadSeq) {
        return;
      }
      if (w > 0 && h > 0) {
        this.videoNaturalW = w;
        this.videoNaturalH = h;
      }
    });

    player.on('durationUpdate', (dur: number) => {
      if (this.videoPlayer !== player || seq !== this.videoLoadSeq) {
        return;
      }
      if (dur > 0) {
        this.videoDurationMs = dur;
      }
    });

    player.on('timeUpdate', (ms: number) => {
      if (this.videoPlayer !== player || seq !== this.videoLoadSeq || this.isSeekingVideo) {
        return;
      }
      this.videoCurrentMs = ms;
    });

    player.on('error', (err) => {
      hilog.warn(0x0000, 'DouyinMedia', 'AVPlayer error code=%{public}d msg=%{public}s', err.code, err.message);
      if (this.videoPlayer !== player || seq !== this.videoLoadSeq) {
        return;
      }
      void this.handleVideoPlaybackError(seq, isRemote);
    });
  }

  private async launchVideoFromLocal(localPath: string, seq: number): Promise<void> {
    this.releaseVideoPlayer();
    if (seq !== this.videoLoadSeq) {
      return;
    }
    try {
      const file = fs.openSync(localPath, fs.OpenMode.READ_ONLY);
      this.videoFd = file.fd;
      const stat = fs.statSync(localPath);
      const player = await media.createAVPlayer();
      if (seq !== this.videoLoadSeq) {
        void player.release().catch(() => {});
        return;
      }
      this.videoPlayer = player;
      this.attachVideoListeners(player, seq, false);
      player.fdSrc = { fd: file.fd, offset: 0, length: stat.size };
    } catch (err) {
      hilog.warn(0x0000, 'DouyinMedia', 'launchVideoFromLocal failed: %{public}s', String(err));
      this.releaseVideoPlayer();
      this.videoBuffering = false;
      this.videoFailed = true;
      this.videoStatusText = '本地视频加载失败';
    }
  }

  private async launchVideoFromRemote(url: string, seq: number): Promise<void> {
    this.releaseVideoPlayer();
    if (seq !== this.videoLoadSeq) {
      return;
    }
    try {
      const player = await media.createAVPlayer();
      if (seq !== this.videoLoadSeq) {
        void player.release().catch(() => {});
        return;
      }
      this.videoPlayer = player;
      this.attachVideoListeners(player, seq, true);
      const headers: Record<string, string> = {
        'Referer': 'https://www.douyin.com/',
        'User-Agent': VIDEO_UA,
      };
      const source = media.createMediaSourceWithUrl(url, headers);
      const strategy: media.PlaybackStrategy = { preferredBufferDuration: 10 };
      await player.setMediaSource(source, strategy);
    } catch (err) {
      hilog.warn(0x0000, 'DouyinMedia', 'setMediaSource failed: %{public}s', String(err));
      await this.handleVideoPlaybackError(seq, true);
    }
  }

  private async handleVideoPlaybackError(seq: number, isRemote: boolean): Promise<void> {
    if (seq !== this.videoLoadSeq) {
      return;
    }
    this.releaseVideoPlayer();
    if (!isRemote) {
      this.videoBuffering = false;
      this.videoFailed = true;
      this.videoStatusText = '视频解码失败，请重试';
      return;
    }

    // Step 1: try next mirror URL
    this.videoUrlIdx += 1;
    if (this.videoUrlIdx < this.videoCandidateUrls.length) {
      this.videoStatusText = '切换备用线路…';
      await this.launchVideoFromRemote(this.videoCandidateUrls[this.videoUrlIdx], seq);
      return;
    }

    // Step 2: refresh work detail once (handles expired CDN tokens)
    if (!this.videoRefreshedOnce) {
      this.videoRefreshedOnce = true;
      this.videoStatusText = '正在刷新视频地址…';
      const refreshed = await this.onRefreshWork(this.work);
      if (seq !== this.videoLoadSeq) {
        return;
      }
      if (refreshed && refreshed.assets.length > 0 && refreshed.assets[0].videoUrls.length > 0) {
        this.videoCandidateUrls = refreshed.assets[0].videoUrls.slice();
        this.videoUrlIdx = 0;
        this.videoStatusText = '正在缓冲新地址…';
        await this.launchVideoFromRemote(this.videoCandidateUrls[0], seq);
        return;
      }
    }

    // Step 3: download to sandbox once and play locally
    if (!this.videoTriedLocalFallback) {
      this.videoTriedLocalFallback = true;
      this.videoStatusText = '正在缓存到本地播放…';
      const cached = await this.onEnsureSlideCached(this.work, 0);
      if (seq !== this.videoLoadSeq) {
        return;
      }
      if (cached && this.work.assets.length > 0 && this.localVideoExists(this.work.assets[0])) {
        await this.launchVideoFromLocal(this.work.assets[0].localVideoPath, seq);
        return;
      }
    }

    this.videoBuffering = false;
    this.videoFailed = true;
    this.videoStatusText = '视频加载失败，点此重试';
  }

  private toggleVideoPlay(): void {
    const p = this.videoPlayer;
    if (!p) {
      void this.startVideoPlayback();
      return;
    }
    try {
      if (this.videoPlaying) {
        void p.pause().catch(() => {});
        this.videoPlaying = false;
      } else {
        void p.play().catch(() => {});
        this.videoPlaying = true;
      }
    } catch {
      void this.startVideoPlayback();
    }
  }

  private toggleVideoMute(): void {
    this.videoMuted = !this.videoMuted;
    if (this.videoPlayer) {
      try {
        this.videoPlayer.setVolume(this.videoMuted ? 0 : 1);
      } catch {
        // ignore
      }
    }
  }

  private cycleVideoSpeed(): void {
    this.videoSpeedIdx = (this.videoSpeedIdx + 1) % SPEED_STEPS.length;
    if (this.videoPlayer) {
      try {
        this.videoPlayer.setSpeed(SPEED_ENUMS[this.videoSpeedIdx]);
      } catch {
        // ignore
      }
    }
  }

  // ---------------------------------------------------------------- BGM

  private releaseBgmPlayer(): void {
    this.bgmPlaying = false;
    this.bgmLoading = false;
    this.bgmPrepared = false;
    this.bgmPendingPlay = false;
    if (this.bgmPlayer) {
      const player = this.bgmPlayer;
      this.bgmPlayer = null;
      try {
        player.off('stateChange');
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

  private localMusicExists(): boolean {
    const p = this.work.localMusicPath || '';
    if (!p) {
      return false;
    }
    try {
      return fs.accessSync(p);
    } catch {
      return false;
    }
  }

  private async prepareBgm(playWhenReady: boolean, forceLocalPath: string = ''): Promise<void> {
    if (this.bgmPlayer) {
      if (playWhenReady) {
        this.bgmPendingPlay = true;
      }
      return;
    }
    this.bgmPendingPlay = playWhenReady;
    if (playWhenReady) {
      this.bgmLoading = true;
    }
    try {
      const player = await media.createAVPlayer();
      this.bgmPlayer = player;
      player.on('stateChange', (state: media.AVPlayerState) => {
        if (this.bgmPlayer !== player) {
          return;
        }
        if (state === 'initialized') {
          void player.prepare().catch(() => {});
        } else if (state === 'prepared') {
          player.loop = true;
          this.bgmPrepared = true;
          if (this.bgmPendingPlay) {
            this.bgmPendingPlay = false;
            void player.play().catch(() => {});
          } else {
            this.bgmLoading = false;
          }
        } else if (state === 'playing') {
          this.bgmPlaying = true;
          this.bgmLoading = false;
        } else if (state === 'paused' || state === 'stopped' || state === 'completed') {
          this.bgmPlaying = false;
        } else if (state === 'error') {
          const wantedPlay = this.bgmPendingPlay || this.bgmLoading;
          this.releaseBgmPlayer();
          if (!this.bgmTriedLocalFallback) {
            this.bgmTriedLocalFallback = true;
            void this.fallbackToDownloadedBgm(wantedPlay);
          }
        }
      });
      player.on('error', () => {
        // handled via stateChange('error')
      });

      const localPath = forceLocalPath || (this.localMusicExists() ? this.work.localMusicPath : '');
      if (localPath) {
        const file = fs.openSync(localPath, fs.OpenMode.READ_ONLY);
        this.bgmFd = file.fd;
        const stat = fs.statSync(localPath);
        player.fdSrc = { fd: file.fd, offset: 0, length: stat.size };
      } else if (this.work.musicUrls.length > 0) {
        player.url = this.work.musicUrls[0];
      } else {
        this.releaseBgmPlayer();
        if (playWhenReady) {
          void this.fallbackToDownloadedBgm(true);
        }
      }
    } catch {
      this.releaseBgmPlayer();
      if (playWhenReady && !this.bgmTriedLocalFallback) {
        this.bgmTriedLocalFallback = true;
        void this.fallbackToDownloadedBgm(true);
      }
    }
  }

  private async fallbackToDownloadedBgm(playWhenReady: boolean): Promise<void> {
    if (playWhenReady) {
      this.bgmLoading = true;
    }
    try {
      const path = await this.onEnsureMusicCached(this.work);
      if (path) {
        await this.prepareBgm(playWhenReady, path);
        return;
      }
    } catch {
      // ignore
    }
    this.bgmLoading = false;
  }

  private async toggleBgmPlayback(): Promise<void> {
    const player = this.bgmPlayer;
    if (player && this.bgmPrepared) {
      try {
        if (this.bgmPlaying) {
          await player.pause();
          this.bgmPlaying = false;
        } else {
          await player.play();
        }
      } catch {
        this.releaseBgmPlayer();
      }
      return;
    }
    if (player) {
      this.bgmPendingPlay = true;
      this.bgmLoading = true;
      return;
    }
    await this.prepareBgm(true);
  }

  // ---------------------------------------------------------------- sources

  private resolveImageSrc(asset: MediaAssetItem): string {
    if (asset.localImagePath) {
      return fileUri.getUriFromPath(asset.localImagePath);
    }
    const clean = cleanImageUrl(asset);
    if (clean) {
      return clean;
    }
    return this.work.coverUrl;
  }

  private resolveThumbSrc(asset: MediaAssetItem): string {
    return this.resolveImageSrc(asset);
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

  private unsavedIndices(): number[] {
    const out: number[] = [];
    for (let i = 0; i < this.work.assets.length; i++) {
      if (!this.isSlideSaved(i)) {
        out.push(i);
      }
    }
    return out;
  }

  private currentTargetIndex(): number {
    return this.work.mediaType === 'video' ? 0 : this.slideIndex;
  }

  private isSlideSaved(idx: number): boolean {
    const _tick = this.savedUpdateTick;
    if (_tick < 0 || idx < 0 || idx >= this.work.assets.length) {
      return false;
    }
    if (this.work.assets[idx].savedToGallery) {
      return true;
    }
    return Array.isArray(this.work.savedAssetIndices) && this.work.savedAssetIndices.indexOf(idx) >= 0;
  }

  // ---------------------------------------------------------------- live photo

  private prepareSlideIfLive(idx: number, delayMs: number = 90): void {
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
    const cachedMp = this.livePhotoCache.get(idx);
    if (cachedMp !== undefined) {
      this.activeMovingPhoto = cachedMp;
      this.loadedLiveSlideIdx = idx;
      this.livePlaying = false;
      this.prefetchNeighborLive(idx);
      return;
    }
    this.activeMovingPhoto = undefined;
    this.loadedLiveSlideIdx = -1;
    this.livePlaying = false;
    const targetIdx = idx;
    this.livePrepTimerId = setTimeout(() => {
      this.livePrepTimerId = -1;
      if (this.slideIndex === targetIdx && !this.isDraggingFilmstrip) {
        void this.loadMovingPhotoForSlide(targetIdx);
      }
    }, delayMs);
  }

  private scheduleFilmstripSync(targetIdx: number): void {
    this.pendingFilmstripIdx = targetIdx;
    const now = Date.now();
    const elapsed = now - this.lastFilmstripSyncMs;
    if (elapsed >= 55) {
      this.flushFilmstripSync();
      return;
    }
    if (this.filmstripSyncTimerId < 0) {
      this.filmstripSyncTimerId = setTimeout(() => {
        this.filmstripSyncTimerId = -1;
        this.flushFilmstripSync();
      }, 55 - elapsed);
    }
  }

  private flushFilmstripSync(): void {
    const idx = this.pendingFilmstripIdx;
    this.pendingFilmstripIdx = -1;
    if (idx < 0 || idx >= this.work.assets.length || idx === this.slideIndex) {
      return;
    }
    HapticHelper.tick();
    this.lastFilmstripSyncMs = Date.now();
    this.onSlideChanged(idx);
    this.swiperController.changeIndex(idx, false);
  }

  private rememberLivePhoto(idx: number, mp: photoAccessHelper.MovingPhoto): void {
    if (this.livePhotoCache.size >= LIVE_CACHE_LIMIT && !this.livePhotoCache.has(idx)) {
      let farthest = -1;
      let farthestDist = -1;
      this.livePhotoCache.forEach((_v: photoAccessHelper.MovingPhoto, k: number) => {
        const d = Math.abs(k - this.slideIndex);
        if (d > farthestDist) {
          farthestDist = d;
          farthest = k;
        }
      });
      if (farthest >= 0) {
        this.livePhotoCache.delete(farthest);
      }
    }
    this.livePhotoCache.set(idx, mp);
  }

  private async buildMovingPhoto(idx: number): Promise<photoAccessHelper.MovingPhoto | undefined> {
    const asset = this.work.assets[idx];
    if (!asset || asset.kind !== 'live_photo') {
      return undefined;
    }
    let hasLocal = false;
    try {
      hasLocal = asset.localImagePath.length > 0 && fs.accessSync(asset.localImagePath);
    } catch {
      hasLocal = false;
    }
    if (!hasLocal) {
      await this.onEnsureSlideCached(this.work, idx);
    }
    const updatedAsset = this.work.assets[idx];
    if (!updatedAsset || !updatedAsset.localImagePath || !this.cacheDir) {
      return undefined;
    }
    const pair = await MediaDownloadService.getInstance().extractLiveSlideForViewer(
      updatedAsset.localImagePath,
      updatedAsset.localVideoPath,
      this.cacheDir,
      `${this.work.awemeId}_${idx}`
    );
    if (!pair[0] || !pair[1]) {
      return undefined;
    }
    const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
    return await photoAccessHelper.MediaAssetManager.loadMovingPhoto(
      ctx,
      fileUri.getUriFromPath(pair[0]),
      fileUri.getUriFromPath(pair[1])
    );
  }

  private async loadMovingPhotoForSlide(idx: number): Promise<void> {
    this.liveReqSeq += 1;
    const seq = this.liveReqSeq;
    this.loadingLiveSlideIdx = idx;
    this.activeMovingPhoto = undefined;
    this.loadedLiveSlideIdx = -1;
    this.livePlaying = false;

    try {
      const mp = await this.buildMovingPhoto(idx);
      if (mp !== undefined) {
        this.rememberLivePhoto(idx, mp);
      }
      if (mp !== undefined && seq === this.liveReqSeq && this.slideIndex === idx) {
        this.activeMovingPhoto = mp;
        this.loadedLiveSlideIdx = idx;
        this.prefetchNeighborLive(idx);
      }
    } catch {
      // keep static still fallback
    } finally {
      if (this.loadingLiveSlideIdx === idx) {
        this.loadingLiveSlideIdx = -1;
      }
    }
  }

  private prefetchNeighborLive(idx: number): void {
    const next = idx + 1;
    if (next >= this.work.assets.length || this.work.assets[next].kind !== 'live_photo') {
      return;
    }
    if (this.livePhotoCache.has(next) || this.livePrefetching.has(next)) {
      return;
    }
    this.livePrefetching.add(next);
    const workId = this.work.awemeId;
    this.buildMovingPhoto(next).then((mp: photoAccessHelper.MovingPhoto | undefined) => {
      if (mp !== undefined && this.work.awemeId === workId) {
        this.rememberLivePhoto(next, mp);
        if (this.slideIndex === next && this.loadedLiveSlideIdx !== next) {
          this.activeMovingPhoto = mp;
          this.loadedLiveSlideIdx = next;
        }
      }
    }).catch(() => {
      // ignore
    }).finally(() => {
      this.livePrefetching.delete(next);
    });
  }

  // ---------------------------------------------------------------- zoom & pan

  private resetZoom(animated: boolean): void {
    if (this.zoomScale === 1 && this.panX === 0 && this.panY === 0) {
      return;
    }
    if (animated) {
      this.getUIContext().animateTo({ curve: curves.springMotion(0.32, 0.94) }, () => {
        this.zoomScale = 1;
        this.panX = 0;
        this.panY = 0;
      });
    } else {
      this.zoomScale = 1;
      this.panX = 0;
      this.panY = 0;
    }
  }

  private contentSize(): number[] {
    const asset = this.currentSlideAsset();
    let cw = this.stageW;
    let ch = this.stageH;
    if (asset && asset.width > 0 && asset.height > 0) {
      const ar = asset.width / asset.height;
      if (this.stageW / this.stageH > ar) {
        cw = this.stageH * ar;
      } else {
        ch = this.stageW / ar;
      }
    }
    return [cw, ch];
  }

  private clampPanX(x: number, scale: number): number {
    const cw = this.contentSize()[0];
    const maxX = Math.max(0, (cw * scale - this.stageW) / 2);
    return Math.max(-maxX, Math.min(maxX, x));
  }

  private clampPanY(y: number, scale: number): number {
    const ch = this.contentSize()[1];
    const maxY = Math.max(0, (ch * scale - this.stageH) / 2);
    return Math.max(-maxY, Math.min(maxY, y));
  }

  private handleDoubleTap(localX: number, localY: number): void {
    if (this.zoomScale > 1.01) {
      this.resetZoom(true);
      return;
    }
    const target = DOUBLE_TAP_ZOOM;
    const nx = this.clampPanX((this.stageW / 2 - localX) * (target - 1), target);
    const ny = this.clampPanY((this.stageH / 2 - localY) * (target - 1), target);
    this.getUIContext().animateTo({ curve: curves.springMotion(0.36, 0.80) }, () => {
      this.zoomScale = target;
      this.panX = nx;
      this.panY = ny;
    });
  }

  private onPinchStart(event: GestureEvent): void {
    this.baseScale = this.zoomScale;
    this.basePanX = this.panX;
    this.basePanY = this.panY;
    const cx = event.pinchCenterX;
    const cy = event.pinchCenterY;
    this.pinchCenterX = (cx > 0 && cx < this.stageW) ? cx : this.stageW / 2;
    this.pinchCenterY = (cy > 0 && cy < this.stageH) ? cy : this.stageH / 2;
  }

  private onPinchUpdate(event: GestureEvent): void {
    const next = Math.max(0.85, Math.min(MAX_ZOOM, this.baseScale * event.scale));
    const ratio = this.baseScale > 0 ? next / this.baseScale : 1;
    const dx = this.pinchCenterX - this.stageW / 2;
    const dy = this.pinchCenterY - this.stageH / 2;
    this.zoomScale = next;
    this.panX = this.clampPanX(this.basePanX * ratio + dx * (1 - ratio), next);
    this.panY = this.clampPanY(this.basePanY * ratio + dy * (1 - ratio), next);
  }

  private onPinchEnd(): void {
    this.lastDragEndMs = Date.now();
    if (this.zoomScale < 1.02) {
      this.resetZoom(true);
      return;
    }
    const cx = this.clampPanX(this.panX, this.zoomScale);
    const cy = this.clampPanY(this.panY, this.zoomScale);
    if (Math.abs(cx - this.panX) > 0.5 || Math.abs(cy - this.panY) > 0.5) {
      this.getUIContext().animateTo({ duration: 200, curve: curves.springMotion(0.35, 0.92) }, () => {
        this.panX = cx;
        this.panY = cy;
      });
    }
  }

  private onPanStart(): void {
    this.basePanX = this.panX;
    this.basePanY = this.panY;
  }

  private onPanUpdate(event: GestureEvent): void {
    if (this.zoomScale <= 1.01) {
      return;
    }
    this.panX = this.clampPanX(this.basePanX + event.offsetX, this.zoomScale);
    this.panY = this.clampPanY(this.basePanY + event.offsetY, this.zoomScale);
  }

  private onPanEnd(): void {
    this.lastDragEndMs = Date.now();
  }

  private currentResolutionText(): string {
    const _tick = this.measuredDimsTick;
    if (_tick < 0) {
      return '';
    }
    if (this.work.mediaType === 'video') {
      if (this.videoNaturalW > 50 && this.videoNaturalH > 50) {
        return `${this.videoNaturalW}×${this.videoNaturalH}`;
      }
      return this.work.resolution || '';
    }
    const cur = this.currentSlideAsset();
    if (cur && cur.width > 0 && cur.height > 0) {
      return `${cur.width}×${cur.height}`;
    }
    const measured = this.measuredDims.get(this.slideIndex);
    if (measured) {
      return measured;
    }
    return this.work.resolution || '';
  }

  // ---------------------------------------------------------------- chrome & theme tokens

  private toggleChrome(): void {
    this.getUIContext().animateTo({ duration: 220, curve: Curve.FastOutSlowIn }, () => {
      this.chromeVisible = !this.chromeVisible;
    });
  }

  private onSlideChanged(index: number): void {
    this.slideIndex = index;
    this.resetZoom(false);
    this.resaveUnlockedSlideIdx = -1;
  }

  private openSelectSheet(): void {
    this.selectedSlideIndices = [];
    this.getUIContext().animateTo({ duration: 300, curve: curves.springMotion(0.4, 0.9) }, () => {
      this.showSelectSheet = true;
    });
  }

  private closeSelectSheet(): void {
    this.getUIContext().animateTo({ duration: 240, curve: Curve.FastOutSlowIn }, () => {
      this.showSelectSheet = false;
    });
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

  private isShaderCanvas(): boolean {
    return this.viewerTheme === 'shader';
  }

  private lightTheme(): boolean {
    if (this.viewerTheme === 'shader') {
      return !themeHeaderIsDark(this.galleryThemeId, this.isDarkMode);
    }
    if (this.viewerTheme === 'light') {
      return true;
    }
    if (this.viewerTheme === 'dark') {
      return false;
    }
    return !this.isDarkMode;
  }

  private useLightSurface(): boolean {
    return this.chromeVisible && this.lightTheme();
  }

  private fg(): string {
    if (this.isShaderCanvas()) {
      return getVisualSurface(this.galleryThemeId, this.isDarkMode).headerInk;
    }
    return this.useLightSurface() ? '#111827' : '#FFFFFF';
  }

  private fgSecondary(): string {
    if (this.isShaderCanvas()) {
      return getVisualSurface(this.galleryThemeId, this.isDarkMode).headerInkSub;
    }
    return this.useLightSurface() ? '#4B5563' : '#D1D5DB';
  }

  private barBg(): string {
    if (this.isShaderCanvas()) {
      return themeHeaderIsDark(this.galleryThemeId, this.isDarkMode)
        ? 'rgba(12, 14, 22, 0.34)'
        : 'rgba(255, 255, 255, 0.42)';
    }
    return this.useLightSurface() ? '#F9FAFB' : '#121318';
  }

  private barDivider(): string {
    if (this.isShaderCanvas()) {
      return getVisualSurface(this.galleryThemeId, this.isDarkMode).headerPillBorder;
    }
    return this.useLightSurface() ? 'rgba(15,23,42,0.08)' : 'rgba(255,255,255,0.08)';
  }

  /** Unified pill background shared by both top bar and bottom bar controls. */
  private pillBg(): string {
    if (this.isShaderCanvas()) {
      return getVisualSurface(this.galleryThemeId, this.isDarkMode).headerPillBg;
    }
    return this.useLightSurface() ? '#EBECEF' : '#262830';
  }

  /** Opaque equivalent for SecurityComponent SaveButton (matches theme & guarantees contrast). */
  private saveBtnBg(): string {
    if (this.isShaderCanvas()) {
      return themeAccentColor(this.galleryThemeId, this.isDarkMode);
    }
    return this.lightTheme() ? '#EBECEF' : '#262830';
  }

  private saveBtnFg(): string {
    if (this.isShaderCanvas()) {
      return '#FFFFFF';
    }
    return this.lightTheme() ? '#111827' : '#FFFFFF';
  }

  private workTagColors(): string[] {
    if (!Array.isArray(this.work.tagIds) || this.work.tagIds.length === 0) {
      return [];
    }
    const colors: string[] = [];
    for (let i = 0; i < this.work.tagIds.length && colors.length < 3; i++) {
      const tid = this.work.tagIds[i];
      for (let j = 0; j < this.allTags.length; j++) {
        if (this.allTags[j].id === tid) {
          colors.push(this.allTags[j].color);
          break;
        }
      }
    }
    return colors;
  }

  private dismissProgress(): number {
    if (this.dismissDragY <= 0) {
      return 0;
    }
    return Math.min(1.0, this.dismissDragY / 260);
  }

  private dismissScale(): number {
    return 1.0 - 0.18 * this.dismissProgress();
  }

  private backdropOpacity(): number {
    return Math.max(0.12, 1.0 - 0.82 * this.dismissProgress());
  }

  private triggerFavoriteTap(): void {
    HapticHelper.light();
    this.onToggleFavorite(this.work);
    this.favPulseScale = 1.28;
    this.getUIContext().animateTo({ curve: SPRING_HEART_BURST }, () => {
      this.favPulseScale = 1.0;
    });
  }

  private titleLooksLong(): boolean {
    const t = this.work.title || '';
    return t.length > 36 || t.indexOf('\n') >= 0;
  }

  // ---------------------------------------------------------------- builders

  @Builder
  imageSlide(asset: MediaAssetItem, idx: number) {
    Stack() {
      // Only layer a low-res placeholder when fetching from remote HTTP;
      // local cached files decode once instead of double-decoding the exact same URI!
      if (!asset.localImagePath) {
        Image(this.resolveThumbSrc(asset))
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Contain)
          .sourceSize(thumbSourceSize(asset))
          .autoResize(true)
          .interpolation(ImageInterpolation.Low)
          .draggable(false)
      }

      Image(this.resolveImageSrc(asset))
        .width('100%')
        .height('100%')
        .objectFit(ImageFit.Contain)
        .sourceSize(viewerSourceSize(asset))
        .autoResize(true)
        .interpolation(ImageInterpolation.Medium)
        .draggable(false)
        .onComplete((ev) => {
          if (ev && ev.width > 0 && ev.height > 0 && (asset.width <= 0 || asset.height <= 0)) {
            const w = Math.round(ev.width);
            const h = Math.round(ev.height);
            asset.width = w;
            asset.height = h;
            this.measuredDims.set(idx, `${w}×${h}`);
            this.measuredDimsTick += 1;
          }
        })
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  gallerySlide(asset: MediaAssetItem, idx: number) {
    Stack({ alignContent: Alignment.Center }) {
      Stack() {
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
            .repeatPlay(this.liveAutoLoop)
            .onStart(() => {
              this.livePlaying = true;
            })
            .onStop(() => {
              this.livePlaying = false;
            })
            .onFinish(() => {
              this.livePlaying = false;
            })
        } else {
          this.imageSlide(asset, idx)
        }
      }
      .width('100%')
      .height('100%')
      .scale({
        x: idx === this.slideIndex ? this.zoomScale : 1,
        y: idx === this.slideIndex ? this.zoomScale : 1,
      })
      .translate({
        x: idx === this.slideIndex ? this.panX : 0,
        y: idx === this.slideIndex ? this.panY : 0,
      })
    }
    .width('100%')
    .height('100%')
    .clip(true)
    .gesture(
      GestureGroup(
        GestureMode.Parallel,
        PinchGesture({ fingers: 2, distance: 1 })
          .onActionStart((event: GestureEvent) => {
            this.onPinchStart(event);
          })
          .onActionUpdate((event: GestureEvent) => {
            this.onPinchUpdate(event);
          })
          .onActionEnd(() => {
            this.onPinchEnd();
          }),
        PanGesture({ fingers: 1, distance: 3 })
          .onActionStart(() => {
            this.onPanStart();
          })
          .onActionUpdate((event: GestureEvent) => {
            this.onPanUpdate(event);
          })
          .onActionEnd(() => {
            this.onPanEnd();
          }),
        GestureGroup(
          GestureMode.Exclusive,
          TapGesture({ count: 2, distanceThreshold: 24 })
            .onAction((event: GestureEvent) => {
              const f = event.fingerList.length > 0 ? event.fingerList[0] : undefined;
              const lx = (f && f.localX > 0) ? f.localX : this.stageW / 2;
              const ly = (f && f.localY > 0) ? f.localY : this.stageH / 2;
              this.handleDoubleTap(lx, ly);
            }),
          TapGesture({ count: 1, distanceThreshold: 12 })
            .onAction(() => {
              if (Date.now() - this.lastDragEndMs < 180) {
                return;
              }
              this.toggleChrome();
            })
        )
      )
    )
    .onGestureJudgeBegin((info: GestureInfo, _ev: BaseGestureEvent): GestureJudgeResult => {
      if (info.type === GestureControl.GestureType.PAN_GESTURE && this.zoomScale <= 1.01) {
        return GestureJudgeResult.REJECT;
      }
      return GestureJudgeResult.CONTINUE;
    })
  }

  @Builder
  videoStage() {
    Stack({ alignContent: Alignment.Center }) {
      // Exact aspect-ratio fitted container: the surrounding area is pure white/black canvas,
      // eliminating the ugly black letterbox bars produced by the default full-screen Video surface.
      Stack({ alignContent: Alignment.Center }) {
        XComponent({
          type: XComponentType.SURFACE,
          controller: this.videoSurfaceController,
        })
          .width('100%')
          .height('100%')

        // Keep cover visible over the surface until the first decoded video frame paints
        if (!this.videoFirstFrame && this.work.coverUrl) {
          Image(this.work.coverUrl)
            .width('100%')
            .height('100%')
            .objectFit(ImageFit.Cover)
            .draggable(false)
        }

        // Loading / error overlay inside video frame
        if (this.videoBuffering || this.videoFailed) {
          Row({ space: 8 }) {
            if (this.videoBuffering) {
              LoadingProgress()
                .width(16)
                .height(16)
                .color(Color.White)
            } else {
              SymbolGlyph($r('sys.symbol.arrow_clockwise'))
                .fontSize(15)
                .fontColor([Color.White])
            }
            Text(this.videoStatusText || (this.videoFailed ? '点此重试' : '缓冲中…'))
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(Color.White)
          }
          .padding({ left: 14, right: 14, top: 8, bottom: 8 })
          .backgroundColor('rgba(17,24,39,0.72)')
          .borderRadius(18)
          .onClick(() => {
            if (this.videoFailed) {
              this.videoRefreshedOnce = false;
              this.videoTriedLocalFallback = false;
              void this.startVideoPlayback();
            }
          })
        } else if (!this.videoPlaying && this.videoFirstFrame) {
          // Subtle center play button when paused
          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.play_fill'))
              .fontSize(24)
              .fontColor([Color.White])
          }
          .width(56)
          .height(56)
          .backgroundColor('rgba(17,24,39,0.58)')
          .onClick(() => {
            this.toggleVideoPlay();
          })
        }
      }
      .width(this.videoFitSize()[0])
      .height(this.videoFitSize()[1])
      .clip(true)
    }
    .width('100%')
    .height('100%')
    .gesture(
      GestureGroup(
        GestureMode.Exclusive,
        TapGesture({ count: 2 })
          .onAction(() => {
            this.toggleVideoPlay();
          }),
        TapGesture({ count: 1 })
          .onAction(() => {
            this.toggleChrome();
          })
      )
    )
  }

  @Builder
  liveBadge() {
    Row({ space: 6 }) {
      Row({ space: 5 }) {
        if (this.loadingLiveSlideIdx === this.slideIndex) {
          LoadingProgress()
            .width(14)
            .height(14)
            .color(this.fg())
        } else {
          SymbolGlyph($r('sys.symbol.livephoto'))
            .fontSize(14)
            .fontColor([this.livePlaying ? '#F59E0B' : this.fg()])
        }
        Text('实况')
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.livePlaying ? '#F59E0B' : this.fg())
      }
      .height(30)
      .padding({ left: 10, right: 10 })
      .borderRadius(15)
      .systemMaterial(glassUltraThinLens(true, false, this.useLightSurface() ? 'rgba(255,255,255,0.45)' : 'rgba(24,24,28,0.42)'))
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
          .fontColor([this.fg()])
      }
      .width(30)
      .height(30)
      .backgroundColor(Color.Transparent)
      .systemMaterial(glassUltraThinLens(true, false, this.useLightSurface() ? 'rgba(255,255,255,0.45)' : 'rgba(24,24,28,0.42)'))
      .onClick(() => {
        this.liveMuted = !this.liveMuted;
      })
    }
    .padding({ left: 14, top: 10 })
  }

  @Builder
  topChrome() {
    Column({ space: 6 }) {
      Row({ space: 6 }) {
        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.xmark'))
            .fontSize(15)
            .fontColor([this.fg()])
        }
        .width(34)
        .height(34)
        .backgroundColor(this.pillBg())
        .flexShrink(0)
        .onClick(() => {
          this.onClose();
        })

        // Author pill takes remaining space and gracefully ellipsizes so right actions NEVER overflow
        Row() {
          Row({ space: 5 }) {
            if (this.work.authorAvatarUrl) {
              Image(this.work.authorAvatarUrl)
                .width(22)
                .height(22)
                .borderRadius(11)
                .objectFit(ImageFit.Cover)
                .autoResize(true)
                .draggable(false)
                .flexShrink(0)
            } else {
              SymbolGlyph($r('sys.symbol.person_crop_circle_fill_1'))
                .fontSize(20)
                .fontColor([this.useLightSurface() ? '#4B5563' : '#E5E7EB'])
                .flexShrink(0)
            }
            Text(this.work.authorName || '作者主页')
              .fontSize(12.5)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.fg())
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .flexShrink(1)
            SymbolGlyph($r('sys.symbol.chevron_right'))
              .fontSize(11)
              .fontColor([this.useLightSurface() ? '#6B7280' : '#D1D5DB'])
              .flexShrink(0)
          }
          .height(34)
          .padding({ left: 5, right: 8 })
          .backgroundColor(this.pillBg())
          .borderRadius(17)
          .constraintSize({ maxWidth: '100%' })
          .onClick(() => {
            this.onOpenAuthor(this.work);
          })
        }
        .layoutWeight(1)
        .justifyContent(FlexAlign.Start)

        if (this.work.mediaType === 'gallery' && this.work.assets.length > 1) {
          Text(`${this.slideIndex + 1}/${this.work.assets.length}`)
            .fontSize(11.5)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.fg())
            .padding({ left: 7, right: 7, top: 6, bottom: 6 })
            .backgroundColor(this.pillBg())
            .borderRadius(13)
            .flexShrink(0)
        }

        // Quick Favorite Toggle
        Button({ type: ButtonType.Circle }) {
          SymbolGlyph(this.work.favorited ? $r('sys.symbol.heart_fill') : $r('sys.symbol.heart'))
            .fontSize(15)
            .fontColor([this.work.favorited ? '#FB7185' : this.fg()])
            .scale({ x: this.favPulseScale, y: this.favPulseScale })
        }
        .width(34)
        .height(34)
        .backgroundColor(this.pillBg())
        .flexShrink(0)
        .onClick(() => {
          this.triggerFavoriteTap();
        })

        // Quick Tag Selector (shows active color dots)
        Button({ type: ButtonType.Capsule }) {
          Row({ space: 3 }) {
            if (this.workTagColors().length > 0) {
              ForEach(this.workTagColors(), (c: string, ti: number) => {
                Circle().width(7).height(7).fill(c)
              }, (c: string, ti: number) => `vt_${ti}_${c}`)
            } else {
              SymbolGlyph($r('sys.symbol.bookmark'))
                .fontSize(13)
                .fontColor([this.fg()])
            }
          }
          .padding({ left: 9, right: 9 })
        }
        .height(34)
        .backgroundColor(this.pillBg())
        .flexShrink(0)
        .onClick(() => {
          this.onOpenTagSheet(this.work);
        })

        // Comments Button (guaranteed visible, never pushed off-screen!)
        Button({ type: ButtonType.Capsule }) {
          Row({ space: 4 }) {
            SymbolGlyph($r('sys.symbol.message'))
              .fontSize(13)
              .fontColor([this.fg()])
            Text(this.work.commentCount > 0 ? formatCompactCount(this.work.commentCount) : '评论')
              .fontSize(12)
              .fontColor(this.fg())
              .maxLines(1)
          }
          .padding({ left: 9, right: 9 })
        }
        .height(34)
        .backgroundColor(this.pillBg())
        .flexShrink(0)
        .onClick(() => {
          this.onOpenComments(this.work);
        })
      }
      .width('100%')

      if (this.work.title) {
        if (!this.titleExpanded) {
          Row({ space: 4 }) {
            Text(this.work.title)
              .fontSize(12)
              .lineHeight(17)
              .fontColor(this.fgSecondary())
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
            if (this.titleLooksLong()) {
              Text('展开')
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.useLightSurface() ? '#0A59F7' : '#7FB0FF')
            }
          }
          .width('100%')
          .alignItems(VerticalAlign.Bottom)
          .onClick(() => {
            this.getUIContext().animateTo({ duration: 220, curve: Curve.FastOutSlowIn }, () => {
              this.titleExpanded = true;
            });
          })
        } else {
          Column({ space: 6 }) {
            Scroll() {
              Text(this.work.title)
                .fontSize(13)
                .lineHeight(20)
                .fontColor(this.fg())
                .copyOption(CopyOptions.LocalDevice)
                .width('100%')
            }
            .width('100%')
            .constraintSize({ maxHeight: 240 })
            .scrollBar(BarState.Auto)
            .edgeEffect(EdgeEffect.Spring)
            .align(Alignment.TopStart)

            Row({ space: 10 }) {
              if (this.work.publishTime) {
                Text(this.work.publishTime)
                  .fontSize(11)
                  .fontColor(this.fgSecondary())
              }
              Blank()
              Text('长按可复制')
                .fontSize(11)
                .fontColor(this.fgSecondary())
              Text('收起')
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.useLightSurface() ? '#0A59F7' : '#7FB0FF')
                .onClick(() => {
                  this.getUIContext().animateTo({ duration: 200, curve: Curve.FastOutSlowIn }, () => {
                    this.titleExpanded = false;
                  });
                })
            }
            .width('100%')
          }
          .width('100%')
        }
      }
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: this.topSafeHeight + 8, bottom: 10 })
    .backgroundColor(this.barBg())
    .border({
      width: { bottom: 0.5 },
      color: this.barDivider(),
    })
  }

  @Builder
  filmstrip() {
    List({ space: 6, scroller: this.thumbScroller, initialIndex: this.slideIndex }) {
      LazyForEach(this.slideSource, (asset: MediaAssetItem, idx: number) => {
        ListItem() {
          Stack({ alignContent: Alignment.BottomEnd }) {
            Image(this.resolveThumbSrc(asset))
              .width(42)
              .height(42)
              .sourceSize(filmstripSourceSize(asset))
              .autoResize(true)
              .interpolation(ImageInterpolation.Low)
              .objectFit(ImageFit.Cover)
              .draggable(false)
              .borderRadius(8)
              .border({
                width: idx === this.slideIndex ? 2 : 0,
                color: this.useLightSurface() ? '#0A59F7' : Color.White,
              })
              .opacity(idx === this.slideIndex ? 1.0 : 0.62)
              .onClick(() => {
                this.isDraggingFilmstrip = false;
                if (this.filmstripSyncTimerId >= 0) {
                  clearTimeout(this.filmstripSyncTimerId);
                  this.filmstripSyncTimerId = -1;
                }
                this.pendingFilmstripIdx = -1;
                this.onSlideChanged(idx);
                this.swiperController.changeIndex(idx, SwiperAnimationMode.FAST_ANIMATION);
                this.thumbScroller.scrollToIndex(idx, true, ScrollAlign.CENTER);
                this.prepareSlideIfLive(idx);
              })

            if (this.isSlideSaved(idx)) {
              SymbolGlyph($r('sys.symbol.checkmark_circle_fill'))
                .fontSize(12)
                .fontColor(['#10B981'])
                .margin(2)
            }
          }
          .width(42)
          .height(44)
        }
      }, (asset: MediaAssetItem, idx: number) => `thumb_${this.work.awemeId}_${idx}`)
    }
    .listDirection(Axis.Horizontal)
    .scrollBar(BarState.Off)
    .cachedCount(4)
    .edgeEffect(EdgeEffect.Spring)
    .fadingEdge(true, { fadingEdgeLength: LengthMetrics.vp(16) })
    .contentStartOffset(4)
    .contentEndOffset(12)
    .layoutWeight(1)
    .height(46)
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
        this.scheduleFilmstripSync(center);
      }
    })
    .onScrollStop(() => {
      if (this.filmstripSyncTimerId >= 0) {
        clearTimeout(this.filmstripSyncTimerId);
        this.filmstripSyncTimerId = -1;
      }
      if (this.isDraggingFilmstrip) {
        this.flushFilmstripSync();
        this.isDraggingFilmstrip = false;
        this.prepareSlideIfLive(this.slideIndex, 80);
      }
    })
  }

  /** Unified monochrome Save / Saved control matching the top bar aesthetic, slightly larger, not centered. */
  @Builder
  unifiedSaveControl() {
    if (
      this.isSlideSaved(this.currentTargetIndex()) &&
      this.resaveUnlockedSlideIdx !== this.currentTargetIndex()
    ) {
      Button({ type: ButtonType.Capsule }) {
        Row({ space: 6 }) {
          SymbolGlyph($r('sys.symbol.checkmark_circle_fill'))
            .fontSize(16)
            .fontColor([this.useLightSurface() ? '#059669' : '#6EE7B7'])
          Text('已保存')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.useLightSurface() ? '#059669' : '#6EE7B7')
        }
        .padding({ left: 18, right: 18 })
      }
      .height(40)
      .backgroundColor(
        this.useLightSurface() ? 'rgba(16,185,129,0.14)' : 'rgba(16,185,129,0.22)'
      )
      .border({
        width: 1,
        color: this.useLightSurface() ? 'rgba(5,150,105,0.28)' : 'rgba(110,231,183,0.38)',
      })
      .enabled(!this.busySavingGallery)
      .onClick(() => {
        this.resaveUnlockedSlideIdx = this.currentTargetIndex();
      })
    } else {
      SaveButton({
        icon: SaveIconStyle.LINES,
        text: SaveDescription.SAVE,
        buttonType: ButtonType.Capsule,
      })
        .height(40)
        .fontSize(14)
        .iconSize(16)
        .padding({ left: 18, right: 18, top: 8, bottom: 8 })
        .backgroundColor(this.saveBtnBg())
        .fontColor(this.saveBtnFg())
        .iconColor(this.saveBtnFg())
        .enabled(!this.busySavingGallery)
        .onClick((_event: ClickEvent, result: SaveButtonOnClickResult) => {
          if (result === SaveButtonOnClickResult.SUCCESS && this.work.assets.length > 0) {
            const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
            this.onSaveSelectedToGallery(ctx, this.work, [this.currentTargetIndex()]);
          }
        })
    }
  }

  @Builder
  bottomChrome() {
    Column({ space: 10 }) {
      // Video playback bar (matches BGM pill and top bar monochrome style)
      if (this.work.mediaType === 'video') {
        Row({ space: 8 }) {
          Button({ type: ButtonType.Circle }) {
            SymbolGlyph(this.videoPlaying ? $r('sys.symbol.pause_fill') : $r('sys.symbol.play_fill'))
              .fontSize(14)
              .fontColor([this.fg()])
          }
          .width(34)
          .height(34)
          .backgroundColor(this.pillBg())
          .onClick(() => {
            this.toggleVideoPlay();
          })

          Text(formatMediaTime(this.videoCurrentMs))
            .fontSize(11)
            .fontColor(this.fgSecondary())
            .width(36)
            .textAlign(TextAlign.End)

          Slider({
            value: this.videoCurrentMs,
            min: 0,
            max: Math.max(1000, this.videoDurationMs),
            style: SliderStyle.OutSet,
          })
            .layoutWeight(1)
            .trackThickness(3)
            .blockSize({ width: 12, height: 12 })
            .trackColor(this.useLightSurface() ? 'rgba(15,23,42,0.12)' : 'rgba(255,255,255,0.20)')
            .selectedColor(this.fg())
            .blockColor(this.fg())
            .onChange((val: number, mode: SliderChangeMode) => {
              if (mode === SliderChangeMode.Begin || mode === SliderChangeMode.Moving) {
                this.isSeekingVideo = true;
                this.videoCurrentMs = Math.round(val);
              } else {
                this.isSeekingVideo = false;
                this.videoCurrentMs = Math.round(val);
                if (this.videoPlayer) {
                  try {
                    this.videoPlayer.seek(Math.round(val), media.SeekMode.SEEK_CLOSEST);
                  } catch {
                    // ignore
                  }
                }
              }
            })

          Text(formatMediaTime(this.videoDurationMs))
            .fontSize(11)
            .fontColor(this.fgSecondary())
            .width(36)

          Button({ type: ButtonType.Circle }) {
            SymbolGlyph(
              this.videoMuted ? $r('sys.symbol.speaker_slash_fill') : $r('sys.symbol.speaker_wave_2_fill')
            )
              .fontSize(14)
              .fontColor([this.fg()])
          }
          .width(34)
          .height(34)
          .backgroundColor(this.pillBg())
          .onClick(() => {
            this.toggleVideoMute();
          })
        }
        .width('100%')
      }

      // Gallery BGM Bar
      if (this.hasGalleryMusic()) {
        Row({ space: 10 }) {
          SymbolGlyph($r('sys.symbol.waveform_circle'))
            .fontSize(20)
            .fontColor([
              this.bgmPlaying ? '#0A59F7' : (this.useLightSurface() ? '#374151' : '#E5E7EB')
            ])

          Text(this.work.musicTitle || '图文配乐')
            .fontSize(12)
            .fontColor(this.fg())
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)

          Button({ type: ButtonType.Circle }) {
            if (this.bgmLoading) {
              LoadingProgress()
                .width(14)
                .height(14)
                .color(this.fg())
            } else {
              SymbolGlyph(this.bgmPlaying ? $r('sys.symbol.pause_fill') : $r('sys.symbol.play_fill'))
                .fontSize(13)
                .fontColor([this.fg()])
            }
          }
          .width(32)
          .height(32)
          .backgroundColor(this.pillBg())
          .onClick(() => {
            void this.toggleBgmPlayback();
          })

          Button({ type: ButtonType.Capsule }) {
            Row({ space: 4 }) {
              SymbolGlyph($r('sys.symbol.square_and_arrow_down'))
                .fontSize(12)
                .fontColor([this.fg()])
              Text(this.busyExportingMusic ? '导出中' : '导出 MP3')
                .fontSize(11)
                .fontColor(this.fg())
            }
            .padding({ left: 10, right: 10 })
          }
          .height(32)
          .backgroundColor(this.pillBg())
          .enabled(!this.busyExportingMusic)
          .onClick(() => {
            const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
            this.onExportMusic(ctx, this.work);
          })
        }
        .width('100%')
        .padding({ left: 12, right: 8, top: 6, bottom: 6 })
        .backgroundColor(this.useLightSurface() ? 'rgba(15,23,42,0.05)' : 'rgba(255,255,255,0.08)')
        .borderRadius(18)
      }

      // Filmstrip Row for multi-slide galleries: LEFT「选存」button + RIGHT smooth thumbnail strip
      if (this.work.mediaType !== 'video' && this.work.assets.length > 1) {
        Row({ space: 8 }) {
          Button({ type: ButtonType.Normal }) {
            Column({ space: 2 }) {
              SymbolGlyph($r('sys.symbol.square_grid_2x2'))
                .fontSize(14)
                .fontColor([this.fg()])
              Text(`选存 ${this.savedSlidesCount()}/${this.work.assets.length}`)
                .fontSize(10)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.fg())
                .maxLines(1)
            }
            .padding({ left: 9, right: 9 })
          }
          .height(44)
          .borderRadius(11)
          .backgroundColor(this.pillBg())
          .flexShrink(0)
          .enabled(!this.busySavingGallery)
          .onClick(() => {
            this.openSelectSheet();
          })

          this.filmstrip()
        }
        .width('100%')
        .height(46)
        .alignItems(VerticalAlign.Center)
      }

      // Unified Bottom Action Row: Bottom-Left Resolution (+ Video Speed) | Bottom-Right Share & Save
      Row({ space: 8 }) {
        if (this.work.mediaType === 'video') {
          Button(`${SPEED_STEPS[this.videoSpeedIdx]}x`)
            .height(38)
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.fg())
            .backgroundColor(this.pillBg())
            .borderRadius(19)
            .padding({ left: 13, right: 13 })
            .flexShrink(0)
            .onClick(() => {
              this.cycleVideoSpeed();
            })
        }

        if (this.currentResolutionText().length > 0) {
          Text(this.currentResolutionText())
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.fgSecondary())
            .padding({ left: 10, right: 10, top: 8, bottom: 8 })
            .backgroundColor(this.useLightSurface() ? 'rgba(15,23,42,0.05)' : 'rgba(255,255,255,0.09)')
            .borderRadius(14)
            .maxLines(1)
            .flexShrink(0)
        } else if (this.work.mediaType !== 'video' && this.work.assets.length > 1) {
          Text(`第 ${this.slideIndex + 1} 张`)
            .fontSize(12)
            .fontColor(this.fgSecondary())
            .padding({ left: 10, right: 10, top: 8, bottom: 8 })
            .backgroundColor(this.useLightSurface() ? 'rgba(15,23,42,0.05)' : 'rgba(255,255,255,0.09)')
            .borderRadius(14)
            .flexShrink(0)
        }

        Blank()

        if (this.resaveUnlockedSlideIdx === this.currentTargetIndex()) {
          Text('点击重存')
            .fontSize(12)
            .fontColor(this.useLightSurface() ? '#0A59F7' : '#7FB0FF')
        }

        // Direct System Share Button (zero album copy, zero extra storage)
        Button({ type: ButtonType.Capsule }) {
          Row({ space: 5 }) {
            if (this.busySharing) {
              LoadingProgress()
                .width(14)
                .height(14)
                .color(this.fg())
            } else {
              SymbolGlyph($r('sys.symbol.share'))
                .fontSize(15)
                .fontColor([this.fg()])
            }
            Text(this.busySharing ? '准备中' : '分享')
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.fg())
          }
          .padding({ left: 14, right: 14 })
        }
        .height(40)
        .backgroundColor(this.pillBg())
        .enabled(!this.busySharing && this.work.assets.length > 0)
        .onClick(() => {
          const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
          this.onShareSelectedAssets(ctx, this.work, [this.currentTargetIndex()]);
        })

        this.unifiedSaveControl()
      }
      .width('100%')
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 10, bottom: Math.max(18, this.bottomSafeHeight + 10) })
    .backgroundColor(this.barBg())
    .border({
      width: { top: 0.5 },
      color: this.barDivider(),
    })
  }

  @Builder
  selectSheet() {
    Column({ space: 12 }) {
      Row({ space: 8 }) {
        Column({ space: 2 }) {
          Text('选择要保存的图片')
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.lightTheme() ? '#111827' : '#F5F5F7')
          Text(`已选 ${this.selectedSlideIndices.length} / ${this.work.assets.length}` +
            (this.savedSlidesCount() > 0 ? ` · 已存过 ${this.savedSlidesCount()}` : ''))
            .fontSize(12)
            .fontColor(this.lightTheme() ? '#6B7280' : '#98989F')
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        if (this.savedSlidesCount() > 0 && this.savedSlidesCount() < this.work.assets.length) {
          Button('选未存')
            .height(32)
            .fontSize(12)
            .fontColor(this.lightTheme() ? '#111827' : '#F5F5F7')
            .backgroundColor(this.saveBtnBg())
            .borderRadius(16)
            .onClick(() => {
              this.selectedSlideIndices = this.unsavedIndices();
            })
        }

        Button(this.selectedSlideIndices.length === this.work.assets.length ? '取消全选' : '全选')
          .height(32)
          .fontSize(12)
          .fontColor(this.lightTheme() ? '#111827' : '#F5F5F7')
          .backgroundColor(this.saveBtnBg())
          .borderRadius(16)
          .onClick(() => {
            this.selectAllSlides();
          })

        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.xmark'))
            .fontSize(14)
            .fontColor([this.lightTheme() ? '#111827' : '#F5F5F7'])
        }
        .width(32)
        .height(32)
        .backgroundColor(this.saveBtnBg())
        .onClick(() => {
          this.closeSelectSheet();
        })
      }
      .width('100%')

      Grid() {
        LazyForEach(this.slideSource, (asset: MediaAssetItem, idx: number) => {
          GridItem() {
            Stack({ alignContent: Alignment.TopEnd }) {
              Image(this.resolveThumbSrc(asset))
                .width('100%')
                .height('100%')
                .sourceSize(thumbSourceSize(asset))
                .autoResize(true)
                .interpolation(ImageInterpolation.Medium)
                .objectFit(ImageFit.Cover)
                .draggable(false)
                .backgroundColor(this.lightTheme() ? '#EEF2F6' : '#2C2C2E')

              if (this.selectedSlideIndices.indexOf(idx) >= 0) {
                Column()
                  .width('100%')
                  .height('100%')
                  .backgroundColor('rgba(10,89,247,0.18)')
                  .border({ width: 2.5, color: '#0A59F7', radius: 10 })
                  .hitTestBehavior(HitTestMode.None)
              }

              Row({ space: 4 }) {
                if (this.isSlideSaved(idx)) {
                  Text('已存')
                    .fontSize(9)
                    .fontColor(Color.White)
                    .padding({ left: 5, right: 5, top: 2, bottom: 2 })
                    .backgroundColor('rgba(5,150,105,0.88)')
                    .borderRadius(6)
                }
                if (asset.kind === 'live_photo') {
                  Text('实况')
                    .fontSize(9)
                    .fontColor(Color.White)
                    .padding({ left: 5, right: 5, top: 2, bottom: 2 })
                    .backgroundColor('rgba(245,158,11,0.88)')
                    .borderRadius(6)
                }
                Blank()
                SymbolGlyph(
                  this.selectedSlideIndices.indexOf(idx) >= 0
                    ? $r('sys.symbol.checkmark_circle_fill')
                    : $r('sys.symbol.circle')
                )
                  .fontSize(22)
                  .fontColor([
                    this.selectedSlideIndices.indexOf(idx) >= 0 ? '#0A59F7' : 'rgba(255,255,255,0.92)'
                  ])
                  .shadow({ radius: 4, color: 'rgba(0,0,0,0.35)' })
              }
              .width('100%')
              .padding(6)
            }
            .width('100%')
            .aspectRatio(0.75)
            .borderRadius(10)
            .clip(true)
            .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.95 })
            .onClick(() => {
              this.toggleSlideSelect(idx);
            })
          }
        }, (asset: MediaAssetItem, idx: number) => `sel_${this.work.awemeId}_${idx}`)
      }
      .columnsTemplate('1fr 1fr 1fr')
      .columnsGap(8)
      .rowsGap(8)
      .cachedCount(6)
      .width('100%')
      .layoutWeight(1)
      .scrollBar(BarState.Off)

      Row({ space: 10 }) {
        Text(this.selectedSlideIndices.length > 0 ? `已选 ${this.selectedSlideIndices.length} 张` : '点选图片后操作')
          .fontSize(13)
          .fontColor(this.lightTheme() ? '#4B5563' : '#D1D5DB')
          .layoutWeight(1)

        Button({ type: ButtonType.Capsule }) {
          Row({ space: 5 }) {
            SymbolGlyph($r('sys.symbol.share'))
              .fontSize(15)
              .fontColor([this.saveBtnFg()])
            Text('直接分享')
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.saveBtnFg())
          }
          .padding({ left: 16, right: 16 })
        }
        .height(40)
        .backgroundColor(this.saveBtnBg())
        .enabled(this.selectedSlideIndices.length > 0 && !this.busySharing)
        .onClick(() => {
          const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
          const picks = this.selectedSlideIndices.slice();
          this.closeSelectSheet();
          this.onShareSelectedAssets(ctx, this.work, picks);
        })

        SaveButton({
          icon: SaveIconStyle.LINES,
          text: SaveDescription.SAVE,
          buttonType: ButtonType.Capsule,
        })
          .height(40)
          .fontSize(14)
          .iconSize(16)
          .padding({ left: 18, right: 18, top: 8, bottom: 8 })
          .backgroundColor(this.saveBtnBg())
          .fontColor(this.saveBtnFg())
          .iconColor(this.saveBtnFg())
          .enabled(this.selectedSlideIndices.length > 0 && !this.busySavingGallery)
          .onClick((_event: ClickEvent, result: SaveButtonOnClickResult) => {
            if (result === SaveButtonOnClickResult.SUCCESS && this.selectedSlideIndices.length > 0) {
              const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
              const picks = this.selectedSlideIndices.slice();
              this.closeSelectSheet();
              this.onSaveSelectedToGallery(ctx, this.work, picks);
            }
          })
      }
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .padding({
      left: 16,
      right: 16,
      top: this.topSafeHeight + 14,
      bottom: Math.max(20, this.bottomSafeHeight + 14),
    })
    .backgroundColor(this.lightTheme() ? '#F7F8FA' : '#0B0B0D')
    .transition(springSheetSlideUpTransition())
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      // Clean 3-zone separated layout: TopBar | PreviewStage | BottomBar.
      // When chrome is hidden, TopBar and BottomBar collapse and PreviewStage expands full-bleed.
      Column() {
        if (this.chromeVisible) {
          this.topChrome()
        }

        // Dedicated Media Preview Stage (never overlapped by TopBar or BottomBar)
        Stack({ alignContent: Alignment.TopStart }) {
          if (this.work.mediaType === 'video' && this.work.assets.length > 0) {
            this.videoStage()
          } else if (this.work.assets.length === 1) {
            this.gallerySlide(this.work.assets[0], 0)
          } else if (this.work.assets.length > 1) {
            Swiper(this.swiperController) {
              LazyForEach(this.slideSource, (asset: MediaAssetItem, idx: number) => {
                this.gallerySlide(asset, idx)
              }, (asset: MediaAssetItem, idx: number) => `${this.work.awemeId}_${idx}_${asset.kind}`)
            }
            .width('100%')
            .height('100%')
            .cachedCount(2)
            .indicator(false)
            .loop(false)
            .disableSwipe(this.zoomScale > 1.01)
            .duration(260)
            .curve(activeSwipePageCurve(this.motionStyle))
            .effectMode(EdgeEffect.Spring)
            .onAnimationStart((_index: number, targetIndex: number) => {
              this.onSlideChanged(targetIndex);
              if (!this.isDraggingFilmstrip) {
                this.thumbScroller.scrollToIndex(targetIndex, true, ScrollAlign.CENTER);
              }
            })
            .onChange((index: number) => {
              if (index !== this.slideIndex) {
                this.onSlideChanged(index);
              }
              if (!this.isDraggingFilmstrip) {
                this.thumbScroller.scrollToIndex(index, true, ScrollAlign.CENTER);
                this.prepareSlideIfLive(index);
              }
            })
          } else {
            Column() {
              Text('暂无可预览媒体')
                .fontSize(14)
                .fontColor(this.useLightSurface() ? '#6B7280' : '#9CA3AF')
            }
            .width('100%')
            .height('100%')
            .justifyContent(FlexAlign.Center)
          }

          Row() {
            if (this.chromeVisible && this.currentSlideAsset()?.kind === 'live_photo') {
              this.liveBadge()
            }
            Blank()
            if (this.work.mediaType !== 'video' && this.zoomScale > 1.05) {
              Text(`${this.zoomScale.toFixed(1)}x`)
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.fg())
                .height(30)
                .padding({ left: 10, right: 10 })
                .borderRadius(15)
                .systemMaterial(glassUltraThinLens(true, false, this.useLightSurface() ? 'rgba(255,255,255,0.45)' : 'rgba(24,24,28,0.42)'))
                .margin({ right: 14, top: this.chromeVisible ? 10 : this.topSafeHeight + 10 })
                .transition(springBadgeTransition())
                .onClick(() => {
                  this.resetZoom(true);
                })
            }
          }
          .width('100%')
          .hitTestBehavior(HitTestMode.Transparent)
        }
        .width('100%')
        .layoutWeight(1)
        .translate({ y: this.dismissDragY })
        .scale({ x: this.dismissScale(), y: this.dismissScale() })
        .gesture(
          PanGesture({ fingers: 1, direction: PanDirection.Down, distance: 16 })
            .onActionStart(() => {
              this.dismissDragging = true;
            })
            .onActionUpdate((ev: GestureEvent) => {
              if (this.zoomScale <= 1.02) {
                this.dismissDragY = Math.max(0, ev.offsetY);
              }
            })
            .onActionEnd((ev: GestureEvent) => {
              this.dismissDragging = false;
              if (this.dismissDragY > 115 || ev.velocityY > 650) {
                HapticHelper.light();
                this.onClose();
              } else {
                this.getUIContext().animateTo({ curve: SPRING_DISMISS_BACK }, () => {
                  this.dismissDragY = 0;
                });
              }
            })
            .onActionCancel(() => {
              this.dismissDragging = false;
              this.getUIContext().animateTo({ curve: SPRING_DISMISS_BACK }, () => {
                this.dismissDragY = 0;
              });
            })
        )
        .onGestureJudgeBegin((info: GestureInfo, _ev: BaseGestureEvent): GestureJudgeResult => {
          if (info.type === GestureControl.GestureType.PAN_GESTURE && this.zoomScale > 1.02) {
            return GestureJudgeResult.REJECT;
          }
          return GestureJudgeResult.CONTINUE;
        })
        .onAreaChange((_o: Area, n: Area) => {
          const nw = Number(n.width);
          const nh = Number(n.height);
          if (nw > 40 && nh > 40) {
            this.stageW = nw;
            this.stageH = nh;
          }
        })

        if (this.chromeVisible && !this.dismissDragging) {
          this.bottomChrome()
        }
      }
      .width('100%')
      .height('100%')

      if (this.showSelectSheet) {
        this.selectSheet()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(
      this.isShaderCanvas()
        ? Color.Transparent
        : (this.useLightSurface()
          ? `rgba(255,255,255,${this.backdropOpacity().toFixed(2)})`
          : `rgba(0,0,0,${this.backdropOpacity().toFixed(2)})`)
    )
    .animation({ duration: 160, curve: Curve.EaseInOut })
  }
}
