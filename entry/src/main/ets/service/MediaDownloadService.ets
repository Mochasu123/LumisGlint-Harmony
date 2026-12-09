import { http } from '@kit.NetworkKit';
import { fileIo as fs, fileUri, picker } from '@kit.CoreFileKit';
import { image } from '@kit.ImageKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  AwemeWork,
  CommentImageItem,
  GallerySaveSummary,
  MediaAssetItem,
} from '../model/DouyinModels';
import { sanitizeFileName, sanitizeGalleryTitle } from '../utils/JsonHelper';
import {
  isHuaweiLivePhotoBuffer,
  isValidMp4Buffer,
  mergeHuaweiLivePhoto,
  readMp4DurationInfo,
  readMp4DurationMsFromBuffer,
  splitHuaweiLivePhoto,
  trimMp4DurationBuffer,
} from '../utils/LivePhotoPacker';

const DOWNLOAD_UA =
  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';
const IMAGE_EXT_CANDIDATES: string[] = ['jpg', 'png', 'gif', 'webp'];
const MOVING_PHOTO_MAX_MS = 10000;
const MOVING_PHOTO_SAFE_TRIM_MS = 9900;
const MOVING_PHOTO_TRIM_TOLERANCE_MS = 10500;
const MOVING_PHOTO_AUDIO_OVERAGE_MAX_MS = 11500;

class PreparedImage {
  data: ArrayBuffer = new ArrayBuffer(0);
  ext: string = 'jpg';
}

export interface DownloadProgressCallback {
  onStep: (message: string, current: number, total: number) => void;
}

export class MediaDownloadService {
  private static instance: MediaDownloadService | null = null;

  static getInstance(): MediaDownloadService {
    if (!MediaDownloadService.instance) {
      MediaDownloadService.instance = new MediaDownloadService();
    }
    return MediaDownloadService.instance;
  }

  private ensureDir(path: string): void {
    try {
      if (!fs.accessSync(path)) {
        fs.mkdirSync(path, true);
      }
    } catch {
      try {
        fs.mkdirSync(path, true);
      } catch {
        // ignore
      }
    }
  }

  private detectImageExtFromBytes(buf: ArrayBuffer): string {
    const bytes = new Uint8Array(buf);
    if (bytes.length >= 3 && bytes[0] === 0xFF && bytes[1] === 0xD8 && bytes[2] === 0xFF) {
      return 'jpg';
    }
    if (
      bytes.length >= 8 &&
      bytes[0] === 0x89 &&
      bytes[1] === 0x50 &&
      bytes[2] === 0x4E &&
      bytes[3] === 0x47 &&
      bytes[4] === 0x0D &&
      bytes[5] === 0x0A &&
      bytes[6] === 0x1A &&
      bytes[7] === 0x0A
    ) {
      return 'png';
    }
    if (
      bytes.length >= 4 &&
      bytes[0] === 0x47 &&
      bytes[1] === 0x49 &&
      bytes[2] === 0x46 &&
      bytes[3] === 0x38
    ) {
      return 'gif';
    }
    if (
      bytes.length >= 12 &&
      bytes[0] === 0x52 &&
      bytes[1] === 0x49 &&
      bytes[2] === 0x46 &&
      bytes[3] === 0x46 &&
      bytes[8] === 0x57 &&
      bytes[9] === 0x45 &&
      bytes[10] === 0x42 &&
      bytes[11] === 0x50
    ) {
      return 'webp';
    }
    if (
      bytes.length >= 12 &&
      bytes[4] === 0x66 &&
      bytes[5] === 0x74 &&
      bytes[6] === 0x79 &&
      bytes[7] === 0x70
    ) {
      const brand =
        String.fromCharCode(bytes[8]) +
        String.fromCharCode(bytes[9]) +
        String.fromCharCode(bytes[10]) +
        String.fromCharCode(bytes[11]);
      if (
        brand === 'heic' ||
        brand === 'heix' ||
        brand === 'hevc' ||
        brand === 'mif1' ||
        brand === 'msf1' ||
        brand === 'avif'
      ) {
        return 'heic';
      }
    }
    return 'jpg';
  }

  private detectImageExtFromFile(filePath: string): string {
    try {
      const file = fs.openSync(filePath, fs.OpenMode.READ_ONLY);
      try {
        const header = new ArrayBuffer(16);
        const n = fs.readSync(file.fd, header);
        if (n > 0) {
          return this.detectImageExtFromBytes(header.slice(0, n));
        }
      } finally {
        fs.closeSync(file);
      }
    } catch {
      // ignore
    }
    return 'jpg';
  }

  private writeBufferToFile(buf: ArrayBuffer, destPath: string): void {
    const lastSlash = destPath.lastIndexOf('/');
    if (lastSlash > 0) {
      this.ensureDir(destPath.slice(0, lastSlash));
    }
    const file = fs.openSync(
      destPath,
      fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC
    );
    try {
      fs.writeSync(file.fd, buf);
    } finally {
      fs.closeSync(file);
    }
  }

  private async transcodeToJpeg(
    buf: ArrayBuffer,
    forceFirstFrame: boolean = false
  ): Promise<ArrayBuffer | null> {
    let src: image.ImageSource | null = null;
    let pixelMap: image.PixelMap | null = null;
    let packer: image.ImagePacker | null = null;
    try {
      src = image.createImageSource(buf);
      if (!src) {
        hilog.warn(0x0000, 'DouyinMedia', 'transcodeToJpeg: createImageSource returned null');
        return null;
      }
      if (!forceFirstFrame) {
        let frameCount = 1;
        try {
          frameCount = await src.getFrameCount();
        } catch {
          frameCount = 1;
        }
        if (frameCount > 1) {
          return null;
        }
      }
      const decodeOpts: image.DecodingOptions = {
        index: 0,
        desiredDynamicRange: image.DecodingDynamicRange.SDR,
      };
      pixelMap = await src.createPixelMap(decodeOpts);
      if (!pixelMap) {
        hilog.warn(0x0000, 'DouyinMedia', 'transcodeToJpeg: createPixelMap returned null');
        return null;
      }
      packer = image.createImagePacker();
      const opts: image.PackingOption = {
        format: 'image/jpeg',
        quality: 95,
        bufferSize: 25 * 1024 * 1024,
        desiredDynamicRange: image.PackingDynamicRange.SDR,
      };
      const outBuf = await packer.packToData(pixelMap, opts);
      if (outBuf && outBuf.byteLength > 0 && this.detectImageExtFromBytes(outBuf) === 'jpg') {
        hilog.info(
          0x0000,
          'DouyinMedia',
          'transcodeToJpeg succeeded: %{public}d -> %{public}d bytes',
          buf.byteLength,
          outBuf.byteLength
        );
        return outBuf;
      }
      hilog.warn(0x0000, 'DouyinMedia', 'transcodeToJpeg output invalid');
      return null;
    } catch (err) {
      hilog.warn(0x0000, 'DouyinMedia', 'transcodeToJpeg failed: %{public}s', String(err));
      return null;
    } finally {
      if (pixelMap) {
        try {
          await pixelMap.release();
        } catch {
          // ignore
        }
      }
      if (src) {
        try {
          await src.release();
        } catch {
          // ignore
        }
      }
      if (packer) {
        try {
          await packer.release();
        } catch {
          // ignore
        }
      }
    }
  }

  private async prepareImageBytes(
    buf: ArrayBuffer,
    convertStaticWebpToJpeg: boolean,
    forceFirstFrame: boolean = false
  ): Promise<PreparedImage> {
    const result = new PreparedImage();
    const ext = this.detectImageExtFromBytes(buf);
    if ((ext === 'webp' || ext === 'heic') && convertStaticWebpToJpeg) {
      const converted = await this.transcodeToJpeg(buf, forceFirstFrame);
      if (converted) {
        result.data = converted;
        result.ext = 'jpg';
        return result;
      }
    }
    result.data = buf;
    result.ext = ext;
    return result;
  }

  private readFileBytes(filePath: string): ArrayBuffer | null {
    try {
      const stat = fs.statSync(filePath);
      if (stat.size <= 0) {
        return null;
      }
      const buf = new ArrayBuffer(stat.size);
      const file = fs.openSync(filePath, fs.OpenMode.READ_ONLY);
      let n = 0;
      try {
        n = fs.readSync(file.fd, buf);
      } finally {
        fs.closeSync(file);
      }
      if (n <= 0) {
        return null;
      }
      return n < stat.size ? buf.slice(0, n) : buf;
    } catch {
      return null;
    }
  }

  isMergedLivePhotoFile(filePath: string): boolean {
    try {
      const stat = fs.statSync(filePath);
      if (stat.size < 20) {
        return false;
      }
      const readSize = Math.min(stat.size, 64);
      const tail = new ArrayBuffer(readSize);
      const file = fs.openSync(filePath, fs.OpenMode.READ_ONLY);
      let n = 0;
      try {
        n = fs.readSync(file.fd, tail, { offset: stat.size - readSize, length: readSize });
      } finally {
        fs.closeSync(file);
      }
      if (n < 20) {
        return false;
      }
      return isHuaweiLivePhotoBuffer(n < readSize ? tail.slice(0, n) : tail);
    } catch {
      return false;
    }
  }

  async extractLiveSlideForViewer(
    mergedFilePath: string,
    localVideoPath: string,
    cacheDir: string,
    tag: string
  ): Promise<[string, string]> {
    const safeTag = sanitizeFileName(tag, 48);
    if (localVideoPath && mergedFilePath) {
      await this.ensureFileConvertedIfLegacyWebp(mergedFilePath);
      return [mergedFilePath, localVideoPath];
    }
    const imgCache = `${cacheDir}/mv_${safeTag}.jpg`;
    const vidCache = `${cacheDir}/mv_${safeTag}.mp4`;
    try {
      if (
        fs.accessSync(imgCache) &&
        fs.accessSync(vidCache) &&
        fs.statSync(imgCache).size > 0 &&
        fs.statSync(vidCache).size > 32 &&
        this.detectImageExtFromFile(imgCache) === 'jpg'
      ) {
        return [imgCache, vidCache];
      }
    } catch {
      // extract fresh
    }
    const fileBytes = this.readFileBytes(mergedFilePath);
    if (!fileBytes) {
      return ['', ''];
    }
    const split = splitHuaweiLivePhoto(fileBytes);
    if (!split || split.imageData.byteLength === 0 || !isValidMp4Buffer(split.videoData)) {
      hilog.warn(0x0000, 'DouyinMedia', 'extractLiveSlide invalid split for %{public}s', mergedFilePath);
      return ['', ''];
    }
    try {
      const origExt = this.detectImageExtFromBytes(split.imageData);
      const prepared = await this.prepareImageBytes(split.imageData, true, true);
      if (origExt !== 'jpg' && prepared.ext === 'jpg') {
        try {
          const repaired = mergeHuaweiLivePhoto(prepared.data, split.videoData);
          this.writeBufferToFile(repaired, mergedFilePath);
        } catch {
          // ignore sandbox repair failure
        }
      }
      this.writeBufferToFile(prepared.data, imgCache);
      this.writeBufferToFile(split.videoData, vidCache);
      return [imgCache, vidCache];
    } catch {
      return ['', ''];
    }
  }

  private async ensureFileConvertedIfLegacyWebp(filePath: string): Promise<string> {
    const ext = this.detectImageExtFromFile(filePath);
    if (ext !== 'webp' && ext !== 'heic') {
      return ext;
    }
    const rawBuf = this.readFileBytes(filePath);
    if (!rawBuf) {
      return ext;
    }
    const converted = await this.transcodeToJpeg(rawBuf, false);
    if (converted) {
      this.writeBufferToFile(converted, filePath);
      return 'jpg';
    }
    return ext;
  }

  private async downloadSingleFileLivePhoto(
    imageUrls: string[],
    videoUrls: string[],
    basePathWithoutExt: string
  ): Promise<string> {
    if (imageUrls.length === 0) {
      return '';
    }
    for (let i = 0; i < IMAGE_EXT_CANDIDATES.length; i++) {
      const candidate = `${basePathWithoutExt}.${IMAGE_EXT_CANDIDATES[i]}`;
      try {
        if (fs.accessSync(candidate) && fs.statSync(candidate).size > 0) {
          if (IMAGE_EXT_CANDIDATES[i] === 'jpg') {
            if (this.isMergedLivePhotoFile(candidate)) {
              const existingBytes = this.readFileBytes(candidate);
              const split = existingBytes ? splitHuaweiLivePhoto(existingBytes) : null;
              if (split && split.imageData.byteLength > 0 && isValidMp4Buffer(split.videoData)) {
                const stillExt = this.detectImageExtFromBytes(split.imageData);
                if (stillExt === 'webp' || stillExt === 'heic') {
                  const fixed = await this.prepareImageBytes(split.imageData, true, true);
                  if (fixed.ext === 'jpg') {
                    const repaired = mergeHuaweiLivePhoto(fixed.data, split.videoData);
                    this.writeBufferToFile(repaired, candidate);
                  }
                }
                return candidate;
              }
              hilog.warn(0x0000, 'DouyinMedia', 'Corrupted cached live photo, re-downloading: %{public}s', candidate);
              try {
                fs.unlinkSync(candidate);
              } catch {
                // ignore unlink error
              }
              break;
            }
            await this.ensureFileConvertedIfLegacyWebp(candidate);
          }
          return candidate;
        }
      } catch {
        // check next extension
      }
    }
    const rawImg = await this.fetchFirstAvailableBuffer(imageUrls, false);
    if (!rawImg) {
      return '';
    }
    const prepared = await this.prepareImageBytes(rawImg, true, true);
    const vidBuf = videoUrls.length > 0 ? await this.fetchFirstAvailableBuffer(videoUrls, true) : null;
    if (vidBuf && prepared.ext === 'jpg' && isValidMp4Buffer(vidBuf)) {
      const merged = mergeHuaweiLivePhoto(prepared.data, vidBuf);
      const outPath = `${basePathWithoutExt}.jpg`;
      this.writeBufferToFile(merged, outPath);
      hilog.info(
        0x0000,
        'DouyinMedia',
        'Downloaded single live photo img=%{public}d vid=%{public}d dur=%{public}dms',
        prepared.data.byteLength,
        vidBuf.byteLength,
        readMp4DurationMsFromBuffer(vidBuf)
      );
      return outPath;
    }
    const fallbackPath = `${basePathWithoutExt}.${prepared.ext}`;
    this.writeBufferToFile(prepared.data, fallbackPath);
    return fallbackPath;
  }

  private async fetchFirstAvailableBuffer(
    urls: string[],
    requireMp4: boolean = false
  ): Promise<ArrayBuffer | null> {
    for (let i = 0; i < urls.length; i++) {
      const targetUrl = urls[i];
      const req = http.createHttp();
      try {
        const resp = await req.request(targetUrl, {
          method: http.RequestMethod.GET,
          expectDataType: http.HttpDataType.ARRAY_BUFFER,
          maxLimit: 100 * 1024 * 1024,
          connectTimeout: 20000,
          readTimeout: 60000,
          header: {
            'User-Agent': DOWNLOAD_UA,
            'Referer': 'https://www.douyin.com/',
            'Accept': '*/*',
          },
        });
        const code = Number(resp.responseCode);
        if (code >= 200 && code < 300 && resp.result instanceof ArrayBuffer) {
          const buf = resp.result as ArrayBuffer;
          if (buf.byteLength > 0) {
            if (requireMp4 && !isValidMp4Buffer(buf)) {
              hilog.warn(0x0000, 'DouyinMedia', 'Rejected non-MP4 payload from url idx=%{public}d size=%{public}d', i, buf.byteLength);
              continue;
            }
            return buf;
          }
        }
      } catch {
        // try next mirror URL
      } finally {
        req.destroy();
      }
    }
    return null;
  }

  private async downloadUrlToFile(
    urls: string[],
    destPath: string,
    requireMp4: boolean = false
  ): Promise<boolean> {
    if (urls.length === 0) {
      return false;
    }
    try {
      if (fs.accessSync(destPath)) {
        const stat = fs.statSync(destPath);
        if (stat.size > 0) {
          if (!requireMp4) {
            return true;
          }
          const existing = this.readFileBytes(destPath);
          if (existing && isValidMp4Buffer(existing)) {
            return true;
          }
        }
      }
    } catch {
      // file does not exist yet
    }
    const buf = await this.fetchFirstAvailableBuffer(urls, requireMp4);
    if (!buf) {
      return false;
    }
    this.writeBufferToFile(buf, destPath);
    return true;
  }

  /**
   * Ensures a permanent local JPEG cover exists at `covers/<awemeId>.jpg` so the gallery grid
   * renders 100% locally and never breaks when Douyin CDN URLs expire.
   */
  async cacheWorkCoverLocally(work: AwemeWork, coversDir: string): Promise<string> {
    if (!work || !work.awemeId || !coversDir) {
      return '';
    }
    this.ensureDir(coversDir);
    const safeId = sanitizeFileName(work.awemeId, 40);
    const targetPath = `${coversDir}/${safeId}.jpg`;
    try {
      if (fs.accessSync(targetPath) && fs.statSync(targetPath).size > 0) {
        work.localCoverPath = targetPath;
        return targetPath;
      }
    } catch {
      // fetch cover
    }

    const candidates: string[] = [];
    if (work.mediaType === 'gallery' && work.assets.length > 0) {
      const first = work.assets[0];
      if (first.localImagePath) {
        try {
          if (fs.accessSync(first.localImagePath) && fs.statSync(first.localImagePath).size > 0) {
            const raw = this.readFileBytes(first.localImagePath);
            if (raw) {
              const split = splitHuaweiLivePhoto(raw);
              const imgBytes = split && split.imageData.byteLength > 0 ? split.imageData : raw;
              const prepared = await this.prepareImageBytes(imgBytes, true, true);
              this.writeBufferToFile(prepared.data, targetPath);
              work.localCoverPath = targetPath;
              return targetPath;
            }
          }
        } catch {
          // fall back to URL
        }
      }
      for (let i = 0; i < first.imageUrls.length; i++) {
        candidates.push(first.imageUrls[i]);
      }
    }
    if (work.coverUrl) {
      candidates.push(work.coverUrl);
    }
    if (candidates.length === 0) {
      return '';
    }
    const rawBuf = await this.fetchFirstAvailableBuffer(candidates);
    if (!rawBuf) {
      return '';
    }
    const prepared = await this.prepareImageBytes(rawBuf, true, true);
    this.writeBufferToFile(prepared.data, targetPath);
    work.localCoverPath = targetPath;
    return targetPath;
  }

  private async downloadImageToFile(
    urls: string[],
    basePathWithoutExt: string,
    convertStaticWebpToJpeg: boolean = true
  ): Promise<string> {
    if (urls.length === 0) {
      return '';
    }
    for (let i = 0; i < IMAGE_EXT_CANDIDATES.length; i++) {
      const candidatePath = `${basePathWithoutExt}.${IMAGE_EXT_CANDIDATES[i]}`;
      try {
        if (fs.accessSync(candidatePath) && fs.statSync(candidatePath).size > 0) {
          if (IMAGE_EXT_CANDIDATES[i] === 'jpg' && convertStaticWebpToJpeg) {
            await this.ensureFileConvertedIfLegacyWebp(candidatePath);
          }
          return candidatePath;
        }
      } catch {
        // check next extension
      }
    }
    const rawBuf = await this.fetchFirstAvailableBuffer(urls);
    if (!rawBuf) {
      return '';
    }
    const prepared = await this.prepareImageBytes(rawBuf, convertStaticWebpToJpeg);
    const outPath = `${basePathWithoutExt}.${prepared.ext}`;
    this.writeBufferToFile(prepared.data, outPath);
    return outPath;
  }

  private resolveWorkDir(work: AwemeWork, downloadsRoot: string): string {
    const safeAuthor = sanitizeFileName(work.authorName, 24);
    const workDir = work.sandboxDir || `${downloadsRoot}/${safeAuthor}_${work.awemeId}`;
    this.ensureDir(workDir);
    work.sandboxDir = workDir;
    return workDir;
  }

  async downloadSingleAssetToSandbox(
    work: AwemeWork,
    assetIndex: number,
    downloadsRoot: string
  ): Promise<boolean> {
    if (assetIndex < 0 || assetIndex >= work.assets.length) {
      return false;
    }
    const workDir = this.resolveWorkDir(work, downloadsRoot);
    const safeTitle = sanitizeFileName(work.title, 36);
    const asset: MediaAssetItem = work.assets[assetIndex];

    if (asset.kind === 'video') {
      const vidPath = asset.localVideoPath || `${workDir}/${safeTitle}_${work.awemeId}.mp4`;
      const ok = await this.downloadUrlToFile(asset.videoUrls, vidPath, true);
      if (ok) {
        asset.localVideoPath = vidPath;
        work.downloaded = true;
      }
      return ok;
    }
    if (asset.kind === 'live_photo') {
      const imgBase = `${workDir}/${safeTitle}_${work.awemeId}_${assetIndex + 1}`;
      const savedLive = await this.downloadSingleFileLivePhoto(
        asset.imageUrls,
        asset.videoUrls,
        imgBase
      );
      if (savedLive) {
        asset.localImagePath = savedLive;
        asset.localVideoPath = '';
        work.downloaded = true;
        return true;
      }
      return false;
    }
    const imgBase = `${workDir}/${safeTitle}_${work.awemeId}_${assetIndex + 1}`;
    const savedImg = await this.downloadImageToFile(asset.imageUrls, imgBase, true);
    if (savedImg) {
      asset.localImagePath = savedImg;
      work.downloaded = true;
      return true;
    }
    return false;
  }

  async downloadWorkMusicToSandbox(work: AwemeWork, downloadsRoot: string): Promise<string> {
    if (work.localMusicPath) {
      try {
        if (fs.accessSync(work.localMusicPath) && fs.statSync(work.localMusicPath).size > 0) {
          return work.localMusicPath;
        }
      } catch {
        // re-download below
      }
    }
    if (work.musicUrls.length === 0) {
      return '';
    }
    const workDir = this.resolveWorkDir(work, downloadsRoot);
    const safeTitle = sanitizeFileName(work.title, 36);
    const musicPath = `${workDir}/${safeTitle}_${work.awemeId}_bgm.mp3`;
    const ok = await this.downloadUrlToFile(work.musicUrls, musicPath);
    if (ok) {
      work.localMusicPath = musicPath;
      return musicPath;
    }
    return '';
  }

  async exportAudioToDevice(
    context: common.UIAbilityContext,
    localAudioPath: string,
    title: string
  ): Promise<boolean> {
    const audioBytes = this.readFileBytes(localAudioPath);
    if (!audioBytes || audioBytes.byteLength === 0) {
      return false;
    }
    const saveOpts = new picker.DocumentSaveOptions();
    saveOpts.newFileNames = [`${sanitizeFileName(title || '配乐', 36)}.mp3`];
    saveOpts.fileSuffixChoices = ['MP3 音频|.mp3'];
    const docPicker = new picker.DocumentViewPicker(context);
    const uris = await docPicker.save(saveOpts);
    if (!uris || uris.length === 0) {
      return false;
    }
    const outFile = fs.openSync(
      uris[0],
      fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC
    );
    try {
      fs.writeSync(outFile.fd, audioBytes);
    } finally {
      fs.closeSync(outFile);
    }
    return true;
  }

  async downloadWorkToSandbox(
    work: AwemeWork,
    downloadsRoot: string,
    includeGalleryMusic: boolean,
    progress?: DownloadProgressCallback
  ): Promise<boolean> {
    this.resolveWorkDir(work, downloadsRoot);
    let anySuccess = false;
    const total = work.assets.length;
    for (let i = 0; i < total; i++) {
      if (progress) {
        progress.onStep(`正在下载 ${i + 1}/${total}`, i + 1, total);
      }
      if (await this.downloadSingleAssetToSandbox(work, i, downloadsRoot)) {
        anySuccess = true;
      }
    }

    if (includeGalleryMusic && work.mediaType === 'gallery' && work.musicUrls.length > 0) {
      await this.downloadWorkMusicToSandbox(work, downloadsRoot);
    }

    work.downloaded = anySuccess;
    return anySuccess;
  }

  async downloadCommentImagesToSandbox(
    awemeId: string,
    items: CommentImageItem[],
    downloadsRoot: string
  ): Promise<number> {
    const baseDir = `${downloadsRoot}/评论图片_${awemeId}`;
    this.ensureDir(baseDir);
    let okCount = 0;

    for (let i = 0; i < items.length; i++) {
      const item = items[i];
      const safeNick = sanitizeFileName(item.nickname, 18);
      if (item.isLive && item.liveVideoUrls.length > 0) {
        const imgBase = `${baseDir}/${safeNick}_${item.key}`;
        const savedLive = await this.downloadSingleFileLivePhoto(
          item.originUrls,
          item.liveVideoUrls,
          imgBase
        );
        if (savedLive) {
          item.localImagePath = savedLive;
          item.localVideoPath = '';
          okCount += 1;
        }
      } else {
        const imgBase = `${baseDir}/${safeNick}_${item.key}`;
        const savedImg = await this.downloadImageToFile(item.originUrls, imgBase, true);
        if (savedImg) {
          item.localImagePath = savedImg;
          okCount += 1;
        }
      }
    }
    return okCount;
  }

  private isDisplayNameError(err: BusinessError): boolean {
    const msg = String(err.message || '');
    if (msg.indexOf('displayName') >= 0 || msg.indexOf('title') >= 0) {
      return true;
    }
    return Number(err.code) === 401 &&
      msg.indexOf('moving photo') < 0 &&
      msg.indexOf('video resource') < 0 &&
      msg.indexOf('duration') < 0;
  }

  private isMovingPhotoDurationError(err: Error | Object): boolean {
    const msg = (err instanceof Error ? err.message : String(err)).toLowerCase();
    return (
      msg.indexOf('moving photo') >= 0 &&
      (msg.indexOf('duration') >= 0 || msg.indexOf('video resource') >= 0 || msg.indexOf('10s') >= 0)
    );
  }

  private async submitGalleryAsset(
    phHelper: photoAccessHelper.PhotoAccessHelper,
    context: common.UIAbilityContext,
    photoType: photoAccessHelper.PhotoType,
    ext: string,
    title: string,
    subtype: photoAccessHelper.PhotoSubtype | null,
    imagePath: string,
    videoPath: string
  ): Promise<void> {
    const candidates: string[] = [
      title,
      `dy_${Date.now()}_${Math.floor(Math.random() * 10000)}`,
    ];
    for (let attempt = 0; attempt < candidates.length; attempt++) {
      const tryTitle = candidates[attempt];
      try {
        const req = subtype !== null
          ? photoAccessHelper.MediaAssetChangeRequest.createAssetRequest(
              context,
              photoType,
              ext,
              { title: tryTitle, subtype }
            )
          : photoAccessHelper.MediaAssetChangeRequest.createAssetRequest(
              context,
              photoType,
              ext,
              { title: tryTitle }
            );
        if (imagePath) {
          req.addResource(
            photoAccessHelper.ResourceType.IMAGE_RESOURCE,
            fileUri.getUriFromPath(imagePath)
          );
        }
        if (videoPath) {
          req.addResource(
            photoAccessHelper.ResourceType.VIDEO_RESOURCE,
            fileUri.getUriFromPath(videoPath)
          );
        }
        await phHelper.applyChanges(req);
        return;
      } catch (err) {
        const bErr = err as BusinessError;
        if (attempt === 0 && this.isDisplayNameError(bErr)) {
          hilog.warn(0x0000, 'DouyinMedia', 'Gallery title rejected (%{public}s), retrying ASCII fallback', tryTitle);
          continue;
        }
        throw new Error(`code=${bErr.code} ${bErr.message}`);
      }
    }
  }

  private async saveSingleVideoToGallery(
    phHelper: photoAccessHelper.PhotoAccessHelper,
    context: common.UIAbilityContext,
    title: string,
    localVideoPath: string
  ): Promise<void> {
    await this.submitGalleryAsset(
      phHelper,
      context,
      photoAccessHelper.PhotoType.VIDEO,
      'mp4',
      title,
      null,
      '',
      localVideoPath
    );
  }

  private async saveSingleImageToGallery(
    phHelper: photoAccessHelper.PhotoAccessHelper,
    context: common.UIAbilityContext,
    title: string,
    localImagePath: string,
    localVideoPath: string,
    isLivePhoto: boolean
  ): Promise<'moving_photo' | 'video' | 'image'> {
    if (isLivePhoto) {
      let imgToExport = '';
      let vidToExport = '';
      let tmpImgPath = '';
      let tmpVidPath = '';
      let tmpTrimVidPath = '';

      try {
        if (localVideoPath && fs.accessSync(localImagePath) && fs.accessSync(localVideoPath)) {
          await this.ensureFileConvertedIfLegacyWebp(localImagePath);
          const vBuf = this.readFileBytes(localVideoPath);
          if (vBuf && isValidMp4Buffer(vBuf)) {
            imgToExport = localImagePath;
            vidToExport = localVideoPath;
          }
        } else {
          const mergedBytes = this.readFileBytes(localImagePath);
          const split = mergedBytes ? splitHuaweiLivePhoto(mergedBytes) : null;
          if (split && split.imageData.byteLength > 0 && isValidMp4Buffer(split.videoData)) {
            const stamp = `${Date.now()}_${Math.floor(Math.random() * 10000)}`;
            tmpImgPath = `${context.cacheDir}/live_export_${stamp}.jpg`;
            tmpVidPath = `${context.cacheDir}/live_export_${stamp}.mp4`;
            const origStillExt = this.detectImageExtFromBytes(split.imageData);
            const preparedStill = await this.prepareImageBytes(split.imageData, true, true);
            if (origStillExt !== 'jpg' && preparedStill.ext === 'jpg') {
              try {
                const repaired = mergeHuaweiLivePhoto(preparedStill.data, split.videoData);
                this.writeBufferToFile(repaired, localImagePath);
              } catch {
                // ignore sandbox self-heal error
              }
            }
            this.writeBufferToFile(preparedStill.data, tmpImgPath);
            this.writeBufferToFile(split.videoData, tmpVidPath);
            imgToExport = tmpImgPath;
            vidToExport = tmpVidPath;
          }
        }

        if (imgToExport && vidToExport) {
          const vidBytes = this.readFileBytes(vidToExport);
          const durInfo = vidBytes ? readMp4DurationInfo(vidBytes) : null;
          const videoFitsLimit =
            durInfo !== null &&
            durInfo.videoMs > 0 &&
            durInfo.videoMs <= MOVING_PHOTO_MAX_MS &&
            durInfo.maxMs <= MOVING_PHOTO_AUDIO_OVERAGE_MAX_MS;
          const withinTrimTolerance =
            durInfo !== null &&
            (durInfo.maxMs <= MOVING_PHOTO_TRIM_TOLERANCE_MS || videoFitsLimit);

          if (durInfo !== null && durInfo.maxMs > MOVING_PHOTO_MAX_MS && !withinTrimTolerance) {
            hilog.info(
              0x0000,
              'DouyinMedia',
              'Live photo video dur=%{public}dms (video=%{public}dms) exceeds 10s limit, saving full clip as VIDEO',
              durInfo.maxMs,
              durInfo.videoMs
            );
            await this.saveSingleVideoToGallery(phHelper, context, title, vidToExport);
            return 'video';
          }

          let activeVidPath = vidToExport;
          let trimmedOnce = false;
          if (vidBytes && durInfo !== null && durInfo.maxMs > MOVING_PHOTO_MAX_MS) {
            const trimmedBuf = trimMp4DurationBuffer(vidBytes, MOVING_PHOTO_MAX_MS);
            if (trimmedBuf !== null) {
              const stamp = `${Date.now()}_${Math.floor(Math.random() * 10000)}`;
              tmpTrimVidPath = `${context.cacheDir}/live_trim_${stamp}.mp4`;
              this.writeBufferToFile(trimmedBuf, tmpTrimVidPath);
              activeVidPath = tmpTrimVidPath;
              trimmedOnce = true;
              const trimmedInfo = readMp4DurationInfo(trimmedBuf);
              hilog.info(
                0x0000,
                'DouyinMedia',
                'Trimmed live photo video from %{public}dms (vid=%{public}dms, aud=%{public}dms) to %{public}dms',
                durInfo.maxMs,
                durInfo.videoMs,
                durInfo.audioMs,
                trimmedInfo.maxMs
              );
            }
          }

          try {
            await this.submitGalleryAsset(
              phHelper,
              context,
              photoAccessHelper.PhotoType.IMAGE,
              'jpg',
              title,
              photoAccessHelper.PhotoSubtype.MOVING_PHOTO,
              imgToExport,
              activeVidPath
            );
            hilog.info(
              0x0000,
              'DouyinMedia',
              'Saved MOVING_PHOTO via fileUri dur=%{public}dms trimmed=%{public}s size=%{public}d',
              durInfo ? durInfo.maxMs : 0,
              trimmedOnce ? 'true' : 'false',
              vidBytes ? vidBytes.byteLength : 0
            );
            return 'moving_photo';
          } catch (submitErr) {
            if (!this.isMovingPhotoDurationError(submitErr as Object)) {
              throw submitErr instanceof Error ? submitErr : new Error(String(submitErr));
            }
            if (vidBytes && (durInfo === null || durInfo.maxMs === 0 || withinTrimTolerance)) {
              const strictTrimmed = trimMp4DurationBuffer(vidBytes, MOVING_PHOTO_SAFE_TRIM_MS);
              if (strictTrimmed !== null) {
                if (!tmpTrimVidPath) {
                  const stamp = `${Date.now()}_${Math.floor(Math.random() * 10000)}`;
                  tmpTrimVidPath = `${context.cacheDir}/live_trim_${stamp}.mp4`;
                }
                this.writeBufferToFile(strictTrimmed, tmpTrimVidPath);
                hilog.warn(
                  0x0000,
                  'DouyinMedia',
                  'MOVING_PHOTO duration rejected by system, retrying with %{public}dms trim',
                  MOVING_PHOTO_SAFE_TRIM_MS
                );
                try {
                  await this.submitGalleryAsset(
                    phHelper,
                    context,
                    photoAccessHelper.PhotoType.IMAGE,
                    'jpg',
                    title,
                    photoAccessHelper.PhotoSubtype.MOVING_PHOTO,
                    imgToExport,
                    tmpTrimVidPath
                  );
                  return 'moving_photo';
                } catch (retryErr) {
                  if (!this.isMovingPhotoDurationError(retryErr as Object)) {
                    throw retryErr instanceof Error ? retryErr : new Error(String(retryErr));
                  }
                }
              }
            }
            if (durInfo !== null && durInfo.maxMs > 0) {
              hilog.warn(
                0x0000,
                'DouyinMedia',
                'MOVING_PHOTO rejected by duration check (%{public}dms), falling back to VIDEO',
                durInfo.maxMs
              );
              await this.saveSingleVideoToGallery(phHelper, context, title, vidToExport);
              return 'video';
            }
            hilog.warn(
              0x0000,
              'DouyinMedia',
              'MOVING_PHOTO has invalid 0ms video duration, falling back to still image: %{public}s',
              localImagePath
            );
          }
        } else {
          hilog.warn(
            0x0000,
            'DouyinMedia',
            'LivePhoto split/mp4 validation failed, falling back to still image: %{public}s',
            localImagePath
          );
        }
      } finally {
        if (tmpImgPath) {
          try {
            fs.unlinkSync(tmpImgPath);
          } catch {
            // ignore
          }
        }
        if (tmpVidPath) {
          try {
            fs.unlinkSync(tmpVidPath);
          } catch {
            // ignore
          }
        }
        if (tmpTrimVidPath) {
          try {
            fs.unlinkSync(tmpTrimVidPath);
          } catch {
            // ignore
          }
        }
      }
    }

    const realExt = await this.ensureFileConvertedIfLegacyWebp(localImagePath);
    let submitImgPath = localImagePath;
    let tmpStillPath = '';
    try {
      if (realExt === 'jpg' && !localImagePath.toLowerCase().endsWith('.jpg') && !localImagePath.toLowerCase().endsWith('.jpeg')) {
        const bytes = this.readFileBytes(localImagePath);
        if (bytes) {
          tmpStillPath = `${context.cacheDir}/still_export_${Date.now()}_${Math.floor(Math.random() * 10000)}.jpg`;
          this.writeBufferToFile(bytes, tmpStillPath);
          submitImgPath = tmpStillPath;
        }
      }
      await this.submitGalleryAsset(
        phHelper,
        context,
        photoAccessHelper.PhotoType.IMAGE,
        realExt,
        title,
        null,
        submitImgPath,
        ''
      );
      hilog.info(
        0x0000,
        'DouyinMedia',
        'Saved still IMAGE ext=%{public}s magic=%{public}s',
        realExt,
        this.detectImageExtFromFile(submitImgPath)
      );
      return 'image';
    } finally {
      if (tmpStillPath) {
        try {
          fs.unlinkSync(tmpStillPath);
        } catch {
          // ignore
        }
      }
    }
  }

  async saveSelectedWorkAssetsToSystemGallery(
    context: common.UIAbilityContext,
    work: AwemeWork,
    indices: number[],
    downloadsRoot: string
  ): Promise<GallerySaveSummary> {
    const summary: GallerySaveSummary = { saved: 0, failed: 0, savedAsVideo: 0, errorMsg: '' };
    if (indices.length === 0) {
      return summary;
    }
    const phHelper = photoAccessHelper.getPhotoAccessHelper(context);
    if (!Array.isArray(work.savedAssetIndices)) {
      work.savedAssetIndices = [];
    }

    const uniqueIndices: number[] = [];
    for (let i = 0; i < indices.length; i++) {
      const idx = indices[i];
      if (idx >= 0 && idx < work.assets.length && uniqueIndices.indexOf(idx) < 0) {
        uniqueIndices.push(idx);
      }
    }

    for (let k = 0; k < uniqueIndices.length; k++) {
      const idx = uniqueIndices[k];
      const asset = work.assets[idx];
      const fallbackTitle = `dy_${work.awemeId || Date.now()}_${idx + 1}`;
      const title = sanitizeGalleryTitle(`${work.title}_${idx + 1}`, fallbackTitle, 32);
      try {
        const ready =
          (asset.kind === 'video' && asset.localVideoPath.length > 0 && fs.accessSync(asset.localVideoPath)) ||
          (asset.kind !== 'video' && asset.localImagePath.length > 0 && fs.accessSync(asset.localImagePath));
        if (!ready) {
          await this.downloadSingleAssetToSandbox(work, idx, downloadsRoot);
        }

        if (asset.kind === 'video' && asset.localVideoPath) {
          await this.saveSingleVideoToGallery(phHelper, context, title, asset.localVideoPath);
          asset.savedToGallery = true;
          if (work.savedAssetIndices.indexOf(idx) < 0) {
            work.savedAssetIndices.push(idx);
          }
          summary.saved += 1;
        } else if (asset.localImagePath) {
          const savedKind = await this.saveSingleImageToGallery(
            phHelper,
            context,
            title,
            asset.localImagePath,
            asset.localVideoPath,
            asset.kind === 'live_photo'
          );
          if (savedKind === 'video') {
            summary.savedAsVideo += 1;
          }
          asset.savedToGallery = true;
          if (work.savedAssetIndices.indexOf(idx) < 0) {
            work.savedAssetIndices.push(idx);
          }
          summary.saved += 1;
        } else {
          summary.failed += 1;
          if (!summary.errorMsg) {
            summary.errorMsg = '源文件下载失败';
          }
        }
      } catch (err) {
        const msg = err instanceof Error ? err.message : String(err);
        summary.failed += 1;
        if (!summary.errorMsg) {
          summary.errorMsg = msg;
        }
      }
    }
    work.savedAssetIndices.sort((a: number, b: number) => a - b);
    work.savedToGallery = work.savedAssetIndices.length > 0;
    return summary;
  }

  async saveWorkAssetsToSystemGallery(
    context: common.UIAbilityContext,
    work: AwemeWork,
    downloadsRoot: string = ''
  ): Promise<GallerySaveSummary> {
    const allIndices: number[] = [];
    for (let i = 0; i < work.assets.length; i++) {
      allIndices.push(i);
    }
    return await this.saveSelectedWorkAssetsToSystemGallery(context, work, allIndices, downloadsRoot);
  }

  async saveCommentImagesToSystemGallery(
    context: common.UIAbilityContext,
    items: CommentImageItem[]
  ): Promise<GallerySaveSummary> {
    const summary: GallerySaveSummary = { saved: 0, failed: 0, savedAsVideo: 0, errorMsg: '' };
    const phHelper = photoAccessHelper.getPhotoAccessHelper(context);

    for (let i = 0; i < items.length; i++) {
      const item = items[i];
      if (!item.localImagePath) {
        continue;
      }
      const title = sanitizeGalleryTitle(`dy_comment_${item.key}`, `dy_comment_${i + 1}`, 32);
      try {
        const savedKind = await this.saveSingleImageToGallery(
          phHelper,
          context,
          title,
          item.localImagePath,
          item.localVideoPath,
          item.isLive
        );
        if (savedKind === 'video') {
          summary.savedAsVideo += 1;
        }
        item.savedToGallery = true;
        summary.saved += 1;
      } catch (err) {
        const msg = err instanceof Error ? err.message : String(err);
        summary.failed += 1;
        if (!summary.errorMsg) {
          summary.errorMsg = msg;
        }
      }
    }
    return summary;
  }

  deleteSandboxFiles(sandboxDir: string, localFiles: string[]): number {
    let deleted = 0;
    for (let i = 0; i < localFiles.length; i++) {
      const p = localFiles[i];
      if (!p) {
        continue;
      }
      try {
        if (fs.accessSync(p)) {
          fs.unlinkSync(p);
          deleted += 1;
        }
      } catch {
        // ignore missing/locked file
      }
    }
    if (sandboxDir) {
      const subRaw = `${sandboxDir}/实况素材`;
      try {
        if (fs.accessSync(subRaw) && fs.listFileSync(subRaw).length === 0) {
          fs.rmdirSync(subRaw);
        }
      } catch {
        // ignore
      }
      try {
        if (fs.accessSync(sandboxDir) && fs.listFileSync(sandboxDir).length === 0) {
          fs.rmdirSync(sandboxDir);
        }
      } catch {
        // ignore if sandboxDir does not exist or still contains non-empty files
      }
    }
    return deleted;
  }

  /** Magic-byte extension probe exposed for accurate UTD matching during system share. */
  detectImageExtPublic(filePath: string): string {
    return this.detectImageExtFromFile(filePath);
  }

  /**
   * Downloads a single work asset into an ephemeral directory (e.g. `cacheDir/share_tmp`)
   * without mutating `work.downloaded` or writing into permanent sandbox storage.
   */
  async downloadSingleAssetToTempDir(
    asset: MediaAssetItem,
    tempDir: string,
    prefix: string
  ): Promise<string> {
    this.ensureDir(tempDir);
    const safePrefix = sanitizeFileName(prefix || 'share', 36);
    if (asset.kind === 'video') {
      const vidPath = `${tempDir}/${safePrefix}.mp4`;
      const ok = await this.downloadUrlToFile(asset.videoUrls, vidPath, true);
      return ok ? vidPath : '';
    }
    if (asset.kind === 'live_photo') {
      return await this.downloadSingleFileLivePhoto(
        asset.imageUrls,
        asset.videoUrls,
        `${tempDir}/${safePrefix}`
      );
    }
    return await this.downloadImageToFile(asset.imageUrls, `${tempDir}/${safePrefix}`, true);
  }

  /**
   * Downloads a single comment image (static, GIF, or 60B live photo) into an ephemeral
   * directory for zero-residue system sharing.
   */
  async downloadCommentImageToTempDir(
    item: CommentImageItem,
    tempDir: string
  ): Promise<string> {
    this.ensureDir(tempDir);
    const safePrefix = sanitizeFileName(`cmt_${item.key || Date.now()}`, 36);
    if (item.isLive && item.liveVideoUrls.length > 0) {
      return await this.downloadSingleFileLivePhoto(
        item.originUrls,
        item.liveVideoUrls,
        `${tempDir}/${safePrefix}`
      );
    }
    return await this.downloadImageToFile(item.originUrls, `${tempDir}/${safePrefix}`, true);
  }

  /** Ensures a legacy separate-file live photo is merged into a single 60B Huawei Moving Photo JPEG. */
  async ensureMergedLivePhotoForShare(
    imagePath: string,
    videoPath: string,
    tempDir: string,
    prefix: string
  ): Promise<[string, boolean]> {
    if (imagePath && !videoPath) {
      return [imagePath, false];
    }
    if (imagePath && this.isMergedLivePhotoFile(imagePath)) {
      return [imagePath, false];
    }
    if (!imagePath || !videoPath) {
      return [imagePath, false];
    }
    try {
      const imgBuf = this.readFileBytes(imagePath);
      const vidBuf = this.readFileBytes(videoPath);
      if (imgBuf && vidBuf && isValidMp4Buffer(vidBuf)) {
        const prepared = await this.prepareImageBytes(imgBuf, true, true);
        if (prepared.ext === 'jpg') {
          this.ensureDir(tempDir);
          const merged = mergeHuaweiLivePhoto(prepared.data, vidBuf);
          const outPath = `${tempDir}/${sanitizeFileName(prefix || 'live', 36)}.jpg`;
          this.writeBufferToFile(merged, outPath);
          return [outPath, true];
        }
      }
    } catch {
      // fallback to still image
    }
    return [imagePath, false];
  }
}
