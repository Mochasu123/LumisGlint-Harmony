import { common } from '@kit.AbilityKit';
import { uniformTypeDescriptor as utd } from '@kit.ArkData';
import { BusinessError } from '@kit.BasicServicesKit';
import { fileIo as fs, fileUri } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { systemShare } from '@kit.ShareKit';
import { AwemeWork, CommentImageItem, MediaAssetItem, ShareOutcome } from '../model/DouyinModels';
import { MediaDownloadService } from './MediaDownloadService';

const LOG_DOMAIN = 0x0000;
const LOG_TAG = 'DouyinShare';
const SHARE_TMP_SUBDIR = 'share_tmp';
const TEMP_CLEANUP_DELAY_MS = 9000;
const FALLBACK_CLEANUP_DELAY_MS = 90000;
const SHARE_PREP_CONCURRENCY = 3;

interface PreparedShareEntry {
  record: systemShare.SharedRecord;
  tempPath: string;
}

/**
 * Native HarmonyOS System Share service (Share Kit):
 * - Zero-copy direct URI sharing from existing local sandbox files (0 extra disk space).
 * - Completely decoupled from System Gallery saving (never modifies `savedToGallery` or album).
 * - Exact type fidelity: video -> MP4, live photo -> 60B Huawei Moving Photo JPEG,
 *   GIF -> GIF, static photo -> JPEG/PNG.
 * - Any ephemeral file needed for uncached works is written under `cacheDir/share_tmp` and
 *   automatically wiped on `dismiss` / `shareCompleted` (+9s grace window) and cold start.
 */
export class ShareService {
  private static instance: ShareService | null = null;
  private downloader: MediaDownloadService = MediaDownloadService.getInstance();

  static getInstance(): ShareService {
    if (!ShareService.instance) {
      ShareService.instance = new ShareService();
    }
    return ShareService.instance;
  }

  /** Unconditionally cleans any leftover ephemeral share files at cold start (0B long-term footprint). */
  cleanupTempShareDir(cacheDir: string): void {
    if (!cacheDir) {
      return;
    }
    const dir = `${cacheDir}/${SHARE_TMP_SUBDIR}`;
    try {
      if (!fs.accessSync(dir)) {
        return;
      }
      const names = fs.listFileSync(dir);
      for (let i = 0; i < names.length; i++) {
        const full = `${dir}/${names[i]}`;
        try {
          const st = fs.statSync(full);
          if (st.isDirectory()) {
            this.removeDirRecursive(full);
          } else {
            fs.unlinkSync(full);
          }
        } catch {
          // ignore locked file
        }
      }
    } catch {
      // ignore
    }
  }

  private removeDirRecursive(dirPath: string): void {
    try {
      const names = fs.listFileSync(dirPath);
      for (let i = 0; i < names.length; i++) {
        const p = `${dirPath}/${names[i]}`;
        try {
          const st = fs.statSync(p);
          if (st.isDirectory()) {
            this.removeDirRecursive(p);
          } else {
            fs.unlinkSync(p);
          }
        } catch {
          // ignore
        }
      }
      fs.rmdirSync(dirPath);
    } catch {
      // ignore
    }
  }

  private scheduleTempCleanup(paths: string[], delayMs: number): void {
    if (paths.length === 0) {
      return;
    }
    const snapshot = paths.slice();
    setTimeout(() => {
      for (let i = 0; i < snapshot.length; i++) {
        const p = snapshot[i];
        if (!p) {
          continue;
        }
        try {
          if (fs.accessSync(p)) {
            fs.unlinkSync(p);
          }
        } catch {
          // ignore; cold-start sweep guarantees eventual cleanup
        }
      }
    }, delayMs);
  }

  private fileExistsNonEmpty(filePath: string): boolean {
    if (!filePath) {
      return false;
    }
    try {
      return fs.accessSync(filePath) && fs.statSync(filePath).size > 0;
    } catch {
      return false;
    }
  }

  private resolveImageUtd(filePath: string): string {
    const ext = this.downloader.detectImageExtPublic(filePath);
    if (ext === 'png') {
      return utd.UniformDataType.PNG;
    }
    if (ext === 'gif') {
      return utd.UniformDataType.GIF;
    }
    return utd.UniformDataType.JPEG;
  }

  private resolveVideoUtd(): string {
    try {
      return utd.getUniformDataTypeByFilenameExtension('.mp4', utd.UniformDataType.VIDEO);
    } catch {
      return utd.UniformDataType.VIDEO;
    }
  }

  /** Zero-decode lightweight cover URI so ShareKit displays preview instantaneously without IPC bloat. */
  private resolveCoverThumbnailUri(coverPath: string): string {
    if (!this.fileExistsNonEmpty(coverPath)) {
      return '';
    }
    try {
      return fileUri.getUriFromPath(coverPath);
    } catch {
      return '';
    }
  }

  private async prepareSingleAssetRecord(
    work: AwemeWork,
    asset: MediaAssetItem,
    assetIdx: number,
    downloadsRoot: string,
    autoCacheLocal: boolean,
    tempDir: string,
    coverThumbUri: string
  ): Promise<PreparedShareEntry | null> {
    const cleanTitle = (work.title || work.authorName || `拾光影_${work.awemeId}`).slice(0, 60);
    const authorDesc = work.authorName ? `@${work.authorName}` : '来自拾光影';

    if (asset.kind === 'video') {
      let vidPath = '';
      let tempPath = '';
      if (this.fileExistsNonEmpty(asset.localVideoPath)) {
        vidPath = asset.localVideoPath;
      } else if (autoCacheLocal && downloadsRoot) {
        const ok = await this.downloader.downloadSingleAssetToSandbox(work, assetIdx, downloadsRoot);
        if (ok && this.fileExistsNonEmpty(asset.localVideoPath)) {
          vidPath = asset.localVideoPath;
        }
      } else {
        const tmp = await this.downloader.downloadSingleAssetToTempDir(
          asset,
          tempDir,
          `v_${work.awemeId}_${Date.now()}_${assetIdx}`
        );
        if (this.fileExistsNonEmpty(tmp)) {
          vidPath = tmp;
          tempPath = tmp;
        }
      }
      if (!vidPath) {
        return null;
      }
      const record: systemShare.SharedRecord = {
        utd: this.resolveVideoUtd(),
        uri: fileUri.getUriFromPath(vidPath),
        title: cleanTitle,
        label: 'VIDEO',
        description: authorDesc,
      };
      if (coverThumbUri) {
        record.thumbnailUri = coverThumbUri;
      }
      return { record, tempPath };
    }

    if (asset.kind === 'live_photo') {
      let livePath = '';
      let tempPath = '';
      if (this.fileExistsNonEmpty(asset.localImagePath)) {
        const res = await this.downloader.ensureMergedLivePhotoForShare(
          asset.localImagePath,
          asset.localVideoPath,
          tempDir,
          `lp_${work.awemeId}_${Date.now()}_${assetIdx}`
        );
        livePath = res[0];
        if (res[1]) {
          tempPath = livePath;
        }
      } else if (autoCacheLocal && downloadsRoot) {
        const ok = await this.downloader.downloadSingleAssetToSandbox(work, assetIdx, downloadsRoot);
        if (ok && this.fileExistsNonEmpty(asset.localImagePath)) {
          livePath = asset.localImagePath;
        }
      } else {
        const tmp = await this.downloader.downloadSingleAssetToTempDir(
          asset,
          tempDir,
          `lp_${work.awemeId}_${Date.now()}_${assetIdx}`
        );
        if (this.fileExistsNonEmpty(tmp)) {
          livePath = tmp;
          tempPath = tmp;
        }
      }
      if (!livePath) {
        return null;
      }
      const record: systemShare.SharedRecord = {
        utd: this.resolveImageUtd(livePath),
        uri: fileUri.getUriFromPath(livePath),
        title: cleanTitle,
        label: 'IMAGE',
        description: authorDesc,
      };
      if (coverThumbUri && assetIdx === 0) {
        record.thumbnailUri = coverThumbUri;
      }
      return { record, tempPath };
    }

    // Static photo or GIF
    let imgPath = '';
    let tempPath = '';
    if (this.fileExistsNonEmpty(asset.localImagePath)) {
      imgPath = asset.localImagePath;
    } else if (autoCacheLocal && downloadsRoot) {
      const ok = await this.downloader.downloadSingleAssetToSandbox(work, assetIdx, downloadsRoot);
      if (ok && this.fileExistsNonEmpty(asset.localImagePath)) {
        imgPath = asset.localImagePath;
      }
    } else {
      const tmp = await this.downloader.downloadSingleAssetToTempDir(
        asset,
        tempDir,
        `img_${work.awemeId}_${Date.now()}_${assetIdx}`
      );
      if (this.fileExistsNonEmpty(tmp)) {
        imgPath = tmp;
        tempPath = tmp;
      }
    }
    if (!imgPath) {
      return null;
    }
    const record: systemShare.SharedRecord = {
      utd: this.resolveImageUtd(imgPath),
      uri: fileUri.getUriFromPath(imgPath),
      title: cleanTitle,
      label: 'IMAGE',
      description: authorDesc,
    };
    if (coverThumbUri && assetIdx === 0) {
      record.thumbnailUri = coverThumbUri;
    }
    return { record, tempPath };
  }

  private async presentSystemShare(
    context: common.UIAbilityContext,
    records: systemShare.SharedRecord[],
    tempPaths: string[]
  ): Promise<ShareOutcome> {
    const out = new ShareOutcome();
    if (records.length === 0) {
      out.errorMsg = '未找到可分享的媒体文件';
      return out;
    }
    try {
      const shareData = new systemShare.SharedData(records[0]);
      for (let i = 1; i < records.length; i++) {
        shareData.addRecord(records[i]);
      }
      const controller = new systemShare.ShareController(shareData);
      let cleaned = false;
      const triggerCleanup = () => {
        if (cleaned) {
          return;
        }
        cleaned = true;
        this.scheduleTempCleanup(tempPaths, TEMP_CLEANUP_DELAY_MS);
      };
      try {
        controller.on('dismiss', triggerCleanup);
      } catch {
        // ignore if event unsupported
      }
      try {
        controller.on('shareCompleted', () => {
          triggerCleanup();
        });
      } catch {
        // ignore if event unsupported
      }
      // Safety net in case panel dismissal callback is skipped by OS
      this.scheduleTempCleanup(tempPaths, FALLBACK_CLEANUP_DELAY_MS);

      // Batch shares use DEFAULT compact card preview so SystemShare renders target apps immediately
      // without blocking on decoding 10+ full-res detail previews simultaneously.
      const showStart = Date.now();
      await controller.show(context, {
        previewMode:
          records.length > 1
            ? systemShare.SharePreviewMode.DEFAULT
            : systemShare.SharePreviewMode.DETAIL,
        selectionMode:
          records.length > 1
            ? systemShare.SelectionMode.BATCH
            : systemShare.SelectionMode.SINGLE,
      });
      hilog.info(
        LOG_DOMAIN,
        LOG_TAG,
        'systemShare presented count=%{public}d temp=%{public}d showMs=%{public}d',
        records.length,
        tempPaths.length,
        Date.now() - showStart
      );
      out.ok = true;
      out.sharedCount = records.length;
      return out;
    } catch (err) {
      const bErr = err as BusinessError;
      this.scheduleTempCleanup(tempPaths, 1000);
      out.errorMsg = `拉起系统分享失败 (${bErr?.code ?? ''}): ${bErr?.message ?? String(err)}`;
      hilog.warn(LOG_DOMAIN, LOG_TAG, '%{public}s', out.errorMsg);
      return out;
    }
  }

  /**
   * Shares selected asset indices of a work directly via HarmonyOS System Share.
   * Video -> MP4, Live Photo -> 60B Moving Photo JPEG, GIF -> GIF, Photo -> JPEG/PNG.
   */
  async shareWorkAssets(
    context: common.UIAbilityContext,
    work: AwemeWork,
    indices: number[],
    downloadsRoot: string,
    autoCacheLocal: boolean,
    cacheDir: string
  ): Promise<ShareOutcome> {
    const out = new ShareOutcome();
    if (!work || work.assets.length === 0) {
      out.errorMsg = '该作品暂无可分享媒体';
      return out;
    }
    const targetIndices: number[] = [];
    if (indices.length === 0) {
      for (let i = 0; i < work.assets.length; i++) {
        targetIndices.push(i);
      }
    } else {
      for (let i = 0; i < indices.length; i++) {
        const idx = indices[i];
        if (idx >= 0 && idx < work.assets.length && targetIndices.indexOf(idx) < 0) {
          targetIndices.push(idx);
        }
      }
    }
    if (targetIndices.length === 0) {
      out.errorMsg = '未选择任何可分享媒体';
      return out;
    }

    const prepStart = Date.now();
    const tempDir = `${cacheDir}/${SHARE_TMP_SUBDIR}`;
    const coverThumbUri = this.resolveCoverThumbnailUri(work.localCoverPath);

    const results: (PreparedShareEntry | null)[] = new Array<PreparedShareEntry | null>(targetIndices.length).fill(null);
    let cursor = 0;
    const worker = async (): Promise<void> => {
      while (cursor < targetIndices.length) {
        const slot = cursor;
        cursor += 1;
        const idx = targetIndices[slot];
        results[slot] = await this.prepareSingleAssetRecord(
          work,
          work.assets[idx],
          idx,
          downloadsRoot,
          autoCacheLocal,
          tempDir,
          coverThumbUri
        );
      }
    };
    const workerCount = Math.min(SHARE_PREP_CONCURRENCY, targetIndices.length);
    const workers: Promise<void>[] = [];
    for (let w = 0; w < workerCount; w++) {
      workers.push(worker());
    }
    await Promise.all(workers);

    const records: systemShare.SharedRecord[] = [];
    const tempPaths: string[] = [];
    for (let i = 0; i < results.length; i++) {
      const entry = results[i];
      if (entry) {
        records.push(entry.record);
        if (entry.tempPath) {
          tempPaths.push(entry.tempPath);
        }
      }
    }
    hilog.info(
      LOG_DOMAIN,
      LOG_TAG,
      'shareWorkAssets prep count=%{public}d prepMs=%{public}d',
      records.length,
      Date.now() - prepStart
    );

    if (records.length === 0) {
      out.errorMsg = '媒体文件准备失败，请检查网络或先刷新作品';
      return out;
    }
    return await this.presentSystemShare(context, records, tempPaths);
  }

  /** Shares multiple gallery works in one batch system share sheet (each work shares its media). */
  async shareWorksBatch(
    context: common.UIAbilityContext,
    works: AwemeWork[],
    downloadsRoot: string,
    autoCacheLocal: boolean,
    cacheDir: string
  ): Promise<ShareOutcome> {
    const out = new ShareOutcome();
    const tempDir = `${cacheDir}/${SHARE_TMP_SUBDIR}`;
    const records: systemShare.SharedRecord[] = [];
    const tempPaths: string[] = [];

    for (let wIdx = 0; wIdx < works.length && records.length < 30; wIdx++) {
      const work = works[wIdx];
      if (!work || work.assets.length === 0) {
        continue;
      }
      const coverThumbUri = this.resolveCoverThumbnailUri(work.localCoverPath);
      for (let aIdx = 0; aIdx < work.assets.length && records.length < 30; aIdx++) {
        const entry = await this.prepareSingleAssetRecord(
          work,
          work.assets[aIdx],
          aIdx,
          downloadsRoot,
          autoCacheLocal,
          tempDir,
          coverThumbUri
        );
        if (entry) {
          records.push(entry.record);
          if (entry.tempPath) {
            tempPaths.push(entry.tempPath);
          }
        }
      }
    }
    if (records.length === 0) {
      out.errorMsg = '选中作品暂无可分享的媒体文件';
      return out;
    }
    return await this.presentSystemShare(context, records, tempPaths);
  }

  /** Shares one or more comment images / GIFs / live photos directly without touching System Gallery. */
  async shareCommentImages(
    context: common.UIAbilityContext,
    items: CommentImageItem[],
    cacheDir: string
  ): Promise<ShareOutcome> {
    const out = new ShareOutcome();
    if (items.length === 0) {
      out.errorMsg = '未选择评论图片';
      return out;
    }
    const tempDir = `${cacheDir}/${SHARE_TMP_SUBDIR}`;
    const records: systemShare.SharedRecord[] = [];
    const tempPaths: string[] = [];

    for (let i = 0; i < items.length && records.length < 30; i++) {
      const item = items[i];
      let filePath = '';
      let isTemp = false;
      if (this.fileExistsNonEmpty(item.localImagePath)) {
        if (item.isLive && item.localVideoPath) {
          const res = await this.downloader.ensureMergedLivePhotoForShare(
            item.localImagePath,
            item.localVideoPath,
            tempDir,
            `cmtlp_${item.key}_${Date.now()}`
          );
          filePath = res[0];
          isTemp = res[1];
        } else {
          filePath = item.localImagePath;
        }
      } else {
        const tmp = await this.downloader.downloadCommentImageToTempDir(item, tempDir);
        if (this.fileExistsNonEmpty(tmp)) {
          filePath = tmp;
          isTemp = true;
        }
      }
      if (!filePath) {
        continue;
      }
      if (isTemp) {
        tempPaths.push(filePath);
      }
      records.push({
        utd: this.resolveImageUtd(filePath),
        uri: fileUri.getUriFromPath(filePath),
        title: item.nickname ? `@${item.nickname} 的评论配图` : '评论配图',
        description: item.isLive ? '动态照片' : '来自拾光影',
      });
    }
    if (records.length === 0) {
      out.errorMsg = '评论图片准备失败，请稍后重试';
      return out;
    }
    return await this.presentSystemShare(context, records, tempPaths);
  }
}
