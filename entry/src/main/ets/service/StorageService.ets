import { fileIo as fs } from '@kit.CoreFileKit';
import {
  AccountStatus,
  AppPreferences,
  AwemeWork,
  CommentImageItem,
  CommentItem,
  CommentsLoadResult,
  DownloadHistoryRecord,
  GalleryTag,
  MediaAssetItem,
  StorageSummary,
} from '../model/DouyinModels';
import { filterPreferredImageUrls, filterPreferredVideoUrls } from '../utils/MediaExtractor';
import { SecureCookieStore } from './SecureCookieStore';

class WorkDetailPayload {
  awemeId: string = '';
  sandboxDir: string = '';
  musicTitle: string = '';
  musicUrls: string[] = [];
  localMusicPath: string = '';
  assets: MediaAssetItem[] = [];
}

export class StorageService {
  private static instance: StorageService | null = null;
  private filesDir: string = '';
  private writeChain: Promise<void> = Promise.resolve();
  private flushTimerId: number = -1;
  private pendingWorks: AwemeWork[] | null = null;
  private pendingHistory: DownloadHistoryRecord[] | null = null;
  private historyCache: DownloadHistoryRecord[] | null = null;

  static getInstance(): StorageService {
    if (!StorageService.instance) {
      StorageService.instance = new StorageService();
    }
    return StorageService.instance;
  }

  init(filesDir: string): void {
    this.filesDir = filesDir;
    this.ensureDir(this.filesDir);
    this.ensureDir(`${this.filesDir}/downloads`);
    this.ensureDir(`${this.filesDir}/works`);
    this.ensureDir(`${this.filesDir}/covers`);
    this.ensureDir(`${this.filesDir}/comments_cache`);
  }

  getCommentsCacheRoot(): string {
    return `${this.filesDir}/comments_cache`;
  }

  getFilesDir(): string {
    return this.filesDir;
  }

  getDownloadsRoot(): string {
    return `${this.filesDir}/downloads`;
  }

  getCoversRoot(): string {
    return `${this.filesDir}/covers`;
  }

  private workDetailRelPath(awemeId: string): string {
    const safe = awemeId.replace(/[^A-Za-z0-9_-]/g, '_');
    return `works/${safe}.json`;
  }

  private ensureDir(dirPath: string): void {
    if (!dirPath) {
      return;
    }
    try {
      if (!fs.accessSync(dirPath)) {
        fs.mkdirSync(dirPath, true);
      }
    } catch {
      try {
        fs.mkdirSync(dirPath, true);
      } catch {
        // ignore if already exists
      }
    }
  }

  private readTextFile(fileName: string): string {
    if (!this.filesDir) {
      return '';
    }
    const target = `${this.filesDir}/${fileName}`;
    try {
      if (!fs.accessSync(target)) {
        return '';
      }
      return fs.readTextSync(target);
    } catch {
      return '';
    }
  }

  private writeTextFile(fileName: string, content: string): void {
    if (!this.filesDir) {
      return;
    }
    this.ensureDir(this.filesDir);
    const target = `${this.filesDir}/${fileName}`;
    try {
      const file = fs.openSync(
        target,
        fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC
      );
      try {
        fs.writeSync(file.fd, content);
      } finally {
        fs.closeSync(file);
      }
    } catch {
      // ignore disk failure
    }
  }

  /** Synchronous atomic write (`tmp` + `renameSync`) for cross-process safety (e.g. ShareExtensionAbility). */
  private writeTextFileAtomicSync(fileName: string, content: string): void {
    if (!this.filesDir) {
      return;
    }
    this.ensureDir(this.filesDir);
    const target = `${this.filesDir}/${fileName}`;
    const tmp = `${target}.${Date.now()}.tmp`;
    try {
      const file = fs.openSync(
        tmp,
        fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC
      );
      try {
        fs.writeSync(file.fd, content);
      } finally {
        fs.closeSync(file);
      }
      fs.renameSync(tmp, target);
    } catch {
      try {
        if (fs.accessSync(tmp)) {
          fs.unlinkSync(tmp);
        }
      } catch {
        // ignore cleanup failure
      }
      this.writeTextFile(fileName, content);
    }
  }

  /**
   * Off-UI-thread write: content goes to `<name>.tmp` asynchronously and is renamed
   * over the target, so a crash mid-write never leaves a truncated JSON behind.
   * Writes to the same file are serialized through a promise chain.
   */
  private writeTextFileAsync(fileName: string, content: string): void {
    if (!this.filesDir) {
      return;
    }
    const target = `${this.filesDir}/${fileName}`;
    const tmp = `${target}.tmp`;
    this.writeChain = this.writeChain.then(async () => {
      try {
        const file = await fs.open(tmp, fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
        try {
          await fs.write(file.fd, content);
        } finally {
          await fs.close(file);
        }
        await fs.rename(tmp, target);
      } catch {
        this.writeTextFile(fileName, content);
      }
    }).catch(() => {
      // keep chain alive
    });
  }

  private scheduleFlush(): void {
    if (this.flushTimerId >= 0) {
      return;
    }
    this.flushTimerId = setTimeout(() => {
      this.flushTimerId = -1;
      this.flushPending();
    }, 600);
  }

  /** Persist any debounced snapshots now (called on a timer and when the app goes to background). */
  flushPending(): void {
    if (this.flushTimerId >= 0) {
      clearTimeout(this.flushTimerId);
      this.flushTimerId = -1;
    }
    if (this.pendingWorks !== null) {
      const capped = this.pendingWorks.slice(0, 200);
      this.pendingWorks = null;
      const indexJson = JSON.stringify(this.buildGalleryIndexEntries(capped));
      this.writeTextFileAsync('gallery_index.json', indexJson);
    }
    if (this.pendingHistory !== null) {
      const snap = this.pendingHistory;
      this.pendingHistory = null;
      this.writeTextFileAsync('download_history.json', JSON.stringify(snap));
    }
  }

  loadSavedCookies(): string {
    return SecureCookieStore.load(this.filesDir);
  }

  saveSavedCookies(raw: string): void {
    const ok = SecureCookieStore.save(this.filesDir, raw);
    if (!ok && raw.trim().length > 0) {
      // Fallback only if AssetStoreKit is unavailable on a restricted environment
      this.writeTextFile('saved_cookies.txt', raw.trim());
    }
  }

  loadCachedAccountStatus(): AccountStatus | null {
    const raw = this.readTextFile('account_status_cache.json').trim();
    if (!raw) {
      return null;
    }
    try {
      const parsed = JSON.parse(raw) as AccountStatus;
      const out = new AccountStatus();
      out.hasCookie = Boolean(parsed.hasCookie);
      out.cookieCount = typeof parsed.cookieCount === 'number' ? parsed.cookieCount : 0;
      out.essentialPresent = typeof parsed.essentialPresent === 'number' ? parsed.essentialPresent : 0;
      out.loggedIn = Boolean(parsed.loggedIn);
      out.verified = Boolean(parsed.verified);
      out.needsCaptcha = Boolean(parsed.needsCaptcha);
      out.verifiedAt = typeof parsed.verifiedAt === 'number' ? parsed.verifiedAt : 0;
      out.uid = typeof parsed.uid === 'string' ? parsed.uid : '';
      out.secUid = typeof parsed.secUid === 'string' ? parsed.secUid : '';
      out.nickname = typeof parsed.nickname === 'string' ? parsed.nickname : '';
      out.avatarUrl = typeof parsed.avatarUrl === 'string' ? parsed.avatarUrl : '';
      out.statusTitle = typeof parsed.statusTitle === 'string' ? parsed.statusTitle : out.statusTitle;
      out.statusDetail = typeof parsed.statusDetail === 'string' ? parsed.statusDetail : out.statusDetail;
      out.bridgeUrl = typeof parsed.bridgeUrl === 'string' ? parsed.bridgeUrl : '';
      out.errorMsg = typeof parsed.errorMsg === 'string' ? parsed.errorMsg : '';
      return out;
    } catch {
      return null;
    }
  }

  saveCachedAccountStatus(status: AccountStatus | null): void {
    if (!status) {
      this.writeTextFile('account_status_cache.json', '');
      return;
    }
    this.writeTextFile('account_status_cache.json', JSON.stringify(status));
  }

  private buildGalleryIndexEntries(works: AwemeWork[]): AwemeWork[] {
    const out: AwemeWork[] = [];
    for (let i = 0; i < works.length; i++) {
      const w = works[i];
      const idx = new AwemeWork();
      idx.awemeId = w.awemeId;
      idx.title = w.title;
      idx.mediaType = w.mediaType;
      idx.isLivePhoto = w.isLivePhoto;
      idx.authorName = w.authorName;
      idx.authorId = w.authorId;
      idx.authorSecUid = w.authorSecUid;
      idx.authorAvatarUrl = w.authorAvatarUrl;
      idx.coverUrl = w.coverUrl;
      idx.localCoverPath = w.localCoverPath;
      idx.shareUrl = w.shareUrl;
      idx.createTime = w.createTime;
      idx.publishTime = w.publishTime;
      idx.durationMs = w.durationMs;
      idx.durationText = w.durationText;
      idx.resolution = w.resolution;
      idx.likeCount = w.likeCount;
      idx.commentCount = w.commentCount;
      idx.collectCount = w.collectCount;
      idx.shareCount = w.shareCount;
      idx.musicTitle = w.musicTitle;
      idx.localMusicPath = w.localMusicPath;
      idx.hasMusic = w.hasMusic || w.musicUrls.length > 0 || w.localMusicPath.length > 0;
      idx.assetCount = w.assets.length > 0 ? w.assets.length : w.assetCount;
      idx.sourceType = w.sourceType;
      idx.sandboxDir = w.sandboxDir;
      idx.downloaded = w.downloaded;
      idx.savedToGallery = w.savedToGallery;
      idx.savedAssetIndices = Array.isArray(w.savedAssetIndices) ? w.savedAssetIndices.slice() : [];
      idx.parsedAt = w.parsedAt;
      idx.tagIds = Array.isArray(w.tagIds) ? w.tagIds.slice() : [];
      idx.favorited = Boolean(w.favorited);
      idx.detailLoaded = false;
      idx.assets = [];
      idx.musicUrls = [];
      out.push(idx);
    }
    return out;
  }

  private cleanAssetsFromRaw(rawAssets: MediaAssetItem[] | undefined): MediaAssetItem[] {
    const assets: MediaAssetItem[] = [];
    if (!Array.isArray(rawAssets)) {
      return assets;
    }
    for (let j = 0; j < rawAssets.length; j++) {
      const sa = rawAssets[j];
      if (!sa) {
        continue;
      }
      const a = new MediaAssetItem();
      a.index = typeof sa.index === 'number' ? sa.index : j;
      a.kind = sa.kind === 'video' || sa.kind === 'live_photo' || sa.kind === 'audio' ? sa.kind : 'image';
      a.imageUrls = Array.isArray(sa.imageUrls) ? filterPreferredImageUrls(sa.imageUrls, 2) : [];
      a.videoUrls = Array.isArray(sa.videoUrls) ? filterPreferredVideoUrls(sa.videoUrls, 3) : [];
      a.thumbUrl = a.imageUrls.length > 0
        ? a.imageUrls[0]
        : (typeof sa.thumbUrl === 'string' ? sa.thumbUrl : '');
      a.width = typeof sa.width === 'number' ? sa.width : 0;
      a.height = typeof sa.height === 'number' ? sa.height : 0;
      a.durationMs = typeof sa.durationMs === 'number' ? sa.durationMs : 0;
      a.localImagePath = typeof sa.localImagePath === 'string' ? sa.localImagePath : '';
      a.localVideoPath = typeof sa.localVideoPath === 'string' ? sa.localVideoPath : '';
      a.savedToGallery = Boolean(sa.savedToGallery);
      assets.push(a);
    }
    return assets;
  }

  private parseWorkSummary(src: AwemeWork, isIndexOnly: boolean): AwemeWork {
    const w = new AwemeWork();
    w.awemeId = typeof src.awemeId === 'string' ? src.awemeId : '';
    w.title = typeof src.title === 'string' ? src.title : '';
    w.mediaType = src.mediaType === 'gallery' || src.mediaType === 'music' ? src.mediaType : 'video';
    w.isLivePhoto = Boolean(src.isLivePhoto);
    w.authorName = typeof src.authorName === 'string' ? src.authorName : '';
    w.authorId = typeof src.authorId === 'string' ? src.authorId : '';
    w.authorSecUid = typeof src.authorSecUid === 'string' ? src.authorSecUid : '';
    w.authorAvatarUrl = typeof src.authorAvatarUrl === 'string' ? src.authorAvatarUrl : '';
    w.coverUrl = typeof src.coverUrl === 'string' ? src.coverUrl : '';
    w.localCoverPath = typeof src.localCoverPath === 'string' ? src.localCoverPath : '';
    if (!w.localCoverPath && w.awemeId && this.filesDir) {
      const candidate = `${this.filesDir}/covers/${w.awemeId.replace(/[^A-Za-z0-9_-]/g, '_')}.jpg`;
      try {
        if (fs.accessSync(candidate)) {
          w.localCoverPath = candidate;
        }
      } catch {
        // not cached yet
      }
    }
    w.shareUrl = typeof src.shareUrl === 'string' ? src.shareUrl : '';
    w.createTime = typeof src.createTime === 'number' ? src.createTime : 0;
    w.publishTime = typeof src.publishTime === 'string' ? src.publishTime : '';
    w.durationMs = typeof src.durationMs === 'number' ? src.durationMs : 0;
    w.durationText = typeof src.durationText === 'string' ? src.durationText : '';
    w.resolution = typeof src.resolution === 'string' ? src.resolution : '';
    w.likeCount = typeof src.likeCount === 'number' ? src.likeCount : 0;
    w.commentCount = typeof src.commentCount === 'number' ? src.commentCount : 0;
    w.collectCount = typeof src.collectCount === 'number' ? src.collectCount : 0;
    w.shareCount = typeof src.shareCount === 'number' ? src.shareCount : 0;
    w.musicTitle = typeof src.musicTitle === 'string' ? src.musicTitle : '';
    w.musicUrls = Array.isArray(src.musicUrls) ? src.musicUrls.slice() : [];
    w.localMusicPath = typeof src.localMusicPath === 'string' ? src.localMusicPath : '';
    w.sourceType = typeof src.sourceType === 'string' ? src.sourceType : '单个作品';
    w.sandboxDir = typeof src.sandboxDir === 'string' ? src.sandboxDir : '';
    w.downloaded = Boolean(src.downloaded);
    w.savedToGallery = Boolean(src.savedToGallery);
    w.parsedAt = typeof src.parsedAt === 'number' ? src.parsedAt : 0;
    w.tagIds = Array.isArray(src.tagIds)
      ? src.tagIds.filter((t: string) => typeof t === 'string' && t.length > 0)
      : [];
    w.favorited = Boolean(src.favorited);

    if (isIndexOnly) {
      w.assets = [];
      w.assetCount = typeof src.assetCount === 'number' ? src.assetCount : 0;
      w.hasMusic = Boolean(src.hasMusic) || w.localMusicPath.length > 0;
      w.detailLoaded = false;
      w.savedAssetIndices = Array.isArray(src.savedAssetIndices) ? src.savedAssetIndices.slice() : [];
    } else {
      w.assets = this.cleanAssetsFromRaw(src.assets);
      w.assetCount = w.assets.length;
      w.hasMusic = w.musicUrls.length > 0 || w.localMusicPath.length > 0;
      w.detailLoaded = true;
      if (Array.isArray(src.savedAssetIndices)) {
        w.savedAssetIndices = src.savedAssetIndices.slice();
      } else {
        w.savedAssetIndices = [];
        for (let j = 0; j < w.assets.length; j++) {
          if (w.assets[j].savedToGallery || w.savedToGallery) {
            w.savedAssetIndices.push(j);
          }
        }
      }
    }
    return w;
  }

  /**
   * Cold-start gallery load: reads ONLY the lightweight ~20KB `gallery_index.json`
   * (no asset URL arrays in memory). On first run after upgrade, transparently splits
   * legacy 1MB `preview_workspace.json` into `gallery_index.json` + per-work `works/<id>.json`.
   */
  loadWorkspaceWorks(): AwemeWork[] {
    const indexRaw = this.readTextFile('gallery_index.json');
    if (indexRaw) {
      try {
        const arr = JSON.parse(indexRaw) as AwemeWork[];
        if (Array.isArray(arr)) {
          const out: AwemeWork[] = [];
          for (let i = 0; i < arr.length; i++) {
            if (arr[i]) {
              out.push(this.parseWorkSummary(arr[i], true));
            }
          }
          return out;
        }
      } catch {
        // fall through to legacy migration
      }
    }

    // One-time seamless migration from legacy monolithic preview_workspace.json
    const legacyRaw = this.readTextFile('preview_workspace.json');
    if (!legacyRaw) {
      return [];
    }
    try {
      const arr = JSON.parse(legacyRaw) as AwemeWork[];
      if (!Array.isArray(arr)) {
        return [];
      }
      const migrated: AwemeWork[] = [];
      for (let i = 0; i < arr.length; i++) {
        if (!arr[i]) {
          continue;
        }
        const full = this.parseWorkSummary(arr[i], false);
        if (full.awemeId) {
          this.saveWorkDetailSync(full);
          // Release asset arrays from RAM after splitting; hydrated on tap
          full.assets = [];
          full.musicUrls = [];
          full.detailLoaded = false;
          migrated.push(full);
        }
      }
      this.writeTextFile('gallery_index.json', JSON.stringify(this.buildGalleryIndexEntries(migrated)));
      try {
        const legacyPath = `${this.filesDir}/preview_workspace.json`;
        if (fs.accessSync(legacyPath)) {
          fs.unlinkSync(legacyPath);
        }
      } catch {
        // ignore cleanup failure
      }
      return migrated;
    } catch {
      return [];
    }
  }

  private buildDetailPayload(work: AwemeWork): WorkDetailPayload {
    const p = new WorkDetailPayload();
    p.awemeId = work.awemeId;
    p.sandboxDir = work.sandboxDir;
    p.musicTitle = work.musicTitle;
    p.musicUrls = work.musicUrls.slice();
    p.localMusicPath = work.localMusicPath;
    p.assets = work.assets;
    return p;
  }

  private saveWorkDetailSync(work: AwemeWork): void {
    if (!work.awemeId || !this.filesDir) {
      return;
    }
    this.ensureDir(`${this.filesDir}/works`);
    this.writeTextFile(this.workDetailRelPath(work.awemeId), JSON.stringify(this.buildDetailPayload(work)));
  }

  saveWorkDetail(work: AwemeWork): void {
    if (!work.awemeId || !this.filesDir) {
      return;
    }
    this.ensureDir(`${this.filesDir}/works`);
    this.writeTextFileAsync(this.workDetailRelPath(work.awemeId), JSON.stringify(this.buildDetailPayload(work)));
  }

  /**
   * Loads a single work's asset URLs and local paths on-demand when tapped (~2KB file, <1ms).
   * Synchronizes per-slide saved status from the authoritative index `work.savedAssetIndices`.
   */
  hydrateWorkDetail(work: AwemeWork): AwemeWork {
    if (!work || !work.awemeId) {
      return work;
    }
    if (work.detailLoaded && work.assets.length > 0) {
      return work;
    }
    const raw = this.readTextFile(this.workDetailRelPath(work.awemeId));
    if (!raw) {
      return work;
    }
    try {
      const payload = JSON.parse(raw) as WorkDetailPayload;
      work.assets = this.cleanAssetsFromRaw(payload.assets);
      work.assetCount = work.assets.length;
      if (Array.isArray(payload.musicUrls)) {
        work.musicUrls = payload.musicUrls.slice();
      }
      if (typeof payload.localMusicPath === 'string' && payload.localMusicPath) {
        work.localMusicPath = payload.localMusicPath;
      }
      if (typeof payload.sandboxDir === 'string' && payload.sandboxDir) {
        work.sandboxDir = payload.sandboxDir;
      }
      work.hasMusic = work.musicUrls.length > 0 || work.localMusicPath.length > 0;
      for (let i = 0; i < work.assets.length; i++) {
        work.assets[i].savedToGallery = work.savedAssetIndices.indexOf(i) >= 0;
      }
      work.detailLoaded = true;
    } catch {
      // keep summary
    }
    return work;
  }

  deleteWorkArtifacts(awemeId: string): void {
    if (!awemeId || !this.filesDir) {
      return;
    }
    const safe = awemeId.replace(/[^A-Za-z0-9_-]/g, '_');
    const paths: string[] = [
      `${this.filesDir}/works/${safe}.json`,
      `${this.filesDir}/covers/${safe}.jpg`,
    ];
    for (let i = 0; i < paths.length; i++) {
      try {
        if (fs.accessSync(paths[i])) {
          fs.unlinkSync(paths[i]);
        }
      } catch {
        // ignore
      }
    }
  }

  saveWorkspaceWorks(works: AwemeWork[]): void {
    this.pendingWorks = works;
    this.scheduleFlush();
  }

  /**
   * Cross-process safe synchronous merge-upsert used by ShareExtensionAbility (`:share`).
   * Writes each work detail + updated `gallery_index.json` atomically and marks a dirty
   * token so the main app reloads immediately on next foreground without restart.
   */
  mergeUpsertWorksSync(incoming: AwemeWork[]): number {
    if (!this.filesDir || incoming.length === 0) {
      return 0;
    }
    this.ensureDir(`${this.filesDir}/works`);
    const existingList = this.loadWorkspaceWorks();
    const existingMap: Map<string, AwemeWork> = new Map();
    for (let i = 0; i < existingList.length; i++) {
      if (existingList[i].awemeId) {
        existingMap.set(existingList[i].awemeId, existingList[i]);
      }
    }

    const front: AwemeWork[] = [];
    const incomingIds: Set<string> = new Set();
    for (let i = 0; i < incoming.length; i++) {
      const w = incoming[i];
      if (!w || !w.awemeId || incomingIds.has(w.awemeId)) {
        continue;
      }
      const prev = existingMap.get(w.awemeId);
      if (prev) {
        if (!w.localCoverPath && prev.localCoverPath) {
          w.localCoverPath = prev.localCoverPath;
        }
        if (w.savedAssetIndices.length === 0 && prev.savedAssetIndices.length > 0) {
          w.savedAssetIndices = prev.savedAssetIndices.slice();
        }
        if (!w.savedToGallery && prev.savedToGallery) {
          w.savedToGallery = true;
        }
        if (!w.downloaded && prev.downloaded) {
          w.downloaded = true;
          if (!w.sandboxDir && prev.sandboxDir) {
            w.sandboxDir = prev.sandboxDir;
          }
        }
        if (w.tagIds.length === 0 && prev.tagIds.length > 0) {
          w.tagIds = prev.tagIds.slice();
        }
        if (!w.favorited && prev.favorited) {
          w.favorited = true;
        }
      }
      if (w.assets.length > 0) {
        for (let k = 0; k < w.assets.length; k++) {
          if (w.savedAssetIndices.indexOf(k) >= 0) {
            w.assets[k].savedToGallery = true;
          }
        }
        this.writeTextFileAtomicSync(
          this.workDetailRelPath(w.awemeId),
          JSON.stringify(this.buildDetailPayload(w))
        );
      }
      incomingIds.add(w.awemeId);
      front.push(w);
    }

    if (front.length === 0) {
      return 0;
    }
    const merged: AwemeWork[] = [];
    for (let i = 0; i < front.length; i++) {
      merged.push(front[i]);
    }
    for (let i = 0; i < existingList.length && merged.length < 200; i++) {
      if (!incomingIds.has(existingList[i].awemeId)) {
        merged.push(existingList[i]);
      }
    }
    this.writeTextFileAtomicSync(
      'gallery_index.json',
      JSON.stringify(this.buildGalleryIndexEntries(merged))
    );
    this.writeTextFileAtomicSync('share_dirty_token.txt', String(Date.now()));
    return front.length;
  }

  /** Returns true (and clears the marker) if ShareExtensionAbility updated the gallery on disk. */
  consumeShareDirtyToken(): boolean {
    if (!this.filesDir) {
      return false;
    }
    const path = `${this.filesDir}/share_dirty_token.txt`;
    try {
      if (!fs.accessSync(path)) {
        return false;
      }
      fs.unlinkSync(path);
      return true;
    } catch {
      return false;
    }
  }

  appendPendingCacheIds(ids: string[]): void {
    if (!this.filesDir || ids.length === 0) {
      return;
    }
    const merged: string[] = [];
    const seen: Set<string> = new Set();
    const raw = this.readTextFile('pending_cache_queue.json').trim();
    if (raw) {
      try {
        const arr = JSON.parse(raw) as string[];
        if (Array.isArray(arr)) {
          for (let i = 0; i < arr.length; i++) {
            const s = typeof arr[i] === 'string' ? arr[i].trim() : '';
            if (s && !seen.has(s)) {
              seen.add(s);
              merged.push(s);
            }
          }
        }
      } catch {
        // ignore corrupt queue
      }
    }
    for (let i = 0; i < ids.length; i++) {
      const s = ids[i] ? ids[i].trim() : '';
      if (s && !seen.has(s)) {
        seen.add(s);
        merged.push(s);
      }
    }
    this.writeTextFileAtomicSync('pending_cache_queue.json', JSON.stringify(merged));
  }

  consumePendingCacheIds(): string[] {
    if (!this.filesDir) {
      return [];
    }
    const path = `${this.filesDir}/pending_cache_queue.json`;
    const raw = this.readTextFile('pending_cache_queue.json').trim();
    try {
      if (fs.accessSync(path)) {
        fs.unlinkSync(path);
      }
    } catch {
      // ignore
    }
    if (!raw) {
      return [];
    }
    try {
      const arr = JSON.parse(raw) as string[];
      if (!Array.isArray(arr)) {
        return [];
      }
      const out: string[] = [];
      for (let i = 0; i < arr.length; i++) {
        const s = typeof arr[i] === 'string' ? arr[i].trim() : '';
        if (s && out.indexOf(s) < 0) {
          out.push(s);
        }
      }
      return out;
    } catch {
      return [];
    }
  }

  appendPendingShareText(text: string): void {
    const clean = text.trim();
    if (!this.filesDir || !clean) {
      return;
    }
    const list: string[] = [];
    const raw = this.readTextFile('pending_share_queue.json').trim();
    if (raw) {
      try {
        const arr = JSON.parse(raw) as string[];
        if (Array.isArray(arr)) {
          for (let i = 0; i < arr.length; i++) {
            if (typeof arr[i] === 'string' && arr[i].trim()) {
              list.push(arr[i].trim());
            }
          }
        }
      } catch {
        // ignore
      }
    }
    if (list.indexOf(clean) < 0) {
      list.push(clean);
    }
    this.writeTextFileAtomicSync('pending_share_queue.json', JSON.stringify(list));
  }

  consumePendingShareTexts(): string[] {
    if (!this.filesDir) {
      return [];
    }
    const path = `${this.filesDir}/pending_share_queue.json`;
    const raw = this.readTextFile('pending_share_queue.json').trim();
    try {
      if (fs.accessSync(path)) {
        fs.unlinkSync(path);
      }
    } catch {
      // ignore
    }
    if (!raw) {
      return [];
    }
    try {
      const arr = JSON.parse(raw) as string[];
      if (!Array.isArray(arr)) {
        return [];
      }
      const out: string[] = [];
      for (let i = 0; i < arr.length; i++) {
        if (typeof arr[i] === 'string' && arr[i].trim()) {
          out.push(arr[i].trim());
        }
      }
      return out;
    } catch {
      return [];
    }
  }

  loadHistory(forceRefresh: boolean = false): DownloadHistoryRecord[] {
    if (this.historyCache !== null && !forceRefresh) {
      return this.historyCache.slice();
    }
    const raw = this.readTextFile('download_history.json');
    if (!raw) {
      this.historyCache = [];
      return [];
    }
    try {
      const arr = JSON.parse(raw) as DownloadHistoryRecord[];
      if (!Array.isArray(arr)) {
        this.historyCache = [];
        return [];
      }
      for (let i = 0; i < arr.length; i++) {
        const rec = arr[i];
        rec.fileExists = this.checkRecordFilesExist(rec);
        if (!Array.isArray(rec.savedAssetIndices)) {
          rec.savedAssetIndices = [];
          if (rec.savedToGallery && rec.assetCount > 0) {
            for (let k = 0; k < rec.assetCount; k++) {
              rec.savedAssetIndices.push(k);
            }
          }
        }
        if (typeof rec.localMusicPath !== 'string') {
          rec.localMusicPath = '';
        }
        if (typeof rec.musicTitle !== 'string') {
          rec.musicTitle = '';
        }
        if (!Array.isArray(rec.musicUrls)) {
          rec.musicUrls = [];
        }
        if (typeof rec.totalSizeBytes !== 'number') {
          rec.totalSizeBytes = 0;
        }
        if (typeof rec.commentCount !== 'number') {
          rec.commentCount = 0;
        }
        if (typeof rec.authorAvatarUrl !== 'string') {
          rec.authorAvatarUrl = '';
        }
      }
      this.historyCache = arr;
      return arr.slice();
    } catch {
      this.historyCache = [];
      return [];
    }
  }

  saveHistory(records: DownloadHistoryRecord[]): void {
    this.historyCache = records.slice();
    this.pendingHistory = this.historyCache;
    this.scheduleFlush();
  }

  checkRecordFilesExist(record: DownloadHistoryRecord): boolean {
    if (record.localFiles && record.localFiles.length > 0) {
      for (let i = 0; i < record.localFiles.length; i++) {
        try {
          if (fs.accessSync(record.localFiles[i])) {
            return true;
          }
        } catch {
          // continue checking remaining files
        }
      }
      return false;
    }
    if (record.primaryFile) {
      try {
        return fs.accessSync(record.primaryFile);
      } catch {
        return false;
      }
    }
    return false;
  }

  upsertHistoryFromWork(work: AwemeWork): DownloadHistoryRecord[] {
    const records = this.loadHistory();
    const localFiles: string[] = [];
    for (let i = 0; i < work.assets.length; i++) {
      const a = work.assets[i];
      if (a.localImagePath) {
        localFiles.push(a.localImagePath);
      }
      if (a.localVideoPath) {
        localFiles.push(a.localVideoPath);
      }
    }
    const primary = localFiles.length > 0 ? localFiles[0] : work.sandboxDir;
    let totalBytes = 0;
    for (let i = 0; i < localFiles.length; i++) {
      try {
        if (fs.accessSync(localFiles[i])) {
          totalBytes += fs.statSync(localFiles[i]).size;
        }
      } catch {
        // ignore missing file
      }
    }
    if (work.localMusicPath) {
      try {
        if (fs.accessSync(work.localMusicPath)) {
          totalBytes += fs.statSync(work.localMusicPath).size;
        }
      } catch {
        // ignore
      }
    }

    const savedIndices: number[] = [];
    if (Array.isArray(work.savedAssetIndices) && work.savedAssetIndices.length > 0) {
      for (let i = 0; i < work.savedAssetIndices.length; i++) {
        const idx = work.savedAssetIndices[i];
        if (savedIndices.indexOf(idx) < 0) {
          savedIndices.push(idx);
        }
      }
    } else {
      for (let i = 0; i < work.assets.length; i++) {
        if (work.assets[i].savedToGallery) {
          savedIndices.push(i);
        }
      }
    }

    const next = new DownloadHistoryRecord();
    next.awemeId = work.awemeId;
    next.awemeType = work.mediaType;
    next.isLivePhoto = work.isLivePhoto;
    next.title = work.title;
    next.authorName = work.authorName;
    next.authorSecUid = work.authorSecUid;
    next.authorAvatarUrl = work.authorAvatarUrl;
    next.coverUrl = work.coverUrl;
    next.sandboxDir = work.sandboxDir;
    next.primaryFile = primary;
    next.localFiles = localFiles;
    next.localMusicPath = work.localMusicPath;
    next.musicTitle = work.musicTitle;
    next.musicUrls = work.musicUrls.slice();
    next.assetCount = work.assets.length;
    next.totalSizeBytes = totalBytes;
    next.commentCount = work.commentCount;
    next.savedAssetIndices = savedIndices;
    next.savedToGallery = work.savedToGallery || savedIndices.length > 0;
    next.createTime = work.createTime;
    next.downloadTime = Math.floor(Date.now() / 1000);
    next.fileExists = this.checkRecordFilesExist(next) || work.localMusicPath.length > 0;

    const filtered: DownloadHistoryRecord[] = [next];
    for (let i = 0; i < records.length; i++) {
      if (records[i].awemeId !== next.awemeId) {
        filtered.push(records[i]);
      }
    }
    this.saveHistory(filtered);
    return filtered;
  }

  loadPreferences(): AppPreferences {
    const raw = this.readTextFile('app_prefs.json');
    const prefs = new AppPreferences();
    if (!raw) {
      return prefs;
    }
    try {
      const loaded = JSON.parse(raw) as AppPreferences;
      if (typeof loaded.downloadGalleryMusic === 'boolean') {
        prefs.downloadGalleryMusic = loaded.downloadGalleryMusic;
      }
      if (typeof loaded.includeCommentReplies === 'boolean') {
        prefs.includeCommentReplies = loaded.includeCommentReplies;
      }
      if (typeof loaded.creatorMaxItems === 'number' && loaded.creatorMaxItems > 0) {
        prefs.creatorMaxItems = loaded.creatorMaxItems;
      }
      if (typeof loaded.autoDownloadAfterParse === 'boolean') {
        prefs.autoDownloadAfterParse = loaded.autoDownloadAfterParse;
      }
      if (loaded.themeMode === 'light' || loaded.themeMode === 'dark' || loaded.themeMode === 'system') {
        prefs.themeMode = loaded.themeMode;
      }
      if (typeof loaded.autoParseOnPaste === 'boolean') {
        prefs.autoParseOnPaste = loaded.autoParseOnPaste;
      }
      if (
        loaded.viewerTheme === 'auto' ||
        loaded.viewerTheme === 'shader' ||
        loaded.viewerTheme === 'dark' ||
        loaded.viewerTheme === 'light'
      ) {
        prefs.viewerTheme = loaded.viewerTheme;
      }
      if (typeof loaded.liveAutoLoop === 'boolean') {
        prefs.liveAutoLoop = loaded.liveAutoLoop;
      }
      if (typeof loaded.autoOpenAfterSingleParse === 'boolean') {
        prefs.autoOpenAfterSingleParse = loaded.autoOpenAfterSingleParse;
      }
      if (typeof loaded.autoCacheLocal === 'boolean') {
        prefs.autoCacheLocal = loaded.autoCacheLocal;
      }
      if (typeof loaded.paperGlow === 'boolean') {
        prefs.paperGlow = loaded.paperGlow;
      }
      if (
        loaded.galleryTheme === 'sky' ||
        loaded.galleryTheme === 'paper' ||
        loaded.galleryTheme === 'celadon' ||
        loaded.galleryTheme === 'blossom' ||
        loaded.galleryTheme === 'sage' ||
        loaded.galleryTheme === 'slate'
      ) {
        prefs.galleryTheme = loaded.galleryTheme;
        prefs.paperGlow = loaded.galleryTheme !== 'sky';
      } else {
        prefs.galleryTheme = prefs.paperGlow ? 'paper' : 'sky';
      }
      if (loaded.motionStyle === 'bouncy' || loaded.motionStyle === 'linear') {
        prefs.motionStyle = loaded.motionStyle;
      }
      if (typeof loaded.galleryCompactGrid === 'boolean') {
        prefs.galleryCompactGrid = loaded.galleryCompactGrid;
      }
      if (loaded.galleryViewMode === 'album' || loaded.galleryViewMode === 'compact' || loaded.galleryViewMode === 'card') {
        prefs.galleryViewMode = loaded.galleryViewMode;
        prefs.galleryCompactGrid = loaded.galleryViewMode === 'compact';
      } else {
        prefs.galleryViewMode = prefs.galleryCompactGrid ? 'compact' : 'album';
      }
      if (Array.isArray(loaded.favoriteTagColors)) {
        const cleanedColors: string[] = [];
        for (let i = 0; i < loaded.favoriteTagColors.length; i++) {
          const c = loaded.favoriteTagColors[i];
          if (typeof c === 'string' && c.trim().length > 0) {
            cleanedColors.push(c.trim());
          }
        }
        prefs.favoriteTagColors = cleanedColors.slice(0, 12);
      }
      if (typeof loaded.hapticFeedback === 'boolean') {
        prefs.hapticFeedback = loaded.hapticFeedback;
      }
      if (typeof loaded.translucentCards === 'boolean') {
        prefs.translucentCards = loaded.translucentCards;
      }
      if (typeof loaded.hidePasteCapsule === 'boolean') {
        prefs.hidePasteCapsule = loaded.hidePasteCapsule;
      }
    } catch {
      // use defaults
    }
    return prefs;
  }

  /** Forget every "already saved to gallery" mark in the download history (files are untouched). */
  clearHistorySavedMarks(): DownloadHistoryRecord[] {
    const records = this.loadHistory();
    for (let i = 0; i < records.length; i++) {
      records[i].savedToGallery = false;
      records[i].savedAssetIndices = [];
    }
    this.saveHistory(records);
    return records.slice();
  }

  savePreferences(prefs: AppPreferences): void {
    this.writeTextFile('app_prefs.json', JSON.stringify(prefs));
  }

  // ---------------------------------------------------------------- Gallery Tags

  loadTags(): GalleryTag[] {
    const raw = this.readTextFile('gallery_tags.json').trim();
    if (!raw) {
      return [];
    }
    try {
      const arr = JSON.parse(raw) as GalleryTag[];
      if (!Array.isArray(arr)) {
        return [];
      }
      const out: GalleryTag[] = [];
      for (let i = 0; i < arr.length; i++) {
        const src = arr[i];
        if (!src || typeof src.id !== 'string' || !src.id || typeof src.name !== 'string' || !src.name.trim()) {
          continue;
        }
        const tag = new GalleryTag();
        tag.id = src.id;
        tag.name = src.name.trim();
        tag.color = typeof src.color === 'string' && src.color.trim().length > 0 ? src.color.trim() : '#0A59F7';
        tag.createdAt = typeof src.createdAt === 'number' ? src.createdAt : 0;
        tag.sortOrder = typeof src.sortOrder === 'number' ? src.sortOrder : i;
        out.push(tag);
      }
      out.sort((a: GalleryTag, b: GalleryTag) => a.sortOrder - b.sortOrder);
      return out;
    } catch {
      return [];
    }
  }

  saveTags(tags: GalleryTag[]): void {
    const normalized: GalleryTag[] = [];
    for (let i = 0; i < tags.length; i++) {
      const src = tags[i];
      const t = new GalleryTag();
      t.id = src.id;
      t.name = src.name.trim();
      t.color = src.color;
      t.createdAt = src.createdAt || Date.now();
      t.sortOrder = i;
      normalized.push(t);
    }
    this.writeTextFileAsync('gallery_tags.json', JSON.stringify(normalized));
  }

  // ---------------------------------------------------------------- Persistent Comment Cache (Anti-Ban)

  private commentCacheRelPath(awemeId: string): string {
    const safe = awemeId.replace(/[^A-Za-z0-9_-]/g, '_');
    return `comments_cache/${safe}.json`;
  }

  private hydrateCommentItem(raw: CommentItem): CommentItem {
    const item = new CommentItem();
    item.cid = typeof raw.cid === 'string' ? raw.cid : '';
    item.nickname = typeof raw.nickname === 'string' ? raw.nickname : '匿名';
    item.avatarUrl = typeof raw.avatarUrl === 'string' ? raw.avatarUrl : '';
    item.text = typeof raw.text === 'string' ? raw.text : '';
    item.timeText = typeof raw.timeText === 'string' ? raw.timeText : '';
    item.createTime = typeof raw.createTime === 'number' ? raw.createTime : 0;
    item.ipLabel = typeof raw.ipLabel === 'string' ? raw.ipLabel : '';
    item.diggCount = typeof raw.diggCount === 'number' ? raw.diggCount : 0;
    item.replyCount = typeof raw.replyCount === 'number' ? raw.replyCount : 0;
    item.hasAudio = Boolean(raw.hasAudio);
    item.authorLiked = Boolean(raw.authorLiked);
    item.authorPinned = Boolean(raw.authorPinned);
    item.labelText = typeof raw.labelText === 'string' ? raw.labelText : '';
    item.replyCursor = typeof raw.replyCursor === 'number' ? raw.replyCursor : 0;
    item.replyHasMore = Boolean(raw.replyHasMore);
    item.repliesLoaded = Boolean(raw.repliesLoaded);
    item.repliesExpanded = false;
    if (Array.isArray(raw.images)) {
      for (let i = 0; i < raw.images.length; i++) {
        item.images.push(this.hydrateCommentImage(raw.images[i]));
      }
    }
    if (Array.isArray(raw.replies)) {
      for (let i = 0; i < raw.replies.length; i++) {
        item.replies.push(this.hydrateCommentItem(raw.replies[i]));
      }
    }
    return item;
  }

  private hydrateCommentImage(raw: CommentImageItem): CommentImageItem {
    const img = new CommentImageItem();
    img.key = typeof raw.key === 'string' ? raw.key : '';
    img.commentId = typeof raw.commentId === 'string' ? raw.commentId : '';
    img.index = typeof raw.index === 'number' ? raw.index : 0;
    img.nickname = typeof raw.nickname === 'string' ? raw.nickname : '';
    img.previewUrl = typeof raw.previewUrl === 'string' ? raw.previewUrl : '';
    img.originUrls = Array.isArray(raw.originUrls) ? raw.originUrls.slice() : [];
    img.liveVideoUrls = Array.isArray(raw.liveVideoUrls) ? raw.liveVideoUrls.slice() : [];
    img.isLive = Boolean(raw.isLive);
    img.width = typeof raw.width === 'number' ? raw.width : 0;
    img.height = typeof raw.height === 'number' ? raw.height : 0;
    img.localImagePath = typeof raw.localImagePath === 'string' ? raw.localImagePath : '';
    img.localVideoPath = typeof raw.localVideoPath === 'string' ? raw.localVideoPath : '';
    img.savedToGallery = Boolean(raw.savedToGallery);
    return img;
  }

  loadCachedComments(awemeId: string, maxAgeMs: number = 24 * 60 * 60 * 1000): CommentsLoadResult | null {
    if (!awemeId || !this.filesDir) {
      return null;
    }
    const raw = this.readTextFile(this.commentCacheRelPath(awemeId)).trim();
    if (!raw) {
      return null;
    }
    try {
      const parsed = JSON.parse(raw) as CommentsLoadResult;
      const cachedAt = typeof parsed.cachedAt === 'number' ? parsed.cachedAt : 0;
      if (cachedAt > 0 && maxAgeMs > 0 && (Date.now() - cachedAt) > maxAgeMs) {
        return null;
      }
      const out = new CommentsLoadResult();
      out.awemeId = parsed.awemeId || awemeId;
      out.voiceCount = typeof parsed.voiceCount === 'number' ? parsed.voiceCount : 0;
      out.complete = Boolean(parsed.complete);
      out.warning = typeof parsed.warning === 'string' ? parsed.warning : '';
      out.nextCursor = typeof parsed.nextCursor === 'number' ? parsed.nextCursor : 0;
      out.hasMore = Boolean(parsed.hasMore);
      out.cachedAt = cachedAt;
      if (Array.isArray(parsed.comments)) {
        for (let i = 0; i < parsed.comments.length; i++) {
          out.comments.push(this.hydrateCommentItem(parsed.comments[i]));
        }
      }
      if (Array.isArray(parsed.images)) {
        for (let i = 0; i < parsed.images.length; i++) {
          out.images.push(this.hydrateCommentImage(parsed.images[i]));
        }
      }
      return out.comments.length > 0 ? out : null;
    } catch {
      return null;
    }
  }

  saveCachedComments(result: CommentsLoadResult): void {
    if (!result || !result.awemeId || !this.filesDir || result.comments.length === 0) {
      return;
    }
    this.ensureDir(`${this.filesDir}/comments_cache`);
    const snap = new CommentsLoadResult();
    snap.awemeId = result.awemeId;
    snap.comments = result.comments.slice(0, 120);
    snap.images = result.images.slice(0, 160);
    snap.voiceCount = result.voiceCount;
    snap.complete = result.complete;
    snap.warning = result.warning;
    snap.nextCursor = result.nextCursor;
    snap.hasMore = result.hasMore;
    snap.cachedAt = result.cachedAt > 0 ? result.cachedAt : Date.now();
    this.writeTextFileAsync(this.commentCacheRelPath(result.awemeId), JSON.stringify(snap));
    this.pruneCommentsCacheDir(30);
  }

  private pruneCommentsCacheDir(maxFiles: number): void {
    if (!this.filesDir) {
      return;
    }
    const dir = `${this.filesDir}/comments_cache`;
    try {
      const names = fs.listFileSync(dir);
      if (names.length <= maxFiles) {
        return;
      }
      const entries: Array<[string, number]> = [];
      for (let i = 0; i < names.length; i++) {
        const full = `${dir}/${names[i]}`;
        try {
          const st = fs.statSync(full);
          entries.push([full, st.mtime]);
        } catch {
          // ignore
        }
      }
      entries.sort((a: [string, number], b: [string, number]) => b[1] - a[1]);
      for (let i = maxFiles; i < entries.length; i++) {
        try {
          fs.unlinkSync(entries[i][0]);
        } catch {
          // ignore
        }
      }
    } catch {
      // ignore
    }
  }

  clearCommentsCache(): number {
    if (!this.filesDir) {
      return 0;
    }
    const dir = `${this.filesDir}/comments_cache`;
    let removed = 0;
    try {
      const names = fs.listFileSync(dir);
      for (let i = 0; i < names.length; i++) {
        try {
          fs.unlinkSync(`${dir}/${names[i]}`);
          removed += 1;
        } catch {
          // ignore
        }
      }
    } catch {
      // ignore
    }
    return removed;
  }

  // ---------------------------------------------------------------- Storage Analytics (Replaces History Tab)

  private calcDirSizeRecursive(dirPath: string): number {
    if (!dirPath) {
      return 0;
    }
    let total = 0;
    try {
      if (!fs.accessSync(dirPath)) {
        return 0;
      }
      const entries = fs.listFileSync(dirPath);
      for (let i = 0; i < entries.length; i++) {
        const p = `${dirPath}/${entries[i]}`;
        try {
          const st = fs.statSync(p);
          if (st.isDirectory()) {
            total += this.calcDirSizeRecursive(p);
          } else {
            total += st.size;
          }
        } catch {
          // ignore
        }
      }
    } catch {
      // ignore
    }
    return total;
  }

  computeStorageSummary(works: AwemeWork[], history: DownloadHistoryRecord[]): StorageSummary {
    const s = new StorageSummary();
    s.totalWorks = works.length;
    for (let i = 0; i < works.length; i++) {
      const w = works[i];
      if (w.downloaded) {
        s.cachedWorks += 1;
      }
      if (w.mediaType === 'video') {
        s.videoCount += 1;
      } else {
        s.galleryCount += 1;
        if (w.isLivePhoto) {
          s.livePhotoCount += 1;
        }
      }
    }
    for (let i = 0; i < history.length; i++) {
      const rec = history[i];
      if (!rec.fileExists) {
        s.missingFileRecords += 1;
        continue;
      }
      const sz = rec.totalSizeBytes > 0 ? rec.totalSizeBytes : 0;
      if (rec.awemeType === 'video') {
        s.videoBytes += sz;
      } else {
        s.galleryBytes += sz;
      }
    }
    s.coverBytes = this.calcDirSizeRecursive(this.getCoversRoot());
    s.commentCacheBytes = this.calcDirSizeRecursive(this.getCommentsCacheRoot());
    const downloadsDisk = this.calcDirSizeRecursive(this.getDownloadsRoot());
    s.totalBytes = downloadsDisk + s.coverBytes + s.commentCacheBytes;
    if (s.videoBytes + s.galleryBytes === 0 && downloadsDisk > 0) {
      s.galleryBytes = downloadsDisk;
    }
    return s;
  }
}
