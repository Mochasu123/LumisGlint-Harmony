export type LinkType =
  | 'video'
  | 'gallery'
  | 'user'
  | 'collection'
  | 'music'
  | 'short'
  | 'unknown';

export type WorkFilterType = 'all' | 'video' | 'gallery' | 'live_photo' | 'unsaved';

export type WorkSortMode = 'parsed' | 'likes' | 'publish';

export type ThemeMode = 'system' | 'light' | 'dark';

export type ToastKind = 'info' | 'success' | 'warning' | 'error';

export interface ParsedLink {
  originalUrl: string;
  resolvedUrl: string;
  linkType: LinkType;
  awemeId: string;
  secUid: string;
  mixId: string;
  musicId: string;
}

export class MediaAssetItem {
  index: number = 0;
  kind: 'video' | 'image' | 'live_photo' | 'audio' = 'image';
  imageUrls: string[] = [];
  videoUrls: string[] = [];
  thumbUrl: string = '';
  width: number = 0;
  height: number = 0;
  durationMs: number = 0;
  localImagePath: string = '';
  localVideoPath: string = '';
  savedToGallery: boolean = false;
}

export class AwemeWork {
  awemeId: string = '';
  title: string = '';
  mediaType: 'video' | 'gallery' | 'music' = 'video';
  isLivePhoto: boolean = false;
  authorName: string = '';
  authorId: string = '';
  authorSecUid: string = '';
  authorAvatarUrl: string = '';
  coverUrl: string = '';
  localCoverPath: string = '';
  shareUrl: string = '';
  createTime: number = 0;
  publishTime: string = '';
  durationMs: number = 0;
  durationText: string = '';
  resolution: string = '';
  likeCount: number = 0;
  commentCount: number = 0;
  collectCount: number = 0;
  shareCount: number = 0;
  musicTitle: string = '';
  musicUrls: string[] = [];
  localMusicPath: string = '';
  hasMusic: boolean = false;
  assetCount: number = 0;
  detailLoaded: boolean = true;
  assets: MediaAssetItem[] = [];
  sourceType: string = '单个作品';
  sandboxDir: string = '';
  downloaded: boolean = false;
  savedToGallery: boolean = false;
  savedAssetIndices: number[] = [];
  parsedAt: number = 0;
}

export class AuthorProfile {
  secUid: string = '';
  uid: string = '';
  nickname: string = '';
  avatarUrl: string = '';
  signature: string = '';
  uniqueId: string = '';
  followerCount: number = 0;
  followingCount: number = 0;
  totalFavorited: number = 0;
  awemeCount: number = 0;
}

export class AuthorPostsPage {
  works: AwemeWork[] = [];
  nextCursor: number = 0;
  hasMore: boolean = false;
  errorMsg: string = '';
}

export class AwemeFetchOutcome {
  work: AwemeWork | null = null;
  errorMsg: string = '';
  httpStatus: number = 0;
}

export class CommentImageItem {
  key: string = '';
  commentId: string = '';
  index: number = 0;
  nickname: string = '';
  previewUrl: string = '';
  originUrls: string[] = [];
  liveVideoUrls: string[] = [];
  isLive: boolean = false;
  width: number = 0;
  height: number = 0;
  localImagePath: string = '';
  localVideoPath: string = '';
  savedToGallery: boolean = false;
}

export class CommentItem {
  cid: string = '';
  nickname: string = '';
  avatarUrl: string = '';
  text: string = '';
  timeText: string = '';
  createTime: number = 0;
  ipLabel: string = '';
  diggCount: number = 0;
  replyCount: number = 0;
  hasAudio: boolean = false;
  images: CommentImageItem[] = [];
  replies: CommentItem[] = [];
  replyCursor: number = 0;
  replyHasMore: boolean = false;
  repliesLoaded: boolean = false;
  repliesExpanded: boolean = false;
}

export class CommentRepliesResult {
  replies: CommentItem[] = [];
  images: CommentImageItem[] = [];
  voiceCount: number = 0;
  nextCursor: number = 0;
  hasMore: boolean = false;
  errorMsg: string = '';
}

export class CommentsLoadResult {
  awemeId: string = '';
  comments: CommentItem[] = [];
  images: CommentImageItem[] = [];
  voiceCount: number = 0;
  complete: boolean = true;
  warning: string = '';
}

export class DownloadHistoryRecord {
  awemeId: string = '';
  awemeType: 'video' | 'gallery' | 'music' = 'video';
  isLivePhoto: boolean = false;
  title: string = '';
  authorName: string = '';
  authorSecUid: string = '';
  authorAvatarUrl: string = '';
  coverUrl: string = '';
  sandboxDir: string = '';
  primaryFile: string = '';
  localFiles: string[] = [];
  localMusicPath: string = '';
  musicTitle: string = '';
  musicUrls: string[] = [];
  assetCount: number = 0;
  totalSizeBytes: number = 0;
  commentCount: number = 0;
  savedToGallery: boolean = false;
  savedAssetIndices: number[] = [];
  createTime: number = 0;
  downloadTime: number = 0;
  fileExists: boolean = false;
}

export class AccountStatus {
  hasCookie: boolean = false;
  cookieCount: number = 0;
  essentialPresent: number = 0;
  loggedIn: boolean = false;
  verified: boolean = false;
  needsCaptcha: boolean = false;
  verifiedAt: number = 0;
  uid: string = '';
  secUid: string = '';
  nickname: string = '';
  avatarUrl: string = '';
  statusTitle: string = '尚未配置 Cookie';
  statusDetail: string = '请在下方粘贴电脑端或浏览器复制的抖音 Cookie，点击「保存并验证」';
  bridgeUrl: string = '';
  errorMsg: string = '';
}

export type ViewerTheme = 'auto' | 'dark' | 'light';

export class AppPreferences {
  downloadGalleryMusic: boolean = true;
  includeCommentReplies: boolean = false;
  creatorMaxItems: number = 30;
  autoDownloadAfterParse: boolean = false;
  themeMode: ThemeMode = 'system';
  /** Paste button immediately starts parsing when the clipboard holds a link. */
  autoParseOnPaste: boolean = true;
  /** Media viewer canvas: follow app appearance, always black, or iOS-style white. */
  viewerTheme: ViewerTheme = 'auto';
  /** Live photos loop automatically (muted) instead of requiring a long press. */
  liveAutoLoop: boolean = true;
  /** Automatically open the viewer when a single link finishes parsing. */
  autoOpenAfterSingleParse: boolean = false;
  /** Automatically cache parsed works to local sandbox so links never expire. */
  autoCacheLocal: boolean = true;
  /** Optional "棉纸暖白 (Paper)" gallery ambient glow theme in light appearance. */
  paperGlow: boolean = false;
}

export interface GallerySaveSummary {
  saved: number;
  failed: number;
  savedAsVideo: number;
  errorMsg: string;
}
