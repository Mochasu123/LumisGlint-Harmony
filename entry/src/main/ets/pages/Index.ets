import { common, ConfigurationConstant } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { SymbolGlyphModifier, uiMaterial } from '@kit.ArkUI';
import { HdsTabs, HdsTabsController, hdsMaterial } from '@kit.UIDesignKit';
import {
  AccountStatus,
  AppPreferences,
  AuthorProfile,
  AwemeWork,
  CommentImageItem,
  CommentItem,
  CommentsLoadResult,
  DownloadHistoryRecord,
  MediaAssetItem,
  ThemeMode,
  ToastKind,
} from '../model/DouyinModels';
import { DouyinWebBridge } from '../service/DouyinWebBridge';
import { MediaDownloadService } from '../service/MediaDownloadService';
import { StorageService } from '../service/StorageService';
import {
  extractUrlsFromText,
  isShortUrl,
  parseDouyinUrl,
  resolveShortUrl,
} from '../utils/UrlParser';
import { ParseView } from '../components/ParseView';
import { CommentsView } from '../components/CommentsView';
import { HistoryView } from '../components/HistoryView';
import { SettingsView } from '../components/SettingsView';
import { MediaViewerSheet } from '../components/MediaViewerSheet';
import { AuthorProfileSheet } from '../components/AuthorProfileSheet';

const COOKIE_REVERIFY_INTERVAL_MS = 15 * 24 * 60 * 60 * 1000;

@Entry
@Component
struct Index {
  private bridge: DouyinWebBridge = DouyinWebBridge.getInstance();
  private storage: StorageService = StorageService.getInstance();
  private downloader: MediaDownloadService = MediaDownloadService.getInstance();

  private tabsController: HdsTabsController = new HdsTabsController();
  private parseGridScroller: Scroller = new Scroller();
  private commentsListScroller: Scroller = new Scroller();
  private historyListScroller: Scroller = new Scroller();
  private settingsScroller: Scroller = new Scroller();

  @StorageProp('topSafeHeight') topSafeHeight: number = 38;
  @StorageProp('bottomSafeHeight') bottomSafeHeight: number = 24;
  @StorageProp('isDarkMode') isDarkMode: boolean = false;
  @State tabMaterialType: hdsMaterial.MaterialType = hdsMaterial.MaterialType.ADAPTIVE;
  @State tabMaterialLevel: hdsMaterial.MaterialLevel = hdsMaterial.MaterialLevel.ADAPTIVE;

  @State currentTabIndex: number = 0;
  @State works: AwemeWork[] = [];
  @State parsing: boolean = false;
  @State parseStatusMsg: string = '';
  @State parseSuccessTick: number = 0;
  @State downloadingId: string = '';

  @State viewerWork: AwemeWork | null = null;
  @State viewerBusyGallery: boolean = false;
  @State viewerBusyExportMusic: boolean = false;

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

  @State commentTargetId: string = '';
  @State commentsList: CommentItem[] = [];
  @State commentImages: CommentImageItem[] = [];
  @State commentVoiceCount: number = 0;
  @State commentsLoading: boolean = false;
  @State loadingReplyCid: string = '';
  @State commentsWarning: string = '';
  private commentsCache: Map<string, CommentsLoadResult> = new Map();

  @State historyRecords: DownloadHistoryRecord[] = [];
  @State accountStatus: AccountStatus = new AccountStatus();
  @State checkingAccount: boolean = false;
  @State savedCookiePreview: string = '';
  @State preferences: AppPreferences = new AppPreferences();

  @State toastText: string = '';
  @State toastKind: ToastKind = 'info';
  @State captchaOverlayVisible: boolean = false;
  @State commentPreviewImage: CommentImageItem | null = null;
  private cacheDir: string = '';
  private toastTimerId: number = -1;

  aboutToAppear(): void {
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
    this.tabsController.bindScroller(0, this.parseGridScroller);
    this.tabsController.bindScroller(1, this.commentsListScroller);
    this.tabsController.bindScroller(2, this.historyListScroller);
    this.tabsController.bindScroller(3, this.settingsScroller);

    const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
    this.cacheDir = ctx.cacheDir;
    this.storage.init(ctx.filesDir);
    this.works = this.storage.loadWorkspaceWorks();
    this.historyRecords = this.storage.loadHistory();
    this.preferences = this.storage.loadPreferences();
    this.applyThemeMode(this.preferences.themeMode);
    this.savedCookiePreview = this.storage.loadSavedCookies();
    this.bridge.setCaptchaListener((visible: boolean) => {
      this.captchaOverlayVisible = visible;
    });
    const cached = this.storage.loadCachedAccountStatus();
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
      void this.refreshAccountStatus(false);
    }
  }

  aboutToDisappear(): void {
    this.tabsController.unbindScroller(this.parseGridScroller);
    this.tabsController.unbindScroller(this.commentsListScroller);
    this.tabsController.unbindScroller(this.historyListScroller);
    this.tabsController.unbindScroller(this.settingsScroller);
  }

  onBackPress(): boolean {
    if (this.captchaOverlayVisible) {
      this.bridge.cancelActiveCaptcha();
      return true;
    }
    if (this.viewerWork !== null) {
      this.viewerWork = null;
      return true;
    }
    if (this.authorSheetVisible) {
      this.authorSheetVisible = false;
      return true;
    }
    if (this.commentPreviewImage !== null) {
      this.commentPreviewImage = null;
      return true;
    }
    return false;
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
      // ignore unsupported platform
    }
  }

  private showToast(kind: ToastKind, msg: string): void {
    this.toastKind = kind;
    this.toastText = msg;
    if (this.toastTimerId >= 0) {
      clearTimeout(this.toastTimerId);
    }
    this.toastTimerId = setTimeout(() => {
      this.toastText = '';
      this.toastTimerId = -1;
    }, 3600);
  }

  private async refreshAccountStatus(notify: boolean): Promise<void> {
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

  private upsertWorksFront(newWorks: AwemeWork[]): void {
    const idSet = new Set<string>();
    for (let i = 0; i < newWorks.length; i++) {
      idSet.add(newWorks[i].awemeId);
    }
    const merged: AwemeWork[] = newWorks.slice();
    for (let i = 0; i < this.works.length; i++) {
      if (!idSet.has(this.works[i].awemeId)) {
        merged.push(this.works[i]);
      }
    }
    this.works = merged;
    this.storage.saveWorkspaceWorks(this.works);
  }

  private refreshWorkReference(updated: AwemeWork): void {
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

  private async handleParseLinks(rawText: string, autoDownload: boolean): Promise<void> {
    const urls = extractUrlsFromText(rawText);
    if (urls.length === 0) {
      this.showToast('warning', '未识别到有效的抖音链接或作品 ID');
      return;
    }
    this.parsing = true;
    this.parseStatusMsg = `准备解析 ${urls.length} 个链接…`;
    const parsedWorks: AwemeWork[] = [];
    let lastError = '';

    try {
      for (let i = 0; i < urls.length; i++) {
        const rawUrl = urls[i];
        this.parseStatusMsg = `正在解析链接 (${i + 1}/${urls.length})…`;
        const resolved = isShortUrl(rawUrl) ? await resolveShortUrl(rawUrl) : rawUrl;
        const parsed = parseDouyinUrl(rawUrl, resolved);

        if ((parsed.linkType === 'video' || parsed.linkType === 'gallery') && parsed.awemeId) {
          this.parseStatusMsg = `正在获取作品详情 ${parsed.awemeId}…`;
          const outcome = await this.bridge.getAwemeDetailDetailed(parsed.awemeId);
          if (outcome.work) {
            parsedWorks.push(outcome.work);
          } else {
            lastError = outcome.errorMsg;
          }
        } else if (parsed.linkType === 'user' && parsed.secUid) {
          const list = await this.bridge.getUserPosts(
            parsed.secUid,
            this.preferences.creatorMaxItems
          );
          for (let j = 0; j < list.length; j++) {
            parsedWorks.push(list[j]);
          }
          if (list.length === 0) {
            lastError = '未能获取到该博主作品列表';
          }
        } else if (parsed.linkType === 'collection' && parsed.mixId) {
          const list = await this.bridge.getMixAwemes(
            parsed.mixId,
            this.preferences.creatorMaxItems
          );
          for (let j = 0; j < list.length; j++) {
            parsedWorks.push(list[j]);
          }
          if (list.length === 0) {
            lastError = '未能获取到该合集作品列表';
          }
        } else {
          lastError = `无法识别作品 ID（${resolved}）`;
        }
      }

      if (parsedWorks.length > 0) {
        this.upsertWorksFront(parsedWorks);
        this.parseSuccessTick += 1;
        this.showToast('success', `解析成功，共 ${parsedWorks.length} 个作品`);
        if (autoDownload) {
          await this.handleBatchDownload(parsedWorks);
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

  private async handleDownloadWork(work: AwemeWork): Promise<boolean> {
    this.downloadingId = work.awemeId;
    try {
      const ok = await this.downloader.downloadWorkToSandbox(
        work,
        this.storage.getDownloadsRoot(),
        this.preferences.downloadGalleryMusic
      );
      if (ok) {
        this.refreshWorkReference(work);
        this.historyRecords = this.storage.upsertHistoryFromWork(work);
        this.showToast('success', `已缓存：${work.title}`);
      } else {
        this.showToast('error', '下载失败（资源地址可能已过期，请重新解析）');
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
    this.viewerBusyGallery = true;
    try {
      const res = await this.downloader.saveSelectedWorkAssetsToSystemGallery(
        context,
        work,
        indices,
        this.storage.getDownloadsRoot()
      );
      if (res.saved > 0) {
        work.downloaded = true;
        this.refreshWorkReference(work);
        this.historyRecords = this.storage.upsertHistoryFromWork(work);
        this.showToast(
          'success',
          `已存入相册 ${res.saved} 项${res.failed > 0 ? `，失败 ${res.failed} 项` : ''}`
        );
      } else {
        this.showToast('error', `存入相册失败：${res.errorMsg || '请检查权限'}`);
      }
    } finally {
      this.viewerBusyGallery = false;
    }
  }

  private async handleOpenAuthorProfile(secUid: string, name: string, avatar: string): Promise<void> {
    if (!secUid) {
      this.showToast('warning', '该作品暂缺作者标识');
      return;
    }
    this.viewerWork = null;
    this.authorSheetVisible = true;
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

  private openCommentsForAweme(awemeId: string): void {
    this.viewerWork = null;
    this.authorSheetVisible = false;
    this.commentTargetId = awemeId;
    this.tabsController.changeIndex(1);
    this.currentTabIndex = 1;
    const cached = this.commentsCache.get(awemeId);
    if (cached && cached.comments.length > 0) {
      this.commentsList = cached.comments;
      this.commentImages = cached.images;
      this.commentVoiceCount = cached.voiceCount;
      this.commentsWarning = cached.warning;
      return;
    }
    void this.handleLoadComments(awemeId);
  }

  private async handleLoadComments(targetRaw: string): Promise<void> {
    this.commentsLoading = true;
    this.commentsWarning = '';
    try {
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
      const res = await this.bridge.getAwemeComments(cleanId, false, 100);
      this.commentsList = res.comments;
      this.commentImages = res.images;
      this.commentVoiceCount = res.voiceCount;
      this.commentsWarning = res.warning;
      this.commentsCache.set(cleanId, res);
      if (res.warning) {
        this.showToast('warning', `已加载 ${res.comments.length} 条评论（${res.warning}）`);
      } else {
        this.showToast(
          'success',
          `共 ${res.comments.length} 条评论 · ${res.images.length} 图${res.voiceCount > 0 ? ` · ${res.voiceCount} 语音` : ''}`
        );
      }
    } catch (err) {
      this.showToast('error', `评论加载失败：${String(err)}`);
    } finally {
      this.commentsLoading = false;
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
      }
    } catch (err) {
      this.showToast('error', `加载回复失败：${String(err)}`);
    } finally {
      this.loadingReplyCid = '';
    }
  }

  private async handleDownloadCommentImages(keys: string[]): Promise<CommentImageItem[]> {
    const selected: CommentImageItem[] = [];
    for (let i = 0; i < this.commentImages.length; i++) {
      if (keys.indexOf(this.commentImages[i].key) >= 0) {
        selected.push(this.commentImages[i]);
      }
    }
    if (selected.length === 0) {
      return [];
    }
    const count = await this.downloader.downloadCommentImagesToSandbox(
      this.commentTargetId || 'comments',
      selected,
      this.storage.getDownloadsRoot()
    );
    this.showToast('success', `评论图片已缓存 ${count}/${selected.length} 项到沙箱`);
    return selected;
  }

  private async handleSaveCommentImagesToGallery(
    context: common.UIAbilityContext,
    keys: string[]
  ): Promise<void> {
    const selected = await this.handleDownloadCommentImages(keys);
    if (selected.length === 0) {
      return;
    }
    const res = await this.downloader.saveCommentImagesToSystemGallery(context, selected);
    if (res.saved > 0) {
      this.showToast(
        'success',
        `已存入相册 ${res.saved} 项${res.failed > 0 ? `，失败 ${res.failed} 项` : ''}`
      );
    } else {
      this.showToast('error', `保存相册失败：${res.errorMsg || '请检查权限'}`);
    }
  }

  private workFromHistoryRecord(record: DownloadHistoryRecord): AwemeWork {
    for (let i = 0; i < this.works.length; i++) {
      if (this.works[i].awemeId === record.awemeId) {
        return this.works[i];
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
          const stem = p.slice(0, p.length - 4);
          videosByStem.set(stem, p);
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
    const kept: DownloadHistoryRecord[] = [];
    for (let i = 0; i < this.historyRecords.length; i++) {
      const rec = this.historyRecords[i];
      if (ids.indexOf(rec.awemeId) >= 0) {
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
    this.historyRecords = kept;
    this.storage.saveHistory(kept);
    this.showToast(
      'success',
      deleteFiles
        ? `已删除 ${ids.length} 条记录，清理 ${filesRemoved} 个源文件`
        : `已移除 ${ids.length} 条记录`
    );
  }

  private toastBg(): string {
    if (this.toastKind === 'success') {
      return '#065F46';
    }
    if (this.toastKind === 'error') {
      return '#991B1B';
    }
    if (this.toastKind === 'warning') {
      return '#92400E';
    }
    return '#1F2937';
  }

  private buildBottomTabStyle(
    label: string,
    normalSym: Resource,
    selectedSym: Resource
  ): BottomTabBarStyle {
    return new BottomTabBarStyle(
      {
        normal: new SymbolGlyphModifier(normalSym)
          .fontColor([$r('sys.color.ohos_id_color_bottom_tab_icon_off')]),
        selected: new SymbolGlyphModifier(selectedSym)
          .fontColor([$r('sys.color.ohos_id_color_activated')]),
      },
      label
    ).labelStyle({
      selectedColor: $r('sys.color.ohos_id_color_activated'),
      unselectedColor: $r('sys.color.ohos_id_color_bottom_tab_text_off'),
    });
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      // Persistent ArkWeb JS Signature & Captcha Bridge (promoted visibly only on captcha)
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
          .onLoadIntercept((event: OnLoadInterceptEvent): boolean => {
            try {
              const reqUrl = event && event.data ? event.data.getRequestUrl() : '';
              if (reqUrl && (reqUrl.startsWith('file://') || reqUrl.startsWith('data:'))) {
                hilog.warn(0x0000, 'DouyinBridge', 'blocked non-web navigation: %{public}s', reqUrl.slice(0, 120));
                return true;
              }
            } catch {
              // ignore
            }
            return false;
          })
          .javaScriptProxy({
            object: this.bridge.jsProxyTarget,
            name: '__dyNativeBridge',
            methodList: ['onFetchStage', 'onFetchReady', 'onCaptchaState'],
            controller: this.bridge.webController,
          })
          .onControllerAttached(() => {
            this.bridge.onControllerAttached(this.storage.loadSavedCookies());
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

      // Main 4-Tab Workspace with official HarmonyOS 沉浸光感 floating bar
      HdsTabs({ controller: this.tabsController }) {
        TabContent() {
          ParseView({
            works: this.works,
            parsing: this.parsing,
            statusMessage: this.parseStatusMsg,
            downloadingId: this.downloadingId,
            accountStatus: this.accountStatus,
            parseSuccessTick: this.parseSuccessTick,
            gridScroller: this.parseGridScroller,
            onParseLinks: (raw: string, autoDl: boolean) => {
              void this.handleParseLinks(raw, autoDl);
            },
            onOpenViewer: (w: AwemeWork) => {
              this.viewerWork = w;
            },
            onDownloadWork: (w: AwemeWork) => {
              void this.handleDownloadWork(w);
            },
            onOpenComments: (w: AwemeWork) => {
              this.openCommentsForAweme(w.awemeId);
            },
            onOpenAuthor: (w: AwemeWork) => {
              void this.handleOpenAuthorProfile(w.authorSecUid, w.authorName, w.authorAvatarUrl);
            },
            onRemoveWork: (id: string) => {
              this.works = this.works.filter((item: AwemeWork) => item.awemeId !== id);
              this.storage.saveWorkspaceWorks(this.works);
            },
            onBatchDownload: (list: AwemeWork[]) => {
              void this.handleBatchDownload(list);
            },
            onClearWorkspace: () => {
              this.works = [];
              this.storage.saveWorkspaceWorks([]);
            },
            onOpenSettings: () => {
              this.tabsController.changeIndex(3);
              this.currentTabIndex = 3;
            },
            onShowToast: (kind: ToastKind, msg: string) => {
              this.showToast(kind, msg);
            },
          })
        }
        .tabBar(this.buildBottomTabStyle(
          '解析',
          $r('sys.symbol.arrow_down_circle_gap'),
          $r('sys.symbol.arrow_down_circle_gap_fill')
        ))

        TabContent() {
          CommentsView({
            targetAwemeId: this.commentTargetId,
            comments: this.commentsList,
            images: this.commentImages,
            voiceCount: this.commentVoiceCount,
            loading: this.commentsLoading,
            loadingReplyCid: this.loadingReplyCid,
            warningMsg: this.commentsWarning,
            previewImage: $commentPreviewImage,
            listScroller: this.commentsListScroller,
            onTargetChange: (val: string) => {
              this.commentTargetId = val;
            },
            onLoadComments: (target: string) => {
              void this.handleLoadComments(target);
            },
            onToggleOrLoadReplies: (cid: string, loadMore: boolean) => {
              void this.handleLoadCommentReplies(cid, loadMore);
            },
            onDownloadSelectedImages: (keys: string[]) => {
              void this.handleDownloadCommentImages(keys);
            },
            onSaveSelectedToGallery: (ctx: common.UIAbilityContext, keys: string[]) => {
              void this.handleSaveCommentImagesToGallery(ctx, keys);
            },
          })
        }
        .tabBar(this.buildBottomTabStyle(
          '评论',
          $r('sys.symbol.message'),
          $r('sys.symbol.message_fill')
        ))

        TabContent() {
          HistoryView({
            records: this.historyRecords,
            listScroller: this.historyListScroller,
            onRefresh: () => {
              this.historyRecords = this.storage.loadHistory();
              this.showToast('info', '历史记录已刷新');
            },
            onOpenViewer: (rec: DownloadHistoryRecord) => {
              this.viewerWork = this.workFromHistoryRecord(rec);
            },
            onOpenAuthor: (rec: DownloadHistoryRecord) => {
              void this.handleOpenAuthorProfile(rec.authorSecUid, rec.authorName, rec.authorAvatarUrl);
            },
            onConfirmDelete: (ids: string[], delFiles: boolean) => {
              this.handleDeleteHistoryRecords(ids, delFiles);
            },
          })
        }
        .tabBar(this.buildBottomTabStyle(
          '记录',
          $r('sys.symbol.clock'),
          $r('sys.symbol.clock_fill')
        ))

        TabContent() {
          SettingsView({
            accountStatus: this.accountStatus,
            preferences: this.preferences,
            checkingAccount: this.checkingAccount,
            savedCookiePreview: this.savedCookiePreview,
            scrollScroller: this.settingsScroller,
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
            },
            onThemeModeChange: (mode: ThemeMode) => {
              this.applyThemeMode(mode);
            },
            onClearWorkspaceCache: () => {
              this.works = [];
              this.storage.saveWorkspaceWorks([]);
              this.showToast('success', '已清空解析工作台缓存');
            },
            onShowToast: (kind: ToastKind, msg: string) => {
              this.showToast(kind, msg);
            },
          })
        }
        .tabBar(this.buildBottomTabStyle(
          '设置',
          $r('sys.symbol.gearshape'),
          $r('sys.symbol.gearshape_fill')
        ))
      }
      .width('100%')
      .height('100%')
      .vertical(false)
      .barPosition(BarPosition.End)
      .barOverlap(true)
      .scrollable(true)
      .animationDuration(280)
      .barFloatingStyle({
        barBottomMargin: this.bottomSafeHeight > 0 ? this.bottomSafeHeight : 16,
        adaptToHandedness: true,
        gradientMask: {
          maskColor: this.isDarkMode ? '#99000000' : '#CCF1F3F5',
          maskHeight: (this.bottomSafeHeight > 0 ? this.bottomSafeHeight : 16) + 74,
        },
        systemMaterialEffect: {
          materialType: this.tabMaterialType,
          materialLevel: this.tabMaterialLevel,
        },
      })
      .zIndex(1)
      .onAttach(() => {
        try {
          this.tabsController.preloadItems([0, 1, 2, 3]);
        } catch (_e) {
        }
      })
      .onSelected((idx: number) => {
        this.currentTabIndex = idx;
      })
      .onChange((idx: number) => {
        this.currentTabIndex = idx;
        hilog.info(0x0000, 'DouyinTabs', 'Tab switched to index=%{public}d', idx);
      })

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
            },
            onOpenWork: (w: AwemeWork) => {
              this.viewerWork = w;
            },
            onAddWorksToWorkspace: (list: AwemeWork[]) => {
              this.upsertWorksFront(list);
              this.showToast('success', `已将 ${list.length} 个作品加入工作台`);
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
        .zIndex(40)
      }

      // Interactive Media Viewer Modal
      if (this.viewerWork !== null) {
        Column() {
          MediaViewerSheet({
            work: this.viewerWork,
            busySavingGallery: this.viewerBusyGallery,
            busyExportingMusic: this.viewerBusyExportMusic,
            cacheDir: this.cacheDir,
            onClose: () => {
              this.viewerWork = null;
            },
            onSaveSelectedToGallery: (
              ctx: common.UIAbilityContext,
              w: AwemeWork,
              indices: number[]
            ) => {
              void this.handleSaveSelectedAssetsToGallery(ctx, w, indices);
            },
            onEnsureSlideCached: async (w: AwemeWork, idx: number): Promise<boolean> => {
              return await this.handleEnsureSlideCached(w, idx);
            },
            onEnsureMusicCached: async (w: AwemeWork): Promise<string> => {
              return await this.handleEnsureMusicCached(w);
            },
            onExportMusic: (ctx: common.UIAbilityContext, w: AwemeWork) => {
              void this.handleExportWorkMusic(ctx, w);
            },
            onOpenComments: (w: AwemeWork) => {
              this.openCommentsForAweme(w.awemeId);
            },
            onOpenAuthor: (w: AwemeWork) => {
              void this.handleOpenAuthorProfile(w.authorSecUid, w.authorName, w.authorAvatarUrl);
            },
          })
        }
        .width('100%')
        .height('100%')
        .zIndex(50)
      }

      // Top Semantic Toast Banner
      if (this.toastText.length > 0) {
        Row({ space: 8 }) {
          SymbolGlyph(
            this.toastKind === 'success'
              ? $r('sys.symbol.checkmark_circle_fill')
              : (this.toastKind === 'error'
                ? $r('sys.symbol.xmark_circle_fill')
                : $r('sys.symbol.exclamationmark_triangle_fill'))
          )
            .fontSize(16)
            .fontColor([Color.White])

          Text(this.toastText)
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(Color.White)
            .layoutWeight(1)
            .maxLines(3)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .padding({ left: 14, right: 14, top: 10, bottom: 10 })
        .backgroundColor(this.toastBg())
        .borderRadius(16)
        .systemMaterial(new uiMaterial.ImmersiveMaterial({
          style: uiMaterial.ImmersiveStyle.THIN,
          applyShadow: true,
        }))
        .margin({ top: this.topSafeHeight + 8, left: 16, right: 16 })
        .zIndex(100)
        .onClick(() => {
          this.toastText = '';
        })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.page_bg'))
  }
}
