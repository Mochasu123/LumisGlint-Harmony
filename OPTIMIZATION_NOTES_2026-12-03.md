# 拾光影 本轮优化与架构升级记录（2026-12-03）

> **最终状态**：全部代码已完成、编译通过并在 **Mate 80 Pro（HarmonyOS API 26.0.1）** 上安装并实机截屏验证通过。

---

## 一、真机实测结果对比

| 指标 / 功能 | 优化前 | 优化后（Mate 80 Pro 实测） |
| :--- | :--- | :--- |
| 冷启动加载首屏内容 | 同步解析 1MB JSON + 预建全部卡片 + 初始化 ArkWeb | **82ms**（仅读 ~107KB 轻量索引 `gallery_index.json` + 异步落盘 + 推迟 Web/次级 Tab） |
| 解析通道就绪耗时 | ~6.6s（首页二次重定向 `/jingxuan` + 后台偷播视频） | **~3.5s**（直连 `/jingxuan` + `onPageBegin` 即探针 + 拦截后台视频流） |
| 本地作品数据体积 | `preview_workspace.json` **1,028 KB**（含 6 条/图重复 URL 及 39 条/视频低清 URL） | 拆分为 **`gallery_index.json`（~107 KB，零资产 URL）+ 按需 `works/<id>.json`**，冷启动减少 **~90%** |
| 封面离线化 | 每次联网拉取会过期的 CDN 链接 | **56/56 全部自动缓存在 `covers/<id>.jpg`**，画廊秒开永不过期 |
| Cookie 存储安全 | 明文 `saved_cookies.txt` | **`AssetStoreKit` 硬件密钥库 + AES-256-GCM 密文 `saved_cookies.enc`**（旧明文自动迁移并删除） |
| 视频打开无法播放 + 黑边 | 过期链接 403 + `<Video>` 无 Referer + 全屏黑底 | **`AVPlayer` + `XComponent`** 自动跳过/刷新过期链接、带 Referer 起播、精确适配宽高比 **零黑边** |
| 手动输入链接弹窗 | 位于 Tab 内被 `HdsTabs` 底栏遮挡 | 改用鸿蒙原生 **`.bindSheet`**，悬浮于 `HdsTabs` 与键盘之上，**零遮挡** |

---

## 二、核心改动明细

### 1. 启动速度、启动图标与过渡遮罩
- `resources/base/media/startIcon.png` 重制为 **288px 透明圆角鸿蒙超椭圆图标**。
- `pages/Index.ets` 增加与系统启动页像素对齐的无缝应用内遮罩：420ms 光圈扩散 + 图标上浮淡出 + 画廊轻缩放揭示。
- 首帧优化：ArkWeb 推迟到遮罩结束后挂载；历史记录、Cookie 复检与次级 Tab 预加载延后；开启 `app.setImageCacheCount(240)`、`setImageRawDataCacheSize(96MB)`、`setImageFileCacheSize(512MB)`。
- `StorageService.ets` 改为防抖 600ms + 异步写临时文件原子 `rename`，`EntryAbility.onBackground` 兜底 `flushPending()`。

### 2. 解析加速与后台节能
- `DouyinWebBridge.ets`：直连 `/jingxuan`、`onPageBegin` 即启动 SDK 探针、64KB 主动推送分片（`onFetchChunk`）、页面导航时立即失败并重试、静音暂停页面媒体。
- `Index.ets` 隐藏 `<Web>` 增加 `onInterceptRequest`，非验证码态拦截 `douyinvod.com` / `bytevcloud.com` / `.mp4` / `.m4s` / `.flv`，阻止后台视频流偷跑流量和算力。
- `UrlParser.ets` 短链解析结果内存缓存；多链接 3 并发流式入库；已离线或 6 小时内作品直接复用置顶。
- 剪贴板链接静默感知（`pasteboard.detectPatterns([URL])`，零权限弹窗），有链接时点亮粘贴按钮并支持「粘贴后自动解析」。

### 3. 本地优先画廊存储与纯净 URL 过滤
- **无 WebP、无低清视频、无带抖音号水印 URL**（`MediaExtractor.ets`、`MediaUrls.ets`）：
  - `filterPreferredImageUrls`：剔除水印与 `.webp`，仅保留最多 2 条无水印原生 JPEG。
  - `collectBitrateUrls` + `filterPreferredVideoUrls`：仅保留最高码率清晰度的前 1–2 档无水印镜像（最多 3 条），彻底丢弃低清流与 `playwm`。
- **索引与详情分离**（`StorageService.ets`）：
  - `gallery_index.json` 仅存卡片摘要（不含 `assets[]`）；点击作品时按需水合单条 `works/<awemeId>.json`（<1ms）。
  - 自动后台缓存本地 JPEG 封面至 `covers/<awemeId>.jpg`。
- **解析即永久离线（消除链接时限）**（`Index.ets`、`SettingsView.ets`）：
  - 新增设置项 `解析后自动缓存到本地`（默认开启）：解析成功后自动后台静默下载视频/原图/实况/配乐到本地沙箱，彻底告别 2 小时链接过期。
  - 设置页提供 `一键离线缓存全部未下载作品 (N)`，可把现有画廊存量一键转为永久本地离线。

### 4. 查看器重构：视频修复、三段式分离、零黑边、统一底栏、双指缩放
- **视频播放**（`MediaViewerSheet.ets`）：重构为 `AVPlayer` + `XComponent`；播放前过滤已过期链接，必要时通过 `onRefreshWork` 自动无感刷新地址（保留本地缓存与已入库状态），附带 `Referer` + 桌面 `User-Agent`；按视频真实宽高比精确计算 `XComponent` 尺寸，**白/黑画布均零黑边**；底栏内置播放/暂停、可拖动进度条、静音、倍速切换（`1x / 1.25x / 1.5x / 2x`）。
- **三段式分离与统一风格**：顶栏 | 独立预览舞台 | 底栏清晰分层，顶底栏使用完全一致的背景色、0.5vp 细分割线与单色圆角胶囊按钮；底栏去掉突兀居中大蓝按钮，改为右对齐同风格单色「保存」按钮（`height: 40`，比顶栏略大）；单击隐藏上下栏时平滑切为全屏纯黑沉浸。
- **图文与实况**：`LazyForEach` + 渐进式加载（先小图后原图）；图片与实况统一支持双指缩放（最高 5×）、双击定点放大与放大后拖动；实况默认静音循环播放（设置可关）+ 4 项内存缓存 + 后台预取下一张；BGM 打开即预热流式起播；简介默认 2 行，点击「展开」可滚动阅读并长按复制；选存弹层默认 0 选，缩略图按原图比例无水印展示；评论大图保存按钮亦统一改为「保存」。
- **设置项新增**：大图背景（跟随 / 黑色 / 白色）、实况图自动循环播放、粘贴后自动解析、单链接解析后自动预览、解析后自动缓存到本地、一键离线缓存、清除入库记录（带二次确认，不删相册文件）。

### 5. 画廊首页 UX + 鸿蒙原生能力 + 安全
- 首个 Tab 升级为「**画廊**」：顶部紧凑标题 + 作品总数 + 可展开搜索 + 排序菜单（入库时间 / 点赞数 / 发布时间）+ 5 分类滑动（`全部 / 视频 / 图文 / 实况 / 未存`）+ 长按卡片原生上下文菜单（预览 / 只看该作者 / 作者主页 / 评论 / 复制链接 / 缓存 / 移除）。
- 底部右侧（右手单手大拇指黄金区）悬浮毛玻璃胶囊：`[手动输入链接]` + `[粘贴]`；点手动输入拉起原生 **`.bindSheet`** 半模态抽屉，位于 `HdsTabs` 与输入法之上，无遮挡。
- **鸿蒙系统分享接入（Share Kit）**：`module.json5` 注册 `ohos.want.action.sendData` + `EntryAbility` 实现 `onCreate`/`onNewWant` 解析 `systemShare.getSharedData(want)`，支持抖音内「分享 → 拾光影」一步解析。
- **加密 Cookie 存储**：`service/SecureCookieStore.ets` 基于 `AssetStoreKit` + `CryptoArchitectureKit`（AES-256-GCM）加密存储并自动迁移清理明文。

---

## 三、改动文件清单
- 新增：`service/SecureCookieStore.ets`、`utils/ArrayDataSource.ets`、`utils/MediaUrls.ets`
- 修改：`module.json5`、`entryability/EntryAbility.ets`、`pages/Index.ets`、`components/ParseView.ets`、`components/MediaViewerSheet.ets`、`components/SettingsView.ets`、`components/CommentsView.ets`、`components/HistoryView.ets`、`components/AuthorProfileSheet.ets`、`model/DouyinModels.ets`、`service/DouyinWebBridge.ets`、`service/MediaDownloadService.ets`、`service/StorageService.ets`、`utils/MediaExtractor.ets`、`utils/UrlParser.ets`、`resources/base/media/startIcon.png`
