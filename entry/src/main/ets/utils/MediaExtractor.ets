import {
  AwemeWork,
  CommentImageItem,
  CommentItem,
  MediaAssetItem,
} from '../model/DouyinModels';
import {
  asRecord,
  extractUrlList,
  formatDurationMs,
  formatTimestamp,
  getNumber,
  getNestedArray,
  getNestedRecord,
  getString,
  getStringList,
} from './JsonHelper';

const WATERMARK_HINTS: string[] = [
  'tplv-dy-water',
  'dy-water',
  'owner_watermark',
  'watermark_image',
  'watermark=1',
  'playwm',
];

export function isWatermarkedUrl(url: string): boolean {
  const lower = url.toLowerCase();
  for (let i = 0; i < WATERMARK_HINTS.length; i++) {
    if (lower.indexOf(WATERMARK_HINTS[i]) >= 0) {
      return true;
    }
  }
  return false;
}

export function isWebpUrl(url: string): boolean {
  const qIdx = url.indexOf('?');
  const pathPart = (qIdx >= 0 ? url.slice(0, qIdx) : url).toLowerCase();
  return pathPart.endsWith('.webp') || pathPart.indexOf('.webp') >= 0;
}

/**
 * Filter image URLs:
 * 1) Drop 抖音号 watermarked URLs whenever clean ones exist.
 * 2) Drop `.webp` URLs whenever standard `.jpeg`/`.jpg`/`.png` URLs exist.
 * 3) Keep at most `maxClean` (default 2: primary + 1 mirror).
 */
export function filterPreferredImageUrls(urls: string[], maxClean: number = 2): string[] {
  const cleanNonWebp: string[] = [];
  const cleanWebp: string[] = [];
  const seen = new Set<string>();
  for (let i = 0; i < urls.length; i++) {
    const u = urls[i].trim();
    if (!u || seen.has(u)) {
      continue;
    }
    seen.add(u);
    if (isWatermarkedUrl(u)) {
      continue;
    }
    if (isWebpUrl(u)) {
      cleanWebp.push(u);
    } else {
      cleanNonWebp.push(u);
    }
  }
  if (cleanNonWebp.length > 0) {
    return cleanNonWebp.slice(0, maxClean);
  }
  if (cleanWebp.length > 0) {
    return cleanWebp.slice(0, maxClean);
  }
  return urls.slice(0, 1);
}

/**
 * Filter video URLs: keep ONLY watermark-free mirrors of the highest clarity tier
 * (input is already sorted highest bitrate first), dropping low-res tiers & `playwm`.
 */
export function filterPreferredVideoUrls(urls: string[], maxClean: number = 3): string[] {
  const out: string[] = [];
  const seen = new Set<string>();
  for (let i = 0; i < urls.length && out.length < maxClean; i++) {
    const u = urls[i].trim();
    if (!u || seen.has(u) || isWatermarkedUrl(u)) {
      continue;
    }
    seen.add(u);
    out.push(u);
  }
  if (out.length === 0) {
    return urls.slice(0, 2);
  }
  return out;
}

export function slimUrlList(urls: string[], maxClean: number): string[] {
  return filterPreferredVideoUrls(urls, maxClean);
}

export function dedupeAndPreferWatermarkFree(urls: string[]): string[] {
  const seen = new Set<string>();
  const clean: string[] = [];
  const watermarked: string[] = [];
  for (let i = 0; i < urls.length; i++) {
    const u = urls[i].trim();
    if (!u || seen.has(u)) {
      continue;
    }
    seen.add(u);
    if (isWatermarkedUrl(u)) {
      watermarked.push(u);
    } else {
      clean.push(u);
    }
  }
  const merged: string[] = [];
  for (let i = 0; i < clean.length; i++) {
    merged.push(clean[i]);
  }
  for (let i = 0; i < watermarked.length; i++) {
    merged.push(watermarked[i]);
  }
  return merged;
}

class BitrateCandidate {
  bitrate: number = 0;
  isH265: number = 0;
  urls: string[] = [];
}

function collectBitrateUrls(videoRec: Record<string, Object> | null, preferH264: boolean = false): string[] {
  if (!videoRec) {
    return [];
  }
  const bitRateArr = getNestedArray(videoRec, 'bit_rate');
  const candidates: BitrateCandidate[] = [];
  for (let i = 0; i < bitRateArr.length; i++) {
    const entry = asRecord(bitRateArr[i]);
    if (!entry) {
      continue;
    }
    const playAddr = getNestedRecord(entry, 'play_addr');
    const urls = extractUrlList(playAddr);
    if (urls.length > 0) {
      const c = new BitrateCandidate();
      c.bitrate = getNumber(entry, 'bit_rate', 0);
      c.isH265 = getNumber(entry, 'is_h265', 0);
      c.urls = urls;
      candidates.push(c);
    }
  }
  candidates.sort((a: BitrateCandidate, b: BitrateCandidate) => {
    if (preferH264 && a.isH265 !== b.isH265) {
      return a.isH265 - b.isH265;
    }
    return b.bitrate - a.bitrate;
  });
  const out: string[] = [];
  // Keep only the top 1-2 highest-bitrate tiers (avoid storing low-res 540p/360p fallback streams)
  const tierCap = Math.min(candidates.length, 2);
  for (let i = 0; i < tierCap; i++) {
    const list = candidates[i].urls;
    for (let j = 0; j < list.length; j++) {
      out.push(list[j]);
    }
  }
  return out;
}

function collectVideoPlayUrls(videoRec: Record<string, Object> | null, preferH264: boolean = false): string[] {
  if (!videoRec) {
    return [];
  }
  const allUrls: string[] = [];
  if (preferH264) {
    const h264Urls = extractUrlList(getNestedRecord(videoRec, 'play_addr_h264'));
    for (let i = 0; i < h264Urls.length; i++) {
      allUrls.push(h264Urls[i]);
    }
  }
  const brUrls = collectBitrateUrls(videoRec, preferH264);
  for (let i = 0; i < brUrls.length; i++) {
    allUrls.push(brUrls[i]);
  }
  const keys: string[] = preferH264
    ? ['play_addr_h264', 'play_addr', 'play_addr_256', 'play_addr_265']
    : ['play_addr', 'play_addr_h264', 'play_addr_265', 'play_addr_256'];
  for (let i = 0; i < keys.length; i++) {
    const addr = getNestedRecord(videoRec, keys[i]);
    const list = extractUrlList(addr);
    for (let j = 0; j < list.length; j++) {
      allUrls.push(list[j]);
    }
  }
  const directList = getStringList(videoRec, 'url_list');
  for (let i = 0; i < directList.length; i++) {
    allUrls.push(directList[i]);
  }
  const downloadAddr = getNestedRecord(videoRec, 'download_addr');
  const dlList = extractUrlList(downloadAddr);
  for (let i = 0; i < dlList.length; i++) {
    allUrls.push(dlList[i]);
  }
  return dedupeAndPreferWatermarkFree(allUrls);
}

function collectGalleryImageItems(raw: Record<string, Object>): Object[] {
  const direct = getNestedArray(raw, 'images');
  if (direct.length > 0) {
    return direct;
  }
  const postInfo = getNestedRecord(raw, 'image_post_info');
  if (postInfo) {
    const postImages = getNestedArray(postInfo, 'images');
    if (postImages.length > 0) {
      return postImages;
    }
  }
  return [];
}

function collectImageCandidateUrls(imgRec: Record<string, Object>): string[] {
  const urls: string[] = [];
  const directClean = getStringList(imgRec, 'watermark_free_download_url_list');
  for (let i = 0; i < directClean.length; i++) {
    urls.push(directClean[i]);
  }
  const objKeys: string[] = [
    'origin_image',
    'origin_url',
    'display_image',
    'download_url',
    'medium_url',
    'thumb_url',
    'owner_watermark_image',
  ];
  for (let i = 0; i < objKeys.length; i++) {
    const rec = getNestedRecord(imgRec, objKeys[i]);
    const list = extractUrlList(rec);
    for (let j = 0; j < list.length; j++) {
      urls.push(list[j]);
    }
  }
  const urlList = getStringList(imgRec, 'url_list');
  for (let i = 0; i < urlList.length; i++) {
    urls.push(urlList[i]);
  }
  const dlUrlList = getStringList(imgRec, 'download_url_list');
  for (let i = 0; i < dlUrlList.length; i++) {
    urls.push(dlUrlList[i]);
  }
  return dedupeAndPreferWatermarkFree(urls);
}

export function extractAwemeWork(
  raw: Record<string, Object>,
  sourceType: string = '单个作品'
): AwemeWork | null {
  const awemeId = getString(raw, 'aweme_id');
  if (!awemeId) {
    return null;
  }

  const work = new AwemeWork();
  work.awemeId = awemeId;
  work.title = getString(raw, 'desc') || `作品 ${awemeId}`;
  work.sourceType = sourceType;
  work.createTime = getNumber(raw, 'create_time', 0);
  work.publishTime = formatTimestamp(work.createTime);
  work.shareUrl = getString(raw, 'share_url') || `https://www.douyin.com/video/${awemeId}`;
  work.parsedAt = Date.now();

  const author = getNestedRecord(raw, 'author');
  work.authorName = getString(author, 'nickname') || '未知作者';
  work.authorId = getString(author, 'uid');
  work.authorSecUid = getString(author, 'sec_uid');
  const avatarUrls = extractUrlList(getNestedRecord(author, 'avatar_thumb'));
  work.authorAvatarUrl = avatarUrls.length > 0 ? avatarUrls[0] : '';

  const stats = getNestedRecord(raw, 'statistics');
  work.likeCount = getNumber(stats, 'digg_count', 0);
  work.commentCount = getNumber(stats, 'comment_count', 0);
  work.collectCount = getNumber(stats, 'collect_count', 0);
  work.shareCount = getNumber(stats, 'share_count', 0);

  const music = getNestedRecord(raw, 'music');
  if (music) {
    work.musicTitle = getString(music, 'title');
    work.musicUrls = dedupeAndPreferWatermarkFree(
      extractUrlList(getNestedRecord(music, 'play_url'))
    );
  }

  const images = collectGalleryImageItems(raw);
  const awemeTypeCode = getNumber(raw, 'aweme_type', 0);
  const videoRec = getNestedRecord(raw, 'video');

  if (images.length > 0 || awemeTypeCode === 68 || awemeTypeCode === 150) {
    work.mediaType = 'gallery';
    let liveCount = 0;
    for (let idx = 0; idx < images.length; idx++) {
      const imgRec = asRecord(images[idx]);
      if (!imgRec) {
        continue;
      }
      const imgUrls = collectImageCandidateUrls(imgRec);
      if (imgUrls.length === 0) {
        continue;
      }
      const clipType = getNumber(imgRec, 'clip_type', 0);
      const slideVideo = getNestedRecord(imgRec, 'video');
      const liveVideoUrls = collectVideoPlayUrls(slideVideo, true);
      const isLive = liveVideoUrls.length > 0 || clipType === 2 || clipType === 3;
      if (isLive && liveVideoUrls.length > 0) {
        liveCount += 1;
      }

      const asset = new MediaAssetItem();
      asset.index = work.assets.length;
      asset.kind = isLive && liveVideoUrls.length > 0 ? 'live_photo' : 'image';
      asset.imageUrls = filterPreferredImageUrls(imgUrls, 2);
      asset.videoUrls = filterPreferredVideoUrls(liveVideoUrls, 3);
      asset.thumbUrl = asset.imageUrls.length > 0 ? asset.imageUrls[0] : imgUrls[0];
      asset.width = getNumber(imgRec, 'width', getNumber(imgRec, 'w', 0));
      asset.height = getNumber(imgRec, 'height', getNumber(imgRec, 'h', 0));
      asset.durationMs = getNumber(slideVideo, 'duration', 0);
      work.assets.push(asset);
    }

    work.assetCount = work.assets.length;
    work.hasMusic = work.musicUrls.length > 0;
    work.isLivePhoto = liveCount > 0;
    const coverRec = getNestedRecord(videoRec, 'cover');
    const coverUrls = filterPreferredImageUrls(extractUrlList(coverRec), 1);
    if (coverUrls.length > 0) {
      work.coverUrl = coverUrls[0];
    } else if (work.assets.length > 0) {
      work.coverUrl = work.assets[0].thumbUrl;
    }
    work.durationText = `${work.assets.length}P${work.isLivePhoto ? ' · 实况' : ''}`;
    if (work.assets.length > 0 && work.assets[0].width > 0 && work.assets[0].height > 0) {
      work.resolution = `${work.assets[0].width}x${work.assets[0].height}`;
    }
    return work;
  }

  work.mediaType = 'video';
  const playUrls = filterPreferredVideoUrls(collectVideoPlayUrls(videoRec), 3);
  const coverUrls = filterPreferredImageUrls(extractUrlList(getNestedRecord(videoRec, 'cover')), 1);
  const originCoverUrls = filterPreferredImageUrls(extractUrlList(getNestedRecord(videoRec, 'origin_cover')), 1);
  if (originCoverUrls.length > 0) {
    work.coverUrl = originCoverUrls[0];
  } else if (coverUrls.length > 0) {
    work.coverUrl = coverUrls[0];
  }

  work.durationMs = getNumber(videoRec, 'duration', 0);
  work.durationText = formatDurationMs(work.durationMs);
  const vw = getNumber(videoRec, 'width', 0);
  const vh = getNumber(videoRec, 'height', 0);
  if (vw > 0 && vh > 0) {
    work.resolution = `${vw}x${vh}`;
  }

  if (playUrls.length > 0) {
    const asset = new MediaAssetItem();
    asset.index = 0;
    asset.kind = 'video';
    asset.videoUrls = playUrls;
    asset.thumbUrl = work.coverUrl;
    asset.width = vw;
    asset.height = vh;
    asset.durationMs = work.durationMs;
    work.assets.push(asset);
  }
  work.assetCount = work.assets.length;
  work.hasMusic = work.musicUrls.length > 0;
  return work;
}

function extractCommentImages(commentRec: Record<string, Object>, cid: string, nickname: string): CommentImageItem[] {
  const imageList = getNestedArray(commentRec, 'image_list');
  const out: CommentImageItem[] = [];
  for (let i = 0; i < imageList.length; i++) {
    const itemRec = asRecord(imageList[i]);
    if (!itemRec) {
      continue;
    }
    const imgUrls = collectImageCandidateUrls(itemRec);
    if (imgUrls.length === 0) {
      continue;
    }
    const liveUrls: string[] = [];
    const videoList = getNestedArray(itemRec, 'video_list');
    for (let j = 0; j < videoList.length; j++) {
      const vRec = asRecord(videoList[j]);
      const vUrls = collectVideoPlayUrls(vRec, true);
      for (let k = 0; k < vUrls.length; k++) {
        liveUrls.push(vUrls[k]);
      }
    }
    const singleVideo = getNestedRecord(itemRec, 'video');
    const svUrls = collectVideoPlayUrls(singleVideo, true);
    for (let k = 0; k < svUrls.length; k++) {
      liveUrls.push(svUrls[k]);
    }

    const thumbRec = getNestedRecord(itemRec, 'thumb_url');
    const thumbList = extractUrlList(thumbRec);

    const cImg = new CommentImageItem();
    cImg.commentId = cid;
    cImg.index = i;
    cImg.key = `${cid}_${i}`;
    cImg.nickname = nickname;
    cImg.originUrls = imgUrls;
    cImg.liveVideoUrls = dedupeAndPreferWatermarkFree(liveUrls);
    cImg.isLive = cImg.liveVideoUrls.length > 0;
    cImg.previewUrl = thumbList.length > 0 ? thumbList[0] : imgUrls[imgUrls.length - 1];
    cImg.width = getNumber(itemRec, 'width', getNumber(itemRec, 'w', 0));
    cImg.height = getNumber(itemRec, 'height', getNumber(itemRec, 'h', 0));
    out.push(cImg);
  }
  return out;
}

export function extractCommentItem(commentRec: Record<string, Object>, fallbackId: string): CommentItem {
  const item = new CommentItem();
  item.cid = getString(commentRec, 'cid') || getString(commentRec, 'comment_id') || fallbackId;
  const user = getNestedRecord(commentRec, 'user');
  item.nickname = getString(user, 'nickname') || '匿名';
  const avList = extractUrlList(getNestedRecord(user, 'avatar_thumb'));
  item.avatarUrl = avList.length > 0 ? avList[0] : '';
  item.text = getString(commentRec, 'text');
  item.createTime = getNumber(commentRec, 'create_time', 0);
  item.timeText = item.createTime > 0 ? formatTimestamp(item.createTime) : '';
  item.ipLabel = getString(commentRec, 'ip_label');
  item.diggCount = getNumber(commentRec, 'digg_count', 0);
  item.authorLiked =
    getNumber(commentRec, 'is_author_digged', 0) > 0 ||
    commentRec['is_author_digged'] === true;
  item.authorPinned = getNumber(commentRec, 'stick_position', 0) > 0;
  item.labelText = getString(commentRec, 'label_text');
  item.hasAudio =
    getNestedRecord(commentRec, 'audio') !== null ||
    getNestedRecord(commentRec, 'voice') !== null;
  item.images = extractCommentImages(commentRec, item.cid, item.nickname);

  const rawReplies = getNestedArray(commentRec, '_replies');
  for (let i = 0; i < rawReplies.length; i++) {
    const rRec = asRecord(rawReplies[i]);
    if (rRec) {
      item.replies.push(extractCommentItem(rRec, `${item.cid}_r${i}`));
    }
  }
  item.replyCount = getNumber(commentRec, 'reply_comment_total', item.replies.length);
  return item;
}

export function extractCommentsAndImages(rawComments: Object[]): [CommentItem[], CommentImageItem[]] {
  const comments: CommentItem[] = [];
  const allImages: CommentImageItem[] = [];
  for (let i = 0; i < rawComments.length; i++) {
    const cRec = asRecord(rawComments[i]);
    if (!cRec) {
      continue;
    }
    const cItem = extractCommentItem(cRec, `c_${i}`);
    comments.push(cItem);
    for (let j = 0; j < cItem.images.length; j++) {
      allImages.push(cItem.images[j]);
    }
    for (let k = 0; k < cItem.replies.length; k++) {
      const rItem = cItem.replies[k];
      for (let m = 0; m < rItem.images.length; m++) {
        allImages.push(rItem.images[m]);
      }
    }
  }
  return [comments, allImages];
}
