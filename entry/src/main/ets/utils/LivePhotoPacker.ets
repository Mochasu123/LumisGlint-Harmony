export class LivePhotoSplit {
  imageData: ArrayBuffer = new ArrayBuffer(0);
  videoData: ArrayBuffer = new ArrayBuffer(0);
}

export class Mp4DurationInfo {
  containerMs: number = 0;
  videoMs: number = 0;
  audioMs: number = 0;
  maxMs: number = 0;
}

class Mp4BoxSlice {
  type: string = '';
  boxStart: number = 0;
  payloadStart: number = 0;
  boxEnd: number = 0;
}

class UintPair {
  a: number = 0;
  b: number = 0;
}

class StscRun {
  firstChunk: number = 0;
  samplesPerChunk: number = 0;
  sampleDescIndex: number = 0;
}

class StblTrimResult {
  payload: Uint8Array = new Uint8Array(0);
  keptSamples: number = 0;
  effMediaUnits: number = 0;
  changed: boolean = false;
  failed: boolean = false;
}

class TrackTrimResult {
  payload: Uint8Array = new Uint8Array(0);
  tkhdDuration: number = 0;
  changed: boolean = false;
  failed: boolean = false;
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

function readInt32BE(bytes: Uint8Array, offset: number): number {
  return (readUint32BE(bytes, offset) | 0);
}

function readUint64BE(bytes: Uint8Array, offset: number): number {
  const hi = readUint32BE(bytes, offset);
  const lo = readUint32BE(bytes, offset + 4);
  return hi * 4294967296 + lo;
}

function readInt64BE(bytes: Uint8Array, offset: number): number {
  const hi = readInt32BE(bytes, offset);
  const lo = readUint32BE(bytes, offset + 4);
  return hi * 4294967296 + lo;
}

function writeUint32BE(bytes: Uint8Array, offset: number, value: number): void {
  const v = (value < 0 ? 0 : Math.floor(value)) >>> 0;
  bytes[offset] = (v >>> 24) & 0xFF;
  bytes[offset + 1] = (v >>> 16) & 0xFF;
  bytes[offset + 2] = (v >>> 8) & 0xFF;
  bytes[offset + 3] = v & 0xFF;
}

function writeInt32BE(bytes: Uint8Array, offset: number, value: number): void {
  const v = (value | 0) >>> 0;
  bytes[offset] = (v >>> 24) & 0xFF;
  bytes[offset + 1] = (v >>> 16) & 0xFF;
  bytes[offset + 2] = (v >>> 8) & 0xFF;
  bytes[offset + 3] = v & 0xFF;
}

function writeUint64BE(bytes: Uint8Array, offset: number, value: number): void {
  const safeVal = value < 0 ? 0 : Math.floor(value);
  const hi = Math.floor(safeVal / 4294967296);
  const lo = safeVal - hi * 4294967296;
  writeUint32BE(bytes, offset, hi);
  writeUint32BE(bytes, offset + 4, lo);
}

function parseChildBoxes(bytes: Uint8Array, start: number, end: number): Mp4BoxSlice[] {
  const out: Mp4BoxSlice[] = [];
  let pos = start;
  while (pos + 8 <= end) {
    let boxSize = readUint32BE(bytes, pos);
    const boxType = decodeAscii(bytes, pos + 4, pos + 8);
    let headerLen = 8;
    if (boxSize === 1) {
      if (pos + 16 > end) {
        break;
      }
      boxSize = readUint64BE(bytes, pos + 8);
      headerLen = 16;
    } else if (boxSize === 0) {
      boxSize = end - pos;
    }
    if (boxSize < headerLen || pos + boxSize > end) {
      break;
    }
    const slice = new Mp4BoxSlice();
    slice.type = boxType;
    slice.boxStart = pos;
    slice.payloadStart = pos + headerLen;
    slice.boxEnd = pos + boxSize;
    out.push(slice);
    pos += boxSize;
  }
  return out;
}

function makeMp4Box(boxType: string, payload: Uint8Array): Uint8Array {
  const out = new Uint8Array(payload.length + 8);
  writeUint32BE(out, 0, out.length);
  for (let i = 0; i < 4; i++) {
    out[4 + i] = i < boxType.length ? (boxType.charCodeAt(i) & 0x7F) : 0x20;
  }
  out.set(payload, 8);
  return out;
}

function concatUint8Arrays(parts: Uint8Array[]): Uint8Array {
  let total = 0;
  for (let i = 0; i < parts.length; i++) {
    total += parts[i].length;
  }
  const out = new Uint8Array(total);
  let offset = 0;
  for (let i = 0; i < parts.length; i++) {
    out.set(parts[i], offset);
    offset += parts[i].length;
  }
  return out;
}

function readMvhdTimescaleAndDuration(bytes: Uint8Array, payloadStart: number, boxEnd: number): UintPair {
  const pair = new UintPair();
  if (payloadStart + 20 > boxEnd) {
    return pair;
  }
  const version = bytes[payloadStart];
  if (version === 0) {
    pair.a = readUint32BE(bytes, payloadStart + 12);
    pair.b = readUint32BE(bytes, payloadStart + 16);
  } else if (version === 1) {
    if (payloadStart + 32 > boxEnd) {
      return pair;
    }
    pair.a = readUint32BE(bytes, payloadStart + 20);
    pair.b = readUint64BE(bytes, payloadStart + 24);
  }
  return pair;
}

function readTkhdDuration(bytes: Uint8Array, payloadStart: number, boxEnd: number): number {
  if (payloadStart + 24 > boxEnd) {
    return 0;
  }
  const version = bytes[payloadStart];
  if (version === 0) {
    return readUint32BE(bytes, payloadStart + 20);
  }
  if (version === 1 && payloadStart + 36 <= boxEnd) {
    return readUint64BE(bytes, payloadStart + 28);
  }
  return 0;
}

class ElstInfo {
  entryCount: number = 0;
  emptyMvhdUnits: number = 0;
  mediaTime: number = 0;
  mediaSegMvhdUnits: number = 0;
  supported: boolean = true;
}

function parseElstInfo(bytes: Uint8Array, payloadStart: number, boxEnd: number): ElstInfo {
  const info = new ElstInfo();
  if (payloadStart + 8 > boxEnd) {
    info.supported = false;
    return info;
  }
  const version = bytes[payloadStart];
  const entryCount = readUint32BE(bytes, payloadStart + 4);
  info.entryCount = entryCount;
  const entryLen = version === 1 ? 20 : 12;
  if (payloadStart + 8 + entryCount * entryLen > boxEnd) {
    info.supported = false;
    return info;
  }
  if (entryCount === 0) {
    return info;
  }
  if (entryCount === 1) {
    const segDur = version === 1
      ? readUint64BE(bytes, payloadStart + 8)
      : readUint32BE(bytes, payloadStart + 8);
    const mediaTime = version === 1
      ? readInt64BE(bytes, payloadStart + 16)
      : readInt32BE(bytes, payloadStart + 12);
    if (mediaTime >= 0) {
      info.mediaTime = mediaTime;
      info.mediaSegMvhdUnits = segDur;
    } else {
      info.supported = false;
    }
    return info;
  }
  if (entryCount === 2) {
    const seg0 = version === 1
      ? readUint64BE(bytes, payloadStart + 8)
      : readUint32BE(bytes, payloadStart + 8);
    const mt0 = version === 1
      ? readInt64BE(bytes, payloadStart + 16)
      : readInt32BE(bytes, payloadStart + 12);
    const off1 = payloadStart + 8 + entryLen;
    const seg1 = version === 1
      ? readUint64BE(bytes, off1)
      : readUint32BE(bytes, off1);
    const mt1 = version === 1
      ? readInt64BE(bytes, off1 + 8)
      : readInt32BE(bytes, off1 + 4);
    if (mt0 === -1 && mt1 >= 0) {
      info.emptyMvhdUnits = seg0;
      info.mediaTime = mt1;
      info.mediaSegMvhdUnits = seg1;
      return info;
    }
  }
  info.supported = false;
  return info;
}

function readSttsTotalDuration(bytes: Uint8Array, payloadStart: number, boxEnd: number): number {
  if (payloadStart + 8 > boxEnd) {
    return 0;
  }
  const count = readUint32BE(bytes, payloadStart + 4);
  let total = 0;
  for (let i = 0; i < count; i++) {
    const off = payloadStart + 8 + i * 8;
    if (off + 8 > boxEnd) {
      break;
    }
    const sampleCnt = readUint32BE(bytes, off);
    const sampleDelta = readUint32BE(bytes, off + 4);
    total += sampleCnt * sampleDelta;
  }
  return total;
}

function readMp4DurationInfoFromBytes(bytes: Uint8Array): Mp4DurationInfo {
  const info = new Mp4DurationInfo();
  const top = parseChildBoxes(bytes, 0, bytes.length);
  let moov: Mp4BoxSlice | null = null;
  for (let i = 0; i < top.length; i++) {
    if (top[i].type === 'moov') {
      moov = top[i];
      break;
    }
  }
  if (!moov) {
    return info;
  }

  const moovChildren = parseChildBoxes(bytes, moov.payloadStart, moov.boxEnd);
  let mvhdTimescale = 0;
  for (let i = 0; i < moovChildren.length; i++) {
    if (moovChildren[i].type === 'mvhd') {
      const mvhd = readMvhdTimescaleAndDuration(
        bytes,
        moovChildren[i].payloadStart,
        moovChildren[i].boxEnd
      );
      mvhdTimescale = mvhd.a;
      if (mvhd.a > 0 && mvhd.b > 0) {
        info.containerMs = Math.round((mvhd.b * 1000.0) / mvhd.a);
        info.maxMs = Math.max(info.maxMs, info.containerMs);
      }
      break;
    }
  }

  for (let i = 0; i < moovChildren.length; i++) {
    if (moovChildren[i].type !== 'trak') {
      continue;
    }
    const trakChildren = parseChildBoxes(bytes, moovChildren[i].payloadStart, moovChildren[i].boxEnd);
    let tkhdMs = 0;
    let mdhdTimescale = 0;
    let mdhdMs = 0;
    let sttsUnits = 0;
    let handlerType = '';
    let elst = new ElstInfo();

    for (let j = 0; j < trakChildren.length; j++) {
      const child = trakChildren[j];
      if (child.type === 'tkhd' && mvhdTimescale > 0) {
        const tkDur = readTkhdDuration(bytes, child.payloadStart, child.boxEnd);
        if (tkDur > 0) {
          tkhdMs = Math.round((tkDur * 1000.0) / mvhdTimescale);
        }
      } else if (child.type === 'edts') {
        const edtsChildren = parseChildBoxes(bytes, child.payloadStart, child.boxEnd);
        for (let k = 0; k < edtsChildren.length; k++) {
          if (edtsChildren[k].type === 'elst') {
            elst = parseElstInfo(bytes, edtsChildren[k].payloadStart, edtsChildren[k].boxEnd);
          }
        }
      } else if (child.type === 'mdia') {
        const mdiaChildren = parseChildBoxes(bytes, child.payloadStart, child.boxEnd);
        for (let k = 0; k < mdiaChildren.length; k++) {
          const mc = mdiaChildren[k];
          if (mc.type === 'mdhd') {
            const md = readMvhdTimescaleAndDuration(bytes, mc.payloadStart, mc.boxEnd);
            mdhdTimescale = md.a;
            if (md.a > 0 && md.b > 0) {
              mdhdMs = Math.round((md.b * 1000.0) / md.a);
            }
          } else if (mc.type === 'hdlr' && mc.payloadStart + 12 <= mc.boxEnd) {
            handlerType = decodeAscii(bytes, mc.payloadStart + 8, mc.payloadStart + 12);
          } else if (mc.type === 'minf') {
            const minfChildren = parseChildBoxes(bytes, mc.payloadStart, mc.boxEnd);
            for (let m = 0; m < minfChildren.length; m++) {
              if (minfChildren[m].type === 'stbl') {
                const stblChildren = parseChildBoxes(
                  bytes,
                  minfChildren[m].payloadStart,
                  minfChildren[m].boxEnd
                );
                for (let s = 0; s < stblChildren.length; s++) {
                  if (stblChildren[s].type === 'stts') {
                    sttsUnits = readSttsTotalDuration(
                      bytes,
                      stblChildren[s].payloadStart,
                      stblChildren[s].boxEnd
                    );
                  }
                }
              }
            }
          }
        }
      }
    }

    let sttsMs = 0;
    if (mdhdTimescale > 0 && sttsUnits > 0) {
      const effectiveUnits = elst.supported && elst.mediaTime > 0 && sttsUnits > elst.mediaTime
        ? (sttsUnits - elst.mediaTime)
        : sttsUnits;
      const emptyMs = (elst.supported && elst.emptyMvhdUnits > 0 && mvhdTimescale > 0)
        ? Math.round((elst.emptyMvhdUnits * 1000.0) / mvhdTimescale)
        : 0;
      sttsMs = Math.round((effectiveUnits * 1000.0) / mdhdTimescale) + emptyMs;
    }

    const trackMs = Math.max(tkhdMs, mdhdMs, sttsMs);
    if (handlerType === 'vide') {
      info.videoMs = Math.max(info.videoMs, trackMs);
    } else if (handlerType === 'soun') {
      info.audioMs = Math.max(info.audioMs, trackMs);
    }
    info.maxMs = Math.max(info.maxMs, trackMs);
  }
  return info;
}

export function readMp4DurationInfo(buf: ArrayBuffer): Mp4DurationInfo {
  return readMp4DurationInfoFromBytes(new Uint8Array(buf));
}

function readMp4DurationMs(videoBytes: Uint8Array): number {
  const info = readMp4DurationInfoFromBytes(videoBytes);
  return info.containerMs > 0 ? info.containerMs : info.maxMs;
}

function trimStblBox(
  bytes: Uint8Array,
  stblSlice: Mp4BoxSlice,
  maxMediaUnits: number,
  elstMediaTime: number
): StblTrimResult {
  const res = new StblTrimResult();
  const children = parseChildBoxes(bytes, stblSlice.payloadStart, stblSlice.boxEnd);

  let sttsSlice: Mp4BoxSlice | null = null;
  let cttsSlice: Mp4BoxSlice | null = null;
  let stscSlice: Mp4BoxSlice | null = null;
  let numChunks = 0;
  for (let i = 0; i < children.length; i++) {
    const c = children[i];
    if (c.type === 'stts') {
      sttsSlice = c;
    } else if (c.type === 'ctts') {
      cttsSlice = c;
    } else if (c.type === 'stsc') {
      stscSlice = c;
    } else if ((c.type === 'stco' || c.type === 'co64') && c.payloadStart + 8 <= c.boxEnd) {
      numChunks = readUint32BE(bytes, c.payloadStart + 4);
    }
  }
  if (!sttsSlice || sttsSlice.payloadStart + 8 > sttsSlice.boxEnd) {
    res.payload = bytes.slice(stblSlice.payloadStart, stblSlice.boxEnd);
    return res;
  }

  const sttsCount = readUint32BE(bytes, sttsSlice.payloadStart + 4);
  const sttsEntries: UintPair[] = [];
  let totalSamples = 0;
  let totalDts = 0;
  for (let i = 0; i < sttsCount; i++) {
    const off = sttsSlice.payloadStart + 8 + i * 8;
    if (off + 8 > sttsSlice.boxEnd) {
      break;
    }
    const p = new UintPair();
    p.a = readUint32BE(bytes, off);
    p.b = readUint32BE(bytes, off + 4);
    sttsEntries.push(p);
    totalSamples += p.a;
    totalDts += p.a * p.b;
  }

  const cttsEntries: UintPair[] = [];
  let cttsVer = 0;
  if (cttsSlice && cttsSlice.payloadStart + 8 <= cttsSlice.boxEnd) {
    cttsVer = bytes[cttsSlice.payloadStart];
    const cttsCount = readUint32BE(bytes, cttsSlice.payloadStart + 4);
    for (let i = 0; i < cttsCount; i++) {
      const off = cttsSlice.payloadStart + 8 + i * 8;
      if (off + 8 > cttsSlice.boxEnd) {
        break;
      }
      const p = new UintPair();
      p.a = readUint32BE(bytes, off);
      p.b = cttsVer === 1 ? readInt32BE(bytes, off + 4) : readUint32BE(bytes, off + 4);
      cttsEntries.push(p);
    }
  }

  let sttsIdx = 0;
  let sttsLeft = sttsEntries.length > 0 ? sttsEntries[0].a : 0;
  let cttsIdx = 0;
  let cttsLeft = cttsEntries.length > 0 ? cttsEntries[0].a : 0;
  let dts = 0;
  let keep = totalSamples;
  let maxEndUnits = 0;

  for (let sampleIdx = 0; sampleIdx < totalSamples; sampleIdx++) {
    while (sttsIdx < sttsEntries.length && sttsLeft <= 0) {
      sttsIdx += 1;
      sttsLeft = sttsIdx < sttsEntries.length ? sttsEntries[sttsIdx].a : 0;
    }
    if (sttsIdx >= sttsEntries.length) {
      keep = sampleIdx;
      break;
    }
    const delta = sttsEntries[sttsIdx].b;
    sttsLeft -= 1;

    let cttsOffset = 0;
    while (cttsIdx < cttsEntries.length && cttsLeft <= 0) {
      cttsIdx += 1;
      cttsLeft = cttsIdx < cttsEntries.length ? cttsEntries[cttsIdx].a : 0;
    }
    if (cttsIdx < cttsEntries.length) {
      cttsOffset = cttsEntries[cttsIdx].b;
      cttsLeft -= 1;
    }

    const dtsEnd = dts + delta - elstMediaTime;
    const ptsEnd = dts + cttsOffset + delta - elstMediaTime;
    if (dtsEnd > maxMediaUnits || ptsEnd > maxMediaUnits) {
      keep = sampleIdx;
      break;
    }
    dts += delta;
    if (ptsEnd > maxEndUnits) {
      maxEndUnits = ptsEnd;
    }
  }

  const rawEffUnits = totalDts > elstMediaTime ? (totalDts - elstMediaTime) : totalDts;
  if (keep === totalSamples && rawEffUnits <= maxMediaUnits) {
    res.payload = bytes.slice(stblSlice.payloadStart, stblSlice.boxEnd);
    res.keptSamples = totalSamples;
    res.effMediaUnits = Math.max(1, rawEffUnits);
    res.changed = false;
    return res;
  }

  if (keep <= 0) {
    res.failed = true;
    return res;
  }

  // Rebuild stsc & determine keepChunks
  let keepChunks = numChunks;
  let newStscPayload: Uint8Array | null = null;
  if (stscSlice && stscSlice.payloadStart + 8 <= stscSlice.boxEnd && numChunks > 0) {
    const runCount = readUint32BE(bytes, stscSlice.payloadStart + 4);
    const runs: StscRun[] = [];
    for (let i = 0; i < runCount; i++) {
      const off = stscSlice.payloadStart + 8 + i * 12;
      if (off + 12 > stscSlice.boxEnd) {
        break;
      }
      const r = new StscRun();
      r.firstChunk = readUint32BE(bytes, off);
      r.samplesPerChunk = readUint32BE(bytes, off + 4);
      r.sampleDescIndex = readUint32BE(bytes, off + 8);
      runs.push(r);
    }

    const outRuns: StscRun[] = [];
    let rem = keep;
    let lastChunk = 0;
    for (let i = 0; i < runs.length; i++) {
      const r = runs[i];
      if (r.samplesPerChunk <= 0 || r.firstChunk <= 0) {
        res.failed = true;
        return res;
      }
      const nextFc = i + 1 < runs.length ? runs[i + 1].firstChunk : (numChunks + 1);
      if (nextFc <= r.firstChunk) {
        continue;
      }
      const runChunks = nextFc - r.firstChunk;
      const runSamples = runChunks * r.samplesPerChunk;
      if (rem >= runSamples) {
        outRuns.push(r);
        rem -= runSamples;
        lastChunk = nextFc - 1;
        if (rem === 0) {
          break;
        }
      } else {
        const fullChunks = Math.floor(rem / r.samplesPerChunk);
        const partialSamples = rem % r.samplesPerChunk;
        if (fullChunks > 0) {
          outRuns.push(r);
          lastChunk = r.firstChunk + fullChunks - 1;
        }
        if (partialSamples > 0) {
          const tailRun = new StscRun();
          tailRun.firstChunk = r.firstChunk + fullChunks;
          tailRun.samplesPerChunk = partialSamples;
          tailRun.sampleDescIndex = r.sampleDescIndex;
          outRuns.push(tailRun);
          lastChunk = tailRun.firstChunk;
        }
        rem = 0;
        break;
      }
    }
    if (lastChunk <= 0 || lastChunk > numChunks || outRuns.length === 0) {
      res.failed = true;
      return res;
    }
    keepChunks = lastChunk;
    const stscBuf = new Uint8Array(8 + outRuns.length * 12);
    stscBuf.set(bytes.subarray(stscSlice.payloadStart, stscSlice.payloadStart + 4), 0);
    writeUint32BE(stscBuf, 4, outRuns.length);
    for (let i = 0; i < outRuns.length; i++) {
      const off = 8 + i * 12;
      writeUint32BE(stscBuf, off, outRuns[i].firstChunk);
      writeUint32BE(stscBuf, off + 4, outRuns[i].samplesPerChunk);
      writeUint32BE(stscBuf, off + 8, outRuns[i].sampleDescIndex);
    }
    newStscPayload = stscBuf;
  }

  const outBoxes: Uint8Array[] = [];
  for (let i = 0; i < children.length; i++) {
    const c = children[i];
    if (c.type === 'stts') {
      let rem = keep;
      const keptEntries: UintPair[] = [];
      for (let j = 0; j < sttsEntries.length && rem > 0; j++) {
        const take = Math.min(sttsEntries[j].a, rem);
        if (take > 0) {
          const p = new UintPair();
          p.a = take;
          p.b = sttsEntries[j].b;
          keptEntries.push(p);
          rem -= take;
        }
      }
      const buf = new Uint8Array(8 + keptEntries.length * 8);
      buf.set(bytes.subarray(c.payloadStart, c.payloadStart + 4), 0);
      writeUint32BE(buf, 4, keptEntries.length);
      for (let j = 0; j < keptEntries.length; j++) {
        writeUint32BE(buf, 8 + j * 8, keptEntries[j].a);
        writeUint32BE(buf, 12 + j * 8, keptEntries[j].b);
      }
      outBoxes.push(makeMp4Box('stts', buf));
    } else if (c.type === 'ctts' && c.payloadStart + 8 <= c.boxEnd) {
      let rem = keep;
      const keptEntries: UintPair[] = [];
      for (let j = 0; j < cttsEntries.length && rem > 0; j++) {
        const take = Math.min(cttsEntries[j].a, rem);
        if (take > 0) {
          const p = new UintPair();
          p.a = take;
          p.b = cttsEntries[j].b;
          keptEntries.push(p);
          rem -= take;
        }
      }
      const buf = new Uint8Array(8 + keptEntries.length * 8);
      buf.set(bytes.subarray(c.payloadStart, c.payloadStart + 4), 0);
      writeUint32BE(buf, 4, keptEntries.length);
      for (let j = 0; j < keptEntries.length; j++) {
        writeUint32BE(buf, 8 + j * 8, keptEntries[j].a);
        if (cttsVer === 1) {
          writeInt32BE(buf, 12 + j * 8, keptEntries[j].b);
        } else {
          writeUint32BE(buf, 12 + j * 8, keptEntries[j].b);
        }
      }
      outBoxes.push(makeMp4Box('ctts', buf));
    } else if (c.type === 'stsz' && c.payloadStart + 12 <= c.boxEnd) {
      const sampleSize = readUint32BE(bytes, c.payloadStart + 4);
      if (sampleSize === 0) {
        if (c.payloadStart + 12 + keep * 4 > c.boxEnd) {
          res.failed = true;
          return res;
        }
        const buf = new Uint8Array(12 + keep * 4);
        buf.set(bytes.subarray(c.payloadStart, c.payloadStart + 8), 0);
        writeUint32BE(buf, 8, keep);
        buf.set(bytes.subarray(c.payloadStart + 12, c.payloadStart + 12 + keep * 4), 12);
        outBoxes.push(makeMp4Box('stsz', buf));
      } else {
        const buf = new Uint8Array(12);
        buf.set(bytes.subarray(c.payloadStart, c.payloadStart + 8), 0);
        writeUint32BE(buf, 8, keep);
        outBoxes.push(makeMp4Box('stsz', buf));
      }
    } else if (c.type === 'stss' && c.payloadStart + 8 <= c.boxEnd) {
      const cnt = readUint32BE(bytes, c.payloadStart + 4);
      const syncs: number[] = [];
      for (let j = 0; j < cnt; j++) {
        const off = c.payloadStart + 8 + j * 4;
        if (off + 4 > c.boxEnd) {
          break;
        }
        const s = readUint32BE(bytes, off);
        if (s <= keep) {
          syncs.push(s);
        }
      }
      const buf = new Uint8Array(8 + syncs.length * 4);
      buf.set(bytes.subarray(c.payloadStart, c.payloadStart + 4), 0);
      writeUint32BE(buf, 4, syncs.length);
      for (let j = 0; j < syncs.length; j++) {
        writeUint32BE(buf, 8 + j * 4, syncs[j]);
      }
      outBoxes.push(makeMp4Box('stss', buf));
    } else if (c.type === 'stsc' && newStscPayload !== null) {
      outBoxes.push(makeMp4Box('stsc', newStscPayload));
    } else if (c.type === 'stco' && c.payloadStart + 8 <= c.boxEnd) {
      if (c.payloadStart + 8 + keepChunks * 4 > c.boxEnd) {
        res.failed = true;
        return res;
      }
      const buf = new Uint8Array(8 + keepChunks * 4);
      buf.set(bytes.subarray(c.payloadStart, c.payloadStart + 4), 0);
      writeUint32BE(buf, 4, keepChunks);
      buf.set(bytes.subarray(c.payloadStart + 8, c.payloadStart + 8 + keepChunks * 4), 8);
      outBoxes.push(makeMp4Box('stco', buf));
    } else if (c.type === 'co64' && c.payloadStart + 8 <= c.boxEnd) {
      if (c.payloadStart + 8 + keepChunks * 8 > c.boxEnd) {
        res.failed = true;
        return res;
      }
      const buf = new Uint8Array(8 + keepChunks * 8);
      buf.set(bytes.subarray(c.payloadStart, c.payloadStart + 4), 0);
      writeUint32BE(buf, 4, keepChunks);
      buf.set(bytes.subarray(c.payloadStart + 8, c.payloadStart + 8 + keepChunks * 8), 8);
      outBoxes.push(makeMp4Box('co64', buf));
    } else if (c.type === 'sbgp' && c.payloadStart + 12 <= c.boxEnd) {
      const ver = bytes[c.payloadStart];
      const hdrLen = ver === 1 ? 16 : 12;
      if (c.payloadStart + hdrLen > c.boxEnd) {
        outBoxes.push(bytes.slice(c.boxStart, c.boxEnd));
      } else {
        const cnt = readUint32BE(bytes, c.payloadStart + hdrLen - 4);
        let rem = keep;
        const keptGroups: UintPair[] = [];
        for (let j = 0; j < cnt && rem > 0; j++) {
          const off = c.payloadStart + hdrLen + j * 8;
          if (off + 8 > c.boxEnd) {
            break;
          }
          const gCount = readUint32BE(bytes, off);
          const gIdx = readUint32BE(bytes, off + 4);
          const take = Math.min(gCount, rem);
          if (take > 0) {
            const p = new UintPair();
            p.a = take;
            p.b = gIdx;
            keptGroups.push(p);
            rem -= take;
          }
        }
        const buf = new Uint8Array(hdrLen + keptGroups.length * 8);
        buf.set(bytes.subarray(c.payloadStart, c.payloadStart + hdrLen - 4), 0);
        writeUint32BE(buf, hdrLen - 4, keptGroups.length);
        for (let j = 0; j < keptGroups.length; j++) {
          writeUint32BE(buf, hdrLen + j * 8, keptGroups[j].a);
          writeUint32BE(buf, hdrLen + j * 8 + 4, keptGroups[j].b);
        }
        outBoxes.push(makeMp4Box('sbgp', buf));
      }
    } else {
      outBoxes.push(bytes.slice(c.boxStart, c.boxEnd));
    }
  }

  const effDts = dts > elstMediaTime ? (dts - elstMediaTime) : dts;
  const effUnits = maxEndUnits > 0 ? Math.min(effDts, maxEndUnits) : effDts;
  res.payload = concatUint8Arrays(outBoxes);
  res.keptSamples = keep;
  res.effMediaUnits = Math.max(1, Math.min(effUnits, maxMediaUnits));
  res.changed = true;
  return res;
}

function trimTrackBox(
  bytes: Uint8Array,
  trakSlice: Mp4BoxSlice,
  mvhdTimescale: number,
  maxDurationMs: number
): TrackTrimResult {
  const res = new TrackTrimResult();
  const children = parseChildBoxes(bytes, trakSlice.payloadStart, trakSlice.boxEnd);

  let mdhdTimescale = 0;
  let mdhdDuration = 0;
  let oldTkhdDuration = 0;
  let elst = new ElstInfo();

  for (let i = 0; i < children.length; i++) {
    const c = children[i];
    if (c.type === 'tkhd') {
      oldTkhdDuration = readTkhdDuration(bytes, c.payloadStart, c.boxEnd);
    } else if (c.type === 'edts') {
      const edtsChildren = parseChildBoxes(bytes, c.payloadStart, c.boxEnd);
      for (let j = 0; j < edtsChildren.length; j++) {
        if (edtsChildren[j].type === 'elst') {
          elst = parseElstInfo(bytes, edtsChildren[j].payloadStart, edtsChildren[j].boxEnd);
        }
      }
    } else if (c.type === 'mdia') {
      const mdiaChildren = parseChildBoxes(bytes, c.payloadStart, c.boxEnd);
      for (let j = 0; j < mdiaChildren.length; j++) {
        if (mdiaChildren[j].type === 'mdhd') {
          const md = readMvhdTimescaleAndDuration(
            bytes,
            mdiaChildren[j].payloadStart,
            mdiaChildren[j].boxEnd
          );
          mdhdTimescale = md.a;
          mdhdDuration = md.b;
        }
      }
    }
  }

  if (mdhdTimescale <= 0 || mvhdTimescale <= 0) {
    res.payload = bytes.slice(trakSlice.payloadStart, trakSlice.boxEnd);
    res.tkhdDuration = oldTkhdDuration;
    return res;
  }

  const maxMvhdUnits = Math.floor((maxDurationMs * mvhdTimescale) / 1000);
  const emptyMvhdUnits = elst.supported ? elst.emptyMvhdUnits : 0;
  if (emptyMvhdUnits >= maxMvhdUnits) {
    res.failed = true;
    return res;
  }
  const availMvhdUnits = maxMvhdUnits - emptyMvhdUnits;
  const maxMediaUnits = Math.floor((availMvhdUnits * mdhdTimescale) / mvhdTimescale);
  if (maxMediaUnits <= 0) {
    res.failed = true;
    return res;
  }
  const elstMediaTime = elst.supported ? elst.mediaTime : 0;

  let stblTrim: StblTrimResult | null = null;
  for (let i = 0; i < children.length; i++) {
    if (children[i].type === 'mdia') {
      const mdiaChildren = parseChildBoxes(bytes, children[i].payloadStart, children[i].boxEnd);
      for (let j = 0; j < mdiaChildren.length; j++) {
        if (mdiaChildren[j].type === 'minf') {
          const minfChildren = parseChildBoxes(
            bytes,
            mdiaChildren[j].payloadStart,
            mdiaChildren[j].boxEnd
          );
          for (let k = 0; k < minfChildren.length; k++) {
            if (minfChildren[k].type === 'stbl') {
              stblTrim = trimStblBox(bytes, minfChildren[k], maxMediaUnits, elstMediaTime);
            }
          }
        }
      }
    }
  }

  if (stblTrim !== null && stblTrim.failed) {
    res.failed = true;
    return res;
  }

  const headerOverLimit =
    oldTkhdDuration > maxMvhdUnits ||
    mdhdDuration > maxMediaUnits ||
    (elst.supported && elst.mediaSegMvhdUnits > availMvhdUnits);

  if ((stblTrim === null || !stblTrim.changed) && !headerOverLimit) {
    res.payload = bytes.slice(trakSlice.payloadStart, trakSlice.boxEnd);
    res.tkhdDuration = oldTkhdDuration;
    res.changed = false;
    return res;
  }

  const newMediaUnits = stblTrim !== null
    ? Math.min(stblTrim.effMediaUnits, maxMediaUnits)
    : Math.min(mdhdDuration, maxMediaUnits);
  const newMediaMvhdUnits = Math.min(
    availMvhdUnits,
    Math.floor((newMediaUnits * mvhdTimescale) / mdhdTimescale)
  );
  const newTkhdDuration = Math.min(maxMvhdUnits, emptyMvhdUnits + newMediaMvhdUnits);

  const outTrackBoxes: Uint8Array[] = [];
  for (let i = 0; i < children.length; i++) {
    const c = children[i];
    if (c.type === 'tkhd') {
      const copy = bytes.slice(c.payloadStart, c.boxEnd);
      if (copy.length >= 24 && copy[0] === 0) {
        writeUint32BE(copy, 20, newTkhdDuration);
      } else if (copy.length >= 36 && copy[0] === 1) {
        writeUint64BE(copy, 28, newTkhdDuration);
      }
      outTrackBoxes.push(makeMp4Box('tkhd', copy));
    } else if (c.type === 'edts' && elst.supported && elst.entryCount > 0) {
      const edtsChildren = parseChildBoxes(bytes, c.payloadStart, c.boxEnd);
      const outEdts: Uint8Array[] = [];
      for (let j = 0; j < edtsChildren.length; j++) {
        const ec = edtsChildren[j];
        if (ec.type === 'elst') {
          const copy = bytes.slice(ec.payloadStart, ec.boxEnd);
          const ver = copy[0];
          const entryLen = ver === 1 ? 20 : 12;
          const targetIdx = elst.entryCount === 2 ? 1 : 0;
          const segOff = 8 + targetIdx * entryLen;
          if (ver === 0 && segOff + 4 <= copy.length) {
            writeUint32BE(copy, segOff, newMediaMvhdUnits);
          } else if (ver === 1 && segOff + 8 <= copy.length) {
            writeUint64BE(copy, segOff, newMediaMvhdUnits);
          }
          outEdts.push(makeMp4Box('elst', copy));
        } else {
          outEdts.push(bytes.slice(ec.boxStart, ec.boxEnd));
        }
      }
      outTrackBoxes.push(makeMp4Box('edts', concatUint8Arrays(outEdts)));
    } else if (c.type === 'mdia') {
      const mdiaChildren = parseChildBoxes(bytes, c.payloadStart, c.boxEnd);
      const outMdia: Uint8Array[] = [];
      for (let j = 0; j < mdiaChildren.length; j++) {
        const mc = mdiaChildren[j];
        if (mc.type === 'mdhd') {
          const copy = bytes.slice(mc.payloadStart, mc.boxEnd);
          if (copy.length >= 20 && copy[0] === 0) {
            writeUint32BE(copy, 16, newMediaUnits);
          } else if (copy.length >= 32 && copy[0] === 1) {
            writeUint64BE(copy, 24, newMediaUnits);
          }
          outMdia.push(makeMp4Box('mdhd', copy));
        } else if (mc.type === 'minf' && stblTrim !== null && stblTrim.changed) {
          const minfChildren = parseChildBoxes(bytes, mc.payloadStart, mc.boxEnd);
          const outMinf: Uint8Array[] = [];
          for (let k = 0; k < minfChildren.length; k++) {
            const nc = minfChildren[k];
            if (nc.type === 'stbl') {
              outMinf.push(makeMp4Box('stbl', stblTrim.payload));
            } else {
              outMinf.push(bytes.slice(nc.boxStart, nc.boxEnd));
            }
          }
          outMdia.push(makeMp4Box('minf', concatUint8Arrays(outMinf)));
        } else {
          outMdia.push(bytes.slice(mc.boxStart, mc.boxEnd));
        }
      }
      outTrackBoxes.push(makeMp4Box('mdia', concatUint8Arrays(outMdia)));
    } else {
      outTrackBoxes.push(bytes.slice(c.boxStart, c.boxEnd));
    }
  }

  res.payload = concatUint8Arrays(outTrackBoxes);
  res.tkhdDuration = newTkhdDuration;
  res.changed = true;
  return res;
}

function shiftChunkOffsetsInPlace(
  moovPayload: Uint8Array,
  start: number,
  end: number,
  thresholdOffset: number,
  delta: number
): boolean {
  const children = parseChildBoxes(moovPayload, start, end);
  for (let i = 0; i < children.length; i++) {
    const c = children[i];
    if (c.type === 'trak' || c.type === 'mdia' || c.type === 'minf' || c.type === 'stbl') {
      if (!shiftChunkOffsetsInPlace(moovPayload, c.payloadStart, c.boxEnd, thresholdOffset, delta)) {
        return false;
      }
    } else if (c.type === 'stco' && c.payloadStart + 8 <= c.boxEnd) {
      const cnt = readUint32BE(moovPayload, c.payloadStart + 4);
      for (let j = 0; j < cnt; j++) {
        const off = c.payloadStart + 8 + j * 4;
        if (off + 4 > c.boxEnd) {
          break;
        }
        const oldPos = readUint32BE(moovPayload, off);
        if (oldPos >= thresholdOffset) {
          const nextPos = oldPos + delta;
          if (nextPos < 0 || nextPos > 4294967295) {
            return false;
          }
          writeUint32BE(moovPayload, off, nextPos);
        }
      }
    } else if (c.type === 'co64' && c.payloadStart + 8 <= c.boxEnd) {
      const cnt = readUint32BE(moovPayload, c.payloadStart + 4);
      for (let j = 0; j < cnt; j++) {
        const off = c.payloadStart + 8 + j * 8;
        if (off + 8 > c.boxEnd) {
          break;
        }
        const oldPos = readUint64BE(moovPayload, off);
        if (oldPos >= thresholdOffset) {
          const nextPos = oldPos + delta;
          if (nextPos < 0) {
            return false;
          }
          writeUint64BE(moovPayload, off, nextPos);
        }
      }
    }
  }
  return true;
}

export function trimMp4DurationBuffer(buf: ArrayBuffer, maxDurationMs: number): ArrayBuffer | null {
  if (maxDurationMs <= 0 || !isValidMp4Buffer(buf)) {
    return null;
  }
  const bytes = new Uint8Array(buf);
  const top = parseChildBoxes(bytes, 0, bytes.length);
  let moovIdx = -1;
  let hasMdat = false;
  for (let i = 0; i < top.length; i++) {
    if (top[i].type === 'moov') {
      moovIdx = i;
    } else if (top[i].type === 'mdat') {
      hasMdat = true;
    } else if (top[i].type === 'moof') {
      return null; // Fragmented MP4 is not supported for in-place moov trimming
    }
  }
  if (moovIdx < 0 || !hasMdat) {
    return null;
  }

  const moovSlice = top[moovIdx];
  const moovChildren = parseChildBoxes(bytes, moovSlice.payloadStart, moovSlice.boxEnd);
  let mvhdTimescale = 0;
  let oldMvhdDuration = 0;
  for (let i = 0; i < moovChildren.length; i++) {
    if (moovChildren[i].type === 'mvex') {
      return null; // Fragmented MP4
    }
    if (moovChildren[i].type === 'mvhd') {
      const mvhd = readMvhdTimescaleAndDuration(
        bytes,
        moovChildren[i].payloadStart,
        moovChildren[i].boxEnd
      );
      mvhdTimescale = mvhd.a;
      oldMvhdDuration = mvhd.b;
    }
  }
  if (mvhdTimescale <= 0) {
    return null;
  }

  const maxMvhdUnits = Math.floor((maxDurationMs * mvhdTimescale) / 1000);
  if (maxMvhdUnits <= 0) {
    return null;
  }

  const rebuiltMoovParts: Uint8Array[] = [];
  let maxTrackDur = 0;
  let anyChanged = oldMvhdDuration > maxMvhdUnits;
  let mvhdIndexInOut = -1;

  for (let i = 0; i < moovChildren.length; i++) {
    const c = moovChildren[i];
    if (c.type === 'trak') {
      const tr = trimTrackBox(bytes, c, mvhdTimescale, maxDurationMs);
      if (tr.failed) {
        return null;
      }
      if (tr.changed) {
        anyChanged = true;
      }
      if (tr.tkhdDuration > maxTrackDur) {
        maxTrackDur = tr.tkhdDuration;
      }
      rebuiltMoovParts.push(makeMp4Box('trak', tr.payload));
    } else if (c.type === 'mvhd') {
      mvhdIndexInOut = rebuiltMoovParts.length;
      rebuiltMoovParts.push(bytes.slice(c.boxStart, c.boxEnd));
    } else {
      rebuiltMoovParts.push(bytes.slice(c.boxStart, c.boxEnd));
    }
  }

  if (!anyChanged || mvhdIndexInOut < 0) {
    return buf;
  }

  const newMvhdDur = Math.max(1, Math.min(maxTrackDur > 0 ? maxTrackDur : oldMvhdDuration, maxMvhdUnits));
  const origMvhdSlice = moovChildren.find((item: Mp4BoxSlice) => item.type === 'mvhd');
  if (origMvhdSlice) {
    const mvhdCopy = bytes.slice(origMvhdSlice.payloadStart, origMvhdSlice.boxEnd);
    if (mvhdCopy.length >= 20 && mvhdCopy[0] === 0) {
      writeUint32BE(mvhdCopy, 16, newMvhdDur);
    } else if (mvhdCopy.length >= 32 && mvhdCopy[0] === 1) {
      writeUint64BE(mvhdCopy, 24, newMvhdDur);
    }
    rebuiltMoovParts[mvhdIndexInOut] = makeMp4Box('mvhd', mvhdCopy);
  }

  const newMoovPayload = concatUint8Arrays(rebuiltMoovParts);
  const oldMoovSize = moovSlice.boxEnd - moovSlice.boxStart;
  const newMoovSize = newMoovPayload.length + 8;
  const delta = newMoovSize - oldMoovSize;

  if (delta !== 0) {
    const shifted = shiftChunkOffsetsInPlace(
      newMoovPayload,
      0,
      newMoovPayload.length,
      moovSlice.boxEnd,
      delta
    );
    if (!shifted) {
      return null;
    }
  }

  const newMoovBox = makeMp4Box('moov', newMoovPayload);
  const outTop: Uint8Array[] = [];
  for (let i = 0; i < top.length; i++) {
    if (i === moovIdx) {
      outTop.push(newMoovBox);
    } else {
      outTop.push(bytes.subarray(top[i].boxStart, top[i].boxEnd));
    }
  }
  return concatUint8Arrays(outTop).buffer;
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
