import { common } from '@kit.AbilityKit';
import { curves, LengthMetrics } from '@kit.ArkUI';
import { fileIo as fs, fileUri } from '@kit.CoreFileKit';
import { media } from '@kit.MediaKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AwemeWork, MediaAssetItem, WorkFilterType, WorkSortMode } from '../model/DouyinModels';
import { ArrayDataSource } from '../utils/ArrayDataSource';
import { formatCompactCount } from '../utils/JsonHelper';
import {
  cleanImageUrl,
  formatMediaTime,
  gridCoverUrl,
  isDouyinVideoUrlExpired,
  thumbSourceSize,
  viewerSourceSize,
} from '../utils/MediaUrls';
import { SPRING_POP_IN, springBadgeTransition } from '../utils/ThemeAndSpring';

const FEED_FILTER_TYPES: WorkFilterType[] = ['all', 'video', 'gallery', 'live_photo', 'unsaved'];
const FEED_FILTER_LABELS: string[] = ['全部', '视频', '图文', '实况', '未存'];
const FEED_VIDEO_UA =
  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/139.0.0.0 Safari/537.36';

class FeedVideoSurfaceController extends XComponentController {
  private onCreatedCb: (surfaceId: string) => void;
  private onDestroyedCb: (surfaceId: string) => void;

  constructor(
    onCreated: (surfaceId: string) => void,
    onDestroyed: (surfaceId: string) => void
  ) {
    super();
    this.onCreatedCb = onCreated;
    this.onDestroyedCb = onDestroyed;
  }

  onSurfaceCreated(surfaceId: string): void {
    this.onCreatedCb(surfaceId);
  }

  onSurfaceDestroyed(surfaceId: string): void {
    this.onDestroyedCb(surfaceId);
  }
}

@Component
export struct DouyinFeedView {
  @StorageProp('topSafeHeight') topSafeHeight: number = 38;
  @StorageProp('bottomSafeHeight') bottomSafeHeight: number = 24;

  @Prop @Watch('onWorksUpdated') works: AwemeWork[] = [];
  @Prop initialFilterIndex: number = 0;
  @Prop initialSortMode: WorkSortMode = 'parsed';
  @Prop @Watch('onActiveChanged') isActive: boolean = true;
  @Prop busySavingGallery: boolean = false;
  @Prop @Watch('onSavedTickChanged') savedUpdateTick: number = 0;

  @State filterIndex: number = 0;
  @State sortMode: WorkSortMode = 'parsed';
  @State currentIndex: number = 0;
  @State slideIndex: number = 0;
  @State feedCount: number = 0;
  @State captionExpanded: boolean = false;
  @State hydratedTick: number = 0;
  @State muted: boolean = false;

  // Stage & video state
  @State stageW: number = 365;
  @State stageH: number = 760;
  @State videoNaturalW: number = 9;
  @State videoNaturalH: number = 16;
  @State videoPlaying: boolean = false;
  @State videoUserPaused: boolean = false;
  @State videoFirstFrame: boolean = false;
  @State videoBuffering: boolean = false;
  @State videoCurrentMs: number = 0;
  @State videoDurationMs: number = 0;
  @State bgmPlaying: boolean = false;
  @State bgmUserPaused: boolean = false;

  private feedWorks: AwemeWork[] = [];
  private feedSource: ArrayDataSource<AwemeWork> = new ArrayDataSource<AwemeWork>();
  private verticalSwiperController: SwiperController = new SwiperController();
  private filterChipScroller: Scroller = new Scroller();
  private workSlideMap: Map<string, number> = new Map<string, number>();

  private videoSurfaceController: FeedVideoSurfaceController = new FeedVideoSurfaceController(
    (sid: string) => {
      this.onVideoSurfaceReady(sid);
    },
    (sid: string) => {
      if (this.videoSurfaceId === sid) {
        this.videoSurfaceId = '';
      }
    }
  );
  private videoPlayer: media.AVPlayer | null = null;
  private videoFd: number = -1;
  private videoSurfaceId: string = '';
  private videoLoadSeq: number = 0;
  private videoUrlIdx: number = 0;
  private videoCandidateUrls: string[] = [];
  private videoRefreshedOnce: boolean = false;
  private isSeekingVideo: boolean = false;

  private bgmPlayer: media.AVPlayer | null = null;
  private bgmFd: number = -1;
  private bgmLoadSeq: number = 0;

  onExitFeed: () => void = () => {};
  onHydrateWork: (work: AwemeWork) => AwemeWork = (w: AwemeWork) => w;
  onRefreshWork: (work: AwemeWork) => Promise<AwemeWork | null> = async () => null;
  onSaveSelectedToGallery: (
    context: common.UIAbilityContext,
    work: AwemeWork,
    indices: number[]
  ) => void = (_c: common.UIAbilityContext, _w: AwemeWork, _idx: number[]) => {};
  onOpenViewer: (work: AwemeWork) => void = (_w: AwemeWork) => {};
  onOpenComments: (work: AwemeWork) => void = (_w: AwemeWork) => {};
  onOpenAuthor: (work: AwemeWork) => void = (_w: AwemeWork) => {};

  aboutToAppear(): void {
    this.filterIndex = Math.max(0, Math.min(FEED_FILTER_TYPES.length - 1, this.initialFilterIndex));
    this.sortMode = this.initialSortMode;
    this.rebuildFeed(true);
  }

  aboutToDisappear(): void {
    this.videoLoadSeq += 1;
    this.bgmLoadSeq += 1;
    this.releaseVideoPlayer();
    this.releaseBgmPlayer();
  }

  onWorksUpdated(): void {
    this.rebuildFeed(false);
  }

  onSavedTickChanged(): void {
    this.hydratedTick += 1;
  }

  onActiveChanged(): void {
    if (!this.isActive) {
      this.pauseAllAudio();
    } else {
      this.resumeActiveMedia();
    }
  }

  private pauseAllAudio(): void {
    if (this.videoPlayer && this.videoPlaying) {
      try {
        void this.videoPlayer.pause();
      } catch {
        // ignore
      }
    }
    if (this.bgmPlayer && this.bgmPlaying) {
      try {
        void this.bgmPlayer.pause();
      } catch {
        // ignore
      }
    }
  }

  private resumeActiveMedia(): void {
    const cur = this.activeWork();
    if (!cur) {
      return;
    }
    if (cur.mediaType === 'video') {
      if (this.videoPlayer && !this.videoUserPaused) {
        try {
          void this.videoPlayer.play();
        } catch {
          // ignore
        }
      } else if (!this.videoPlayer && this.videoSurfaceId) {
        void this.startVideoPlaybackFor(cur);
      }
    } else if (this.bgmPlayer && !this.muted && !this.bgmUserPaused) {
      try {
        void this.bgmPlayer.play();
      } catch {
        // ignore
      }
    }
  }

  private totalAssets(w: AwemeWork): number {
    return w.assets.length > 0 ? w.assets.length : Math.max(0, w.assetCount);
  }

  private savedAssetsCount(w: AwemeWork): number {
    if (w.assets.length > 0) {
      let cnt = 0;
      for (let i = 0; i < w.assets.length; i++) {
        if (
          w.assets[i].savedToGallery ||
          (Array.isArray(w.savedAssetIndices) && w.savedAssetIndices.indexOf(i) >= 0)
        ) {
          cnt += 1;
        }
      }
      return cnt;
    }
    if (Array.isArray(w.savedAssetIndices) && w.savedAssetIndices.length > 0) {
      return w.savedAssetIndices.length;
    }
    return w.savedToGallery ? Math.max(1, this.totalAssets(w)) : 0;
  }

  private isWorkFullySaved(w: AwemeWork): boolean {
    const total = Math.max(1, this.totalAssets(w));
    return this.savedAssetsCount(w) >= total;
  }

  private isCurrentTargetSaved(w: AwemeWork): boolean {
    const _tick = this.savedUpdateTick + this.hydratedTick;
    if (_tick < 0) {
      return false;
    }
    const targetIdx = w.mediaType === 'video' ? 0 : this.slideIndex;
    if (Array.isArray(w.savedAssetIndices) && w.savedAssetIndices.indexOf(targetIdx) >= 0) {
      return true;
    }
    if (targetIdx >= 0 && targetIdx < w.assets.length && w.assets[targetIdx].savedToGallery) {
      return true;
    }
    return w.mediaType === 'video' && w.savedToGallery;
  }

  private rebuildFeed(resetIndex: boolean): void {
    const curId = !resetIndex && this.currentIndex < this.feedWorks.length
      ? this.feedWorks[this.currentIndex].awemeId
      : '';
    const fType = FEED_FILTER_TYPES[this.filterIndex];
    const list: AwemeWork[] = [];
    for (let i = 0; i < this.works.length; i++) {
      const w = this.works[i];
      if (fType === 'video' && w.mediaType !== 'video') {
        continue;
      }
      if (fType === 'gallery' && w.mediaType !== 'gallery') {
        continue;
      }
      if (fType === 'live_photo' && !w.isLivePhoto) {
        continue;
      }
      if (fType === 'unsaved' && this.isWorkFullySaved(w)) {
        continue;
      }
      list.push(w);
    }
    if (this.sortMode === 'likes') {
      list.sort((a: AwemeWork, b: AwemeWork) => b.likeCount - a.likeCount);
    } else if (this.sortMode === 'publish') {
      list.sort((a: AwemeWork, b: AwemeWork) => b.createTime - a.createTime);
    }

    if (resetIndex) {
      this.workSlideMap.clear();
    }
    this.feedWorks = list;
    this.feedCount = list.length;
    this.feedSource.setData(list);

    let nextIdx = 0;
    if (!resetIndex && curId) {
      for (let i = 0; i < list.length; i++) {
        if (list[i].awemeId === curId) {
          nextIdx = i;
          break;
        }
      }
    }
    if (nextIdx >= list.length) {
      nextIdx = Math.max(0, list.length - 1);
    }
    const changedWork = resetIndex || nextIdx !== this.currentIndex || !curId;
    this.currentIndex = nextIdx;
    if (changedWork) {
      this.activateIndex(nextIdx);
    } else {
      this.hydrateNeighbors(nextIdx);
    }
  }

  private activeWork(): AwemeWork | null {
    if (this.currentIndex >= 0 && this.currentIndex < this.feedWorks.length) {
      return this.feedWorks[this.currentIndex];
    }
    return null;
  }

  private hydrateNeighbors(idx: number): void {
    const indices: number[] = [idx, idx + 1, idx - 1];
    let hydratedAny = false;
    for (let i = 0; i < indices.length; i++) {
      const k = indices[i];
      if (k >= 0 && k < this.feedWorks.length) {
        const w = this.feedWorks[k];
        if (!w.detailLoaded || w.assets.length === 0) {
          this.onHydrateWork(w);
          hydratedAny = true;
        }
      }
    }
    if (hydratedAny) {
      this.hydratedTick += 1;
    }
  }

  private activateIndex(idx: number): void {
    this.slideIndex = 0;
    this.captionExpanded = false;
    this.videoUserPaused = false;
    this.bgmUserPaused = false;
    this.releaseVideoPlayer();
    this.releaseBgmPlayer();

    if (idx < 0 || idx >= this.feedWorks.length) {
      return;
    }
    this.hydrateNeighbors(idx);
    const work = this.feedWorks[idx];
    const savedSlide = this.workSlideMap.get(work.awemeId) ?? 0;
    const maxSlide = Math.max(0, work.assets.length - 1);
    this.slideIndex = Math.max(0, Math.min(savedSlide, maxSlide));
    this.initVideoMetricsFromWork(work);

    if (work.mediaType === 'video') {
      if (this.videoSurfaceId) {
        void this.startVideoPlaybackFor(work);
      }
    } else if (this.hasWorkMusic(work) && this.isActive && !this.muted) {
      void this.startBgmForWork(work);
    }
  }

  // ---------------------------------------------------------------- Video Playback

  private initVideoMetricsFromWork(w: AwemeWork): void {
    this.videoPlaying = false;
    this.videoBuffering = false;
    this.videoFirstFrame = false;
    this.videoCurrentMs = 0;
    this.videoDurationMs = w.durationMs > 0 ? w.durationMs : 0;
    this.videoRefreshedOnce = false;
    this.videoUrlIdx = 0;
    this.videoCandidateUrls = [];

    if (w.assets.length > 0 && w.assets[0].width > 0 && w.assets[0].height > 0) {
      this.videoNaturalW = w.assets[0].width;
      this.videoNaturalH = w.assets[0].height;
      if (w.assets[0].durationMs > 0) {
        this.videoDurationMs = w.assets[0].durationMs;
      }
      return;
    }
    const m = (w.resolution || '').match(/(\d+)\s*[xX×]\s*(\d+)/);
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
    const cur = this.activeWork();
    if (cur && cur.mediaType === 'video') {
      void this.startVideoPlaybackFor(cur);
    }
  }

  private closeVideoFd(): void {
    if (this.videoFd >= 0) {
      try {
        fs.closeSync(this.videoFd);
      } catch {
        // ignore
      }
      this.videoFd = -1;
    }
  }

  private releaseVideoPlayer(): void {
    this.videoLoadSeq += 1;
    const p = this.videoPlayer;
    this.videoPlayer = null;
    this.videoPlaying = false;
    this.videoBuffering = false;
    this.videoFirstFrame = false;
    if (p) {
      try {
        p.off('stateChange');
        p.off('timeUpdate');
        p.off('durationUpdate');
        p.off('videoSizeChange');
        p.off('startRenderFrame');
        p.off('bufferingUpdate');
        p.off('error');
        void p.release();
      } catch {
        // ignore
      }
    }
    this.closeVideoFd();
  }

  private buildCandidateVideoUrls(asset: MediaAssetItem): string[] {
    const fresh: string[] = [];
    const fallback: string[] = [];
    for (let i = 0; i < asset.videoUrls.length; i++) {
      const u = asset.videoUrls[i];
      if (!u) {
        continue;
      }
      if (!isDouyinVideoUrlExpired(u)) {
        fresh.push(u);
      } else {
        fallback.push(u);
      }
    }
    return fresh.length > 0 ? fresh : fallback;
  }

  private async startVideoPlaybackFor(work: AwemeWork): Promise<void> {
    if (!this.videoSurfaceId || work.mediaType !== 'video') {
      return;
    }
    this.onHydrateWork(work);
    if (work.assets.length === 0) {
      return;
    }
    const asset = work.assets[0];
    let localPath = '';
    if (asset.localVideoPath) {
      try {
        if (fs.accessSync(asset.localVideoPath)) {
          localPath = asset.localVideoPath;
        }
      } catch {
        localPath = '';
      }
    }

    if (localPath) {
      await this.launchVideoPlayer(work, localPath, '');
      return;
    }

    let urls = this.buildCandidateVideoUrls(asset);
    const allExpired = urls.length > 0 && isDouyinVideoUrlExpired(urls[0]);
    if ((urls.length === 0 || allExpired) && !this.videoRefreshedOnce) {
      this.videoRefreshedOnce = true;
      this.videoBuffering = true;
      const refreshed = await this.onRefreshWork(work);
      if (refreshed && refreshed.assets.length > 0) {
        urls = this.buildCandidateVideoUrls(refreshed.assets[0]);
      }
    }
    this.videoCandidateUrls = urls;
    this.videoUrlIdx = 0;
    if (urls.length === 0) {
      this.videoBuffering = false;
      return;
    }
    await this.launchVideoPlayer(work, '', urls[0]);
  }

  private async launchVideoPlayer(work: AwemeWork, localPath: string, remoteUrl: string): Promise<void> {
    this.releaseVideoPlayer();
    const seq = this.videoLoadSeq;
    this.videoBuffering = true;
    const workId = work.awemeId;

    try {
      const player = await media.createAVPlayer();
      if (seq !== this.videoLoadSeq || this.activeWork()?.awemeId !== workId || !this.videoSurfaceId) {
        void player.release();
        return;
      }
      this.videoPlayer = player;

      player.on('videoSizeChange', (w: number, h: number) => {
        if (seq === this.videoLoadSeq && w > 0 && h > 0) {
          this.videoNaturalW = w;
          this.videoNaturalH = h;
        }
      });
      player.on('durationUpdate', (dur: number) => {
        if (seq === this.videoLoadSeq && dur > 0) {
          this.videoDurationMs = dur;
        }
      });
      player.on('timeUpdate', (ms: number) => {
        if (seq === this.videoLoadSeq && !this.isSeekingVideo && ms >= 0) {
          this.videoCurrentMs = ms;
        }
      });
      player.on('startRenderFrame', () => {
        if (seq === this.videoLoadSeq) {
          this.videoFirstFrame = true;
          this.videoBuffering = false;
        }
      });
      player.on('bufferingUpdate', (infoType: media.BufferingInfoType, _val: number) => {
        if (seq !== this.videoLoadSeq) {
          return;
        }
        if (infoType === media.BufferingInfoType.BUFFERING_START) {
          this.videoBuffering = true;
        } else if (infoType === media.BufferingInfoType.BUFFERING_END) {
          this.videoBuffering = false;
        }
      });
      player.on('error', (err) => {
        if (seq !== this.videoLoadSeq) {
          return;
        }
        hilog.warn(0x0000, 'DouyinFeed', 'video error code=%{public}d msg=%{public}s', err.code, err.message);
        void this.handleVideoError(work);
      });
      player.on('stateChange', (state: media.AVPlayerState) => {
        if (seq !== this.videoLoadSeq) {
          return;
        }
        if (state === 'initialized') {
          try {
            player.surfaceId = this.videoSurfaceId;
            player.videoScaleType = media.VideoScaleType.VIDEO_SCALE_TYPE_FIT;
            void player.prepare();
          } catch {
            void this.handleVideoError(work);
          }
        } else if (state === 'prepared') {
          player.loop = true;
          if (player.duration > 0) {
            this.videoDurationMs = player.duration;
          }
          try {
            player.setVolume(this.muted ? 0.0 : 1.0);
          } catch {
            // ignore
          }
          if (this.isActive && !this.videoUserPaused) {
            void player.play();
          }
        } else if (state === 'playing') {
          this.videoPlaying = true;
          this.videoBuffering = false;
        } else if (state === 'paused' || state === 'stopped') {
          this.videoPlaying = false;
        }
      });

      if (localPath) {
        const file = fs.openSync(localPath, fs.OpenMode.READ_ONLY);
        this.videoFd = file.fd;
        player.url = `fd://${file.fd}`;
      } else {
        const headers: Record<string, string> = {
          'User-Agent': FEED_VIDEO_UA,
          'Referer': 'https://www.douyin.com/',
        };
        const mediaSource = media.createMediaSourceWithUrl(remoteUrl, headers);
        const strategy: media.PlaybackStrategy = { preferredBufferDuration: 6 };
        await player.setMediaSource(mediaSource, strategy);
      }
    } catch (err) {
      hilog.warn(0x0000, 'DouyinFeed', 'launchVideoPlayer exception: %{public}s', String(err));
      if (seq === this.videoLoadSeq) {
        await this.handleVideoError(work);
      }
    }
  }

  private async handleVideoError(work: AwemeWork): Promise<void> {
    if (this.activeWork()?.awemeId !== work.awemeId) {
      return;
    }
    this.videoUrlIdx += 1;
    if (this.videoUrlIdx < this.videoCandidateUrls.length) {
      await this.launchVideoPlayer(work, '', this.videoCandidateUrls[this.videoUrlIdx]);
      return;
    }
    if (!this.videoRefreshedOnce) {
      this.videoRefreshedOnce = true;
      const refreshed = await this.onRefreshWork(work);
      if (refreshed && refreshed.assets.length > 0 && this.activeWork()?.awemeId === work.awemeId) {
        this.videoCandidateUrls = this.buildCandidateVideoUrls(refreshed.assets[0]);
        this.videoUrlIdx = 0;
        if (this.videoCandidateUrls.length > 0) {
          await this.launchVideoPlayer(refreshed, '', this.videoCandidateUrls[0]);
          return;
        }
      }
    }
    this.videoBuffering = false;
  }

  private toggleVideoPlay(): void {
    const cur = this.activeWork();
    if (!cur || cur.mediaType !== 'video') {
      return;
    }
    if (!this.videoPlayer) {
      this.videoUserPaused = false;
      void this.startVideoPlaybackFor(cur);
      return;
    }
    try {
      if (this.videoPlaying) {
        this.videoUserPaused = true;
        void this.videoPlayer.pause();
      } else if (this.videoBuffering && !this.videoUserPaused) {
        this.videoUserPaused = true;
      } else {
        this.videoUserPaused = false;
        void this.videoPlayer.play();
      }
    } catch {
      // ignore
    }
  }

  // ---------------------------------------------------------------- Gallery BGM

  private hasWorkMusic(w: AwemeWork): boolean {
    return w.mediaType === 'gallery' &&
      ((w.musicUrls?.length ?? 0) > 0 || (w.localMusicPath?.length ?? 0) > 0);
  }

  private closeBgmFd(): void {
    if (this.bgmFd >= 0) {
      try {
        fs.closeSync(this.bgmFd);
      } catch {
        // ignore
      }
      this.bgmFd = -1;
    }
  }

  private releaseBgmPlayer(): void {
    this.bgmLoadSeq += 1;
    const p = this.bgmPlayer;
    this.bgmPlayer = null;
    this.bgmPlaying = false;
    if (p) {
      try {
        p.off('stateChange');
        p.off('error');
        void p.release();
      } catch {
        // ignore
      }
    }
    this.closeBgmFd();
  }

  private async startBgmForWork(work: AwemeWork): Promise<void> {
    this.releaseBgmPlayer();
    if (!this.hasWorkMusic(work) || !this.isActive || this.muted) {
      return;
    }
    const seq = this.bgmLoadSeq;
    const workId = work.awemeId;
    try {
      const player = await media.createAVPlayer();
      if (seq !== this.bgmLoadSeq || this.activeWork()?.awemeId !== workId) {
        void player.release();
        return;
      }
      this.bgmPlayer = player;
      player.on('error', () => {
        if (seq === this.bgmLoadSeq) {
          this.bgmPlaying = false;
        }
      });
      player.on('stateChange', (state: media.AVPlayerState) => {
        if (seq !== this.bgmLoadSeq) {
          return;
        }
        if (state === 'initialized') {
          void player.prepare();
        } else if (state === 'prepared') {
          player.loop = true;
          try {
            player.setVolume(this.muted ? 0.0 : 1.0);
          } catch {
            // ignore
          }
          if (this.isActive && !this.muted && !this.bgmUserPaused) {
            void player.play();
          }
        } else if (state === 'playing') {
          this.bgmPlaying = true;
        } else if (state === 'paused' || state === 'stopped') {
          this.bgmPlaying = false;
        }
      });

      let localPath = '';
      if (work.localMusicPath) {
        try {
          if (fs.accessSync(work.localMusicPath)) {
            localPath = work.localMusicPath;
          }
        } catch {
          localPath = '';
        }
      }
      if (localPath) {
        const f = fs.openSync(localPath, fs.OpenMode.READ_ONLY);
        this.bgmFd = f.fd;
        player.url = `fd://${f.fd}`;
      } else if (work.musicUrls.length > 0) {
        const headers: Record<string, string> = {
          'User-Agent': FEED_VIDEO_UA,
          'Referer': 'https://www.douyin.com/',
        };
        const src = media.createMediaSourceWithUrl(work.musicUrls[0], headers);
        await player.setMediaSource(src, { preferredBufferDuration: 4 });
      }
    } catch {
      this.bgmPlaying = false;
    }
  }

  private toggleBgmPlay(): void {
    const cur = this.activeWork();
    if (!cur || cur.mediaType === 'video' || !this.hasWorkMusic(cur)) {
      return;
    }
    if (this.muted) {
      this.muted = false;
      this.bgmUserPaused = false;
      void this.startBgmForWork(cur);
      return;
    }
    if (!this.bgmUserPaused) {
      this.bgmUserPaused = true;
      if (this.bgmPlayer && this.bgmPlaying) {
        try {
          void this.bgmPlayer.pause();
        } catch {
          // ignore
        }
      }
      return;
    }
    this.bgmUserPaused = false;
    if (!this.bgmPlayer) {
      void this.startBgmForWork(cur);
      return;
    }
    try {
      void this.bgmPlayer.play();
    } catch {
      void this.startBgmForWork(cur);
    }
  }

  private toggleMute(): void {
    this.muted = !this.muted;
    if (this.videoPlayer) {
      try {
        this.videoPlayer.setVolume(this.muted ? 0.0 : 1.0);
      } catch {
        // ignore
      }
    }
    const cur = this.activeWork();
    if (cur && cur.mediaType !== 'video' && this.hasWorkMusic(cur)) {
      if (this.muted) {
        this.bgmUserPaused = false;
        this.releaseBgmPlayer();
      } else if (this.isActive) {
        this.bgmUserPaused = false;
        void this.startBgmForWork(cur);
      }
    }
  }

  // ---------------------------------------------------------------- Media Helpers

  private resolveSlideSrc(asset: MediaAssetItem, fallbackCover: string): string {
    if (asset.localImagePath) {
      try {
        if (fs.accessSync(asset.localImagePath)) {
          return fileUri.getUriFromPath(asset.localImagePath);
        }
      } catch {
        // fallback to URL
      }
    }
    return cleanImageUrl(asset) || fallbackCover;
  }

  private mediaTagLabel(w: AwemeWork, isCurrent: boolean): string {
    if (w.mediaType === 'video') {
      return w.durationText ? `视频 · ${w.durationText}` : '视频';
    }
    const total = Math.max(1, this.totalAssets(w));
    const prefix = w.isLivePhoto ? '实况' : '图文';
    if (total > 1) {
      return isCurrent ? `${prefix} ${this.slideIndex + 1}/${total}` : `${prefix} ${total}P`;
    }
    return prefix;
  }

  private currentResolution(w: AwemeWork, isCurrent: boolean): string {
    if (w.mediaType === 'video') {
      if (isCurrent && this.videoNaturalW > 50 && this.videoNaturalH > 50) {
        return `${this.videoNaturalW}×${this.videoNaturalH}`;
      }
      return w.resolution || '';
    }
    const idx = isCurrent ? this.slideIndex : 0;
    if (idx >= 0 && idx < w.assets.length && w.assets[idx].width > 0 && w.assets[idx].height > 0) {
      return `${w.assets[idx].width}×${w.assets[idx].height}`;
    }
    return w.resolution || '';
  }

  private bottomDockClearance(): number {
    return (this.bottomSafeHeight > 0 ? this.bottomSafeHeight : 16) + 18;
  }

  // ---------------------------------------------------------------- Builders

  @Builder
  feedCard(w: AwemeWork, idx: number) {
    Stack({ alignContent: Alignment.Bottom }) {
      // 1) Full-bleed Media Layer
      if (w.mediaType === 'video') {
        Stack({ alignContent: Alignment.Center }) {
          if (idx === this.currentIndex) {
            Stack({ alignContent: Alignment.Center }) {
              XComponent({
                type: XComponentType.SURFACE,
                controller: this.videoSurfaceController,
              })
                .width('100%')
                .height('100%')
                .hitTestBehavior(HitTestMode.None)

              if (!this.videoFirstFrame) {
                Image(gridCoverUrl(w))
                  .width('100%')
                  .height('100%')
                  .objectFit(ImageFit.Cover)
                  .draggable(false)
                  .hitTestBehavior(HitTestMode.None)
              }
            }
            .width(this.videoFitSize()[0])
            .height(this.videoFitSize()[1])
            .clip(true)
            .hitTestBehavior(HitTestMode.None)

            if (this.videoBuffering && !this.videoFirstFrame && !this.videoUserPaused) {
              LoadingProgress()
                .width(34)
                .height(34)
                .color('rgba(255,255,255,0.88)')
                .hitTestBehavior(HitTestMode.None)
            } else if (this.videoUserPaused || (!this.videoPlaying && this.videoFirstFrame)) {
              Column() {
                SymbolGlyph($r('sys.symbol.play_fill'))
                  .fontSize(34)
                  .fontColor(['rgba(255,255,255,0.92)'])
              }
              .width(66)
              .height(66)
              .borderRadius(33)
              .backgroundColor('rgba(0,0,0,0.45)')
              .justifyContent(FlexAlign.Center)
              .hitTestBehavior(HitTestMode.None)
              .transition(springBadgeTransition())
            }
          } else {
            Image(gridCoverUrl(w))
              .width('100%')
              .height('100%')
              .objectFit(ImageFit.Contain)
              .draggable(false)
          }
        }
        .width('100%')
        .height('100%')
        .gesture(
          GestureGroup(
            GestureMode.Exclusive,
            TapGesture({ count: 2, distanceThreshold: 24 })
              .onAction(() => {
                if (idx === this.currentIndex) {
                  this.onOpenViewer(w);
                }
              }),
            TapGesture({ count: 1, distanceThreshold: 12 })
              .onAction(() => {
                if (idx === this.currentIndex) {
                  this.toggleVideoPlay();
                }
              })
          )
        )
      } else if (w.assets.length > 1 && this.hydratedTick >= 0) {
        // Multi-image gallery: horizontal Swiper inside vertical feed (Douyin 图文 style!)
        Stack({ alignContent: Alignment.Center }) {
          Swiper() {
            ForEach(w.assets, (asset: MediaAssetItem, sIdx: number) => {
              Stack({ alignContent: Alignment.Center }) {
                Image(sIdx === 0 ? gridCoverUrl(w) : this.resolveSlideSrc(asset, gridCoverUrl(w)))
                  .width('100%')
                  .height('100%')
                  .objectFit(ImageFit.Contain)
                  .sourceSize(thumbSourceSize(asset))
                  .interpolation(ImageInterpolation.Medium)
                  .draggable(false)

                Image(this.resolveSlideSrc(asset, gridCoverUrl(w)))
                  .width('100%')
                  .height('100%')
                  .objectFit(ImageFit.Contain)
                  .sourceSize(viewerSourceSize(asset))
                  .interpolation(ImageInterpolation.High)
                  .draggable(false)
              }
              .width('100%')
              .height('100%')
              .gesture(
                GestureGroup(
                  GestureMode.Exclusive,
                  TapGesture({ count: 2, distanceThreshold: 24 })
                    .onAction(() => {
                      this.onOpenViewer(w);
                    }),
                  TapGesture({ count: 1, distanceThreshold: 12 })
                    .onAction(() => {
                      if (idx === this.currentIndex && this.hasWorkMusic(w)) {
                        this.toggleBgmPlay();
                      }
                    })
                )
              )
            }, (_asset: MediaAssetItem, sIdx: number) => `feed_slide_${w.awemeId}_${sIdx}`)
          }
          .width('100%')
          .height('100%')
          .index(this.workSlideMap.get(w.awemeId) ?? 0)
          .disableSwipe(idx !== this.currentIndex)
          .cachedCount(1)
          .indicator(false)
          .loop(false)
          .duration(360)
          .curve(curves.interpolatingSpring(0, 1, 145, 24))
          .effectMode(EdgeEffect.Spring)
          .onAnimationStart((_i: number, targetIdx: number) => {
            this.workSlideMap.set(w.awemeId, targetIdx);
            if (idx === this.currentIndex) {
              this.slideIndex = targetIdx;
            }
          })
          .onChange((sIdx: number) => {
            this.workSlideMap.set(w.awemeId, sIdx);
            if (idx === this.currentIndex) {
              this.slideIndex = sIdx;
            }
          })

          if (idx === this.currentIndex && this.hasWorkMusic(w) && this.bgmUserPaused) {
            Column() {
              SymbolGlyph($r('sys.symbol.play_fill'))
                .fontSize(34)
                .fontColor(['rgba(255,255,255,0.92)'])
            }
            .width(66)
            .height(66)
            .borderRadius(33)
            .backgroundColor('rgba(0,0,0,0.45)')
            .justifyContent(FlexAlign.Center)
            .hitTestBehavior(HitTestMode.None)
            .transition(springBadgeTransition())
          }
        }
        .width('100%')
        .height('100%')
      } else {
        Stack({ alignContent: Alignment.Center }) {
          Image(gridCoverUrl(w))
            .width('100%')
            .height('100%')
            .objectFit(ImageFit.Contain)
            .interpolation(ImageInterpolation.Medium)
            .draggable(false)

          if (w.assets.length > 0) {
            Image(this.resolveSlideSrc(w.assets[0], gridCoverUrl(w)))
              .width('100%')
              .height('100%')
              .objectFit(ImageFit.Contain)
              .sourceSize(viewerSourceSize(w.assets[0]))
              .interpolation(ImageInterpolation.High)
              .draggable(false)
          }

          if (idx === this.currentIndex && this.hasWorkMusic(w) && this.bgmUserPaused) {
            Column() {
              SymbolGlyph($r('sys.symbol.play_fill'))
                .fontSize(34)
                .fontColor(['rgba(255,255,255,0.92)'])
            }
            .width(66)
            .height(66)
            .borderRadius(33)
            .backgroundColor('rgba(0,0,0,0.45)')
            .justifyContent(FlexAlign.Center)
            .hitTestBehavior(HitTestMode.None)
            .transition(springBadgeTransition())
          }
        }
        .width('100%')
        .height('100%')
        .gesture(
          GestureGroup(
            GestureMode.Exclusive,
            TapGesture({ count: 2, distanceThreshold: 24 })
              .onAction(() => {
                this.onOpenViewer(w);
              }),
            TapGesture({ count: 1, distanceThreshold: 12 })
              .onAction(() => {
                if (idx === this.currentIndex && this.hasWorkMusic(w)) {
                  this.toggleBgmPlay();
                }
              })
          )
        )
      }

      // 2) Bottom Gradient Scrim (anchored to Bottom via parent Stack; upper screen stays 100% touch-free!)
      Column()
        .width('100%')
        .height(250)
        .linearGradient({
          direction: GradientDirection.Bottom,
          colors: [['rgba(0,0,0,0)', 0.0], ['rgba(0,0,0,0.72)', 1.0]],
        })
        .hitTestBehavior(HitTestMode.None)

      // 3) Bottom Caption + Right-Side Action Rail (anchored strictly at bottom, zero full-screen Blank blocking!)
      Row({ space: 12 }) {
          // Bottom-Left Metadata & Caption
          Column({ space: 8 }) {
            // Gallery Slide Segmented Indicator Bars (like real Douyin 图文!)
            if (w.mediaType !== 'video' && this.totalAssets(w) > 1 && idx === this.currentIndex) {
              Row({ space: 4 }) {
                ForEach(w.assets, (_a: MediaAssetItem, dotIdx: number) => {
                  Column()
                    .layoutWeight(1)
                    .height(2.5)
                    .borderRadius(1.5)
                    .backgroundColor(
                      dotIdx === this.slideIndex ? Color.White : 'rgba(255,255,255,0.34)'
                    )
                }, (_a: MediaAssetItem, dotIdx: number) => `fdot_${w.awemeId}_${dotIdx}`)
              }
              .width('100%')
              .margin({ bottom: 2 })
            }

            // Author Handle
            Row({ space: 6 }) {
              Text(`@${w.authorName || '抖音作者'}`)
                .fontSize(15)
                .fontWeight(FontWeight.Bold)
                .fontColor(Color.White)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .shadow({ radius: 4, color: 'rgba(0,0,0,0.5)' })
            }
            .onClick(() => {
              this.onOpenAuthor(w);
            })

            // Caption Text (tap to expand/collapse)
            if (w.title) {
              Text(w.title)
                .fontSize(13)
                .lineHeight(19)
                .fontColor('rgba(255,255,255,0.92)')
                .maxLines(this.captionExpanded && idx === this.currentIndex ? 6 : 2)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .shadow({ radius: 3, color: 'rgba(0,0,0,0.45)' })
                .onClick(() => {
                  if (idx === this.currentIndex) {
                    this.getUIContext().animateTo({ curve: SPRING_POP_IN }, () => {
                      this.captionExpanded = !this.captionExpanded;
                    });
                  }
                })
            }

            // Metadata Tags Row
            Row({ space: 6 }) {
              Text(this.mediaTagLabel(w, idx === this.currentIndex))
                .fontSize(11)
                .fontWeight(FontWeight.Medium)
                .fontColor(w.isLivePhoto ? '#FDE68A' : 'rgba(255,255,255,0.9)')
                .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                .backgroundColor('rgba(255,255,255,0.16)')
                .borderRadius(10)

              if (this.currentResolution(w, idx === this.currentIndex).length > 0) {
                Text(this.currentResolution(w, idx === this.currentIndex))
                  .fontSize(11)
                  .fontColor('rgba(255,255,255,0.82)')
                  .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                  .backgroundColor('rgba(255,255,255,0.12)')
                  .borderRadius(10)
              }

              if (this.hasWorkMusic(w)) {
                Row({ space: 3 }) {
                  SymbolGlyph($r('sys.symbol.music_note_circle'))
                    .fontSize(12)
                    .fontColor([this.bgmPlaying && idx === this.currentIndex ? '#60A5FA' : Color.White])
                  Text(w.musicTitle || '配乐')
                    .fontSize(10)
                    .fontColor('rgba(255,255,255,0.85)')
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .constraintSize({ maxWidth: 96 })
                }
                .padding({ left: 7, right: 8, top: 3, bottom: 3 })
                .backgroundColor('rgba(255,255,255,0.12)')
                .borderRadius(10)
                .onClick(() => {
                  this.toggleMute();
                })
              }
            }

            // Video Slim Progress Scrubber
            if (w.mediaType === 'video' && idx === this.currentIndex && this.videoDurationMs > 0) {
              Row({ space: 8 }) {
                Text(formatMediaTime(this.videoCurrentMs))
                  .fontSize(10)
                  .fontColor('rgba(255,255,255,0.78)')
                  .width(32)
                Slider({
                  value: this.videoCurrentMs,
                  min: 0,
                  max: Math.max(1000, this.videoDurationMs),
                  style: SliderStyle.OutSet,
                })
                  .layoutWeight(1)
                  .trackThickness(2.5)
                  .blockSize({ width: 10, height: 10 })
                  .trackColor('rgba(255,255,255,0.24)')
                  .selectedColor(Color.White)
                  .blockColor(Color.White)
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
                  .fontSize(10)
                  .fontColor('rgba(255,255,255,0.78)')
                  .width(32)
              }
              .width('100%')
            }
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)

          // Bottom-Right Douyin-Style Action Rail
          Column({ space: 14 }) {
            // Author Avatar
            Stack({ alignContent: Alignment.Center }) {
              if (w.authorAvatarUrl) {
                Image(w.authorAvatarUrl)
                  .width(42)
                  .height(42)
                  .borderRadius(21)
                  .objectFit(ImageFit.Cover)
                  .border({ width: 1.5, color: Color.White })
                  .draggable(false)
              } else {
                Column() {
                  SymbolGlyph($r('sys.symbol.person_crop_circle_fill_1'))
                    .fontSize(26)
                    .fontColor([Color.White])
                }
                .width(42)
                .height(42)
                .borderRadius(21)
                .backgroundColor('rgba(255,255,255,0.2)')
                .border({ width: 1.5, color: Color.White })
                .justifyContent(FlexAlign.Center)
              }
            }
            .onClick(() => {
              this.onOpenAuthor(w);
            })

            // Like Count
            Column({ space: 3 }) {
              SymbolGlyph($r('sys.symbol.heart_fill'))
                .fontSize(24)
                .fontColor(['#FB7185'])
                .shadow({ radius: 6, color: 'rgba(0,0,0,0.45)' })
              Text(formatCompactCount(w.likeCount))
                .fontSize(11)
                .fontColor(Color.White)
                .shadow({ radius: 4, color: 'rgba(0,0,0,0.5)' })
            }

            // Comments
            Column({ space: 3 }) {
              Button({ type: ButtonType.Circle }) {
                SymbolGlyph($r('sys.symbol.message'))
                  .fontSize(20)
                  .fontColor([Color.White])
              }
              .width(42)
              .height(42)
              .backgroundColor('rgba(24,24,28,0.58)')
              .onClick(() => {
                this.onOpenComments(w);
              })
              Text(w.commentCount > 0 ? formatCompactCount(w.commentCount) : '评论')
                .fontSize(11)
                .fontColor(Color.White)
                .shadow({ radius: 4, color: 'rgba(0,0,0,0.5)' })
            }

            // Sound Mute / Unmute
            if (w.mediaType === 'video' || this.hasWorkMusic(w)) {
              Column({ space: 3 }) {
                Button({ type: ButtonType.Circle }) {
                  SymbolGlyph(
                    this.muted
                      ? $r('sys.symbol.speaker_slash_fill')
                      : $r('sys.symbol.speaker_wave_2_fill')
                  )
                    .fontSize(18)
                    .fontColor([Color.White])
                }
                .width(42)
                .height(42)
                .backgroundColor('rgba(24,24,28,0.58)')
                .onClick(() => {
                  this.toggleMute();
                })
                Text(this.muted ? '静音' : '声音')
                  .fontSize(10)
                  .fontColor('rgba(255,255,255,0.88)')
              }
            }

            // Direct Save to System Album
            Column({ space: 3 }) {
              if (this.isCurrentTargetSaved(w)) {
                Button({ type: ButtonType.Circle }) {
                  SymbolGlyph($r('sys.symbol.checkmark_circle_fill'))
                    .fontSize(20)
                    .fontColor(['#6EE7B7'])
                }
                .width(42)
                .height(42)
                .backgroundColor('rgba(16,185,129,0.28)')
                .onClick(() => {
                  this.onOpenViewer(w);
                })
                Text('已存')
                  .fontSize(10)
                  .fontColor('#6EE7B7')
              } else {
                SaveButton({
                  icon: SaveIconStyle.LINES,
                  buttonType: ButtonType.Circle,
                })
                  .width(42)
                  .height(42)
                  .iconSize(19)
                  .backgroundColor('#262830')
                  .iconColor(Color.White)
                  .enabled(!this.busySavingGallery)
                  .onClick((_ev: ClickEvent, result: SaveButtonOnClickResult) => {
                    if (result === SaveButtonOnClickResult.SUCCESS) {
                      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
                      const target = w.mediaType === 'video' ? 0 : this.slideIndex;
                      this.onSaveSelectedToGallery(ctx, w, [target]);
                    }
                  })
                Text('保存')
                  .fontSize(10)
                  .fontColor(Color.White)
              }
            }

            // Full Interactive Viewer (Zoom / Multi-Select / Live Photo / MP3)
            Column({ space: 3 }) {
              Button({ type: ButtonType.Circle }) {
                SymbolGlyph($r('sys.symbol.full_screen_fill'))
                  .fontSize(17)
                  .fontColor([Color.White])
              }
              .width(42)
              .height(42)
              .backgroundColor('rgba(24,24,28,0.58)')
              .onClick(() => {
                this.onOpenViewer(w);
              })
              Text('详情')
                .fontSize(10)
                .fontColor('rgba(255,255,255,0.88)')
            }
          }
          .alignItems(HorizontalAlign.Center)
        }
        .width('100%')
        .alignItems(VerticalAlign.Bottom)
        .padding({
          left: 16,
          right: 12,
          bottom: this.bottomDockClearance(),
        })
        .hitTestBehavior(HitTestMode.Transparent)
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#000000')
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      // Main Vertical Single-Work Douyin Feed
      if (this.feedCount === 0) {
        Column({ space: 12 }) {
          SymbolGlyph($r('sys.symbol.play_square'))
            .fontSize(34)
            .fontColor(['rgba(255,255,255,0.6)'])
          Text(`当前「${FEED_FILTER_LABELS[this.filterIndex]}」暂无作品`)
            .fontSize(14)
            .fontColor('rgba(255,255,255,0.75)')
          Button('返回网格画廊')
            .height(36)
            .fontSize(13)
            .fontColor(Color.White)
            .backgroundColor('#262830')
            .borderRadius(18)
            .padding({ left: 18, right: 18 })
            .onClick(() => {
              this.onExitFeed();
            })
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .backgroundColor('#000000')
      } else {
        Swiper(this.verticalSwiperController) {
          LazyForEach(this.feedSource, (w: AwemeWork, idx: number) => {
            this.feedCard(w, idx)
          }, (w: AwemeWork, idx: number) => `feed_${w.awemeId}_${idx}_${this.filterIndex}_${this.sortMode}`)
        }
        .width('100%')
        .height('100%')
        .vertical(true)
        .index(this.currentIndex)
        .cachedCount(1)
        .indicator(false)
        .loop(false)
        .duration(380)
        .curve(curves.interpolatingSpring(0, 1, 155, 25))
        .effectMode(EdgeEffect.Spring)
        .onChange((idx: number) => {
          if (idx !== this.currentIndex) {
            this.currentIndex = idx;
            this.activateIndex(idx);
          }
        })
      }

      // Top Subtle Gradient Scrim + Floating Mode/Filter Bar
      Row({ space: 8 }) {
        Button({ type: ButtonType.Capsule }) {
          Row({ space: 4 }) {
            SymbolGlyph($r('sys.symbol.square_grid_2x2'))
              .fontSize(13)
              .fontColor([Color.White])
            Text('网格')
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(Color.White)
              .maxLines(1)
          }
          .padding({ left: 10, right: 11 })
        }
        .height(32)
        .backgroundColor('rgba(24,24,28,0.68)')
        .flexShrink(0)
        .onClick(() => {
          this.onExitFeed();
        })

        Scroll(this.filterChipScroller) {
          Row({ space: 6 }) {
            ForEach([0, 1, 2, 3, 4], (idx: number) => {
              Button({ type: ButtonType.Capsule }) {
                Text(FEED_FILTER_LABELS[idx])
                  .fontSize(12)
                  .fontWeight(this.filterIndex === idx ? FontWeight.Bold : FontWeight.Normal)
                  .fontColor(this.filterIndex === idx ? Color.White : 'rgba(255,255,255,0.72)')
                  .maxLines(1)
                  .padding({ left: 10, right: 10 })
              }
              .height(30)
              .backgroundColor(
                this.filterIndex === idx ? 'rgba(255,255,255,0.24)' : 'rgba(24,24,28,0.48)'
              )
              .flexShrink(0)
              .onClick(() => {
                if (this.filterIndex !== idx) {
                  this.filterIndex = idx;
                  this.rebuildFeed(true);
                  this.verticalSwiperController.changeIndex(0, false);
                }
              })
            }, (idx: number) => `feed_fchip_${idx}`)
          }
          .padding({ right: 8 })
        }
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .fadingEdge(true, { fadingEdgeLength: LengthMetrics.vp(14) })
        .layoutWeight(1)

        if (this.feedCount > 0) {
          Text(`${this.currentIndex + 1}/${this.feedCount}`)
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor('rgba(255,255,255,0.88)')
            .padding({ left: 9, right: 9, top: 6, bottom: 6 })
            .backgroundColor('rgba(24,24,28,0.62)')
            .borderRadius(14)
            .flexShrink(0)
        }
      }
      .width('100%')
      .padding({
        left: 12,
        right: 12,
        top: this.topSafeHeight + 8,
        bottom: 14,
      })
      .linearGradient({
        direction: GradientDirection.Top,
        colors: [['rgba(0,0,0,0)', 0.0], ['rgba(0,0,0,0.58)', 1.0]],
      })
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#000000')
    .onAreaChange((_o: Area, n: Area) => {
      const nw = Number(n.width);
      const nh = Number(n.height);
      if (nw > 40 && nh > 40) {
        this.stageW = nw;
        this.stageH = nh;
      }
    })
  }
}
