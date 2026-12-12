import { common } from '@kit.AbilityKit';
import { LengthMetrics } from '@kit.ArkUI';
import { fileIo as fs, fileUri } from '@kit.CoreFileKit';
import { media } from '@kit.MediaKit';
import { MovingPhotoView, MovingPhotoViewController, photoAccessHelper } from '@kit.MediaLibraryKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  AwemeWork,
  CommentImageItem,
  CommentItem,
  GalleryTag,
  MediaAssetItem,
  WorkFilterType,
  WorkSortMode,
} from '../model/DouyinModels';
import { MediaDownloadService } from '../service/MediaDownloadService';
import { ArrayDataSource } from '../utils/ArrayDataSource';
import { HapticHelper } from '../utils/HapticHelper';
import { formatCompactCount } from '../utils/JsonHelper';
import {
  cleanImageUrl,
  formatMediaTime,
  gridCoverUrl,
  isDouyinVideoUrlExpired,
  thumbSourceSize,
  viewerSourceSize,
} from '../utils/MediaUrls';
import {
  SPRING_HEART_BURST,
  SPRING_POP_IN,
  SPRING_SHEET_ENTER,
  SPRING_SHEET_EXIT,
  activeSwipeFeedCurve,
  activeSwipePageCurve,
  glassUltraThinLens,
  springBadgeTransition,
  springSheetSlideUpTransition,
} from '../utils/ThemeAndSpring';
import { CommentPanelContent } from './CommentPanelContent';

const FEED_FILTER_TYPES: WorkFilterType[] = ['all', 'favorited', 'video', 'gallery', 'live_photo', 'unsaved'];
const FEED_FILTER_LABELS: string[] = ['全部', '收藏', '视频', '图文', '实况', '未存'];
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
  @StorageProp('isDarkMode') isDarkMode: boolean = false;
  @StorageProp('motionStyle') motionStyle: string = 'bouncy';

  @Prop @Watch('onWorksUpdated') works: AwemeWork[] = [];
  @Prop allTags: GalleryTag[] = [];
  @Prop initialSortMode: WorkSortMode = 'parsed';
  @Prop @Watch('onActiveChanged') isActive: boolean = false;
  @Prop busySavingGallery: boolean = false;
  @Prop busySharing: boolean = false;
  @Prop liveAutoLoop: boolean = true;
  @Prop cacheDir: string = '';
  @Prop @Watch('onSavedTickChanged') savedUpdateTick: number = 0;
  @Prop @Watch('onJumpWorkChanged') jumpWorkId: string = '';
  @Prop @Watch('onJumpWorkChanged') jumpTick: number = 0;
  @Prop @Watch('onCloseDrawerTickChanged') closeDrawerTick: number = 0;

  // Shared comment state for the Douyin-style bottom half-screen comment drawer
  @Prop commentsTargetId: string = '';
  @Prop comments: CommentItem[] = [];
  @Prop commentImages: CommentImageItem[] = [];
  @Prop commentVoiceCount: number = 0;
  @Prop commentsLoading: boolean = false;
  @Prop commentsLoadingMore: boolean = false;
  @Prop commentsHasMore: boolean = false;
  @Prop commentsRateLimited: boolean = false;
  @Prop loadingReplyCid: string = '';
  @Prop commentsWarning: string = '';
  @Prop busySavingCommentImages: boolean = false;
  @Link previewCommentImage: CommentImageItem | null;

  @State filterIndex: number = 0;
  @State activeTagFilterId: string = '';
  @State sortMode: WorkSortMode = 'parsed';
  @State currentIndex: number = 0;
  @State slideIndex: number = 0;
  @State feedCount: number = 0;
  @State captionExpanded: boolean = false;
  @State hydratedTick: number = 0;
  @State muted: boolean = false;
  @State cleanMode: boolean = false;
  @State fastForward2x: boolean = false;

  // Douyin-style bottom comment drawer state
  @State commentDrawerOpen: boolean = false;
  @State drawerDragY: number = 0;

  // Double-tap heart burst animation state
  @State heartBurstVisible: boolean = false;
  @State heartBurstX: number = 180;
  @State heartBurstY: number = 340;
  @State heartBurstScale: number = 0.2;
  @State heartBurstOpacity: number = 0;
  @State heartBurstAngle: number = -10;
  @State favRailScale: number = 1.0;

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

  // Live Photo inline playback state
  @State activeMovingPhoto: photoAccessHelper.MovingPhoto | undefined = undefined;
  @State loadedLiveKey: string = '';

  private feedWorks: AwemeWork[] = [];
  private feedSource: ArrayDataSource<AwemeWork> = new ArrayDataSource<AwemeWork>();
  private verticalSwiperController: SwiperController = new SwiperController();
  private filterChipScroller: Scroller = new Scroller();
  private drawerCommentsScroller: Scroller = new Scroller();
  private movingPhotoController: MovingPhotoViewController = new MovingPhotoViewController();
  private downloader: MediaDownloadService = MediaDownloadService.getInstance();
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
  private liveLoadSeq: number = 0;
  private heartTimerId: number = -1;

  onHydrateWork: (work: AwemeWork) => AwemeWork = (w: AwemeWork) => w;
  onRefreshWork: (work: AwemeWork) => Promise<AwemeWork | null> = async () => null;
  onEnsureSlideCached: (work: AwemeWork, slideIndex: number) => Promise<boolean> = async () => false;
  onSaveSelectedToGallery: (
    context: common.UIAbilityContext,
    work: AwemeWork,
    indices: number[]
  ) => void = (_c: common.UIAbilityContext, _w: AwemeWork, _idx: number[]) => {};
  onShareWorkAssets: (
    context: common.UIAbilityContext,
    work: AwemeWork,
    indices: number[]
  ) => void = (_c: common.UIAbilityContext, _w: AwemeWork, _idx: number[]) => {};
  onSetFavorite: (work: AwemeWork, fav: boolean) => void = (_w: AwemeWork, _f: boolean) => {};
  onOpenTagSheet: (work: AwemeWork) => void = (_w: AwemeWork) => {};
  onOpenViewer: (work: AwemeWork) => void = (_w: AwemeWork) => {};
  onOpenAuthor: (work: AwemeWork) => void = (_w: AwemeWork) => {};
  onRequestComments: (awemeId: string, forceRefresh: boolean) => void = (_id: string, _f: boolean) => {};
  onLoadMoreComments: () => void = () => {};
  onToggleOrLoadReplies: (cid: string, loadMore: boolean) => void = (_c: string, _m: boolean) => {};
  onSaveCommentImages: (ctx: common.UIAbilityContext, keys: string[]) => void = () => {};
  onShareCommentImages: (ctx: common.UIAbilityContext, keys: string[]) => void = () => {};
  onOpenFullCommentsTab: (awemeId: string) => void = (_id: string) => {};
  onToggleDockHidden: (hidden: boolean) => void = (_h: boolean) => {};
  onExitRoam: () => void = () => {};
  onCommentDrawerStateChange: (open: boolean) => void = (_o: boolean) => {};

  onCloseDrawerTickChanged(): void {
    if (this.commentDrawerOpen) {
      this.closeCommentDrawer();
    } else if (this.cleanMode) {
      this.setCleanMode(false);
    }
  }

  aboutToAppear(): void {
    this.sortMode = this.initialSortMode;
    this.rebuildFeed(true);
    if (this.jumpWorkId) {
      for (let i = 0; i < this.feedWorks.length; i++) {
        if (this.feedWorks[i].awemeId === this.jumpWorkId) {
          this.currentIndex = i;
          this.activateIndex(i);
          break;
        }
      }
    }
  }

  aboutToDisappear(): void {
    this.videoLoadSeq += 1;
    this.bgmLoadSeq += 1;
    this.liveLoadSeq += 1;
    if (this.heartTimerId >= 0) {
      clearTimeout(this.heartTimerId);
      this.heartTimerId = -1;
    }
    this.releaseVideoPlayer();
    this.releaseBgmPlayer();
  }

  onWorksUpdated(): void {
    this.rebuildFeed(false);
  }

  onSavedTickChanged(): void {
    this.hydratedTick += 1;
  }

  onJumpWorkChanged(): void {
    if (!this.jumpWorkId) {
      return;
    }
    this.filterIndex = 0;
    this.activeTagFilterId = '';
    this.rebuildFeed(false);
    for (let i = 0; i < this.feedWorks.length; i++) {
      if (this.feedWorks[i].awemeId === this.jumpWorkId) {
        this.currentIndex = i;
        this.verticalSwiperController.changeIndex(i, SwiperAnimationMode.NO_ANIMATION);
        this.activateIndex(i);
        break;
      }
    }
  }

  onActiveChanged(): void {
    if (!this.isActive) {
      this.setFastForward(false);
      this.pauseAllAudio();
      if (this.cleanMode) {
        this.cleanMode = false;
        this.onToggleDockHidden(false);
      }
      if (this.commentDrawerOpen) {
        this.closeCommentDrawer();
      }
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
    try {
      this.movingPhotoController.stopPlayback();
    } catch {
      // ignore
    }
  }

  private resumeActiveMedia(): void {
    const cur = this.activeWork();
    if (!cur || !this.isActive) {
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
    } else {
      if (this.hasWorkMusic(cur) && !this.muted && !this.bgmUserPaused) {
        if (this.bgmPlayer) {
          try {
            void this.bgmPlayer.play();
          } catch {
            // ignore
          }
        } else {
          void this.startBgmForWork(cur);
        }
      }
      this.prepareLiveSlideIfNeeded(cur, this.slideIndex);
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

  private workTagColors(w: AwemeWork): string[] {
    if (!Array.isArray(w.tagIds) || w.tagIds.length === 0) {
      return [];
    }
    const colors: string[] = [];
    for (let i = 0; i < w.tagIds.length && colors.length < 3; i++) {
      const tid = w.tagIds[i];
      for (let j = 0; j < this.allTags.length; j++) {
        if (this.allTags[j].id === tid) {
          colors.push(this.allTags[j].color);
          break;
        }
      }
    }
    return colors;
  }

  private rebuildFeed(resetIndex: boolean): void {
    const curId = !resetIndex && this.currentIndex < this.feedWorks.length
      ? this.feedWorks[this.currentIndex].awemeId
      : '';
    const fType = FEED_FILTER_TYPES[this.filterIndex] || 'all';
    const list: AwemeWork[] = [];
    for (let i = 0; i < this.works.length; i++) {
      const w = this.works[i];
      if (this.activeTagFilterId) {
        if (!Array.isArray(w.tagIds) || w.tagIds.indexOf(this.activeTagFilterId) < 0) {
          continue;
        }
      } else {
        if (fType === 'favorited' && !w.favorited) {
          continue;
        }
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
      }
      list.push(w);
    }
    if (this.sortMode === 'parsed_asc') {
      list.reverse();
    } else if (this.sortMode === 'likes') {
      list.sort((a: AwemeWork, b: AwemeWork) => b.likeCount - a.likeCount);
    } else if (this.sortMode === 'publish') {
      list.sort((a: AwemeWork, b: AwemeWork) => b.createTime - a.createTime);
    } else if (this.sortMode === 'publish_asc') {
      list.sort((a: AwemeWork, b: AwemeWork) => a.createTime - b.createTime);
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
    this.setFastForward(false);
    this.activeMovingPhoto = undefined;
    this.loadedLiveKey = '';
    this.liveLoadSeq += 1;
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

    if (this.commentDrawerOpen) {
      this.onRequestComments(work.awemeId, false);
    }

    if (!this.isActive) {
      return;
    }
    if (work.mediaType === 'video') {
      if (this.videoSurfaceId) {
        void this.startVideoPlaybackFor(work);
      }
    } else {
      if (this.hasWorkMusic(work) && !this.muted) {
        void this.startBgmForWork(work);
      }
      this.prepareLiveSlideIfNeeded(work, this.slideIndex);
    }
  }

  // ---------------------------------------------------------------- Live Photo Inline Playback

  private prepareLiveSlideIfNeeded(work: AwemeWork, sIdx: number): void {
    if (!this.isActive || work.mediaType === 'video' || !this.cacheDir) {
      return;
    }
    if (sIdx < 0 || sIdx >= work.assets.length) {
      return;
    }
    const asset = work.assets[sIdx];
    const liveKey = `${work.awemeId}_${sIdx}`;
    if (asset.kind !== 'live_photo') {
      this.activeMovingPhoto = undefined;
      this.loadedLiveKey = '';
      return;
    }
    if (this.loadedLiveKey === liveKey && this.activeMovingPhoto !== undefined) {
      return;
    }
    this.liveLoadSeq += 1;
    const seq = this.liveLoadSeq;
    void this.loadLivePhotoAsync(work, sIdx, liveKey, seq);
  }

  private async loadLivePhotoAsync(
    work: AwemeWork,
    sIdx: number,
    liveKey: string,
    seq: number
  ): Promise<void> {
    try {
      const asset = work.assets[sIdx];
      if (!asset) {
        return;
      }
      if (!asset.localImagePath) {
        await this.onEnsureSlideCached(work, sIdx);
      }
      if (seq !== this.liveLoadSeq || !this.isActive || !asset.localImagePath) {
        return;
      }
      const pair = await this.downloader.extractLiveSlideForViewer(
        asset.localImagePath,
        asset.localVideoPath,
        this.cacheDir,
        `feed_${liveKey}`
      );
      if (seq !== this.liveLoadSeq || !this.isActive || !pair[0] || !pair[1]) {
        return;
      }
      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const mp = await photoAccessHelper.MediaAssetManager.loadMovingPhoto(
        ctx,
        fileUri.getUriFromPath(pair[0]),
        fileUri.getUriFromPath(pair[1])
      );
      if (seq !== this.liveLoadSeq || !this.isActive) {
        return;
      }
      this.activeMovingPhoto = mp;
      this.loadedLiveKey = liveKey;
    } catch {
      // gracefully stay on static high-res frame
    }
  }

  // ---------------------------------------------------------------- Double-Tap Favorite Burst

  private triggerDoubleTapFavorite(work: AwemeWork, localX: number, localY: number): void {
    HapticHelper.medium();
    this.onSetFavorite(work, true);
    this.heartBurstX = Math.max(44, Math.min(this.stageW - 44, localX));
    this.heartBurstY = Math.max(80, Math.min(this.stageH - 120, localY));
    this.heartBurstAngle = Math.round((Math.random() - 0.5) * 28);
    this.heartBurstScale = 0.22;
    this.heartBurstOpacity = 1.0;
    this.heartBurstVisible = true;
    this.hydratedTick += 1;

    this.getUIContext().animateTo({ curve: SPRING_HEART_BURST }, () => {
      this.heartBurstScale = 1.18;
    });
    this.pulseFavRailIcon();

    if (this.heartTimerId >= 0) {
      clearTimeout(this.heartTimerId);
    }
    this.heartTimerId = setTimeout(() => {
      this.heartTimerId = -1;
      this.getUIContext().animateTo({
        duration: 280,
        curve: Curve.EaseOut,
        onFinish: () => {
          this.heartBurstVisible = false;
        },
      }, () => {
        this.heartBurstScale = 1.55;
        this.heartBurstOpacity = 0;
      });
    }, 460);
  }

  private pulseFavRailIcon(): void {
    this.favRailScale = 1.32;
    this.getUIContext().animateTo({ curve: SPRING_HEART_BURST }, () => {
      this.favRailScale = 1.0;
    });
  }

  // ---------------------------------------------------------------- Douyin Bottom Comment Drawer

  private openCommentDrawerFor(work: AwemeWork): void {
    HapticHelper.light();
    if (this.cleanMode) {
      this.setCleanMode(false);
    }
    this.onRequestComments(work.awemeId, false);
    this.drawerDragY = 0;
    this.onCommentDrawerStateChange(true);
    this.getUIContext().animateTo({ curve: SPRING_SHEET_ENTER }, () => {
      this.commentDrawerOpen = true;
    });
  }

  private closeCommentDrawer(): void {
    if (!this.commentDrawerOpen) {
      return;
    }
    HapticHelper.light();
    this.onCommentDrawerStateChange(false);
    this.getUIContext().animateTo({ curve: SPRING_SHEET_EXIT }, () => {
      this.commentDrawerOpen = false;
      this.drawerDragY = 0;
    });
  }

  private setCleanMode(active: boolean): void {
    if (this.cleanMode === active) {
      return;
    }
    this.getUIContext().animateTo({ curve: SPRING_POP_IN }, () => {
      this.cleanMode = active;
    });
  }

  // ---------------------------------------------------------------- Video Playback & 2x Fast Forward

  private setFastForward(active: boolean): void {
    if (this.fastForward2x === active) {
      return;
    }
    if (active) {
      HapticHelper.medium();
    } else {
      HapticHelper.tick();
    }
    this.fastForward2x = active;
    if (this.videoPlayer && this.videoPlaying) {
      try {
        this.videoPlayer.setSpeed(
          active
            ? media.PlaybackSpeed.SPEED_FORWARD_2_00_X
            : media.PlaybackSpeed.SPEED_FORWARD_1_00_X
        );
      } catch {
        // ignore
      }
    }
  }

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
    const sh = Math.max(120, this.commentDrawerOpen ? Math.round(this.stageH * 0.34) : this.stageH);
    const vw = this.videoNaturalW > 0 ? this.videoNaturalW : 9;
    const vh = this.videoNaturalH > 0 ? this.videoNaturalH : 16;
    const ratio = Math.min(sw / vw, sh / vh);
    return [Math.max(1, Math.round(vw * ratio)), Math.max(1, Math.round(vh * ratio))];
  }

  private onVideoSurfaceReady(surfaceId: string): void {
    this.videoSurfaceId = surfaceId;
    const cur = this.activeWork();
    if (cur && cur.mediaType === 'video' && this.isActive) {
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
    if (!this.videoSurfaceId || work.mediaType !== 'video' || !this.isActive) {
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
            void player.prepare();
          } catch {
            void this.handleVideoError(work);
          }
        } else if (state === 'prepared') {
          try {
            player.videoScaleType = media.VideoScaleType.VIDEO_SCALE_TYPE_FIT;
          } catch {
            // ignore
          }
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
          if (this.fastForward2x) {
            try {
              player.setSpeed(media.PlaybackSpeed.SPEED_FORWARD_2_00_X);
            } catch {
              // ignore
            }
          }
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
        // fallback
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
    // Bottom HdsTabs dock auto-hides upon entering Roam, giving true edge-to-edge full-screen playback
    const base = this.bottomSafeHeight > 0 ? this.bottomSafeHeight : 16;
    return base + 14;
  }

  private handleStageSingleTap(w: AwemeWork, idx: number): void {
    if (this.commentDrawerOpen) {
      this.closeCommentDrawer();
      return;
    }
    if (this.cleanMode) {
      this.setCleanMode(false);
      return;
    }
    if (idx !== this.currentIndex) {
      return;
    }
    if (w.mediaType === 'video') {
      this.toggleVideoPlay();
    } else if (this.hasWorkMusic(w)) {
      this.toggleBgmPlay();
    }
  }

  private handleStageDoubleTap(w: AwemeWork, idx: number, event: GestureEvent): void {
    if (this.commentDrawerOpen) {
      this.closeCommentDrawer();
      return;
    }
    if (idx !== this.currentIndex) {
      return;
    }
    const f = event.fingerList.length > 0 ? event.fingerList[0] : undefined;
    const lx = (f && f.localX > 0) ? f.localX : this.stageW / 2;
    const ly = (f && f.localY > 0) ? f.localY : this.stageH * 0.45;
    this.triggerDoubleTapFavorite(w, lx, ly);
  }

  // ---------------------------------------------------------------- Builders

  @Builder
  slideVisual(w: AwemeWork, asset: MediaAssetItem, sIdx: number, isCurrentWork: boolean) {
    Stack({ alignContent: Alignment.Center }) {
      if (
        isCurrentWork &&
        asset.kind === 'live_photo' &&
        this.loadedLiveKey === `${w.awemeId}_${sIdx}` &&
        this.activeMovingPhoto !== undefined
      ) {
        MovingPhotoView({
          movingPhoto: this.activeMovingPhoto,
          controller: this.movingPhotoController,
        })
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Contain)
          .muted(this.muted || this.liveAutoLoop)
          .repeatPlay(this.liveAutoLoop)
      } else {
        if (!asset.localImagePath) {
          Image(sIdx === 0 ? gridCoverUrl(w) : this.resolveSlideSrc(asset, gridCoverUrl(w)))
            .width('100%')
            .height('100%')
            .objectFit(ImageFit.Contain)
            .sourceSize(thumbSourceSize(asset))
            .autoResize(true)
            .interpolation(ImageInterpolation.Low)
            .draggable(false)
        }

        Image(this.resolveSlideSrc(asset, gridCoverUrl(w)))
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Contain)
          .sourceSize(viewerSourceSize(asset))
          .autoResize(true)
          .interpolation(ImageInterpolation.Medium)
          .draggable(false)
      }
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  feedCard(w: AwemeWork, idx: number) {
    Stack({ alignContent: Alignment.Bottom }) {
      // 1) Media Stage — smoothly shrinks into top 34% when Douyin Comment Drawer is open!
      Column() {
        Stack({ alignContent: Alignment.Center }) {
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
                } else if ((this.videoUserPaused || (!this.videoPlaying && this.videoFirstFrame)) && !this.commentDrawerOpen) {
                  Column() {
                    SymbolGlyph($r('sys.symbol.play_fill'))
                      .fontSize(34)
                      .fontColor(['rgba(255,255,255,0.94)'])
                  }
                  .width(66)
                  .height(66)
                  .borderRadius(33)
                  .justifyContent(FlexAlign.Center)
                  .systemMaterial(glassUltraThinLens(false, false, 'rgba(0,0,0,0.35)'))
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
            // Long-press 2.0x fast-forward belongs strictly on videos, never on horizontal gallery Swipers
            .gesture(
              GestureGroup(
                GestureMode.Parallel,
                LongPressGesture({ duration: 350 })
                  .onAction(() => {
                    if (idx === this.currentIndex && !this.commentDrawerOpen) {
                      this.setFastForward(true);
                    }
                  })
                  .onActionEnd(() => {
                    this.setFastForward(false);
                  })
                  .onActionCancel(() => {
                    this.setFastForward(false);
                  }),
                GestureGroup(
                  GestureMode.Exclusive,
                  TapGesture({ count: 2, distanceThreshold: 24 })
                    .onAction((ev: GestureEvent) => {
                      this.handleStageDoubleTap(w, idx, ev);
                    }),
                  TapGesture({ count: 1, distanceThreshold: 12 })
                    .onAction(() => {
                      this.handleStageSingleTap(w, idx);
                    })
                )
              )
            )
          } else if (w.assets.length > 1 && this.hydratedTick >= 0) {
            // Isolated multi-image horizontal Swiper with zero competing parent LongPressGesture or re-bound .index()
            Stack({ alignContent: Alignment.Center }) {
              RoamGallerySwiper({
                work: w,
                assets: w.assets,
                initialSlide: this.workSlideMap.get(w.awemeId) ?? 0,
                isCurrentWork: idx === this.currentIndex,
                disableSwipe: this.commentDrawerOpen,
                muted: this.muted,
                liveAutoLoop: this.liveAutoLoop,
                loadedLiveKey: this.loadedLiveKey,
                activeMovingPhoto: $activeMovingPhoto,
                movingPhotoController: this.movingPhotoController,
                onSlideChanged: (sIdx: number) => {
                  this.workSlideMap.set(w.awemeId, sIdx);
                  if (idx === this.currentIndex) {
                    this.slideIndex = sIdx;
                    this.prepareLiveSlideIfNeeded(w, sIdx);
                  }
                },
                onSingleTap: () => {
                  this.handleStageSingleTap(w, idx);
                },
                onDoubleTap: (ev: GestureEvent) => {
                  this.handleStageDoubleTap(w, idx, ev);
                },
              })

              if (idx === this.currentIndex && this.hasWorkMusic(w) && this.bgmUserPaused && !this.commentDrawerOpen) {
                Column() {
                  SymbolGlyph($r('sys.symbol.play_fill'))
                    .fontSize(34)
                    .fontColor(['rgba(255,255,255,0.94)'])
                }
                .width(66)
                .height(66)
                .borderRadius(33)
                .justifyContent(FlexAlign.Center)
                .systemMaterial(glassUltraThinLens(false, false, 'rgba(0,0,0,0.35)'))
                .hitTestBehavior(HitTestMode.None)
                .transition(springBadgeTransition())
              }
            }
            .width('100%')
            .height('100%')
          } else {
            Stack({ alignContent: Alignment.Center }) {
              if (w.assets.length > 0) {
                this.slideVisual(w, w.assets[0], 0, idx === this.currentIndex)
              } else {
                Image(gridCoverUrl(w))
                  .width('100%')
                  .height('100%')
                  .objectFit(ImageFit.Contain)
                  .draggable(false)
              }

              if (idx === this.currentIndex && this.hasWorkMusic(w) && this.bgmUserPaused && !this.commentDrawerOpen) {
                Column() {
                  SymbolGlyph($r('sys.symbol.play_fill'))
                    .fontSize(34)
                    .fontColor(['rgba(255,255,255,0.94)'])
                }
                .width(66)
                .height(66)
                .borderRadius(33)
                .justifyContent(FlexAlign.Center)
                .systemMaterial(glassUltraThinLens(false, false, 'rgba(0,0,0,0.35)'))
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
                  .onAction((ev: GestureEvent) => {
                    this.handleStageDoubleTap(w, idx, ev);
                  }),
                TapGesture({ count: 1, distanceThreshold: 12 })
                  .onAction(() => {
                    this.handleStageSingleTap(w, idx);
                  })
              )
            )
          }
        }
        .width('100%')
        .height(this.commentDrawerOpen ? '34%' : '100%')
        .padding({ top: this.commentDrawerOpen ? this.topSafeHeight : 0 })
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Start)

      // 2) Bottom Gradient Scrim (hidden in cleanMode & commentDrawerOpen)
      if (!this.cleanMode && !this.commentDrawerOpen) {
        Column()
          .width('100%')
          .height(265)
          .linearGradient({
            direction: GradientDirection.Bottom,
            colors: [['rgba(0,0,0,0)', 0.0], ['rgba(0,0,0,0.74)', 1.0]],
          })
          .hitTestBehavior(HitTestMode.None)
      }

      // 3) Bottom Metadata + Right-Side Liquid Glass Action Rail
      if (!this.cleanMode && !this.commentDrawerOpen) {
        Row({ space: 12 }) {
          // Bottom-Left Metadata & Caption
          Column({ space: 7 }) {
            // Gallery Slide Segmented Progress Bars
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

            // Author Handle + Tag Dots
            Row({ space: 6 }) {
              Text(`@${w.authorName || '抖音作者'}`)
                .fontSize(15)
                .fontWeight(FontWeight.Bold)
                .fontColor(Color.White)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .textShadow({ radius: 5, color: 'rgba(0,0,0,0.65)', offsetX: 0, offsetY: 1 })

              if (this.workTagColors(w).length > 0) {
                Row({ space: 3 }) {
                  ForEach(this.workTagColors(w), (hex: string, ti: number) => {
                    Circle().width(7).height(7).fill(hex).stroke(Color.White).strokeWidth(0.8)
                  }, (hex: string, ti: number) => `ftag_${w.awemeId}_${ti}_${hex}`)
                }
                .padding({ left: 6, right: 6, top: 3, bottom: 3 })
                .backgroundColor('rgba(255,255,255,0.16)')
                .borderRadius(8)
              }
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
                .textShadow({ radius: 4, color: 'rgba(0,0,0,0.60)', offsetX: 0, offsetY: 1 })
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
                .fontColor(w.isLivePhoto ? '#FDE68A' : 'rgba(255,255,255,0.92)')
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

              if (this.hasWorkMusic(w) || w.mediaType === 'video') {
                Row({ space: 3 }) {
                  SymbolGlyph(
                    this.muted
                      ? $r('sys.symbol.speaker_slash_fill')
                      : $r('sys.symbol.speaker_wave_2_fill')
                  )
                    .fontSize(11)
                    .fontColor([this.muted ? '#FCA5A5' : '#93C5FD'])
                  Text(this.muted ? '已静音' : (w.musicTitle || '原声'))
                    .fontSize(10)
                    .fontColor('rgba(255,255,255,0.86)')
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .constraintSize({ maxWidth: 88 })
                }
                .padding({ left: 7, right: 8, top: 3, bottom: 3 })
                .backgroundColor('rgba(255,255,255,0.14)')
                .borderRadius(10)
                .onClick(() => {
                  this.toggleMute();
                })
              }
            }

            // Slim Video Scrubber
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

          // Bottom-Right Douyin-Style Liquid Glass Action Rail
          Column({ space: 13 }) {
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

            // Favorite Heart (double-tap or tap here)
            Column({ space: 3 }) {
              Button({ type: ButtonType.Circle }) {
                SymbolGlyph(w.favorited ? $r('sys.symbol.heart_fill') : $r('sys.symbol.heart'))
                  .fontSize(21)
                  .fontColor([w.favorited ? '#FB7185' : Color.White])
                  .scale({ x: idx === this.currentIndex ? this.favRailScale : 1, y: idx === this.currentIndex ? this.favRailScale : 1 })
              }
              .width(42)
              .height(42)
              .backgroundColor(w.favorited ? 'rgba(251,113,133,0.22)' : 'rgba(20,22,28,0.44)')
              .border({
                width: 0.7,
                color: w.favorited ? 'rgba(251,113,133,0.55)' : 'rgba(255,255,255,0.22)',
              })
              .onClick(() => {
                this.onSetFavorite(w, !w.favorited);
                this.hydratedTick += 1;
                this.pulseFavRailIcon();
              })
              Text(w.favorited ? '已收藏' : (w.likeCount > 0 ? formatCompactCount(w.likeCount) : '收藏'))
                .fontSize(10.5)
                .fontColor(w.favorited ? '#FDA4AF' : Color.White)
                .textShadow({ radius: 5, color: 'rgba(0,0,0,0.70)', offsetX: 0, offsetY: 1 })
            }

            // Comments (opens Douyin-style bottom half-screen drawer right here!)
            Column({ space: 3 }) {
              Button({ type: ButtonType.Circle }) {
                SymbolGlyph($r('sys.symbol.message'))
                  .fontSize(20)
                  .fontColor([Color.White])
              }
              .width(42)
              .height(42)
              .backgroundColor('rgba(20,22,28,0.44)')
              .border({ width: 0.7, color: 'rgba(255,255,255,0.22)' })
              .onClick(() => {
                this.openCommentDrawerFor(w);
              })
              Text(w.commentCount > 0 ? formatCompactCount(w.commentCount) : '评论')
                .fontSize(10.5)
                .fontColor(Color.White)
                .textShadow({ radius: 5, color: 'rgba(0,0,0,0.70)', offsetX: 0, offsetY: 1 })
            }

            // Tag Pill (color-coded organization)
            Column({ space: 3 }) {
              Button({ type: ButtonType.Circle }) {
                if (this.workTagColors(w).length > 0) {
                  Row({ space: 2 }) {
                    ForEach(this.workTagColors(w).slice(0, 2), (c: string, ti: number) => {
                      Circle().width(8).height(8).fill(c).stroke(Color.White).strokeWidth(0.8)
                    }, (c: string, ti: number) => `rtag_${ti}_${c}`)
                  }
                } else {
                  SymbolGlyph($r('sys.symbol.bookmark'))
                    .fontSize(19)
                    .fontColor([Color.White])
                }
              }
              .width(42)
              .height(42)
              .backgroundColor('rgba(20,22,28,0.44)')
              .border({ width: 0.7, color: 'rgba(255,255,255,0.22)' })
              .onClick(() => {
                this.onOpenTagSheet(w);
              })
              Text('标签')
                .fontSize(10.5)
                .fontColor('rgba(255,255,255,0.92)')
                .textShadow({ radius: 5, color: 'rgba(0,0,0,0.70)', offsetX: 0, offsetY: 1 })
            }

            // Direct System Share (Video -> Video, Live -> Live, Photo -> Photo, zero waste)
            Column({ space: 3 }) {
              Button({ type: ButtonType.Circle }) {
                if (this.busySharing) {
                  LoadingProgress().width(16).height(16).color(Color.White)
                } else {
                  SymbolGlyph($r('sys.symbol.share'))
                    .fontSize(19)
                    .fontColor([Color.White])
                }
              }
              .width(42)
              .height(42)
              .backgroundColor('rgba(20,22,28,0.44)')
              .border({ width: 0.7, color: 'rgba(255,255,255,0.22)' })
              .enabled(!this.busySharing)
              .onClick(() => {
                const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
                const target = w.mediaType === 'video' ? [0] : [this.slideIndex];
                this.onShareWorkAssets(ctx, w, target);
              })
              Text('分享')
                .fontSize(10.5)
                .fontColor('rgba(255,255,255,0.92)')
                .textShadow({ radius: 5, color: 'rgba(0,0,0,0.70)', offsetX: 0, offsetY: 1 })
            }

            // Save to System Album
            Column({ space: 3 }) {
              if (this.isCurrentTargetSaved(w)) {
                Button({ type: ButtonType.Circle }) {
                  SymbolGlyph($r('sys.symbol.checkmark_circle_fill'))
                    .fontSize(20)
                    .fontColor(['#6EE7B7'])
                }
                .width(42)
                .height(42)
                .backgroundColor(Color.Transparent)
                .systemMaterial(glassUltraThinLens(true, false, 'rgba(16,185,129,0.28)'))
                .onClick(() => {
                  this.onOpenViewer(w);
                })
                Text('已存')
                  .fontSize(10)
                  .fontColor('#6EE7B7')
              } else {
                Column() {
                  SaveButton({
                    icon: SaveIconStyle.LINES,
                    buttonType: ButtonType.Circle,
                  })
                    .width(42)
                    .height(42)
                    .iconSize(19)
                    .backgroundColor('#25272F')
                    .iconColor(Color.White)
                    .enabled(!this.busySavingGallery)
                    .onClick((_ev: ClickEvent, result: SaveButtonOnClickResult) => {
                      if (result === SaveButtonOnClickResult.SUCCESS) {
                        const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
                        const target = w.mediaType === 'video' ? 0 : this.slideIndex;
                        this.onSaveSelectedToGallery(ctx, w, [target]);
                      }
                    })
                }
                .borderRadius(22)
                .border({ width: 0.7, color: 'rgba(255,255,255,0.22)' })
                Text('保存')
                  .fontSize(10)
                  .fontColor(Color.White)
              }
            }

            // Full Interactive Viewer
            Column({ space: 3 }) {
              Button({ type: ButtonType.Circle }) {
                SymbolGlyph($r('sys.symbol.full_screen_fill'))
                  .fontSize(17)
                  .fontColor([Color.White])
              }
              .width(38)
              .height(38)
              .backgroundColor('rgba(20,22,28,0.44)')
              .border({ width: 0.7, color: 'rgba(255,255,255,0.22)' })
              .onClick(() => {
                this.onOpenViewer(w);
              })
              Text('详情')
                .fontSize(10)
                .fontColor('rgba(255,255,255,0.84)')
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
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#000000')
  }

  @Builder
  douyinCommentDrawer() {
    Column({ space: 8 }) {
      // Draggable Glass Header Handle
      Column({ space: 8 }) {
        Column()
          .width(38)
          .height(4)
          .borderRadius(2)
          .backgroundColor(this.isDarkMode ? 'rgba(255,255,255,0.28)' : 'rgba(15,23,42,0.20)')

        Row({ space: 8 }) {
          Text(
            this.comments.length > 0
              ? `${this.comments.length} 条评论${this.commentImages.length > 0 ? ` · ${this.commentImages.length} 图` : ''}`
              : '作品评论'
          )
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))
            .layoutWeight(1)

          if (this.activeWork() !== null) {
            Button({ type: ButtonType.Circle }) {
              SymbolGlyph($r('sys.symbol.arrow_clockwise'))
                .fontSize(14)
                .fontColor([$r('app.color.text_secondary')])
            }
            .width(30)
            .height(30)
            .backgroundColor($r('app.color.pill_bg'))
            .enabled(!this.commentsLoading)
            .onClick(() => {
              const cur = this.activeWork();
              if (cur) {
                this.onRequestComments(cur.awemeId, true);
              }
            })

            Button({ type: ButtonType.Capsule }) {
              Text('完整页')
                .fontSize(11)
                .fontColor($r('app.color.accent'))
                .padding({ left: 10, right: 10 })
            }
            .height(28)
            .backgroundColor($r('app.color.accent_soft'))
            .onClick(() => {
              const cur = this.activeWork();
              this.closeCommentDrawer();
              if (cur) {
                this.onOpenFullCommentsTab(cur.awemeId);
              }
            })
          }

          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.xmark'))
              .fontSize(14)
              .fontColor([$r('app.color.text_secondary')])
          }
          .width(30)
          .height(30)
          .backgroundColor($r('app.color.pill_bg'))
          .onClick(() => {
            this.closeCommentDrawer();
          })
        }
        .width('100%')
      }
      .width('100%')
      .padding({ left: 14, right: 14, top: 10, bottom: 2 })
      .gesture(
        PanGesture({ fingers: 1, direction: PanDirection.Down, distance: 8 })
          .onActionUpdate((ev: GestureEvent) => {
            this.drawerDragY = Math.max(0, ev.offsetY);
          })
          .onActionEnd((ev: GestureEvent) => {
            if (this.drawerDragY > 95 || ev.velocityY > 600) {
              this.closeCommentDrawer();
            } else {
              this.getUIContext().animateTo({ curve: SPRING_SHEET_ENTER }, () => {
                this.drawerDragY = 0;
              });
            }
          })
      )

      // Shared Comment List & Gallery Body
      Column() {
        CommentPanelContent({
          comments: this.comments,
          images: this.commentImages,
          voiceCount: this.commentVoiceCount,
          loading: this.commentsLoading,
          loadingMore: this.commentsLoadingMore,
          hasMore: this.commentsHasMore,
          rateLimited: this.commentsRateLimited,
          loadingReplyCid: this.loadingReplyCid,
          warningMsg: this.commentsWarning,
          busySavingImages: this.busySavingCommentImages,
          busySharing: this.busySharing,
          savedUpdateTick: this.savedUpdateTick,
          sheetMode: true,
          previewImage: $previewCommentImage,
          listScroller: this.drawerCommentsScroller,
          onToggleOrLoadReplies: (cid: string, more: boolean) => {
            this.onToggleOrLoadReplies(cid, more);
          },
          onLoadMoreComments: () => {
            this.onLoadMoreComments();
          },
          onRefreshComments: () => {
            const cur = this.activeWork();
            if (cur) {
              this.onRequestComments(cur.awemeId, true);
            }
          },
          onSaveSelectedToGallery: (ctx: common.UIAbilityContext, keys: string[]) => {
            this.onSaveCommentImages(ctx, keys);
          },
          onShareSelectedImages: (ctx: common.UIAbilityContext, keys: string[]) => {
            this.onShareCommentImages(ctx, keys);
          },
        })
      }
      .width('100%')
      .layoutWeight(1)
      .padding({ left: 12, right: 12 })
    }
    .width('100%')
    .height('66%')
    .borderRadius({ topLeft: 24, topRight: 24 })
    .clip(true)
    .translate({ y: this.drawerDragY })
    .backgroundColor(this.isDarkMode ? 'rgba(20,21,26,0.92)' : 'rgba(250,251,253,0.94)')
    .backgroundBlurStyle(BlurStyle.COMPONENT_THICK)
    .border({
      width: { top: 0.75 },
      color: this.isDarkMode ? 'rgba(255,255,255,0.14)' : 'rgba(15,23,42,0.08)',
    })
    .shadow({ radius: 24, color: 'rgba(0,0,0,0.36)', offsetY: -6 })
    .transition(springSheetSlideUpTransition())
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      // Main Vertical Single-Work Roam Feed
      if (this.feedCount === 0) {
        Column({ space: 12 }) {
          SymbolGlyph($r('sys.symbol.play_square'))
            .fontSize(36)
            .fontColor(['rgba(255,255,255,0.55)'])
          Text(
            this.activeTagFilterId
              ? '该标签下暂无作品'
              : `「${FEED_FILTER_LABELS[this.filterIndex] || '全部'}」暂无作品`
          )
            .fontSize(14)
            .fontColor('rgba(255,255,255,0.78)')
          Row({ space: 10 }) {
            if (this.filterIndex !== 0 || this.activeTagFilterId.length > 0) {
              Button('查看全部作品')
                .height(36)
                .fontSize(13)
                .fontColor(Color.White)
                .backgroundColor('#262830')
                .borderRadius(18)
                .padding({ left: 18, right: 18 })
                .onClick(() => {
                  this.filterIndex = 0;
                  this.activeTagFilterId = '';
                  this.rebuildFeed(true);
                })
            }
            Button('返回画廊')
              .height(36)
              .fontSize(13)
              .fontColor(Color.White)
              .backgroundColor($r('app.color.accent'))
              .borderRadius(18)
              .padding({ left: 18, right: 18 })
              .onClick(() => {
                this.onExitRoam();
              })
          }
          if (this.filterIndex === 0 && !this.activeTagFilterId) {
            Text('在画廊解析抖音作品后，来这里沉浸漫游')
              .fontSize(12)
              .fontColor('rgba(255,255,255,0.52)')
          }
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .backgroundColor('#000000')
      } else {
        Swiper(this.verticalSwiperController) {
          LazyForEach(this.feedSource, (w: AwemeWork, idx: number) => {
            this.feedCard(w, idx)
          }, (w: AwemeWork, idx: number) => `roam_${w.awemeId}_${idx}_${this.filterIndex}_${this.activeTagFilterId}_${this.sortMode}`)
        }
        .width('100%')
        .height('100%')
        .vertical(true)
        .index(this.currentIndex)
        .disableSwipe(this.commentDrawerOpen)
        .cachedCount(1)
        .indicator(false)
        .loop(false)
        .duration(280)
        .curve(activeSwipeFeedCurve(this.motionStyle))
        .effectMode(EdgeEffect.Spring)
        .onChange((idx: number) => {
          if (idx !== this.currentIndex) {
            this.currentIndex = idx;
            this.activateIndex(idx);
          }
        })
      }

      // Double-Tap Floating Favorite Heart Burst Overlay
      if (this.heartBurstVisible) {
        SymbolGlyph($r('sys.symbol.heart_fill'))
          .fontSize(84)
          .fontColor(['#FB7185'])
          .scale({ x: this.heartBurstScale, y: this.heartBurstScale })
          .opacity(this.heartBurstOpacity)
          .rotate({ z: 1, angle: this.heartBurstAngle })
          .position({ x: this.heartBurstX - 42, y: this.heartBurstY - 42 })
          .hitTestBehavior(HitTestMode.None)
          .zIndex(20)
      }

      // 2.0x Fast Forward Liquid Glass Indicator
      if (this.fastForward2x) {
        Row({ space: 6 }) {
          SymbolGlyph($r('sys.symbol.fast_forward'))
            .fontSize(13)
            .fontColor(['#FDE68A'])
          Text('2.0× 倍速播放中')
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(Color.White)
        }
        .padding({ left: 14, right: 14, top: 7, bottom: 7 })
        .borderRadius(16)
        .margin({ top: this.topSafeHeight + 52 })
        .systemMaterial(glassUltraThinLens(false, false, 'rgba(0,0,0,0.48)'))
        .hitTestBehavior(HitTestMode.None)
        .transition(springBadgeTransition())
        .zIndex(22)
      }

      // Top Editorial Cinema Header (clean Douyin-style floating typography, zero bulky grey pills)
      if (!this.cleanMode && !this.commentDrawerOpen) {
        Row({ space: 6 }) {
          // Bare white Back chevron (returns to previous tab and restores bottom dock)
          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.chevron_left'))
              .fontSize(19)
              .fontColor([Color.White])
          }
          .width(34)
          .height(34)
          .backgroundColor(Color.Transparent)
          .flexShrink(0)
          .onClick(() => {
            this.onExitRoam();
          })

          // Center Pure-Typography Scrollable Channel & Tag Strip
          Scroll(this.filterChipScroller) {
            Row({ space: 18 }) {
              ForEach([0, 1, 2, 3, 4, 5], (idx: number) => {
                Column({ space: 4 }) {
                  Text(FEED_FILTER_LABELS[idx])
                    .fontSize(!this.activeTagFilterId && this.filterIndex === idx ? 15.5 : 14.5)
                    .fontWeight(!this.activeTagFilterId && this.filterIndex === idx ? FontWeight.Bold : FontWeight.Medium)
                    .fontColor(
                      !this.activeTagFilterId && this.filterIndex === idx
                        ? Color.White
                        : 'rgba(255,255,255,0.60)'
                    )
                    .textShadow({ radius: 5, color: 'rgba(0,0,0,0.65)', offsetX: 0, offsetY: 1 })
                    .maxLines(1)

                  Column()
                    .width(!this.activeTagFilterId && this.filterIndex === idx ? 16 : 0)
                    .height(2.5)
                    .borderRadius(1.5)
                    .backgroundColor(Color.White)
                    .animation({ duration: 200, curve: Curve.FastOutSlowIn })
                }
                .height(34)
                .justifyContent(FlexAlign.Center)
                .alignItems(HorizontalAlign.Center)
                .flexShrink(0)
                .onClick(() => {
                  if (this.activeTagFilterId || this.filterIndex !== idx) {
                    this.activeTagFilterId = '';
                    this.filterIndex = idx;
                    this.rebuildFeed(true);
                    this.verticalSwiperController.changeIndex(0, SwiperAnimationMode.NO_ANIMATION);
                  }
                })
              }, (idx: number) => `roam_fchip_${idx}`)

              // Colored gallery tags in matching editorial typography style
              ForEach(this.allTags, (tag: GalleryTag) => {
                Column({ space: 4 }) {
                  Row({ space: 5 }) {
                    Circle().width(6.5).height(6.5).fill(tag.color)
                    Text(tag.name)
                      .fontSize(this.activeTagFilterId === tag.id ? 15.5 : 14.5)
                      .fontWeight(this.activeTagFilterId === tag.id ? FontWeight.Bold : FontWeight.Medium)
                      .fontColor(this.activeTagFilterId === tag.id ? Color.White : 'rgba(255,255,255,0.66)')
                      .textShadow({ radius: 5, color: 'rgba(0,0,0,0.65)', offsetX: 0, offsetY: 1 })
                      .maxLines(1)
                  }

                  Column()
                    .width(this.activeTagFilterId === tag.id ? 16 : 0)
                    .height(2.5)
                    .borderRadius(1.5)
                    .backgroundColor(tag.color)
                    .animation({ duration: 200, curve: Curve.FastOutSlowIn })
                }
                .height(34)
                .justifyContent(FlexAlign.Center)
                .alignItems(HorizontalAlign.Center)
                .flexShrink(0)
                .onClick(() => {
                  if (this.activeTagFilterId === tag.id) {
                    this.activeTagFilterId = '';
                  } else {
                    this.activeTagFilterId = tag.id;
                  }
                  this.rebuildFeed(true);
                  this.verticalSwiperController.changeIndex(0, SwiperAnimationMode.NO_ANIMATION);
                })
              }, (tag: GalleryTag) => `roam_tag_${tag.id}_${tag.color}_${this.activeTagFilterId === tag.id ? 1 : 0}`)
            }
            .padding({ left: 6, right: 14 })
          }
          .scrollable(ScrollDirection.Horizontal)
          .align(Alignment.Start)
          .scrollBar(BarState.Off)
          .fadingEdge(true, { fadingEdgeLength: LengthMetrics.vp(18) })
          .layoutWeight(1)

          // Right Minimal Utility Cluster (subtle index + clean-screen icon)
          if (this.feedCount > 0) {
            Row({ space: 4 }) {
              Text(`${this.currentIndex + 1}/${this.feedCount}`)
                .fontSize(11.5)
                .fontWeight(FontWeight.Medium)
                .fontColor('rgba(255,255,255,0.78)')
                .textShadow({ radius: 5, color: 'rgba(0,0,0,0.65)', offsetX: 0, offsetY: 1 })
                .maxLines(1)

              Button({ type: ButtonType.Circle }) {
                SymbolGlyph($r('sys.symbol.eye_slash'))
                  .fontSize(17)
                  .fontColor(['rgba(255,255,255,0.88)'])
              }
              .width(32)
              .height(32)
              .backgroundColor(Color.Transparent)
              .onClick(() => {
                this.setCleanMode(true);
              })
            }
            .alignItems(VerticalAlign.Center)
            .flexShrink(0)
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        .padding({
          left: 8,
          right: 10,
          top: this.topSafeHeight + 6,
          bottom: 18,
        })
        .linearGradient({
          direction: GradientDirection.Top,
          colors: [['rgba(0,0,0,0)', 0.0], ['rgba(0,0,0,0.54)', 1.0]],
        })
        .zIndex(10)
      }

      // Exit Clean Screen Floating Pill
      if (this.cleanMode && !this.commentDrawerOpen) {
        Column() {
          Blank()
          Row() {
            Blank()
            Button({ type: ButtonType.Capsule }) {
              Row({ space: 5 }) {
                SymbolGlyph($r('sys.symbol.eye'))
                  .fontSize(13)
                  .fontColor([Color.White])
                Text('退出清屏')
                  .fontSize(11)
                  .fontColor(Color.White)
              }
              .padding({ left: 12, right: 12 })
            }
            .height(32)
            .backgroundColor(Color.Transparent)
            .systemMaterial(glassUltraThinLens(true, false, 'rgba(24,24,28,0.5)'))
            .onClick(() => {
              this.setCleanMode(false);
            })
          }
          .width('100%')
          .padding({ right: 16, bottom: Math.max(24, this.bottomSafeHeight + 16) })
        }
        .width('100%')
        .height('100%')
        .hitTestBehavior(HitTestMode.Transparent)
        .zIndex(15)
      }

      // Douyin-Style Bottom Half-Screen Comment Drawer (anchored to bottom, video keeps playing above!)
      if (this.commentDrawerOpen) {
        Column() {
          Blank()
            .width('100%')
            .layoutWeight(1)
            .hitTestBehavior(HitTestMode.None)

          this.douyinCommentDrawer()
        }
        .width('100%')
        .height('100%')
        .hitTestBehavior(HitTestMode.Transparent)
        .zIndex(30)
      }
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

/**
 * Isolated horizontal gallery Swiper for multi-image works inside the vertical Roam feed.
 * Owns its own SwiperController and initial index so parent `@State` changes (BGM pause,
 * heart burst, caption expand) NEVER interrupt or lock horizontal swiping.
 */
@Component
struct RoamGallerySwiper {
  @StorageProp('motionStyle') motionStyle: string = 'bouncy';

  @Prop work: AwemeWork = new AwemeWork();
  @Prop assets: MediaAssetItem[] = [];
  @Prop initialSlide: number = 0;
  @Prop isCurrentWork: boolean = false;
  @Prop disableSwipe: boolean = false;
  @Prop muted: boolean = false;
  @Prop liveAutoLoop: boolean = true;
  @Prop loadedLiveKey: string = '';
  @Link activeMovingPhoto: photoAccessHelper.MovingPhoto | undefined;
  movingPhotoController: MovingPhotoViewController = new MovingPhotoViewController();

  private swiperCtrl: SwiperController = new SwiperController();
  private initApplied: boolean = false;

  onSlideChanged: (slideIdx: number) => void = (_s: number) => {};
  onSingleTap: () => void = () => {};
  onDoubleTap: (ev: GestureEvent) => void = (_e: GestureEvent) => {};

  private resolveSlideSrc(asset: MediaAssetItem, fallback: string): string {
    if (asset.localImagePath) {
      return fileUri.getUriFromPath(asset.localImagePath);
    }
    return cleanImageUrl(asset) || fallback;
  }

  build() {
    Swiper(this.swiperCtrl) {
      ForEach(this.assets, (asset: MediaAssetItem, sIdx: number) => {
        Stack({ alignContent: Alignment.Center }) {
          if (
            this.isCurrentWork &&
            asset.kind === 'live_photo' &&
            this.loadedLiveKey === `${this.work.awemeId}_${sIdx}` &&
            this.activeMovingPhoto !== undefined
          ) {
            MovingPhotoView({
              movingPhoto: this.activeMovingPhoto,
              controller: this.movingPhotoController,
            })
              .width('100%')
              .height('100%')
              .objectFit(ImageFit.Contain)
              .muted(this.muted || this.liveAutoLoop)
              .repeatPlay(this.liveAutoLoop)
          } else {
            if (!asset.localImagePath) {
              Image(sIdx === 0 ? gridCoverUrl(this.work) : this.resolveSlideSrc(asset, gridCoverUrl(this.work)))
                .width('100%')
                .height('100%')
                .objectFit(ImageFit.Contain)
                .sourceSize(thumbSourceSize(asset))
                .autoResize(true)
                .interpolation(ImageInterpolation.Low)
                .draggable(false)
            }

            Image(this.resolveSlideSrc(asset, gridCoverUrl(this.work)))
              .width('100%')
              .height('100%')
              .objectFit(ImageFit.Contain)
              .sourceSize(viewerSourceSize(asset))
              .autoResize(true)
              .interpolation(ImageInterpolation.Medium)
              .draggable(false)
          }
        }
        .width('100%')
        .height('100%')
        .gesture(
          GestureGroup(
            GestureMode.Exclusive,
            TapGesture({ count: 2, distanceThreshold: 24 })
              .onAction((ev: GestureEvent) => {
                this.onDoubleTap(ev);
              }),
            TapGesture({ count: 1, distanceThreshold: 12 })
              .onAction(() => {
                this.onSingleTap();
              })
          )
        )
      }, (_asset: MediaAssetItem, sIdx: number) => `rg_${this.work.awemeId}_${sIdx}`)
    }
    .width('100%')
    .height('100%')
    .vertical(false)
    .disableSwipe(this.disableSwipe)
    .cachedCount(1)
    .indicator(false)
    .loop(false)
    .duration(250)
    .curve(activeSwipePageCurve(this.motionStyle))
    .effectMode(EdgeEffect.Spring)
    .onAppear(() => {
      if (!this.initApplied && this.initialSlide > 0 && this.initialSlide < this.assets.length) {
        this.initApplied = true;
        this.swiperCtrl.changeIndex(this.initialSlide, SwiperAnimationMode.NO_ANIMATION);
      }
    })
    .onAnimationStart((_i: number, targetIdx: number) => {
      this.onSlideChanged(targetIdx);
    })
    .onChange((sIdx: number) => {
      this.onSlideChanged(sIdx);
    })
  }
}
