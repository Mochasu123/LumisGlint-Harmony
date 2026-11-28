import { fileIo as fs } from '@kit.CoreFileKit';
import {
  AccountStatus,
  AppPreferences,
  AwemeWork,
  DownloadHistoryRecord,
  MediaAssetItem,
} from '../model/DouyinModels';

export class StorageService {
  private static instance: StorageService | null = null;
  private filesDir: string = '';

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
  }

  getFilesDir(): string {
    return this.filesDir;
  }

  getDownloadsRoot(): string {
    return `${this.filesDir}/downloads`;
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

  loadSavedCookies(): string {
    return this.readTextFile('saved_cookies.txt').trim();
  }

  saveSavedCookies(raw: string): void {
    this.writeTextFile('saved_cookies.txt', raw.trim());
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

  loadWorkspaceWorks(): AwemeWork[] {
    const raw = this.readTextFile('preview_workspace.json');
    if (!raw) {
      return [];
    }
    try {
      const arr = JSON.parse(raw) as AwemeWork[];
      if (!Array.isArray(arr)) {
        return [];
      }
      const out: AwemeWork[] = [];
      for (let i = 0; i < arr.length; i++) {
        const src = arr[i];
        if (!src) {
          continue;
        }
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

        const assets: MediaAssetItem[] = [];
        if (Array.isArray(src.assets)) {
          for (let j = 0; j < src.assets.length; j++) {
            const sa = src.assets[j];
            if (!sa) {
              continue;
            }
            const a = new MediaAssetItem();
            a.index = typeof sa.index === 'number' ? sa.index : j;
            a.kind = sa.kind === 'video' || sa.kind === 'live_photo' || sa.kind === 'audio' ? sa.kind : 'image';
            a.imageUrls = Array.isArray(sa.imageUrls) ? sa.imageUrls.slice() : [];
            a.videoUrls = Array.isArray(sa.videoUrls) ? sa.videoUrls.slice() : [];
            a.thumbUrl = typeof sa.thumbUrl === 'string' ? sa.thumbUrl : '';
            a.width = typeof sa.width === 'number' ? sa.width : 0;
            a.height = typeof sa.height === 'number' ? sa.height : 0;
            a.durationMs = typeof sa.durationMs === 'number' ? sa.durationMs : 0;
            a.localImagePath = typeof sa.localImagePath === 'string' ? sa.localImagePath : '';
            a.localVideoPath = typeof sa.localVideoPath === 'string' ? sa.localVideoPath : '';
            a.savedToGallery = Boolean(sa.savedToGallery);
            assets.push(a);
          }
        }
        w.assets = assets;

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
        out.push(w);
      }
      return out;
    } catch {
      return [];
    }
  }

  saveWorkspaceWorks(works: AwemeWork[]): void {
    const capped = works.slice(0, 120);
    this.writeTextFile('preview_workspace.json', JSON.stringify(capped));
  }

  loadHistory(): DownloadHistoryRecord[] {
    const raw = this.readTextFile('download_history.json');
    if (!raw) {
      return [];
    }
    try {
      const arr = JSON.parse(raw) as DownloadHistoryRecord[];
      if (!Array.isArray(arr)) {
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
      return arr;
    } catch {
      return [];
    }
  }

  saveHistory(records: DownloadHistoryRecord[]): void {
    this.writeTextFile('download_history.json', JSON.stringify(records));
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
    } catch {
      // use defaults
    }
    return prefs;
  }

  savePreferences(prefs: AppPreferences): void {
    this.writeTextFile('app_prefs.json', JSON.stringify(prefs));
  }
}
