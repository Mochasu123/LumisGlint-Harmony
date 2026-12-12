import { common, ConfigurationConstant } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { SymbolGlyphModifier, window } from '@kit.ArkUI';
import { HdsTabs, HdsTabsController, hdsMaterial } from '@kit.UIDesignKit';
import app from '@system.app';
import {
  AccountStatus,
  AppPreferences,
  AuthorProfile,
  AwemeWork,
  CommentImageItem,
  CommentItem,
  CommentsLoadResult,
  DownloadHistoryRecord,
  GalleryTag,
  GalleryViewMode,
  MediaAssetItem,
  StorageSummary,
  ThemeMode,
  ToastKind,
} from '../model/DouyinModels';
import { DouyinWebBridge } from '../service/DouyinWebBridge';
import { MediaDownloadService } from '../service/MediaDownloadService';
import { ShareService } from '../service/ShareService';
import { StorageService } from '../service/StorageService';
import {
  extractUrlsFromText,
  isShortUrl,
  parseDouyinUrl,
  resolveShortUrl,
} from '../utils/UrlParser';
import { ParseView } from '../components/ParseView';
import { DouyinFeedView } from '../components/DouyinFeedView';
import { CommentImageLightbox, CommentsView } from '../components/CommentsView';
import { SettingsView } from '../components/SettingsView';
import { MediaViewerSheet } from '../components/MediaViewerSheet';
import { AuthorProfileSheet } from '../components/AuthorProfileSheet';
import { LivingShaderBackdrop } from '../components/LivingShaderBackdrop';
import { TagManagerSheet } from '../components/TagManagerSheet';
import { StorageManageSheet } from '../components/StorageManageSheet';
import {
  GlassConfirmModal,
  GlassConfirmRequest,
  GlassToastBus,
  GlassToasterOverlay,
} from '../components/GlassMotionKit';
import { HapticHelper } from '../utils/HapticHelper';
import {
  getVisualSurface,
  glassSheetSurface,
  springModalTransition,
  springSheetSlideUpTransition,
  themeAccentColor,
  themeBaseBg,
  themeHeaderIsDark,
} from '../utils/ThemeAndSpring';

const COOKIE_REVERIFY_INTERVAL_MS = 15 * 24 * 60 * 60 * 1000;
const START_ICON_PX = 288;
const REPARSE_REUSE_MS = 6 * 60 * 60 * 1000;
const PARSE_CONCURRENCY = 3;

const TAB_GALLERY = 0;
const TAB_COMMENTS = 1;

class ParseOneResult {
  works: AwemeWork[] = [];
  reused: number = 0;
  errorMsg: string = '';
}

@Entry
@Component
struct Index {
  private bridge: DouyinWebBridge = DouyinWebBridge.getInstance();
  private storage: StorageService = StorageService.getInstance();
  private downloader: MediaDownloadService = MediaDownloadService.getInstance();
  private shareService: ShareService = ShareService.getInstance();

  private tabsController: HdsTabsController = new HdsTabsController();
  private parseGridScroller: Scroller = new Scroller();
  private commentsListScroller: Scroller = new Scroller();
  private settingsScroller: Scroller = new Scroller();

  @StorageProp('topSafeHeight') topSafeHeight: number = 38;
  @StorageProp('bottomSafeHeight') bottomSafeHeight: number = 24;
  @StorageProp('isDarkMode') @Watch('onDarkModeChanged') isDarkMode: boolean = false;
  @StorageProp('paperThemeActive') paperTheme: boolean = false;
  @StorageProp('galleryThemeId') galleryThemeId: string = 'sky';
  @StorageProp('motionStyle') motionStyle: string = 'bouncy';
  @StorageProp('translucentCards') translucentCards: boolean = false;
  @StorageProp('pendingSharedTick') @Watch('onPendingShareChanged') pendingSharedTick: number = 0;
  @State tabMaterialType: hdsMaterial.MaterialType = hdsMaterial.MaterialType.ADAPTIVE;
  @State tabMaterialLevel: hdsMaterial.MaterialLevel = hdsMaterial.MaterialLevel.ADAPTIVE;

  @State currentTabIndex: number = TAB_GALLERY;
  @State settingsVisible: boolean = false;
  @State talentShuffleNonce: number = 0;
  @State roamVisible: boolean = false;
  @State roamCommentDrawerOpen: boolean = false;
  @State roamCloseDrawerTick: number = 0;
  @State works: AwemeWork[] = [];
  @State tags: GalleryTag[] = [];
  @State parsing: boolean = false;
  @State parseStatusMsg: string = '';
  @State parseSuccessTick: number = 0;
  @State downloadingId: string = '';
  @State busySharing: boolean = false;

  @State viewerWork: AwemeWork | null = null;
  @State viewerBusyGallery: boolean = false;
  @State viewerBusyExportMusic: boolean = false;
  @State commentBusyGallery: boolean = false;
  @State gallerySaveTick: number = 0;

  @State authorSheetVisible: boolean = false;
  @State authorProfile: AuthorProfile | null = null;
  @State authorFallbackName: string = '';
  @State authorFallbackAvatar: string = '';
  @State authorTargetSecUid: string = '';
  @State authorWorks: AwemeWork[] = [];
  @State authorLoading: boolean = false;
  @State authorNextCursor: number = 0;
  @State authorHasMore: boolean = false;
  @State authorErrorMsg: string = '';

  // Shared Comments State (serves both Tab 1 Roam bottom drawer & Tab 2 Comments!)
  @State commentTargetId: string = '';
  @State commentsList: CommentItem[] = [];
  @State commentImages: CommentImageItem[] = [];
  @State commentVoiceCount: number = 0;
  @State commentsLoading: boolean = false;
  @State commentsLoadingMore: boolean = false;
  @State commentsHasMore: boolean = false;
  @State commentsNextCursor: number = 0;
  @State commentsRateLimited: boolean = false;
  @State loadingReplyCid: string = '';
  @State commentsWarning: string = '';
  private commentsCache: Map<string, CommentsLoadResult> = new Map();

  // Roam Full-Screen Layer Jump State
  @State roamJumpWorkId: string = '';
  @State roamJumpTick: number = 0;

  // Tag & Storage Native Liquid Glass Sheets
  @State tagSheetOpen: boolean = false;
  @State tagSheetWork: AwemeWork | null = null;
  @State tagSheetBatchIds: string[] = [];
  @State storageSheetOpen: boolean = false;
  @State storageSummary: StorageSummary = new StorageSummary();

  @State historyRecords: DownloadHistoryRecord[] = [];
  @State accountStatus: AccountStatus = new AccountStatus();
  @State checkingAccount: boolean = false;
  @State savedCookiePreview: string = '';
  @State preferences: AppPreferences = new AppPreferences();

  @State toastText: string = '';
  @State toastKind: ToastKind = 'info';
  @State toastSeq: number = 0;
  @State toastActionLabel: string = '';
  @State confirmRequest: GlassConfirmRequest | null = null;
  @State captchaOverlayVisible: boolean = false;
  @State commentPreviewImage: CommentImageItem | null = null;
  @State splashVisible: boolean = true;
  @State splashExiting: boolean = false;
  @State bridgeMounted: boolean = false;
  @State clipboardCheckTick: number = 0;
  @State backgroundCaching: boolean = false;
  @State pageForeground: boolean = true;

  private cacheDir: string = '';
  private toastActionCb: (() => void) | null = null;
  private splashIconVp: number = 88;
  private bgCacheQueue: AwemeWork[] = [];
  private bgCacheQueuedIds: Set<string> = new Set();
  private bgCacheRunning: boolean = false;

  aboutToAppear(): void {
    try {
      app.setImageCacheCount(240);
      app.setImageRawDataCacheSize(96 * 1024 * 1024);
      app.setImageFileCacheSize(512 * 1024 * 1024);
    } catch (_e) {
      // ignore
    }
    try {
      this.splashIconVp = this.getUIContext().px2vp(START_ICON_PX);
    } catch (_e) {
      this.splashIconVp = 88;
    }
    try {
      const materialTypes: Array<hdsMaterial.MaterialType> = hdsMaterial.getSystemMaterialTypes();
      if (materialTypes.indexOf(hdsMaterial.MaterialType.IMMERSIVE) >= 0) {
        this.tabMaterialType = hdsMaterial.MaterialType.IMMERSIVE;
        this.tabMaterialLevel = hdsMaterial.MaterialLevel.ADAPTIVE;
      } else {
        this.tabMaterialType = hdsMaterial.MaterialType.ADAPTIVE;
        this.tabMaterialLevel = hdsMaterial.MaterialLevel.SMOOTH;
      }
    } catch (_err) {
      this.tabMaterialType = hdsMaterial.MaterialType.ADAPTIVE;
      this.tabMaterialLevel = hdsMaterial.MaterialLevel.ADAPTIVE;
    }

    this.tabsController.bindScroller(TAB_GALLERY, this.parseGridScroller);
    this.tabsController.bindScroller(TAB_COMMENTS, this.commentsListScroller);

    const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
    this.cacheDir = ctx.cacheDir;
    this.storage.init(ctx.filesDir);
    // Guarantee zero leftover ephemeral share files at cold start
    this.shareService.cleanupTempShareDir(this.cacheDir);

    this.works = this.storage.loadWorkspaceWorks();
    this.tags = this.storage.loadTags();
    this.preferences = this.storage.loadPreferences();
    HapticHelper.enabled = this.preferences.hapticFeedback;
    this.syncPaperThemeStorage();
    this.applyThemeMode(this.preferences.themeMode);
    GlassToastBus.bind((kind: ToastKind, msg: string, actionLabel: string, onAction: (() => void) | null) => {
      this.toastKind = kind;
      this.toastText = msg;
      this.toastActionLabel = actionLabel;
      this.toastActionCb = onAction;
      this.toastSeq += 1;
    });
    this.savedCookiePreview = this.storage.loadSavedCookies();
    this.bridge.setCaptchaListener((visible: boolean) => {
      this.captchaOverlayVisible = visible;
    });

    const cached = this.storage.loadCachedAccountStatus();
    let needsVerify = false;
    if (this.savedCookiePreview.length === 0) {
      this.accountStatus = new AccountStatus();
    } else if (
      cached !== null &&
      cached.verified &&
      cached.verifiedAt > 0 &&
      (Date.now() - cached.verifiedAt) < COOKIE_REVERIFY_INTERVAL_MS
    ) {
      this.accountStatus = cached;
    } else {
      if (cached !== null) {
        this.accountStatus = cached;
      }
      needsVerify = true;
    }

    // First frame first — fast, whisper-clean 180ms optical dissolve into live gallery
    setTimeout(() => {
      this.startSplashExit();
    }, 16);
    setTimeout(() => {
      this.historyRecords = this.storage.loadHistory(true);
      this.refreshStorageSummary();
      if (needsVerify) {
        void this.refreshAccountStatus(false);
      }
      setTimeout(() => {
        this.syncCrossProcessShareQueues();
        void this.backfillLocalCovers();
      }, 900);
    }, 650);
  }

  private startSplashExit(): void {
    if (this.splashExiting) {
      return;
    }
    this.getUIContext().animateTo({
      duration: 180,
      curve: Curve.FastOutSlowIn,
      onFinish: () => {
        this.splashVisible = false;
        this.bridgeMounted = true;
        setTimeout(() => {
          try {
            this.tabsController.preloadItems([TAB_COMMENTS]);
          } catch (_e) {
            // ignore
          }
        }, 900);
      },
    }, () => {
      this.splashExiting = true;
    });
  }

  aboutToDisappear(): void {
    this.tabsController.unbindScroller(this.parseGridScroller);
    this.tabsController.unbindScroller(this.commentsListScroller);
  }

  onPageShow(): void {
    this.pageForeground = true;
    this.clipboardCheckTick += 1;
    this.syncCrossProcessShareQueues();
    this.consumePendingShare();
  }

  onPageHide(): void {
    this.pageForeground = false;
  }

  onPendingShareChanged(): void {
    this.syncCrossProcessShareQueues();
    this.consumePendingShare();
  }

  private refreshStorageSummary(): void {
    this.storageSummary = this.storage.computeStorageSummary(this.works, this.historyRecords);
  }

  private syncCrossProcessShareQueues(): void {
    const dirty = this.storage.consumeShareDirtyToken();
    if (dirty) {
      this.works = this.storage.loadWorkspaceWorks();
      this.parseSuccessTick += 1;
      this.refreshStorageSummary();
    }

    const pendingCacheIds = this.storage.consumePendingCacheIds();
    if (pendingCacheIds.length > 0 && this.preferences.autoCacheLocal) {
      const idSet: Set<string> = new Set(pendingCacheIds);
      const targets: AwemeWork[] = [];
      for (let i = 0; i < this.works.length; i++) {
        const w = this.works[i];
        if (idSet.has(w.awemeId) && !w.downloaded) {
          targets.push(w);
        }
      }
      if (targets.length > 0) {
        this.enqueueBackgroundCache(targets, false);
      }
    }

    const pendingTexts = this.storage.consumePendingShareTexts();
    if (pendingTexts.length > 0) {
      if (!this.bridgeMounted) {
        this.bridgeMounted = true;
      }
      this.viewerWork = null;
      this.authorSheetVisible = false;
      this.settingsVisible = false;
      this.switchToTab(TAB_GALLERY);
      void this.handleParseLinks(pendingTexts.join('\n'), false);
    }
  }

  private consumePendingShare(): void {
    const openTab = AppStorage.get<number>('pendingShareOpenTab') ?? -1;
    if (openTab >= 0) {
      AppStorage.setOrCreate('pendingShareOpenTab', -1);
      this.viewerWork = null;
      this.authorSheetVisible = false;
      if (openTab >= 2) {
        this.openSettingsOverlay();
      } else {
        this.settingsVisible = false;
        this.switchToTab(Math.min(TAB_COMMENTS, openTab));
      }
    }

    const shareErr = AppStorage.get<string>('pendingShareErrorMsg') || '';
    if (shareErr.trim().length > 0) {
      AppStorage.setOrCreate('pendingShareErrorMsg', '');
      this.showToast('warning', shareErr.trim());
    }

    const shared = AppStorage.get<string>('pendingSharedText') || '';
    if (!shared || !shared.trim()) {
      return;
    }
    AppStorage.setOrCreate('pendingSharedText', '');
    if (!this.bridgeMounted) {
      this.bridgeMounted = true;
    }
    this.viewerWork = null;
    this.authorSheetVisible = false;
    this.settingsVisible = false;
    this.switchToTab(TAB_GALLERY);
    void this.handleParseLinks(shared, false);
  }

  private switchToTab(idx: number): void {
    this.roamVisible = false;
    this.roamCommentDrawerOpen = false;
    this.settingsVisible = false;
    const clamped = Math.max(TAB_GALLERY, Math.min(TAB_COMMENTS, idx));
    this.tabsController.changeIndex(clamped);
    this.currentTabIndex = clamped;
    this.syncOverlaySystemBar();
  }

  private openSettingsOverlay(): void {
    this.roamVisible = false;
    this.roamCommentDrawerOpen = false;
    this.refreshStorageSummary();
    this.settingsVisible = true;
    this.syncOverlaySystemBar();
  }

  private closeSettingsOverlay(): void {
    this.settingsVisible = false;
    this.syncOverlaySystemBar();
  }

  private openRoamOverlay(jumpWorkId: string = ''): void {
    this.roamJumpWorkId = jumpWorkId;
    this.roamJumpTick += 1;
    this.roamCommentDrawerOpen = false;
    this.roamVisible = true;
    this.syncOverlaySystemBar();
  }

  private closeRoamOverlay(): void {
    this.roamVisible = false;
    this.roamCommentDrawerOpen = false;
    this.syncOverlaySystemBar();
  }

  onBackPress(): boolean {
    if (this.captchaOverlayVisible) {
      this.bridge.cancelActiveCaptcha();
      return true;
    }
    if (this.confirmRequest !== null) {
      this.confirmRequest = null;
      return true;
    }
    if (this.commentPreviewImage !== null) {
      this.commentPreviewImage = null;
      return true;
    }
    if (this.viewerWork !== null) {
      this.viewerWork = null;
      this.syncOverlaySystemBar();
      return true;
    }
    if (this.authorSheetVisible) {
      this.authorSheetVisible = false;
      this.syncOverlaySystemBar();
      return true;
    }
    if (this.tagSheetOpen) {
      this.tagSheetOpen = false;
      return true;
    }
    if (this.storageSheetOpen) {
      this.storageSheetOpen = false;
      return true;
    }
    if (this.settingsVisible) {
      this.closeSettingsOverlay();
      return true;
    }
    if (this.roamVisible) {
      if (this.roamCommentDrawerOpen) {
        this.roamCloseDrawerTick += 1;
        return true;
      }
      this.closeRoamOverlay();
      return true;
    }
    if (this.currentTabIndex !== TAB_GALLERY) {
      this.switchToTab(TAB_GALLERY);
      return true;
    }
    return false;
  }

  private isDarkTabStage(): boolean {
    return this.roamVisible && !this.authorSheetVisible;
  }

  private isTalentCardStage(): boolean {
    return this.currentTabIndex === TAB_GALLERY &&
      this.preferences.galleryViewMode === 'card' &&
      !this.settingsVisible &&
      !this.authorSheetVisible &&
      !this.roamVisible &&
      this.viewerWork === null;
  }

  private viewerUsesLiveShader(): boolean {
    return this.viewerWork !== null && this.preferences.viewerTheme === 'shader';
  }

  private syncOverlaySystemBar(): void {
    try {
      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
      window.getLastWindow(ctx).then((win: window.Window) => {
        const activeTheme = this.preferences.galleryTheme || this.galleryThemeId;
        let useWhiteStatus = this.isDarkMode || this.isDarkTabStage();
        if (!useWhiteStatus && this.viewerWork !== null) {
          if (this.preferences.viewerTheme === 'shader') {
            useWhiteStatus = themeHeaderIsDark(activeTheme, this.isDarkMode);
          } else {
            useWhiteStatus = this.preferences.viewerTheme === 'dark';
          }
        } else if (!useWhiteStatus && this.viewerWork === null) {
          useWhiteStatus = themeHeaderIsDark(activeTheme, this.isDarkMode);
        }
        const statusColor = useWhiteStatus ? '#FFFFFF' : '#1A130D';
        const navColor = useWhiteStatus ? '#FFFFFF' : '#111827';
        void win.setWindowSystemBarProperties({
          statusBarColor: '#00000000',
          statusBarContentColor: statusColor,
          navigationBarColor: '#00000000',
          navigationBarContentColor: navColor,
        });
      }).catch(() => {
        // ignore
      });
    } catch {
      // ignore
    }
  }

  onDarkModeChanged(): void {
    this.syncPaperThemeStorage();
    this.syncOverlaySystemBar();
  }

  private syncPaperThemeStorage(): void {
    const gt = this.preferences.galleryTheme || (this.preferences.paperGlow ? 'paper' : 'sky');
    const hasAmbient = gt !== 'sky';
    AppStorage.setOrCreate('galleryThemePref', gt);
    AppStorage.setOrCreate('paperGlowPref', hasAmbient);
    AppStorage.setOrCreate('paperThemeActive', hasAmbient);
    // Preserve user's chosen Living-Shader theme across BOTH Light and Dark modes!
    AppStorage.setOrCreate('galleryThemeId', gt);
    AppStorage.setOrCreate('motionStyle', this.preferences.motionStyle || 'bouncy');
    AppStorage.setOrCreate('translucentCards', Boolean(this.preferences.translucentCards));
    HapticHelper.enabled = this.preferences.hapticFeedback;
    this.syncOverlaySystemBar();
  }

  private applyThemeMode(mode: ThemeMode): void {
    const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
    let colorMode = ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET;
    if (mode === 'light') {
      colorMode = ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT;
    } else if (mode === 'dark') {
      colorMode = ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
    }
    try {
      ctx.getApplicationContext().setColorMode(colorMode);
    } catch {
      // ignore
    }
    const gt = this.preferences.galleryTheme || (this.preferences.paperGlow ? 'paper' : 'sky');
    AppStorage.setOrCreate('paperThemeActive', gt !== 'sky');
    AppStorage.setOrCreate('galleryThemeId', gt);
    this.syncOverlaySystemBar();
  }

  private showToast(kind: ToastKind, msg: string): void {
    this.toastKind = kind;
    this.toastText = msg;
    this.toastActionLabel = '';
    this.toastActionCb = null;
    this.toastSeq += 1;
  }

  private showToastWithAction(kind: ToastKind, msg: string, actionLabel: string, onAction: () => void): void {
    this.toastKind = kind;
    this.toastText = msg;
    this.toastActionLabel = actionLabel;
    this.toastActionCb = onAction;
    this.toastSeq += 1;
  }

  // ---------------------------------------------------------------- Account / Cookie

  private async refreshAccountStatus(notify: boolean): Promise<void> {
    if (!this.bridgeMounted) {
      this.bridgeMounted = true;
    }
    this.checkingAccount = true;
    try {
      const next = await this.bridge.checkAccountStatus(notify);
      if (next.verified) {
        next.verifiedAt = Date.now();
        this.storage.saveCachedAccountStatus(next);
      } else if (!next.hasCookie) {
        this.storage.saveCachedAccountStatus(null);
      }
      this.accountStatus = next;
      if (notify) {
        if (next.verified) {
          this.showToast('success', `${next.statusTitle}：${next.nickname || '可正常使用'}`);
        } else if (next.needsCaptcha) {
          this.showToast('warning', next.statusTitle);
        } else if (next.hasCookie) {
          this.showToast('error', `${next.statusTitle}：${next.statusDetail}`);
        } else {
          this.showToast('warning', next.statusTitle);
        }
      }
    } catch (err) {
      if (notify) {
        this.showToast('error', `验证异常：${String(err)}`);
      }
    } finally {
      this.checkingAccount = false;
    }
  }

  private async handleApplyCookies(raw: string): Promise<void> {
    this.checkingAccount = true;
    try {
      const count = await this.bridge.applyCookieString(raw);
      if (count <= 0) {
        this.showToast('error', '未识别到有效的 Cookie 键值对，请检查格式');
        return;
      }
      this.storage.saveSavedCookies(raw);
      this.savedCookiePreview = raw;
      await this.refreshAccountStatus(true);
    } catch (err) {
      this.showToast('error', `写入 Cookie 失败：${String(err)}`);
    } finally {
      this.checkingAccount = false;
    }
  }

  // ---------------------------------------------------------------- Works, Tags & Favorites

  private upsertWorksFront(newWorks: AwemeWork[]): void {
    const existingById = new Map<string, AwemeWork>();
    for (let i = 0; i < this.works.length; i++) {
      existingById.set(this.works[i].awemeId, this.works[i]);
    }
    const idSet = new Set<string>();
    for (let i = 0; i < newWorks.length; i++) {
      const nw = newWorks[i];
      const prev = existingById.get(nw.awemeId);
      if (prev) {
        if (nw.tagIds.length === 0 && prev.tagIds.length > 0) {
          nw.tagIds = prev.tagIds.slice();
        }
        if (!nw.favorited && prev.favorited) {
          nw.favorited = true;
        }
      }
      idSet.add(nw.awemeId);
      if (nw.detailLoaded && nw.assets.length > 0) {
        nw.assetCount = nw.assets.length;
        nw.hasMusic = nw.musicUrls.length > 0 || nw.localMusicPath.length > 0;
        this.storage.saveWorkDetail(nw);
      }
    }
    const merged: AwemeWork[] = newWorks.slice();
    for (let i = 0; i < this.works.length; i++) {
      if (!idSet.has(this.works[i].awemeId)) {
        merged.push(this.works[i]);
      }
    }
    this.works = merged;
    this.storage.saveWorkspaceWorks(this.works);
    this.refreshStorageSummary();
    void this.cacheCoversForWorks(newWorks);
  }

  private refreshWorkReference(updated: AwemeWork): void {
    if (updated.detailLoaded && updated.assets.length > 0) {
      updated.assetCount = updated.assets.length;
      updated.hasMusic = updated.musicUrls.length > 0 || updated.localMusicPath.length > 0;
      this.storage.saveWorkDetail(updated);
    }
    const next: AwemeWork[] = [];
    let foundInWorks = false;
    for (let i = 0; i < this.works.length; i++) {
      if (this.works[i].awemeId === updated.awemeId) {
        next.push(updated);
        foundInWorks = true;
      } else {
        next.push(this.works[i]);
      }
    }
    if (foundInWorks) {
      this.works = next;
      this.storage.saveWorkspaceWorks(this.works);
    }
    if (this.viewerWork && this.viewerWork.awemeId === updated.awemeId) {
      this.viewerWork = updated;
    }
  }

  private handleSetWorkFavorite(work: AwemeWork, fav: boolean): void {
    if (!work || !work.awemeId) {
      return;
    }
    work.favorited = fav;
    for (let i = 0; i < this.works.length; i++) {
      if (this.works[i].awemeId === work.awemeId) {
        this.works[i].favorited = fav;
        break;
      }
    }
    this.works = this.works.slice();
    this.storage.saveWorkspaceWorks(this.works);
    this.gallerySaveTick += 1;
  }

  private handleCreateOrUpdateTag(tag: GalleryTag): void {
    const next: GalleryTag[] = [];
    let updated = false;
    for (let i = 0; i < this.tags.length; i++) {
      if (this.tags[i].id === tag.id) {
        tag.sortOrder = i;
        next.push(tag);
        updated = true;
      } else {
        next.push(this.tags[i]);
      }
    }
    if (!updated) {
      tag.sortOrder = next.length;
      next.push(tag);
    }
    this.tags = next;
    this.storage.saveTags(next);
    this.showToast('success', updated ? `已更新标签「${tag.name}」` : `已创建标签「${tag.name}」`);
  }

  private handleDeleteTag(tagId: string): void {
    const nextTags = this.tags.filter((t: GalleryTag) => t.id !== tagId);
    this.tags = nextTags;
    this.storage.saveTags(nextTags);

    let changedWorks = false;
    for (let i = 0; i < this.works.length; i++) {
      const tids = this.works[i].tagIds;
      if (Array.isArray(tids) && tids.indexOf(tagId) >= 0) {
        this.works[i].tagIds = tids.filter((x: string) => x !== tagId);
        changedWorks = true;
      }
    }
    if (changedWorks) {
      this.works = this.works.slice();
      this.storage.saveWorkspaceWorks(this.works);
    }
    this.showToast('info', '标签已删除');
  }

  private handleToggleWorkTag(workId: string, tagId: string): void {
    for (let i = 0; i < this.works.length; i++) {
      if (this.works[i].awemeId === workId) {
        const cur = Array.isArray(this.works[i].tagIds) ? this.works[i].tagIds.slice() : [];
        const idx = cur.indexOf(tagId);
        if (idx >= 0) {
          cur.splice(idx, 1);
        } else {
          cur.push(tagId);
        }
        this.works[i].tagIds = cur;
        if (this.viewerWork && this.viewerWork.awemeId === workId) {
          this.viewerWork.tagIds = cur.slice();
        }
        break;
      }
    }
    this.works = this.works.slice();
    this.storage.saveWorkspaceWorks(this.works);
  }

  private handleApplyBatchTags(tagIds: string[]): void {
    if (this.tagSheetBatchIds.length === 0 || tagIds.length === 0) {
      return;
    }
    const idSet = new Set<string>(this.tagSheetBatchIds);
    for (let i = 0; i < this.works.length; i++) {
      const w = this.works[i];
      if (!idSet.has(w.awemeId)) {
        continue;
      }
      const cur = Array.isArray(w.tagIds) ? w.tagIds.slice() : [];
      for (let t = 0; t < tagIds.length; t++) {
        if (cur.indexOf(tagIds[t]) < 0) {
          cur.push(tagIds[t]);
        }
      }
      w.tagIds = cur;
    }
    this.works = this.works.slice();
    this.storage.saveWorkspaceWorks(this.works);
    this.showToast('success', `已为 ${this.tagSheetBatchIds.length} 个作品贴上标签`);
    this.tagSheetBatchIds = [];
  }

  private openTagSheetForWork(work: AwemeWork): void {
    this.tagSheetWork = work;
    this.tagSheetBatchIds = [];
    this.tagSheetOpen = true;
  }

  private openTagSheetForBatch(ids: string[]): void {
    this.tagSheetWork = null;
    this.tagSheetBatchIds = ids.slice();
    this.tagSheetOpen = true;
  }

  private openTagManager(): void {
    this.tagSheetWork = null;
    this.tagSheetBatchIds = [];
    this.tagSheetOpen = true;
  }

  private handleRemoveWorks(ids: string[], deleteFiles: boolean): void {
    const idSet = new Set<string>(ids);
    const removedWorks: AwemeWork[] = [];
    const keptWorks: AwemeWork[] = [];
    for (let i = 0; i < this.works.length; i++) {
      if (idSet.has(this.works[i].awemeId)) {
        removedWorks.push(this.works[i]);
      } else {
        keptWorks.push(this.works[i]);
      }
    }
    this.works = keptWorks;
    this.storage.saveWorkspaceWorks(keptWorks);

    let filesDeleted = 0;
    for (let i = 0; i < removedWorks.length; i++) {
      const w = removedWorks[i];
      if (deleteFiles) {
        const full = this.storage.hydrateWorkDetail(w);
        const paths: string[] = [];
        for (let a = 0; a < full.assets.length; a++) {
          if (full.assets[a].localImagePath) {
            paths.push(full.assets[a].localImagePath);
          }
          if (full.assets[a].localVideoPath) {
            paths.push(full.assets[a].localVideoPath);
          }
        }
        if (full.localMusicPath) {
          paths.push(full.localMusicPath);
        }
        filesDeleted += this.downloader.deleteSandboxFiles(full.sandboxDir, paths);
        this.storage.deleteWorkArtifacts(w.awemeId);
      }
    }
    if (deleteFiles) {
      const keptHist = this.historyRecords.filter((r: DownloadHistoryRecord) => !idSet.has(r.awemeId));
      this.historyRecords = keptHist;
      this.storage.saveHistory(keptHist);
      this.refreshStorageSummary();
      this.showToast('success', `已移除 ${ids.length} 项并清理 ${filesDeleted} 个缓存文件`);
    } else {
      this.refreshStorageSummary();
      const undoSnap = removedWorks.slice();
      this.showToastWithAction(
        'warning',
        `已从画廊移除 ${ids.length} 项`,
        '撤销',
        () => {
          this.restoreRemovedWorks(undoSnap);
        }
      );
    }
  }

  private restoreRemovedWorks(snapshot: AwemeWork[]): void {
    if (snapshot.length === 0) {
      return;
    }
    const existingIds = new Set<string>();
    for (let i = 0; i < this.works.length; i++) {
      existingIds.add(this.works[i].awemeId);
    }
    const restored: AwemeWork[] = [];
    for (let i = 0; i < snapshot.length; i++) {
      if (!existingIds.has(snapshot[i].awemeId)) {
        restored.push(snapshot[i]);
      }
    }
    if (restored.length === 0) {
      return;
    }
    this.works = restored.concat(this.works);
    this.storage.saveWorkspaceWorks(this.works);
    this.refreshStorageSummary();
    this.showToast('success', `已撤销并恢复 ${restored.length} 项到画廊`);
  }

  // ---------------------------------------------------------------- Direct System Share (Zero Storage Waste)

  private async handleShareWorkAssets(
    context: common.UIAbilityContext,
    work: AwemeWork,
    indices: number[]
  ): Promise<void> {
    if (this.busySharing) {
      return;
    }
    this.storage.hydrateWorkDetail(work);
    this.busySharing = true;
    try {
      let outcome = await this.shareService.shareWorkAssets(
        context,
        work,
        indices,
        this.storage.getDownloadsRoot(),
        this.preferences.autoCacheLocal,
        this.cacheDir
      );
      if (!outcome.ok && !work.downloaded) {
        const refreshed = await this.handleRefreshWork(work);
        if (refreshed) {
          outcome = await this.shareService.shareWorkAssets(
            context,
            refreshed,
            indices,
            this.storage.getDownloadsRoot(),
            this.preferences.autoCacheLocal,
            this.cacheDir
          );
        }
      }
      if (outcome.ok) {
        if (this.preferences.autoCacheLocal && work.downloaded) {
          this.refreshWorkReference(work);
        }
      } else {
        this.showToast('error', outcome.errorMsg || '分享失败');
      }
    } finally {
      this.busySharing = false;
    }
  }

  private async handleShareWorksBatch(
    context: common.UIAbilityContext,
    targets: AwemeWork[]
  ): Promise<void> {
    if (this.busySharing || targets.length === 0) {
      return;
    }
    this.busySharing = true;
    try {
      const hydrated: AwemeWork[] = [];
      for (let i = 0; i < targets.length; i++) {
        hydrated.push(this.storage.hydrateWorkDetail(targets[i]));
      }
      const outcome = await this.shareService.shareWorksBatch(
        context,
        hydrated,
        this.storage.getDownloadsRoot(),
        this.preferences.autoCacheLocal,
        this.cacheDir
      );
      if (!outcome.ok) {
        this.showToast('error', outcome.errorMsg || '批量分享失败');
      }
    } finally {
      this.busySharing = false;
    }
  }

  private async handleShareCommentImages(
    context: common.UIAbilityContext,
    keys: string[]
  ): Promise<void> {
    if (this.busySharing || keys.length === 0) {
      return;
    }
    const picks: CommentImageItem[] = [];
    for (let i = 0; i < this.commentImages.length; i++) {
      if (keys.indexOf(this.commentImages[i].key) >= 0) {
        picks.push(this.commentImages[i]);
      }
    }
    if (picks.length === 0) {
      return;
    }
    this.busySharing = true;
    try {
      const outcome = await this.shareService.shareCommentImages(context, picks, this.cacheDir);
      if (!outcome.ok) {
        this.showToast('error', outcome.errorMsg || '分享评论图片失败');
      }
    } finally {
      this.busySharing = false;
    }
  }

  // ---------------------------------------------------------------- Viewer, Covers & Background Cache

  private openViewerForWork(w: AwemeWork): void {
    const full = this.storage.hydrateWorkDetail(w);
    this.viewerWork = full;
    this.syncOverlaySystemBar();
    if (!full.downloaded && this.preferences.autoCacheLocal) {
      setTimeout(() => {
        if (!full.downloaded) {
          this.enqueueBackgroundCache([full], false);
        }
      }, 1500);
    }
  }

  private async cacheCoversForWorks(targets: AwemeWork[]): Promise<void> {
    const coversDir = this.storage.getCoversRoot();
    if (!coversDir || targets.length === 0) {
      return;
    }
    let changed = false;
    let idx = 0;
    const worker = async (): Promise<void> => {
      while (idx < targets.length) {
        const w = targets[idx];
        idx += 1;
        if (!w || !w.awemeId || w.localCoverPath) {
          continue;
        }
        if (w.mediaType === 'gallery' && !w.detailLoaded) {
          this.storage.hydrateWorkDetail(w);
        }
        const local = await this.downloader.cacheWorkCoverLocally(w, coversDir);
        if (local) {
          changed = true;
        }
      }
    };
    const pool: Promise<void>[] = [];
    const n = Math.min(2, targets.length);
    for (let i = 0; i < n; i++) {
      pool.push(worker());
    }
    await Promise.all(pool);
    if (changed) {
      this.works = this.works.slice();
      this.storage.saveWorkspaceWorks(this.works);
    }
  }

  private async backfillLocalCovers(): Promise<void> {
    const missing: AwemeWork[] = [];
    for (let i = 0; i < this.works.length; i++) {
      if (!this.works[i].localCoverPath) {
        missing.push(this.works[i]);
      }
    }
    if (missing.length > 0) {
      await this.cacheCoversForWorks(missing);
    }
  }

  private countUncachedWorks(): number {
    let n = 0;
    for (let i = 0; i < this.works.length; i++) {
      if (!this.works[i].downloaded) {
        n += 1;
      }
    }
    return n;
  }

  private enqueueBackgroundCache(targets: AwemeWork[], notifySummary: boolean): void {
    let added = 0;
    for (let i = 0; i < targets.length; i++) {
      const w = targets[i];
      if (!w || !w.awemeId || w.downloaded || this.bgCacheQueuedIds.has(w.awemeId)) {
        continue;
      }
      this.bgCacheQueuedIds.add(w.awemeId);
      this.bgCacheQueue.push(w);
      added += 1;
    }
    if (added > 0 && !this.bgCacheRunning) {
      void this.drainBackgroundCache(notifySummary);
    }
  }

  private async drainBackgroundCache(notifySummary: boolean): Promise<void> {
    if (this.bgCacheRunning) {
      return;
    }
    this.bgCacheRunning = true;
    this.backgroundCaching = true;
    let okCount = 0;
    let failCount = 0;
    try {
      while (this.bgCacheQueue.length > 0) {
        const w = this.bgCacheQueue.shift();
        if (!w) {
          continue;
        }
        this.bgCacheQueuedIds.delete(w.awemeId);
        if (w.downloaded) {
          continue;
        }
        const full = this.storage.hydrateWorkDetail(w);
        let ok = await this.downloader.downloadWorkToSandbox(
          full,
          this.storage.getDownloadsRoot(),
          this.preferences.downloadGalleryMusic
        );
        if (!ok) {
          const refreshed = await this.handleRefreshWork(full);
          if (refreshed) {
            ok = await this.downloader.downloadWorkToSandbox(
              refreshed,
              this.storage.getDownloadsRoot(),
              this.preferences.downloadGalleryMusic
            );
          }
        }
        if (ok) {
          okCount += 1;
          if (!full.localCoverPath) {
            await this.downloader.cacheWorkCoverLocally(full, this.storage.getCoversRoot());
          }
          this.refreshWorkReference(full);
          this.historyRecords = this.storage.upsertHistoryFromWork(full);
        } else {
          failCount += 1;
        }
      }
      this.refreshStorageSummary();
      if (notifySummary && (okCount > 0 || failCount > 0)) {
        this.showToast(
          failCount > 0 ? 'warning' : 'success',
          `离线缓存完成：成功 ${okCount} 项${failCount > 0 ? `，失败 ${failCount} 项` : ''}`
        );
      }
    } finally {
      this.bgCacheRunning = false;
      this.backgroundCaching = false;
    }
  }

  private handleCacheAllOffline(): void {
    const targets: AwemeWork[] = [];
    for (let i = 0; i < this.works.length; i++) {
      if (!this.works[i].downloaded) {
        targets.push(this.works[i]);
      }
    }
    if (targets.length === 0) {
      this.showToast('info', '画廊作品已全部离线缓存');
      return;
    }
    this.showToast('info', `开始后台离线缓存 ${targets.length} 个作品…`);
    this.enqueueBackgroundCache(targets, true);
  }

  // ---------------------------------------------------------------- Parsing & Downloading

  private findRecentWork(awemeId: string): AwemeWork | null {
    for (let i = 0; i < this.works.length; i++) {
      const w = this.works[i];
      if (w.awemeId === awemeId) {
        if (w.downloaded || (Date.now() - w.parsedAt) < REPARSE_REUSE_MS) {
          const full = this.storage.hydrateWorkDetail(w);
          return full.assets.length > 0 ? full : null;
        }
        return null;
      }
    }
    return null;
  }

  private async parseSingleUrl(rawUrl: string): Promise<ParseOneResult> {
    const out = new ParseOneResult();
    try {
      const resolved = isShortUrl(rawUrl) ? await resolveShortUrl(rawUrl) : rawUrl;
      const parsed = parseDouyinUrl(rawUrl, resolved);
      if ((parsed.linkType === 'video' || parsed.linkType === 'gallery') && parsed.awemeId) {
        const recent = this.findRecentWork(parsed.awemeId);
        if (recent !== null) {
          out.works.push(recent);
          out.reused = 1;
          return out;
        }
        const outcome = await this.bridge.getAwemeDetailDetailed(parsed.awemeId);
        if (outcome.work) {
          out.works.push(outcome.work);
        } else {
          out.errorMsg = outcome.errorMsg;
        }
      } else if (parsed.linkType === 'user' && parsed.secUid) {
        out.works = await this.bridge.getUserPosts(parsed.secUid, this.preferences.creatorMaxItems);
        if (out.works.length === 0) {
          out.errorMsg = '未能获取到该博主作品列表';
        }
      } else if (parsed.linkType === 'collection' && parsed.mixId) {
        out.works = await this.bridge.getMixAwemes(parsed.mixId, this.preferences.creatorMaxItems);
        if (out.works.length === 0) {
          out.errorMsg = '未能获取到该合集作品列表';
        }
      } else {
        out.errorMsg = `无法识别作品 ID（${resolved}）`;
      }
    } catch (err) {
      out.errorMsg = String(err);
    }
    return out;
  }

  private async handleParseLinks(rawText: string, autoDownload: boolean): Promise<void> {
    const urls = extractUrlsFromText(rawText);
    if (urls.length === 0) {
      this.showToast('warning', '未识别到有效的抖音链接或作品 ID');
      return;
    }
    if (this.parsing) {
      return;
    }
    if (!this.bridgeMounted) {
      this.bridgeMounted = true;
    }
    this.parsing = true;
    this.parseStatusMsg = urls.length > 1 ? `正在解析 ${urls.length} 个链接…` : '正在解析…';
    const parsedWorks: AwemeWork[] = [];
    let lastError = '';
    let reusedCount = 0;
    let finished = 0;
    let nextIdx = 0;

    const worker = async (): Promise<void> => {
      while (nextIdx < urls.length) {
        const myIdx = nextIdx;
        nextIdx += 1;
        const res = await this.parseSingleUrl(urls[myIdx]);
        finished += 1;
        if (res.works.length > 0) {
          for (let j = 0; j < res.works.length; j++) {
            parsedWorks.push(res.works[j]);
          }
          reusedCount += res.reused;
          this.upsertWorksFront(res.works);
        } else if (res.errorMsg) {
          lastError = res.errorMsg;
        }
        if (urls.length > 1) {
          this.parseStatusMsg = `已完成 ${finished}/${urls.length}…`;
        }
      }
    };

    try {
      const pool: Promise<void>[] = [];
      const n = Math.min(PARSE_CONCURRENCY, urls.length);
      for (let i = 0; i < n; i++) {
        pool.push(worker());
      }
      await Promise.all(pool);

      if (parsedWorks.length > 0) {
        this.parseSuccessTick += 1;
        const reuseNote = reusedCount > 0 && reusedCount === parsedWorks.length ? '（已在画廊中，已置顶）' : '';
        this.showToast('success', `解析成功，共 ${parsedWorks.length} 个作品${reuseNote}`);
        if (this.preferences.autoOpenAfterSingleParse && urls.length === 1 && parsedWorks.length === 1) {
          this.openViewerForWork(parsedWorks[0]);
        }
        if (autoDownload) {
          await this.handleBatchDownload(parsedWorks);
        } else if (this.preferences.autoCacheLocal) {
          this.enqueueBackgroundCache(parsedWorks, false);
        }
      } else {
        this.showToast('error', `解析失败：${lastError || '请检查 Cookie 是否有效'}`);
      }
    } catch (err) {
      this.showToast('error', `解析出错：${String(err)}`);
    } finally {
      this.parsing = false;
      this.parseStatusMsg = '';
    }
  }

  private async handleRefreshWork(work: AwemeWork): Promise<AwemeWork | null> {
    if (!work || !work.awemeId) {
      return null;
    }
    this.storage.hydrateWorkDetail(work);
    if (!this.bridgeMounted) {
      this.bridgeMounted = true;
    }
    try {
      const outcome = await this.bridge.getAwemeDetailDetailed(work.awemeId);
      const fresh = outcome.work;
      if (!fresh) {
        return null;
      }
      if (fresh.coverUrl) {
        work.coverUrl = fresh.coverUrl;
      }
      if (fresh.musicUrls.length > 0) {
        work.musicUrls = fresh.musicUrls.slice();
      }
      if (fresh.resolution) {
        work.resolution = fresh.resolution;
      }
      if (fresh.durationMs > 0) {
        work.durationMs = fresh.durationMs;
      }
      work.parsedAt = Date.now();
      for (let i = 0; i < fresh.assets.length; i++) {
        if (i < work.assets.length) {
          if (fresh.assets[i].videoUrls.length > 0) {
            work.assets[i].videoUrls = fresh.assets[i].videoUrls.slice();
          }
          if (fresh.assets[i].imageUrls.length > 0) {
            work.assets[i].imageUrls = fresh.assets[i].imageUrls.slice();
          }
          if (fresh.assets[i].thumbUrl) {
            work.assets[i].thumbUrl = fresh.assets[i].thumbUrl;
          }
          if (fresh.assets[i].width > 0) {
            work.assets[i].width = fresh.assets[i].width;
          }
          if (fresh.assets[i].height > 0) {
            work.assets[i].height = fresh.assets[i].height;
          }
        } else {
          work.assets.push(fresh.assets[i]);
        }
      }
      this.refreshWorkReference(work);
      return work;
    } catch {
      return null;
    }
  }

  private async handleDownloadWork(work: AwemeWork): Promise<boolean> {
    this.storage.hydrateWorkDetail(work);
    this.downloadingId = work.awemeId;
    try {
      let ok = await this.downloader.downloadWorkToSandbox(
        work,
        this.storage.getDownloadsRoot(),
        this.preferences.downloadGalleryMusic
      );
      if (!ok) {
        const refreshed = await this.handleRefreshWork(work);
        if (refreshed) {
          ok = await this.downloader.downloadWorkToSandbox(
            refreshed,
            this.storage.getDownloadsRoot(),
            this.preferences.downloadGalleryMusic
          );
        }
      }
      if (ok) {
        this.refreshWorkReference(work);
        this.historyRecords = this.storage.upsertHistoryFromWork(work);
        this.refreshStorageSummary();
        this.showToast('success', `已缓存：${work.title}`);
      } else {
        this.showToast('error', '下载失败（请检查网络或 Cookie 是否有效）');
      }
      return ok;
    } finally {
      this.downloadingId = '';
    }
  }

  private async handleBatchDownload(targets: AwemeWork[]): Promise<void> {
    let okCount = 0;
    let failCount = 0;
    for (let i = 0; i < targets.length; i++) {
      this.parseStatusMsg = `正在下载 (${i + 1}/${targets.length})：${targets[i].title}`;
      const ok = await this.handleDownloadWork(targets[i]);
      if (ok) {
        okCount += 1;
      } else {
        failCount += 1;
      }
    }
    this.parseStatusMsg = '';
    this.showToast(
      failCount > 0 ? 'warning' : 'success',
      `下载完成：成功 ${okCount} 项，失败 ${failCount} 项`
    );
  }

  private async handleEnsureSlideCached(work: AwemeWork, slideIdx: number): Promise<boolean> {
    this.storage.hydrateWorkDetail(work);
    const ok = await this.downloader.downloadSingleAssetToSandbox(
      work,
      slideIdx,
      this.storage.getDownloadsRoot()
    );
    if (ok) {
      this.refreshWorkReference(work);
    }
    return ok;
  }

  private async handleEnsureMusicCached(work: AwemeWork): Promise<string> {
    const path = await this.downloader.downloadWorkMusicToSandbox(
      work,
      this.storage.getDownloadsRoot()
    );
    if (path) {
      this.refreshWorkReference(work);
      if (work.downloaded) {
        this.historyRecords = this.storage.upsertHistoryFromWork(work);
      }
    }
    return path;
  }

  private async handleExportWorkMusic(
    context: common.UIAbilityContext,
    work: AwemeWork
  ): Promise<void> {
    this.viewerBusyExportMusic = true;
    try {
      const musicPath = await this.handleEnsureMusicCached(work);
      if (!musicPath) {
        this.showToast('error', '配乐下载失败');
        return;
      }
      const exported = await this.downloader.exportAudioToDevice(
        context,
        musicPath,
        work.musicTitle || `${work.title}_bgm`
      );
      if (exported) {
        this.showToast('success', '背景音乐已导出至设备文件');
      }
    } catch (err) {
      this.showToast('error', `导出配乐失败：${String(err)}`);
    } finally {
      this.viewerBusyExportMusic = false;
    }
  }

  private async handleSaveSelectedAssetsToGallery(
    context: common.UIAbilityContext,
    work: AwemeWork,
    indices: number[]
  ): Promise<void> {
    this.storage.hydrateWorkDetail(work);
    this.viewerBusyGallery = true;
    try {
      let res = await this.downloader.saveSelectedWorkAssetsToSystemGallery(
        context,
        work,
        indices,
        this.storage.getDownloadsRoot()
      );
      if (res.saved === 0 && res.failed > 0) {
        const refreshed = await this.handleRefreshWork(work);
        if (refreshed) {
          res = await this.downloader.saveSelectedWorkAssetsToSystemGallery(
            context,
            refreshed,
            indices,
            this.storage.getDownloadsRoot()
          );
        }
      }
      if (res.saved > 0) {
        work.downloaded = true;
        this.refreshWorkReference(work);
        this.historyRecords = this.storage.upsertHistoryFromWork(work);
        this.refreshStorageSummary();
        this.gallerySaveTick += 1;
        const videoNote = res.savedAsVideo > 0 ? '（超10秒实况已按完整视频保存）' : '';
        this.showToast(
          'success',
          `已存入相册 ${res.saved} 项${res.failed > 0 ? `，失败 ${res.failed} 项` : ''}${videoNote}`
        );
      } else {
        this.showToast('error', `存入相册失败：${res.errorMsg || '请检查权限'}`);
      }
    } finally {
      this.viewerBusyGallery = false;
    }
  }

  // ---------------------------------------------------------------- Author Profile

  private async handleOpenAuthorProfile(secUid: string, name: string, avatar: string): Promise<void> {
    if (!secUid) {
      this.showToast('warning', '该作品暂缺作者标识');
      return;
    }
    this.viewerWork = null;
    this.authorSheetVisible = true;
    this.syncOverlaySystemBar();
    this.authorTargetSecUid = secUid;
    this.authorFallbackName = name;
    this.authorFallbackAvatar = avatar;
    this.authorProfile = null;
    this.authorWorks = [];
    this.authorNextCursor = 0;
    this.authorHasMore = false;
    this.authorErrorMsg = '';
    this.authorLoading = true;

    try {
      const profile = await this.bridge.getUserProfile(secUid);
      if (this.authorTargetSecUid !== secUid) {
        return;
      }
      this.authorProfile = profile;
      const page = await this.bridge.getUserPostsPage(secUid, 0, 18);
      if (this.authorTargetSecUid !== secUid) {
        return;
      }
      this.authorWorks = page.works;
      this.authorNextCursor = page.nextCursor;
      this.authorHasMore = page.hasMore;
      if (page.works.length === 0 && page.errorMsg) {
        this.authorErrorMsg = page.errorMsg;
      }
    } catch (err) {
      this.authorErrorMsg = String(err);
      this.showToast('error', `加载作者主页失败：${String(err)}`);
    } finally {
      this.authorLoading = false;
    }
  }

  private async handleLoadMoreAuthorPosts(): Promise<void> {
    if (this.authorLoading || !this.authorHasMore || !this.authorTargetSecUid) {
      return;
    }
    this.authorLoading = true;
    const secUid = this.authorTargetSecUid;
    try {
      const page = await this.bridge.getUserPostsPage(secUid, this.authorNextCursor, 18);
      if (this.authorTargetSecUid !== secUid) {
        return;
      }
      const seen = new Set<string>();
      for (let i = 0; i < this.authorWorks.length; i++) {
        seen.add(this.authorWorks[i].awemeId);
      }
      const appended = this.authorWorks.slice();
      for (let i = 0; i < page.works.length; i++) {
        if (!seen.has(page.works[i].awemeId)) {
          appended.push(page.works[i]);
        }
      }
      this.authorWorks = appended;
      this.authorNextCursor = page.nextCursor;
      this.authorHasMore = page.hasMore;
    } finally {
      this.authorLoading = false;
    }
  }

  // ---------------------------------------------------------------- Anti-Ban Shared Comments (Roam Drawer + Comments Tab)

  private applyCommentsResult(res: CommentsLoadResult): void {
    this.commentsList = res.comments;
    this.commentImages = res.images;
    this.commentVoiceCount = res.voiceCount;
    this.commentsWarning = res.warning;
    this.commentsNextCursor = res.nextCursor;
    this.commentsHasMore = res.hasMore;
    this.commentsRateLimited = res.rateLimited;
  }

  private openFullCommentsTabForAweme(awemeId: string): void {
    this.viewerWork = null;
    this.authorSheetVisible = false;
    this.roamVisible = false;
    this.roamCommentDrawerOpen = false;
    this.switchToTab(TAB_COMMENTS);
    void this.handleLoadComments(awemeId, false);
  }

  private async handleLoadComments(targetRaw: string, forceRefresh: boolean): Promise<void> {
    if (!this.bridgeMounted) {
      this.bridgeMounted = true;
    }
    let cleanId = targetRaw.trim();
    if (cleanId.indexOf('http') >= 0 || cleanId.indexOf('douyin.com') >= 0) {
      const urls = extractUrlsFromText(cleanId);
      const first = urls.length > 0 ? urls[0] : cleanId;
      const resolved = isShortUrl(first) ? await resolveShortUrl(first) : first;
      const parsed = parseDouyinUrl(first, resolved);
      if (parsed.awemeId) {
        cleanId = parsed.awemeId;
      }
    }
    if (!cleanId) {
      this.showToast('warning', '请输入有效的作品 ID 或链接');
      return;
    }

    this.commentTargetId = cleanId;
    if (!forceRefresh) {
      // 1) In-memory cache hit (0 network requests!)
      const mem = this.commentsCache.get(cleanId);
      if (mem && mem.comments.length > 0) {
        this.applyCommentsResult(mem);
        return;
      }
      // 2) Persistent disk cache hit (0 network requests!)
      const disk = this.storage.loadCachedComments(cleanId);
      if (disk && disk.comments.length > 0) {
        this.commentsCache.set(cleanId, disk);
        this.applyCommentsResult(disk);
        return;
      }
    }

    // Clear stale comments when switching to a brand new uncached work
    if (!forceRefresh) {
      this.commentsList = [];
      this.commentImages = [];
      this.commentVoiceCount = 0;
      this.commentsHasMore = false;
      this.commentsNextCursor = 0;
    }
    this.commentsLoading = true;
    this.commentsWarning = '';
    this.commentsRateLimited = false;
    try {
      const res = await this.bridge.getAwemeCommentsPage(cleanId, 0, 20);
      if (this.commentTargetId !== cleanId) {
        return;
      }
      this.applyCommentsResult(res);
      if (res.comments.length > 0) {
        this.commentsCache.set(cleanId, res);
        this.storage.saveCachedComments(res);
      }
      if (res.warning) {
        this.showToast('warning', res.warning);
      }
    } catch (err) {
      this.showToast('error', `评论加载失败：${String(err)}`);
    } finally {
      this.commentsLoading = false;
    }
  }

  private async handleLoadMoreComments(): Promise<void> {
    if (
      this.commentsLoading ||
      this.commentsLoadingMore ||
      !this.commentsHasMore ||
      !this.commentTargetId
    ) {
      return;
    }
    const targetId = this.commentTargetId;
    this.commentsLoadingMore = true;
    this.commentsRateLimited = false;
    try {
      const page = await this.bridge.getAwemeCommentsPage(targetId, this.commentsNextCursor, 20);
      if (this.commentTargetId !== targetId) {
        return;
      }
      if (page.rateLimited) {
        this.commentsRateLimited = true;
        this.commentsWarning = page.warning;
        return;
      }
      if (page.warning) {
        this.commentsWarning = page.warning;
      }

      const seenCids = new Set<string>();
      for (let i = 0; i < this.commentsList.length; i++) {
        seenCids.add(this.commentsList[i].cid);
      }
      const mergedComments = this.commentsList.slice();
      for (let i = 0; i < page.comments.length; i++) {
        const c = page.comments[i];
        if (!seenCids.has(c.cid)) {
          seenCids.add(c.cid);
          mergedComments.push(c);
        }
      }

      const seenImgKeys = new Set<string>();
      for (let i = 0; i < this.commentImages.length; i++) {
        seenImgKeys.add(this.commentImages[i].key);
      }
      const mergedImgs = this.commentImages.slice();
      for (let i = 0; i < page.images.length; i++) {
        if (!seenImgKeys.has(page.images[i].key)) {
          seenImgKeys.add(page.images[i].key);
          mergedImgs.push(page.images[i]);
        }
      }

      const nextVoices = this.commentVoiceCount + page.voiceCount;
      this.commentsList = mergedComments;
      this.commentImages = mergedImgs;
      this.commentVoiceCount = nextVoices;
      this.commentsNextCursor = page.nextCursor;
      this.commentsHasMore = page.hasMore;

      const updatedCache = new CommentsLoadResult();
      updatedCache.awemeId = targetId;
      updatedCache.comments = mergedComments;
      updatedCache.images = mergedImgs;
      updatedCache.voiceCount = nextVoices;
      updatedCache.nextCursor = page.nextCursor;
      updatedCache.hasMore = page.hasMore;
      updatedCache.complete = !page.hasMore;
      updatedCache.warning = this.commentsWarning;
      updatedCache.cachedAt = Date.now();
      this.commentsCache.set(targetId, updatedCache);
      this.storage.saveCachedComments(updatedCache);
    } catch (err) {
      this.showToast('error', `加载更多评论失败：${String(err)}`);
    } finally {
      this.commentsLoadingMore = false;
    }
  }

  private async handleLoadCommentReplies(cid: string, loadMore: boolean): Promise<void> {
    if (!cid || !this.commentTargetId) {
      return;
    }
    let targetIdx = -1;
    for (let i = 0; i < this.commentsList.length; i++) {
      if (this.commentsList[i].cid === cid) {
        targetIdx = i;
        break;
      }
    }
    if (targetIdx < 0) {
      return;
    }
    const target = this.commentsList[targetIdx];
    if (!loadMore && target.repliesLoaded) {
      target.repliesExpanded = !target.repliesExpanded;
      this.commentsList = this.commentsList.slice();
      return;
    }
    if (this.loadingReplyCid.length > 0) {
      return;
    }
    this.loadingReplyCid = cid;
    try {
      const res = await this.bridge.getCommentReplies(
        this.commentTargetId,
        cid,
        loadMore ? target.replyCursor : 0,
        20
      );
      if (res.errorMsg) {
        this.showToast('warning', res.errorMsg);
        return;
      }
      const seenReply = new Set<string>();
      for (let i = 0; i < target.replies.length; i++) {
        seenReply.add(target.replies[i].cid);
      }
      let newVoices = 0;
      const mergedReplies = target.replies.slice();
      for (let i = 0; i < res.replies.length; i++) {
        const rep = res.replies[i];
        if (!seenReply.has(rep.cid)) {
          seenReply.add(rep.cid);
          mergedReplies.push(rep);
          if (rep.hasAudio) {
            newVoices += 1;
          }
        }
      }
      target.replies = mergedReplies;
      target.replyCursor = res.nextCursor;
      target.replyHasMore = res.hasMore;
      target.repliesLoaded = true;
      target.repliesExpanded = true;

      if (res.images.length > 0) {
        const imgKeys = new Set<string>();
        for (let i = 0; i < this.commentImages.length; i++) {
          imgKeys.add(this.commentImages[i].key);
        }
        const mergedImgs = this.commentImages.slice();
        for (let i = 0; i < res.images.length; i++) {
          if (!imgKeys.has(res.images[i].key)) {
            imgKeys.add(res.images[i].key);
            mergedImgs.push(res.images[i]);
          }
        }
        this.commentImages = mergedImgs;
      }
      if (newVoices > 0) {
        this.commentVoiceCount += newVoices;
      }
      this.commentsList = this.commentsList.slice();
      const cached = this.commentsCache.get(this.commentTargetId);
      if (cached) {
        cached.comments = this.commentsList;
        cached.images = this.commentImages;
        cached.voiceCount = this.commentVoiceCount;
        this.storage.saveCachedComments(cached);
      }
    } catch (err) {
      this.showToast('error', `加载回复失败：${String(err)}`);
    } finally {
      this.loadingReplyCid = '';
    }
  }

  private async handleSaveCommentImagesToGallery(
    context: common.UIAbilityContext,
    keys: string[]
  ): Promise<void> {
    this.commentBusyGallery = true;
    try {
      const selected: CommentImageItem[] = [];
      for (let i = 0; i < this.commentImages.length; i++) {
        if (keys.indexOf(this.commentImages[i].key) >= 0) {
          selected.push(this.commentImages[i]);
        }
      }
      if (selected.length === 0) {
        return;
      }
      await this.downloader.downloadCommentImagesToSandbox(
        this.commentTargetId || 'comments',
        selected,
        this.storage.getDownloadsRoot()
      );
      const res = await this.downloader.saveCommentImagesToSystemGallery(context, selected);
      if (res.saved > 0) {
        this.commentImages = this.commentImages.slice();
        this.gallerySaveTick += 1;
        const videoNote = res.savedAsVideo > 0 ? '（超10秒实况已按完整视频保存）' : '';
        this.showToast(
          'success',
          `已存入相册 ${res.saved} 项${res.failed > 0 ? `，失败 ${res.failed} 项` : ''}${videoNote}`
        );
      } else {
        this.showToast('error', `保存相册失败：${res.errorMsg || '请检查权限'}`);
      }
    } finally {
      this.commentBusyGallery = false;
    }
  }

  // ---------------------------------------------------------------- Storage / History Cleanup

  private workFromHistoryRecord(record: DownloadHistoryRecord): AwemeWork {
    for (let i = 0; i < this.works.length; i++) {
      if (this.works[i].awemeId === record.awemeId) {
        return this.storage.hydrateWorkDetail(this.works[i]);
      }
    }
    const w = new AwemeWork();
    w.awemeId = record.awemeId;
    w.title = record.title;
    w.mediaType = record.awemeType;
    w.isLivePhoto = record.isLivePhoto;
    w.authorName = record.authorName;
    w.authorSecUid = record.authorSecUid;
    w.authorAvatarUrl = record.authorAvatarUrl || '';
    w.coverUrl = record.coverUrl;
    w.sandboxDir = record.sandboxDir;
    w.localMusicPath = record.localMusicPath || '';
    w.musicTitle = record.musicTitle || '';
    w.musicUrls = Array.isArray(record.musicUrls) ? record.musicUrls.slice() : [];
    w.commentCount = record.commentCount || 0;
    w.downloaded = record.fileExists;
    w.savedToGallery = record.savedToGallery;
    w.savedAssetIndices = Array.isArray(record.savedAssetIndices) ? record.savedAssetIndices.slice() : [];

    if (record.awemeType === 'video') {
      const a = new MediaAssetItem();
      a.kind = 'video';
      a.localVideoPath = record.primaryFile;
      a.savedToGallery = w.savedAssetIndices.indexOf(0) >= 0 || record.savedToGallery;
      w.assets.push(a);
    } else {
      const videosByStem = new Map<string, string>();
      const images: string[] = [];
      for (let i = 0; i < record.localFiles.length; i++) {
        const p = record.localFiles[i];
        const lower = p.toLowerCase();
        if (lower.endsWith('.mp4')) {
          videosByStem.set(p.slice(0, p.length - 4), p);
        } else if (
          lower.endsWith('.jpg') ||
          lower.endsWith('.jpeg') ||
          lower.endsWith('.png') ||
          lower.endsWith('.webp') ||
          lower.endsWith('.gif')
        ) {
          images.push(p);
        }
      }
      for (let i = 0; i < images.length; i++) {
        const imgPath = images[i];
        const dotIdx = imgPath.lastIndexOf('.');
        const stem = dotIdx > 0 ? imgPath.slice(0, dotIdx) : imgPath;
        const matchedVideo = videosByStem.get(stem) || '';
        const isMergedLive = !matchedVideo && this.downloader.isMergedLivePhotoFile(imgPath);
        const a = new MediaAssetItem();
        a.index = i;
        a.kind = (matchedVideo || isMergedLive) ? 'live_photo' : 'image';
        a.localImagePath = imgPath;
        a.localVideoPath = matchedVideo;
        a.savedToGallery = w.savedAssetIndices.indexOf(i) >= 0;
        w.assets.push(a);
      }
    }
    return w;
  }

  private handleDeleteHistoryRecords(ids: string[], deleteFiles: boolean): void {
    let filesRemoved = 0;
    const idSet = new Set<string>(ids);
    const kept: DownloadHistoryRecord[] = [];
    for (let i = 0; i < this.historyRecords.length; i++) {
      const rec = this.historyRecords[i];
      if (idSet.has(rec.awemeId)) {
        if (deleteFiles) {
          const toDelete = rec.localFiles.slice();
          if (rec.localMusicPath) {
            toDelete.push(rec.localMusicPath);
          }
          filesRemoved += this.downloader.deleteSandboxFiles(rec.sandboxDir, toDelete);
        }
      } else {
        kept.push(rec);
      }
    }
    if (deleteFiles) {
      for (let i = 0; i < this.works.length; i++) {
        if (idSet.has(this.works[i].awemeId)) {
          this.works[i].downloaded = false;
        }
      }
      this.works = this.works.slice();
      this.storage.saveWorkspaceWorks(this.works);
    }
    this.historyRecords = kept;
    this.storage.saveHistory(kept);
    this.refreshStorageSummary();
    this.showToast(
      'success',
      deleteFiles
        ? `已清理 ${ids.length} 项记录与 ${filesRemoved} 个缓存文件`
        : `已移除 ${ids.length} 条记录`
    );
  }

  private handleClearSavedMarks(): void {
    let cleared = 0;
    const next: AwemeWork[] = [];
    for (let i = 0; i < this.works.length; i++) {
      const w = this.works[i];
      if (w.savedToGallery || w.savedAssetIndices.length > 0) {
        cleared += 1;
      }
      w.savedToGallery = false;
      w.savedAssetIndices = [];
      for (let j = 0; j < w.assets.length; j++) {
        w.assets[j].savedToGallery = false;
      }
      next.push(w);
    }
    this.works = next;
    this.storage.saveWorkspaceWorks(next);
    this.historyRecords = this.storage.clearHistorySavedMarks();
    for (let i = 0; i < this.commentImages.length; i++) {
      this.commentImages[i].savedToGallery = false;
    }
    this.commentImages = this.commentImages.slice();
    this.gallerySaveTick += 1;
    this.showToast('success', cleared > 0 ? `已清除 ${cleared} 个作品的入库标记` : '已清除入库标记');
  }

  private handleClearCommentsCache(): void {
    const removed = this.storage.clearCommentsCache();
    this.commentsCache.clear();
    this.refreshStorageSummary();
    this.showToast('success', removed > 0 ? `已清理 ${removed} 份评论磁盘缓存` : '评论缓存已清空');
  }

  private buildBottomTabStyle(
    label: string,
    normalSym: Resource,
    selectedSym: Resource
  ): BottomTabBarStyle {
    const activeHex = themeAccentColor(this.galleryThemeId, this.isDarkMode);
    return new BottomTabBarStyle(
      {
        normal: new SymbolGlyphModifier(normalSym)
          .fontColor([$r('sys.color.ohos_id_color_bottom_tab_icon_off')]),
        selected: new SymbolGlyphModifier(selectedSym)
          .fontColor([activeHex]),
      },
      label
    ).labelStyle({
      selectedColor: activeHex,
      unselectedColor: $r('sys.color.ohos_id_color_bottom_tab_text_off'),
    });
  }

  @Builder
  tagSheetBuilder() {
    TagManagerSheet({
      tags: this.tags,
      favoriteColors: this.preferences.favoriteTagColors,
      targetWork: this.tagSheetWork,
      batchCount: this.tagSheetBatchIds.length,
      onClose: () => {
        this.tagSheetOpen = false;
      },
      onCreateOrUpdateTag: (t: GalleryTag) => {
        this.handleCreateOrUpdateTag(t);
      },
      onDeleteTag: (id: string) => {
        this.handleDeleteTag(id);
      },
      onToggleWorkTag: (workId: string, tagId: string) => {
        this.handleToggleWorkTag(workId, tagId);
      },
      onApplyBatchTags: (tagIds: string[]) => {
        this.handleApplyBatchTags(tagIds);
      },
      onFavoriteColorsChange: (colors: string[]) => {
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
        next.favoriteTagColors = colors.slice(0, 12);
        next.hapticFeedback = this.preferences.hapticFeedback;
        next.translucentCards = this.preferences.translucentCards;
        next.hidePasteCapsule = this.preferences.hidePasteCapsule;
        this.preferences = next;
        this.storage.savePreferences(next);
      },
    })
  }

  @Builder
  storageSheetBuilder() {
    StorageManageSheet({
      summary: this.storageSummary,
      records: this.historyRecords,
      uncachedWorkCount: this.countUncachedWorks(),
      backgroundCaching: this.backgroundCaching,
      onClose: () => {
        this.storageSheetOpen = false;
      },
      onRefresh: () => {
        this.historyRecords = this.storage.loadHistory(true);
        this.refreshStorageSummary();
        this.showToast('info', '本地存储统计已刷新');
      },
      onOpenViewer: (rec: DownloadHistoryRecord) => {
        this.viewerWork = this.workFromHistoryRecord(rec);
      },
      onDeleteRecords: (ids: string[], delFiles: boolean) => {
        this.handleDeleteHistoryRecords(ids, delFiles);
      },
      onClearCommentsCache: () => {
        this.handleClearCommentsCache();
      },
      onCacheAllOffline: () => {
        this.handleCacheAllOffline();
      },
    })
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      // Persistent Hidden ArkWeb JS Signature & Captcha Bridge
      if (this.bridgeMounted) {
        Column() {
          if (this.captchaOverlayVisible) {
            Row({ space: 10 }) {
              Column({ space: 2 }) {
                Text('抖音安全验证')
                  .fontSize(16)
                  .fontWeight(FontWeight.Bold)
                  .fontColor($r('app.color.text_primary'))
                Text('完成下方验证后自动继续解析')
                  .fontSize(12)
                  .fontColor($r('app.color.text_secondary'))
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)

              Button('取消')
                .height(34)
                .fontSize(13)
                .fontColor($r('app.color.text_secondary'))
                .backgroundColor($r('app.color.pill_bg'))
                .borderRadius(17)
                .padding({ left: 16, right: 16 })
                .onClick(() => {
                  this.bridge.cancelActiveCaptcha();
                })
            }
            .width('100%')
            .padding({ left: 16, right: 16, top: this.topSafeHeight + 8, bottom: 10 })
            .backgroundColor($r('app.color.card_bg'))
            .border({ width: { bottom: 0.5 }, color: $r('app.color.divider') })
          }

          Web({ src: 'about:blank', controller: this.bridge.webController })
            .width('100%')
            .layoutWeight(1)
            .enabled(this.captchaOverlayVisible)
            .hitTestBehavior(this.captchaOverlayVisible ? HitTestMode.Default : HitTestMode.None)
            .javaScriptAccess(true)
            .domStorageAccess(true)
            .fileAccess(false)
            .allowDrop(null)
            .mixedMode(MixedMode.All)
            .mediaPlayGestureAccess(true)
            .onLoadIntercept((event: OnLoadInterceptEvent): boolean => {
              try {
                const reqUrl = event && event.data ? event.data.getRequestUrl() : '';
                if (reqUrl && (reqUrl.startsWith('file://') || reqUrl.startsWith('data:'))) {
                  return true;
                }
              } catch {
                // ignore
              }
              return false;
            })
            .onInterceptRequest((event: OnInterceptRequestEvent): WebResourceResponse | null => {
              if (this.captchaOverlayVisible) {
                return null;
              }
              try {
                const reqUrl = event && event.request ? event.request.getRequestUrl().toLowerCase() : '';
                if (
                  reqUrl.indexOf('douyinvod.com') >= 0 ||
                  reqUrl.indexOf('bytevcloud.com') >= 0 ||
                  reqUrl.indexOf('.mp4') >= 0 ||
                  reqUrl.indexOf('.m4s') >= 0 ||
                  reqUrl.indexOf('.flv') >= 0
                ) {
                  const blocked = new WebResourceResponse();
                  blocked.setResponseData('');
                  blocked.setResponseEncoding('utf-8');
                  blocked.setResponseMimeType('text/plain');
                  blocked.setResponseCode(204);
                  blocked.setReasonMessage('Blocked');
                  blocked.setResponseIsReady(true);
                  return blocked;
                }
              } catch {
                // ignore
              }
              return null;
            })
            .javaScriptProxy({
              object: this.bridge.jsProxyTarget,
              name: '__dyNativeBridge',
              methodList: ['onFetchStage', 'onFetchReady', 'onCaptchaState', 'onFetchChunk'],
              controller: this.bridge.webController,
            })
            .onControllerAttached(() => {
              this.bridge.onControllerAttached(this.storage.loadSavedCookies());
            })
            .onPageBegin((event: OnPageBeginEvent) => {
              if (event && event.url) {
                this.bridge.onPageStarted(event.url);
              }
            })
            .onPageEnd((event: OnPageEndEvent) => {
              if (event && event.url) {
                this.bridge.onPageFinished(event.url);
              }
            })
            .onConsole((event: OnConsoleEvent): boolean => {
              if (event && event.message) {
                this.bridge.logWebConsole(
                  Number(event.message.getMessageLevel()),
                  event.message.getMessage()
                );
              }
              return false;
            })
        }
        .width('100%')
        .height('100%')
        .backgroundColor(this.captchaOverlayVisible ? $r('app.color.card_bg') : Color.Transparent)
        .opacity(this.captchaOverlayVisible ? 1 : 0)
        .zIndex(this.captchaOverlayVisible ? 95 : 0)
        .enabled(this.captchaOverlayVisible)
        .hitTestBehavior(this.captchaOverlayVisible ? HitTestMode.Default : HitTestMode.None)
      }

      // Full-Screen 60fps OpenGL ES 3.0 Living Shader Backdrop covering ALL pages (Gallery, Comments, Settings, Author)
      Stack() {
        Column()
          .width('100%')
          .height('100%')
          .linearGradient({
            angle: 145,
            colors: [
              [getVisualSurface(this.galleryThemeId, this.isDarkMode).headerGradStart, 0.0],
              [getVisualSurface(this.galleryThemeId, this.isDarkMode).headerGradEnd, 1.0],
            ],
          })

        LivingShaderBackdrop({
          themeId: this.galleryThemeId,
          isDark: this.isDarkMode,
          variant: 'header',
          paused: !this.pageForeground ||
            (this.roamVisible && !this.authorSheetVisible && !this.viewerUsesLiveShader()) ||
            (this.viewerWork !== null && !this.viewerUsesLiveShader()),
          phaseOffset: 0.25,
        })

        // Gentle Theater Dim Vignette in 炫光大卡 mode (keeps live shader colorful & luminous, just subtly toned!)
        Column()
          .width('100%')
          .height('100%')
          .linearGradient({
            direction: GradientDirection.Bottom,
            colors: [
              ['rgba(8, 10, 18, 0.16)', 0.0],
              ['rgba(8, 10, 18, 0.11)', 0.48],
              ['rgba(8, 10, 18, 0.24)', 1.0],
            ],
          })
          .opacity(this.isTalentCardStage() ? 1 : 0)
          .animation({ duration: 260, curve: Curve.EaseInOut })
          .hitTestBehavior(HitTestMode.None)
      }
      .width('100%')
      .height('100%')
      .hitTestBehavior(HitTestMode.None)
      .zIndex(0)

      // Clean 2-Tab Workspace: 画廊 · 评论 (设置 enters via top-right gear icon as zIndex(35) full-bleed overlay!)
      HdsTabs({ controller: this.tabsController }) {
        // Tab 0: 画廊
        TabContent() {
          ParseView({
            works: $works,
            tags: this.tags,
            viewMode: this.preferences.galleryViewMode,
            talentShuffleNonce: this.talentShuffleNonce,
            hidePasteCapsule: this.preferences.hidePasteCapsule,
            parsing: this.parsing,
            statusMessage: this.parseStatusMsg,
            downloadingId: this.downloadingId,
            busySharing: this.busySharing,
            accountStatus: this.accountStatus,
            parseSuccessTick: this.parseSuccessTick,
            autoParseOnPaste: this.preferences.autoParseOnPaste,
            clipboardCheckTick: this.clipboardCheckTick,
            isActiveTab: this.pageForeground &&
              !this.roamVisible &&
              !this.settingsVisible &&
              this.viewerWork === null &&
              !this.authorSheetVisible &&
              this.currentTabIndex === TAB_GALLERY,
            gridScroller: this.parseGridScroller,
            onParseLinks: (raw: string, autoDl: boolean) => {
              void this.handleParseLinks(raw, autoDl);
            },
            onHydrateWork: (w: AwemeWork): AwemeWork => {
              return this.storage.hydrateWorkDetail(w);
            },
            onRefreshWork: async (w: AwemeWork): Promise<AwemeWork | null> => {
              return await this.handleRefreshWork(w);
            },
            onOpenViewer: (w: AwemeWork) => {
              this.openViewerForWork(w);
            },
            onOpenRoam: () => {
              this.openRoamOverlay('');
            },
            onJumpToRoam: (w: AwemeWork) => {
              this.openRoamOverlay(w.awemeId);
            },
            onDownloadWork: (w: AwemeWork) => {
              void this.handleDownloadWork(w);
            },
            onShareWork: (ctx: common.UIAbilityContext, w: AwemeWork) => {
              void this.handleShareWorkAssets(ctx, w, []);
            },
            onShareBatchWorks: (ctx: common.UIAbilityContext, list: AwemeWork[]) => {
              void this.handleShareWorksBatch(ctx, list);
            },
            onToggleFavorite: (w: AwemeWork) => {
              this.handleSetWorkFavorite(w, !w.favorited);
              this.showToast('success', w.favorited ? '已加入收藏' : '已取消收藏');
            },
            onOpenTagForWork: (w: AwemeWork) => {
              this.openTagSheetForWork(w);
            },
            onOpenTagForBatch: (ids: string[]) => {
              this.openTagSheetForBatch(ids);
            },
            onOpenTagManager: () => {
              this.openTagManager();
            },
            onCycleViewMode: () => {
              const cur = this.preferences.galleryViewMode;
              const nextMode: GalleryViewMode = cur === 'album' ? 'compact' : (cur === 'compact' ? 'card' : 'album');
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
              next.galleryCompactGrid = nextMode === 'compact';
              next.galleryViewMode = nextMode;
              next.favoriteTagColors = this.preferences.favoriteTagColors.slice();
              next.hapticFeedback = this.preferences.hapticFeedback;
              next.translucentCards = this.preferences.translucentCards;
              next.hidePasteCapsule = this.preferences.hidePasteCapsule;
              this.preferences = next;
              this.storage.savePreferences(next);
              if (nextMode === 'card') {
                this.talentShuffleNonce += 1;
              }
              this.syncOverlaySystemBar();
              const modeLabel = nextMode === 'card'
                ? '炫光大卡 · 真随机发牌 & 冰水碎裂'
                : (nextMode === 'compact' ? '已切换 · 3 列纯图模式' : '已切换 · 2 列画册模式');
              this.showToast('info', modeLabel);
            },
            onOpenComments: (w: AwemeWork) => {
              this.openFullCommentsTabForAweme(w.awemeId);
            },
            onOpenAuthor: (w: AwemeWork) => {
              void this.handleOpenAuthorProfile(w.authorSecUid, w.authorName, w.authorAvatarUrl);
            },
            onRemoveWork: (id: string, delFiles: boolean) => {
              this.handleRemoveWorks([id], delFiles);
            },
            onBatchDownload: (list: AwemeWork[]) => {
              void this.handleBatchDownload(list);
            },
            onBatchRemove: (ids: string[], delFiles: boolean) => {
              this.handleRemoveWorks(ids, delFiles);
            },
            onOpenSettings: () => {
              this.openSettingsOverlay();
            },
            onShowToast: (kind: ToastKind, msg: string) => {
              this.showToast(kind, msg);
            },
            onRequestConfirm: (req: GlassConfirmRequest) => {
              this.confirmRequest = req;
            },
          })
        }
        .tabBar(this.buildBottomTabStyle(
          '画廊',
          $r('sys.symbol.picture'),
          $r('sys.symbol.picture_fill')
        ))

        // Tab 1: 评论 (Anti-Ban Guarded Comments & Image Explorer)
        TabContent() {
          CommentsView({
            galleryWorks: this.works,
            targetAwemeId: this.commentTargetId,
            comments: this.commentsList,
            images: this.commentImages,
            voiceCount: this.commentVoiceCount,
            loading: this.commentsLoading,
            loadingMore: this.commentsLoadingMore,
            hasMore: this.commentsHasMore,
            rateLimited: this.commentsRateLimited,
            loadingReplyCid: this.loadingReplyCid,
            warningMsg: this.commentsWarning,
            busySavingImages: this.commentBusyGallery,
            busySharing: this.busySharing,
            savedUpdateTick: this.gallerySaveTick,
            isActiveTab: this.pageForeground &&
              !this.roamVisible &&
              !this.settingsVisible &&
              this.viewerWork === null &&
              !this.authorSheetVisible &&
              this.currentTabIndex === TAB_COMMENTS,
            previewImage: $commentPreviewImage,
            listScroller: this.commentsListScroller,
            onTargetChange: (val: string) => {
              this.commentTargetId = val;
            },
            onLoadComments: (target: string, forceRefresh: boolean) => {
              void this.handleLoadComments(target, forceRefresh);
            },
            onLoadMoreComments: () => {
              void this.handleLoadMoreComments();
            },
            onToggleOrLoadReplies: (cid: string, loadMore: boolean) => {
              void this.handleLoadCommentReplies(cid, loadMore);
            },
            onSaveSelectedToGallery: (ctx: common.UIAbilityContext, keys: string[]) => {
              void this.handleSaveCommentImagesToGallery(ctx, keys);
            },
            onShareSelectedImages: (ctx: common.UIAbilityContext, keys: string[]) => {
              void this.handleShareCommentImages(ctx, keys);
            },
          })
        }
        .tabBar(this.buildBottomTabStyle(
          '评论',
          $r('sys.symbol.message'),
          $r('sys.symbol.message_fill')
        ))
      }
      .width('100%')
      .height('100%')
      .scale({ x: this.splashExiting ? 1 : 0.988, y: this.splashExiting ? 1 : 0.988 })
      .opacity(this.settingsVisible || this.authorSheetVisible || this.viewerUsesLiveShader() ? 0 : 1)
      .hitTestBehavior(
        this.settingsVisible || this.authorSheetVisible || this.viewerUsesLiveShader()
          ? HitTestMode.None
          : HitTestMode.Default
      )
      .vertical(false)
      .barPosition(BarPosition.End)
      .barOverlap(true)
      .scrollable(this.preferences.galleryViewMode !== 'card')
      .animationDuration(240)
      .barFloatingStyle({
        barBottomMargin: this.bottomSafeHeight > 0 ? this.bottomSafeHeight : 16,
        adaptToHandedness: true,
        gradientMask: {
          maskColor: '#00000000',
          maskHeight: (this.bottomSafeHeight > 0 ? this.bottomSafeHeight : 16) + 74,
        },
        systemMaterialEffect: {
          materialType: this.tabMaterialType,
          materialLevel: this.tabMaterialLevel,
        },
      })
      .zIndex(1)
      .onSelected((idx: number) => {
        if (idx !== this.currentTabIndex) {
          HapticHelper.tick();
        }
        this.currentTabIndex = idx;
        this.syncOverlaySystemBar();
      })
      .onChange((idx: number) => {
        this.currentTabIndex = idx;
        this.syncOverlaySystemBar();
        hilog.info(0x0000, 'DouyinTabs', 'Tab switched to index=%{public}d', idx);
      })

      // Full-Screen Immersive「漫游」Overlay Layer (zIndex 30: covers bottom Tab bar, keeps Gallery scroll intact)
      if (this.roamVisible) {
        Column() {
          DouyinFeedView({
            works: this.works,
            allTags: this.tags,
            isActive: this.pageForeground &&
              this.roamVisible &&
              this.viewerWork === null &&
              !this.authorSheetVisible &&
              this.commentPreviewImage === null,
            busySavingGallery: this.viewerBusyGallery,
            busySharing: this.busySharing,
            liveAutoLoop: this.preferences.liveAutoLoop,
            cacheDir: this.cacheDir,
            savedUpdateTick: this.gallerySaveTick,
            jumpWorkId: this.roamJumpWorkId,
            jumpTick: this.roamJumpTick,
            closeDrawerTick: this.roamCloseDrawerTick,
            commentsTargetId: this.commentTargetId,
            comments: this.commentsList,
            commentImages: this.commentImages,
            commentVoiceCount: this.commentVoiceCount,
            commentsLoading: this.commentsLoading,
            commentsLoadingMore: this.commentsLoadingMore,
            commentsHasMore: this.commentsHasMore,
            commentsRateLimited: this.commentsRateLimited,
            loadingReplyCid: this.loadingReplyCid,
            commentsWarning: this.commentsWarning,
            busySavingCommentImages: this.commentBusyGallery,
            previewCommentImage: $commentPreviewImage,
            onHydrateWork: (w: AwemeWork): AwemeWork => {
              return this.storage.hydrateWorkDetail(w);
            },
            onRefreshWork: async (w: AwemeWork): Promise<AwemeWork | null> => {
              return await this.handleRefreshWork(w);
            },
            onEnsureSlideCached: async (w: AwemeWork, idx: number): Promise<boolean> => {
              return await this.handleEnsureSlideCached(w, idx);
            },
            onSaveSelectedToGallery: (ctx: common.UIAbilityContext, w: AwemeWork, indices: number[]) => {
              void this.handleSaveSelectedAssetsToGallery(ctx, w, indices);
            },
            onShareWorkAssets: (ctx: common.UIAbilityContext, w: AwemeWork, indices: number[]) => {
              void this.handleShareWorkAssets(ctx, w, indices);
            },
            onSetFavorite: (w: AwemeWork, fav: boolean) => {
              this.handleSetWorkFavorite(w, fav);
            },
            onOpenTagSheet: (w: AwemeWork) => {
              this.openTagSheetForWork(w);
            },
            onOpenViewer: (w: AwemeWork) => {
              this.openViewerForWork(w);
            },
            onOpenAuthor: (w: AwemeWork) => {
              void this.handleOpenAuthorProfile(w.authorSecUid, w.authorName, w.authorAvatarUrl);
            },
            onRequestComments: (awemeId: string, force: boolean) => {
              void this.handleLoadComments(awemeId, force);
            },
            onLoadMoreComments: () => {
              void this.handleLoadMoreComments();
            },
            onToggleOrLoadReplies: (cid: string, more: boolean) => {
              void this.handleLoadCommentReplies(cid, more);
            },
            onSaveCommentImages: (ctx: common.UIAbilityContext, keys: string[]) => {
              void this.handleSaveCommentImagesToGallery(ctx, keys);
            },
            onShareCommentImages: (ctx: common.UIAbilityContext, keys: string[]) => {
              void this.handleShareCommentImages(ctx, keys);
            },
            onOpenFullCommentsTab: (awemeId: string) => {
              this.openFullCommentsTabForAweme(awemeId);
            },
            onExitRoam: () => {
              this.closeRoamOverlay();
            },
            onCommentDrawerStateChange: (open: boolean) => {
              this.roamCommentDrawerOpen = open;
            },
          })
        }
        .width('100%')
        .height('100%')
        .opacity(this.authorSheetVisible || this.viewerUsesLiveShader() ? 0 : 1)
        .hitTestBehavior(this.authorSheetVisible || this.viewerUsesLiveShader() ? HitTestMode.None : HitTestMode.Default)
        .zIndex(30)
        .transition(springSheetSlideUpTransition(this.motionStyle))
      }

      // Full-Bleed Settings Overlay (entered from Gallery top-right gear icon; shares root 60fps live GPU shader!)
      if (this.settingsVisible) {
        Column() {
          SettingsView({
            accountStatus: this.accountStatus,
            preferences: this.preferences,
            checkingAccount: this.checkingAccount,
            savedCookiePreview: this.savedCookiePreview,
            uncachedWorkCount: this.countUncachedWorks(),
            backgroundCaching: this.backgroundCaching,
            storageSummary: this.storageSummary,
            tagCount: this.tags.length,
            isActiveTab: this.pageForeground &&
              this.settingsVisible &&
              this.viewerWork === null &&
              !this.authorSheetVisible &&
              !this.storageSheetOpen &&
              !this.tagSheetOpen,
            scrollScroller: this.settingsScroller,
            onClose: () => {
              this.closeSettingsOverlay();
            },
            onApplyCookieString: (raw: string) => {
              void this.handleApplyCookies(raw);
            },
            onCheckAccount: () => {
              void this.refreshAccountStatus(true);
            },
            onClearCookies: () => {
              this.storage.saveSavedCookies('');
              this.storage.saveCachedAccountStatus(null);
              this.savedCookiePreview = '';
              this.bridge.clearCookies();
              this.accountStatus = new AccountStatus();
              this.showToast('success', '已清除保存的 Cookie');
            },
            onUpdatePrefs: (prefs: AppPreferences) => {
              this.preferences = prefs;
              this.storage.savePreferences(prefs);
              this.syncPaperThemeStorage();
            },
            onThemeModeChange: (mode: ThemeMode) => {
              this.applyThemeMode(mode);
            },
            onOpenStorageManager: () => {
              this.historyRecords = this.storage.loadHistory(true);
              this.refreshStorageSummary();
              this.storageSheetOpen = true;
            },
            onOpenTagManager: () => {
              this.openTagManager();
            },
            onClearCommentsCache: () => {
              this.handleClearCommentsCache();
            },
            onClearWorkspaceCache: () => {
              this.works = [];
              this.storage.saveWorkspaceWorks([]);
              this.refreshStorageSummary();
              this.showToast('success', '已清空画廊工作台列表');
            },
            onClearSavedMarks: () => {
              this.handleClearSavedMarks();
            },
            onCacheAllOffline: () => {
              this.handleCacheAllOffline();
            },
            onShowToast: (kind: ToastKind, msg: string) => {
              this.showToast(kind, msg);
            },
            onRequestConfirm: (req: GlassConfirmRequest) => {
              this.confirmRequest = req;
            },
          })
        }
        .width('100%')
        .height('100%')
        .zIndex(35)
        .transition(springSheetSlideUpTransition(this.motionStyle))
      }

      // Author Profile Modal Sheet
      if (this.authorSheetVisible) {
        Column() {
          AuthorProfileSheet({
            profile: this.authorProfile,
            fallbackName: this.authorFallbackName,
            fallbackAvatar: this.authorFallbackAvatar,
            works: this.authorWorks,
            loading: this.authorLoading,
            hasMore: this.authorHasMore,
            errorMsg: this.authorErrorMsg,
            onClose: () => {
              this.authorSheetVisible = false;
              this.syncOverlaySystemBar();
            },
            onOpenWork: (w: AwemeWork) => {
              this.openViewerForWork(w);
            },
            onAddWorksToWorkspace: (list: AwemeWork[]) => {
              this.upsertWorksFront(list);
              this.showToast('success', `已将 ${list.length} 个作品加入画廊`);
            },
            onLoadMore: () => {
              void this.handleLoadMoreAuthorPosts();
            },
            onRetry: () => {
              void this.handleOpenAuthorProfile(
                this.authorTargetSecUid,
                this.authorFallbackName,
                this.authorFallbackAvatar
              );
            },
          })
        }
        .width('100%')
        .height('100%')
        .opacity(this.viewerUsesLiveShader() ? 0 : 1)
        .hitTestBehavior(this.viewerUsesLiveShader() ? HitTestMode.None : HitTestMode.Default)
        .zIndex(40)
        .transition(springSheetSlideUpTransition(this.motionStyle))
      }

      // Interactive Media Viewer Modal
      if (this.viewerWork !== null) {
        Column() {
          MediaViewerSheet({
            work: this.viewerWork,
            allTags: this.tags,
            busySavingGallery: this.viewerBusyGallery,
            busySharing: this.busySharing,
            busyExportingMusic: this.viewerBusyExportMusic,
            cacheDir: this.cacheDir,
            savedUpdateTick: this.gallerySaveTick,
            viewerTheme: this.preferences.viewerTheme,
            liveAutoLoop: this.preferences.liveAutoLoop,
            onClose: () => {
              this.viewerWork = null;
              this.syncOverlaySystemBar();
            },
            onSaveSelectedToGallery: (
              ctx: common.UIAbilityContext,
              w: AwemeWork,
              indices: number[]
            ) => {
              void this.handleSaveSelectedAssetsToGallery(ctx, w, indices);
            },
            onShareSelectedAssets: (
              ctx: common.UIAbilityContext,
              w: AwemeWork,
              indices: number[]
            ) => {
              void this.handleShareWorkAssets(ctx, w, indices);
            },
            onToggleFavorite: (w: AwemeWork) => {
              this.handleSetWorkFavorite(w, !w.favorited);
            },
            onOpenTagSheet: (w: AwemeWork) => {
              this.openTagSheetForWork(w);
            },
            onEnsureSlideCached: async (w: AwemeWork, idx: number): Promise<boolean> => {
              return await this.handleEnsureSlideCached(w, idx);
            },
            onEnsureMusicCached: async (w: AwemeWork): Promise<string> => {
              return await this.handleEnsureMusicCached(w);
            },
            onRefreshWork: async (w: AwemeWork): Promise<AwemeWork | null> => {
              return await this.handleRefreshWork(w);
            },
            onExportMusic: (ctx: common.UIAbilityContext, w: AwemeWork) => {
              void this.handleExportWorkMusic(ctx, w);
            },
            onOpenComments: (w: AwemeWork) => {
              this.openFullCommentsTabForAweme(w.awemeId);
            },
            onOpenAuthor: (w: AwemeWork) => {
              void this.handleOpenAuthorProfile(w.authorSecUid, w.authorName, w.authorAvatarUrl);
            },
          })
        }
        .width('100%')
        .height('100%')
        .zIndex(50)
        .transition(springModalTransition(this.motionStyle))
      }

      // Full-Screen Swipeable Comment Image Lightbox (with direct share + save)
      if (this.commentPreviewImage !== null) {
        Column() {
          CommentImageLightbox({
            images: this.commentImages,
            initialImage: this.commentPreviewImage,
            busySaving: this.commentBusyGallery,
            busySharing: this.busySharing,
            savedUpdateTick: this.gallerySaveTick,
            onClose: () => {
              this.commentPreviewImage = null;
            },
            onSaveImage: (ctx: common.UIAbilityContext, key: string) => {
              void this.handleSaveCommentImagesToGallery(ctx, [key]);
            },
            onShareImage: (ctx: common.UIAbilityContext, key: string) => {
              void this.handleShareCommentImages(ctx, [key]);
            },
          })
        }
        .width('100%')
        .height('100%')
        .zIndex(55)
        .transition(springModalTransition(this.motionStyle))
      }

      // Native Spring LiquidGlass Confirm Modal (replaces jarring system AlertDialogs!)
      if (this.confirmRequest !== null) {
        GlassConfirmModal({
          request: this.confirmRequest,
          onDismiss: () => {
            this.confirmRequest = null;
          },
        })
          .zIndex(110)
      }

      // Global Hardware Frosted Spring Toast Overlay (HitTestMode.None pass-through + 4s Undo capsule!)
      GlassToasterOverlay({
        triggerSeq: this.toastSeq,
        message: this.toastText,
        kind: this.toastKind,
        actionLabel: this.toastActionLabel,
        forceDarkSurface: this.roamVisible,
        onActionTap: () => {
          const cb = this.toastActionCb;
          this.toastActionCb = null;
          if (cb !== null) {
            cb();
          }
        },
      })
        .zIndex(120)

      // Seamless, Ultra-Fast Launch Handoff (zero ugly ring, exact icon parity, 180ms optical dissolve)
      if (this.splashVisible) {
        Stack() {
          Image($r('app.media.startIcon'))
            .width(this.splashIconVp)
            .height(this.splashIconVp)
            .objectFit(ImageFit.Contain)
            .draggable(false)
            .syncLoad(true)
            .scale({ x: this.splashExiting ? 0.94 : 1, y: this.splashExiting ? 0.94 : 1 })
            .opacity(this.splashExiting ? 0 : 1)
        }
        .width('100%')
        .height('100%')
        .alignContent(Alignment.Center)
        .backgroundColor(this.paperTheme ? themeBaseBg(true) : $r('app.color.start_window_background'))
        .opacity(this.splashExiting ? 0 : 1)
        .hitTestBehavior(this.splashExiting ? HitTestMode.None : HitTestMode.Default)
        .zIndex(300)
      }

      // Invisible host anchor for Liquid Glass Tag & Storage bindSheets
      Column()
        .width(0)
        .height(0)
        .bindSheet($$this.tagSheetOpen, this.tagSheetBuilder(), {
          height: SheetSize.FIT_CONTENT,
          dragBar: true,
          showClose: false,
          preferType: SheetType.BOTTOM,
          backgroundColor: Color.Transparent,
          systemMaterial: glassSheetSurface(this.paperTheme),
        })
      Column()
        .width(0)
        .height(0)
        .bindSheet($$this.storageSheetOpen, this.storageSheetBuilder(), {
          height: SheetSize.LARGE,
          dragBar: true,
          showClose: false,
          preferType: SheetType.BOTTOM,
          backgroundColor: Color.Transparent,
          systemMaterial: glassSheetSurface(this.paperTheme),
        })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(
      this.roamVisible
        ? '#000000'
        : themeBaseBg(this.paperTheme, this.galleryThemeId, this.isDarkMode)
    )
  }
}
