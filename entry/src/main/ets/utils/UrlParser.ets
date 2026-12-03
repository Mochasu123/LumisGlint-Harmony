import { rcp } from '@kit.RemoteCommunicationKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { ParsedLink } from '../model/DouyinModels';
import { asRecord, getString } from './JsonHelper';

const URL_REGEX = /https?:\/\/[^\s"'<>\]\)），。！？、]+/gi;
const SHORT_HOST_HINTS: string[] = ['v.douyin.com', 'vt.tiktok.com', 'vm.tiktok.com'];
const DESKTOP_UA =
  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';
const LOG_DOMAIN = 0x0000;
const LOG_TAG = 'DouyinUrl';
/** v.douyin.com short link -> resolved canonical URL (re-pasting the same share text is instant). */
const SHORT_URL_CACHE: Map<string, string> = new Map();

export function extractUrlsFromText(rawText: string): string[] {
  const seen = new Set<string>();
  const out: string[] = [];
  const lines = rawText.split(/\r?\n/);
  for (let i = 0; i < lines.length; i++) {
    const line = lines[i].trim();
    if (!line || line.startsWith('#')) {
      continue;
    }
    const matches = line.match(URL_REGEX);
    if (matches && matches.length > 0) {
      for (let j = 0; j < matches.length; j++) {
        let u = matches[j].trim();
        u = u.replace(/[.,;!?]+$/g, '');
        if (u && !seen.has(u)) {
          seen.add(u);
          out.push(u);
        }
      }
    } else if (/^\d{15,22}$/.test(line)) {
      const canonical = `https://www.douyin.com/video/${line}`;
      if (!seen.has(canonical)) {
        seen.add(canonical);
        out.push(canonical);
      }
    }
  }
  return out;
}

export function isShortUrl(url: string): boolean {
  const lower = url.toLowerCase();
  for (let i = 0; i < SHORT_HOST_HINTS.length; i++) {
    if (lower.indexOf(SHORT_HOST_HINTS[i]) >= 0) {
      return true;
    }
  }
  return false;
}

export function normalizeShortUrl(url: string): string {
  const trimmed = url.trim();
  if (!trimmed.endsWith('/') && trimmed.indexOf('?') < 0) {
    return `${trimmed}/`;
  }
  return trimmed;
}

function resolveRelativeLocation(baseUrl: string, location: string): string {
  const loc = location.trim();
  if (loc.startsWith('http://') || loc.startsWith('https://')) {
    return loc;
  }
  const schemeEnd = baseUrl.indexOf('://');
  if (schemeEnd < 0) {
    return loc;
  }
  const hostStart = schemeEnd + 3;
  const pathStart = baseUrl.indexOf('/', hostStart);
  const origin = pathStart >= 0 ? baseUrl.slice(0, pathStart) : baseUrl;
  if (loc.startsWith('//')) {
    const scheme = baseUrl.slice(0, schemeEnd);
    return `${scheme}:${loc}`;
  }
  if (loc.startsWith('/')) {
    return `${origin}${loc}`;
  }
  return `${origin}/${loc}`;
}

function hasResolvableId(url: string): boolean {
  const parsed = parseDouyinUrl(url, url);
  return parsed.linkType !== 'unknown' && parsed.linkType !== 'short';
}

function readLocationHeader(headersObj: Object | undefined): string {
  const headerRec = asRecord(headersObj);
  if (!headerRec) {
    return '';
  }
  const allKeys = Object.keys(headerRec);
  for (let i = 0; i < allKeys.length; i++) {
    if (allKeys[i].toLowerCase() === 'location') {
      const val = headerRec[allKeys[i]];
      if (typeof val === 'string' && val.length > 0) {
        return val;
      }
      if (Array.isArray(val) && val.length > 0 && typeof val[0] === 'string') {
        return val[0] as string;
      }
    }
  }
  return getString(headerRec, 'location') || getString(headerRec, 'Location');
}

export async function resolveShortUrl(rawUrl: string): Promise<string> {
  const cacheKey = normalizeShortUrl(rawUrl);
  const cached = SHORT_URL_CACHE.get(cacheKey);
  if (cached) {
    return cached;
  }
  const resolved = await resolveShortUrlUncached(rawUrl);
  if (hasResolvableId(resolved)) {
    if (SHORT_URL_CACHE.size > 300) {
      SHORT_URL_CACHE.clear();
    }
    SHORT_URL_CACHE.set(cacheKey, resolved);
  }
  return resolved;
}

async function resolveShortUrlUncached(rawUrl: string): Promise<string> {
  let current = normalizeShortUrl(rawUrl);
  hilog.info(LOG_DOMAIN, LOG_TAG, 'resolveShortUrl start=%{public}s', current);

  // Strategy 1: Manual redirect hops using RemoteCommunicationKit (autoRedirect: false)
  const session = rcp.createSession({
    headers: {
      'user-agent': DESKTOP_UA,
      'accept': 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
    },
    requestConfiguration: {
      transfer: {
        autoRedirect: false,
        timeout: {
          connectMs: 10000,
          transferMs: 10000,
        },
      },
    },
  });

  try {
    for (let hop = 0; hop < 6; hop++) {
      const resp = await session.get(current);
      const code = Number(resp.statusCode);
      const loc = readLocationHeader(resp.headers as Object);
      hilog.info(
        LOG_DOMAIN,
        LOG_TAG,
        'hop=%{public}d code=%{public}d loc=%{public}s',
        hop,
        code,
        loc || '-'
      );
      if (code >= 300 && code < 400 && loc) {
        current = resolveRelativeLocation(current, loc);
        if (hasResolvableId(current)) {
          hilog.info(LOG_DOMAIN, LOG_TAG, 'resolved early=%{public}s', current);
          return current;
        }
        continue;
      }
      if (resp.effectiveUrl && resp.effectiveUrl.href && hasResolvableId(resp.effectiveUrl.href)) {
        return resp.effectiveUrl.href;
      }
      const bodyStr = resp.toString();
      if (bodyStr && bodyStr.length > 0) {
        const canonicalMatch = bodyStr.match(
          /https:\/\/(?:www\.douyin\.com|www\.iesdouyin\.com\/share)\/(?:video|note|slides)\/(\d{15,22})/
        );
        if (canonicalMatch && canonicalMatch[0]) {
          return canonicalMatch[0];
        }
      }
      break;
    }
  } catch (err) {
    hilog.warn(LOG_DOMAIN, LOG_TAG, 'manual hop resolve error: %{public}s', String(err));
  } finally {
    session.close();
  }

  if (hasResolvableId(current)) {
    return current;
  }

  // Strategy 2: Auto-redirect session reading response.effectiveUrl
  const autoSession = rcp.createSession({
    headers: {
      'user-agent': DESKTOP_UA,
    },
    requestConfiguration: {
      transfer: {
        autoRedirect: true,
        maxAutoRedirects: 10,
        timeout: {
          connectMs: 10000,
          transferMs: 12000,
        },
      },
    },
  });
  try {
    const resp = await autoSession.get(current);
    const eff = resp.effectiveUrl ? resp.effectiveUrl.href : '';
    hilog.info(LOG_DOMAIN, LOG_TAG, 'autoRedirect effectiveUrl=%{public}s', eff || '-');
    if (eff) {
      return eff;
    }
  } catch (err) {
    hilog.warn(LOG_DOMAIN, LOG_TAG, 'autoRedirect error: %{public}s', String(err));
  } finally {
    autoSession.close();
  }
  return current;
}

export function parseDouyinUrl(originalUrl: string, resolvedUrl?: string): ParsedLink {
  const target = (resolvedUrl || originalUrl).trim();
  const res: ParsedLink = {
    originalUrl,
    resolvedUrl: target,
    linkType: 'unknown',
    awemeId: '',
    secUid: '',
    mixId: '',
    musicId: '',
  };

  if (isShortUrl(target) && !resolvedUrl) {
    res.linkType = 'short';
    return res;
  }

  const galleryMatch = target.match(/\/(?:note|gallery|slides)\/(\d{15,22})/);
  if (galleryMatch && galleryMatch[1]) {
    res.linkType = 'gallery';
    res.awemeId = galleryMatch[1];
    return res;
  }

  const videoMatch = target.match(/\/video\/(\d{15,22})/);
  if (videoMatch && videoMatch[1]) {
    res.linkType = 'video';
    res.awemeId = videoMatch[1];
    return res;
  }

  const modalMatch = target.match(/[?&]modal_id=(\d{15,22})/);
  if (modalMatch && modalMatch[1]) {
    res.linkType = 'video';
    res.awemeId = modalMatch[1];
    return res;
  }

  const userMatch = target.match(/\/user\/([A-Za-z0-9_-]+)/);
  if (userMatch && userMatch[1]) {
    res.linkType = 'user';
    res.secUid = userMatch[1];
    return res;
  }

  const mixMatch = target.match(/\/(?:collection|mix)\/(\d+)/);
  if (mixMatch && mixMatch[1]) {
    res.linkType = 'collection';
    res.mixId = mixMatch[1];
    return res;
  }

  const musicMatch = target.match(/\/music\/(\d+)/);
  if (musicMatch && musicMatch[1]) {
    res.linkType = 'music';
    res.musicId = musicMatch[1];
    return res;
  }

  if (/^\d{15,22}$/.test(target)) {
    res.linkType = 'video';
    res.awemeId = target;
  }

  return res;
}
