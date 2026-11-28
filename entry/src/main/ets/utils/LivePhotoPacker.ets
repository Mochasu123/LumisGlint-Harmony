export class LivePhotoSplit {
  imageData: ArrayBuffer = new ArrayBuffer(0);
  videoData: ArrayBuffer = new ArrayBuffer(0);
}

const HUAWEI_TAG_LEN = 20;
const HUAWEI_TRAILER_LEN = 60;

function encodeAsciiPadded20(text: string): Uint8Array {
  const out = new Uint8Array(HUAWEI_TAG_LEN);
  out.fill(0x20); // ASCII space padding
  const maxCopy = Math.min(text.length, HUAWEI_TAG_LEN);
  for (let i = 0; i < maxCopy; i++) {
    out[i] = text.charCodeAt(i) & 0x7F;
  }
  return out;
}

function decodeAscii(bytes: Uint8Array, start: number, end: number): string {
  let s = '';
  for (let i = start; i < end; i++) {
    s += String.fromCharCode(bytes[i]);
  }
  return s;
}

function readUint32BE(bytes: Uint8Array, offset: number): number {
  const b0 = bytes[offset];
  const b1 = bytes[offset + 1];
  const b2 = bytes[offset + 2];
  const b3 = bytes[offset + 3];
  return (((b0 << 24) >>> 0) + (b1 << 16) + (b2 << 8) + b3);
}

function readUint64BE(bytes: Uint8Array, offset: number): number {
  const hi = readUint32BE(bytes, offset);
  const lo = readUint32BE(bytes, offset + 4);
  return hi * 4294967296 + lo;
}

function readMp4DurationMs(videoBytes: Uint8Array): number {
  const n = videoBytes.length;
  let pos = 0;
  let moovStart = -1;
  let moovEnd = -1;

  while (pos + 8 <= n) {
    let boxSize = readUint32BE(videoBytes, pos);
    const boxType = decodeAscii(videoBytes, pos + 4, pos + 8);
    let headerLen = 8;
    if (boxSize === 1) {
      if (pos + 16 > n) {
        return 0;
      }
      boxSize = readUint64BE(videoBytes, pos + 8);
      headerLen = 16;
    } else if (boxSize === 0) {
      boxSize = n - pos;
    }
    if (boxSize < headerLen || pos + boxSize > n) {
      return 0;
    }
    if (boxType === 'moov') {
      moovStart = pos + headerLen;
      moovEnd = pos + boxSize;
      break;
    }
    pos += boxSize;
  }

  if (moovStart < 0 || moovEnd <= moovStart) {
    return 0;
  }

  let mpos = moovStart;
  while (mpos + 8 <= moovEnd) {
    let boxSize = readUint32BE(videoBytes, mpos);
    const boxType = decodeAscii(videoBytes, mpos + 4, mpos + 8);
    let headerLen = 8;
    if (boxSize === 1) {
      if (mpos + 16 > moovEnd) {
        return 0;
      }
      boxSize = readUint64BE(videoBytes, mpos + 8);
      headerLen = 16;
    } else if (boxSize === 0) {
      boxSize = moovEnd - mpos;
    }
    if (boxSize < headerLen || mpos + boxSize > moovEnd) {
      return 0;
    }
    if (boxType === 'mvhd') {
      const payloadStart = mpos + headerLen;
      if (payloadStart + 20 > mpos + boxSize) {
        return 0;
      }
      const version = videoBytes[payloadStart];
      let timescale = 0;
      let duration = 0;
      if (version === 0) {
        timescale = readUint32BE(videoBytes, payloadStart + 12);
        duration = readUint32BE(videoBytes, payloadStart + 16);
      } else if (version === 1) {
        if (payloadStart + 32 > mpos + boxSize) {
          return 0;
        }
        timescale = readUint32BE(videoBytes, payloadStart + 20);
        duration = readUint64BE(videoBytes, payloadStart + 24);
      }
      if (timescale <= 0 || duration <= 0) {
        return 0;
      }
      return Math.round((duration * 1000.0) / timescale);
    }
    mpos += boxSize;
  }
  return 0;
}

function buildHuaweiTrailer(videoSize: number, durationMs: number): Uint8Array {
  const trailer = new Uint8Array(HUAWEI_TRAILER_LEN);
  const block1 = encodeAsciiPadded20('v6_f0');
  const block2 = encodeAsciiPadded20(`0:${Math.max(0, Math.round(durationMs))}`);
  const block3 = encodeAsciiPadded20(`LIVE_${Math.max(0, videoSize + HUAWEI_TAG_LEN)}`);
  trailer.set(block1, 0);
  trailer.set(block2, 20);
  trailer.set(block3, 40);
  return trailer;
}

export function isValidMp4Buffer(buf: ArrayBuffer): boolean {
  const bytes = new Uint8Array(buf);
  if (bytes.length < 32) {
    return false;
  }
  const boxType = decodeAscii(bytes, 4, 8);
  if (boxType === 'ftyp') {
    return true;
  }
  return decodeAscii(bytes, 0, 12).indexOf('ftyp') >= 0;
}

export function readMp4DurationMsFromBuffer(buf: ArrayBuffer): number {
  return readMp4DurationMs(new Uint8Array(buf));
}

export function isHuaweiLivePhotoBuffer(tailBuf: ArrayBuffer): boolean {
  const bytes = new Uint8Array(tailBuf);
  if (bytes.length < HUAWEI_TAG_LEN) {
    return false;
  }
  const footer = decodeAscii(bytes, bytes.length - HUAWEI_TAG_LEN, bytes.length);
  if (!footer.startsWith('LIVE_')) {
    return false;
  }
  const rest = footer.slice(5).trim();
  return /^\d+$/.test(rest);
}

export function mergeHuaweiLivePhoto(jpegBuf: ArrayBuffer, mp4Buf: ArrayBuffer): ArrayBuffer {
  const imgBytes = new Uint8Array(jpegBuf);
  const vidBytes = new Uint8Array(mp4Buf);
  if (imgBytes.length === 0 || vidBytes.length === 0) {
    return jpegBuf;
  }
  const durMs = readMp4DurationMs(vidBytes);
  const trailer = buildHuaweiTrailer(vidBytes.length, durMs);
  const out = new Uint8Array(imgBytes.length + vidBytes.length + trailer.length);
  out.set(imgBytes, 0);
  out.set(vidBytes, imgBytes.length);
  out.set(trailer, imgBytes.length + vidBytes.length);
  return out.buffer;
}

export function splitHuaweiLivePhoto(mergedBuf: ArrayBuffer): LivePhotoSplit | null {
  const bytes = new Uint8Array(mergedBuf);
  const n = bytes.length;
  if (n < HUAWEI_TAG_LEN) {
    return null;
  }
  const footer = decodeAscii(bytes, n - HUAWEI_TAG_LEN, n);
  if (!footer.startsWith('LIVE_')) {
    return null;
  }
  const digits = footer.slice(5).trim();
  if (!/^\d+$/.test(digits)) {
    return null;
  }
  const liveVal = Number(digits);
  if (!(liveVal > 0)) {
    return null;
  }

  let start = -1;
  let end = -1;
  if (n >= HUAWEI_TRAILER_LEN) {
    const vTag = decodeAscii(bytes, n - 60, n - 40).trim();
    if (/^v\d+_f\d+$/.test(vTag) && liveVal > 20) {
      start = n - 40 - liveVal;
      end = n - 60;
    }
  }
  if (start < 0 && n >= 40) {
    const midTag = decodeAscii(bytes, n - 40, n - 20);
    if (midTag.indexOf(':') >= 0) {
      start = n - 40 - liveVal;
      end = n - 40;
    }
  }
  if (start < 0) {
    start = n - 20 - liveVal;
    end = n - 20;
  }

  if (start <= 0 || end <= start || end > n) {
    return null;
  }
  const split = new LivePhotoSplit();
  split.imageData = mergedBuf.slice(0, start);
  split.videoData = mergedBuf.slice(start, end);
  return split;
}
