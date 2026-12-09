import { fileIo as fs, fileUri } from '@kit.CoreFileKit';
import { AwemeWork, MediaAssetItem } from '../model/DouyinModels';
import { isWatermarkedUrl, isWebpUrl } from './MediaExtractor';

/** Sentinel decode size: larger than any real image, so sourceSize is ignored and autoResize decides. */
const NO_RESIZE: ImageSourceSize = { width: 8192, height: 8192 };

/**
 * First watermark-free, non-webp (JPEG/PNG) image URL of a gallery slide.
 * Falls back to clean webp only if no JPEG exists.
 */
export function cleanImageUrl(asset: MediaAssetItem): string {
  let cleanWebpFallback = '';
  for (let i = 0; i < asset.imageUrls.length; i++) {
    const u = asset.imageUrls[i];
    if (!u || isWatermarkedUrl(u)) {
      continue;
    }
    if (!isWebpUrl(u)) {
      return u;
    }
    if (!cleanWebpFallback) {
      cleanWebpFallback = u;
    }
  }
  if (cleanWebpFallback) {
    return cleanWebpFallback;
  }
  if (asset.imageUrls.length > 0) {
    return asset.imageUrls[0];
  }
  return asset.thumbUrl;
}

/**
 * Aspect-preserving decode size whose longest side is <= maxSidePx.
 * IMPORTANT: When natural width/height is unknown, return NO_RESIZE so ArkUI's `.autoResize(true)`
 * downscales while strictly preserving the original aspect ratio (never stretches into a square!).
 */
export function fitSourceSize(width: number, height: number, maxSidePx: number): ImageSourceSize {
  if (!(width > 0) || !(height > 0)) {
    return NO_RESIZE;
  }
  const longest = Math.max(width, height);
  if (longest <= maxSidePx) {
    return { width: Math.round(width), height: Math.round(height) };
  }
  const ratio = maxSidePx / longest;
  return {
    width: Math.max(1, Math.round(width * ratio)),
    height: Math.max(1, Math.round(height * ratio)),
  };
}

/** Tiny 144px aspect-preserving decode cap for 42vp viewer filmstrip tiles. */
export function filmstripSourceSize(asset: MediaAssetItem): ImageSourceSize {
  return fitSourceSize(asset.width, asset.height, 144);
}

/** Small aspect-preserving thumbnail decode size. */
export function thumbSourceSize(asset: MediaAssetItem): ImageSourceSize {
  return fitSourceSize(asset.width, asset.height, 300);
}

/** Full-screen decode cap (keeps 4K originals from stalling the UI thread on decode). */
export function viewerSourceSize(asset: MediaAssetItem): ImageSourceSize {
  return fitSourceSize(asset.width, asset.height, 2160);
}

/**
 * Local-first gallery cover:
 * 1) Local cached cover file (`covers/<awemeId>.jpg`) — instant, offline, never expires.
 * 2) First slide's downloaded local image file (if detail loaded).
 * 3) Clean JPEG cover / slide URL (only before background cover caching completes).
 */
export function gridCoverUrl(work: AwemeWork): string {
  if (work.localCoverPath) {
    try {
      if (fs.accessSync(work.localCoverPath)) {
        return fileUri.getUriFromPath(work.localCoverPath);
      }
    } catch {
      // fall through
    }
  }
  if (work.mediaType === 'gallery' && work.assets.length > 0) {
    const first = work.assets[0];
    if (first.localImagePath) {
      return fileUri.getUriFromPath(first.localImagePath);
    }
    const clean = cleanImageUrl(first);
    if (clean) {
      return clean;
    }
  }
  return work.coverUrl;
}

/**
 * Douyin VOD URLs embed a hex expiry timestamp right before `/video/`
 * (e.g. `https://v26-web.douyinvod.com/<sig>/6b0ed07a/video/...`) or an `x-expires` query param.
 * Detect expired links ahead of time so the viewer refreshes fresh URLs instead of hitting 403.
 */
export function isDouyinVideoUrlExpired(url: string): boolean {
  if (!url || !url.startsWith('http')) {
    return false;
  }
  const nowSec = Math.floor(Date.now() / 1000);
  const hexMatch = url.match(/\/([0-9a-fA-F]{8})\/video\//);
  if (hexMatch && hexMatch[1]) {
    const ts = parseInt(hexMatch[1], 16);
    if (ts > 1600000000 && ts < 2500000000) {
      return nowSec >= ts - 60;
    }
  }
  const expMatch = url.match(/[?&]x-expires=(\d{9,11})/);
  if (expMatch && expMatch[1]) {
    const ts = parseInt(expMatch[1], 10);
    if (ts > 1600000000 && ts < 2500000000) {
      return nowSec >= ts - 60;
    }
  }
  return false;
}

export function formatMediaTime(ms: number): string {
  const totalSec = Math.max(0, Math.floor(ms / 1000));
  const mins = Math.floor(totalSec / 60);
  const secs = totalSec % 60;
  const mStr = mins < 10 ? `0${mins}` : `${mins}`;
  const sStr = secs < 10 ? `0${secs}` : `${secs}`;
  return `${mStr}:${sStr}`;
}
