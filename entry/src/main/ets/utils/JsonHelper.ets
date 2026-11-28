export function parseJsonObject(raw: string): Record<string, Object> | null {
  try {
    const trimmed = raw.trim();
    if (!trimmed) {
      return null;
    }
    const parsed: Object = JSON.parse(trimmed) as Object;
    return asRecord(parsed);
  } catch {
    return null;
  }
}

export function asRecord(val: Object | undefined | null): Record<string, Object> | null {
  if (val === null || val === undefined) {
    return null;
  }
  if (typeof val === 'object' && !Array.isArray(val)) {
    return val as Record<string, Object>;
  }
  return null;
}

export function asArray(val: Object | undefined | null): Object[] {
  if (Array.isArray(val)) {
    return val as Object[];
  }
  return [];
}

export function getField(obj: Record<string, Object> | null, key: string): Object | undefined {
  if (!obj) {
    return undefined;
  }
  return obj[key];
}

export function getNestedRecord(
  obj: Record<string, Object> | null,
  key: string
): Record<string, Object> | null {
  return asRecord(getField(obj, key));
}

export function getNestedArray(obj: Record<string, Object> | null, key: string): Object[] {
  return asArray(getField(obj, key));
}

export function getString(obj: Record<string, Object> | null, key: string, fallback: string = ''): string {
  const val = getField(obj, key);
  if (typeof val === 'string') {
    return val;
  }
  if (typeof val === 'number' || typeof val === 'boolean') {
    return String(val);
  }
  return fallback;
}

export function getNumber(obj: Record<string, Object> | null, key: string, fallback: number = 0): number {
  const val = getField(obj, key);
  if (typeof val === 'number') {
    return Number.isFinite(val) ? val : fallback;
  }
  if (typeof val === 'string') {
    const parsed = Number(val);
    return Number.isFinite(parsed) ? parsed : fallback;
  }
  return fallback;
}

export function getBool(obj: Record<string, Object> | null, key: string, fallback: boolean = false): boolean {
  const val = getField(obj, key);
  if (typeof val === 'boolean') {
    return val;
  }
  if (typeof val === 'number') {
    return val !== 0;
  }
  if (typeof val === 'string') {
    const lower = val.trim().toLowerCase();
    if (lower === 'true' || lower === '1') {
      return true;
    }
    if (lower === 'false' || lower === '0') {
      return false;
    }
  }
  return fallback;
}

export function getStringList(obj: Record<string, Object> | null, key: string): string[] {
  const arr = getNestedArray(obj, key);
  const out: string[] = [];
  for (let i = 0; i < arr.length; i++) {
    const item = arr[i];
    if (typeof item === 'string' && item.length > 0) {
      out.push(item);
    }
  }
  return out;
}

export function extractUrlList(source: Record<string, Object> | null): string[] {
  if (!source) {
    return [];
  }
  const direct = getStringList(source, 'url_list');
  if (direct.length > 0) {
    return direct;
  }
  return getStringList(source, 'urlList');
}

export function formatTimestamp(tsSeconds: number): string {
  if (!tsSeconds || tsSeconds <= 0) {
    return '未知时间';
  }
  const ms = tsSeconds > 1000000000000 ? tsSeconds : tsSeconds * 1000;
  const d = new Date(ms);
  const yyyy = d.getFullYear();
  const mm = String(d.getMonth() + 1).padStart(2, '0');
  const dd = String(d.getDate()).padStart(2, '0');
  const hh = String(d.getHours()).padStart(2, '0');
  const mi = String(d.getMinutes()).padStart(2, '0');
  return `${yyyy}-${mm}-${dd} ${hh}:${mi}`;
}

export function formatDurationMs(durationMs: number): string {
  if (!durationMs || durationMs <= 0) {
    return '00:00';
  }
  const totalSec = Math.max(1, Math.round(durationMs / 1000));
  const mins = Math.floor(totalSec / 60);
  const secs = totalSec % 60;
  return `${String(mins).padStart(2, '0')}:${String(secs).padStart(2, '0')}`;
}

export function formatCompactCount(count: number): string {
  if (!count || count <= 0) {
    return '0';
  }
  if (count >= 10000) {
    return `${(count / 10000).toFixed(1)}w`;
  }
  return String(count);
}

export function sanitizeFileName(name: string, maxLen: number = 48): string {
  const cleaned = name
    .replace(/[\uD800-\uDFFF\uFE00-\uFE0F\u200B-\u200D]/g, '')
    .replace(/[\\/:*?"<>|\x00-\x1F\r\n\t]+/g, ' ')
    .replace(/\s+/g, ' ')
    .replace(/^\.+|\.+$/g, '')
    .trim();
  if (!cleaned) {
    return 'douyin_media';
  }
  return cleaned.length > maxLen ? cleaned.slice(0, maxLen).replace(/\.+$/g, '').trim() : cleaned;
}

export function sanitizeGalleryTitle(
  name: string,
  fallback: string = 'shiguangying',
  maxLen: number = 32
): string {
  const cleaned = name
    .replace(/[\uD800-\uDFFF\uFE00-\uFE0F\u200B-\u200D]/g, '')
    .replace(/[^\u4E00-\u9FFFA-Za-z0-9_-]+/g, '_')
    .replace(/_+/g, '_')
    .replace(/^[_-]+|[_-]+$/g, '');
  if (cleaned.length > 0) {
    const capped = cleaned.length > maxLen ? cleaned.slice(0, maxLen).replace(/[_-]+$/g, '') : cleaned;
    if (capped.length > 0) {
      return capped;
    }
  }
  const fb = fallback.replace(/[^A-Za-z0-9_-]+/g, '_').replace(/^[_-]+|[_-]+$/g, '');
  return fb.length > 0 ? fb.slice(0, maxLen) : 'shiguangying';
}
