# 拾光影（HarmonyOS NEXT 客户端）开发与设计交接文档

> **文档最后更新**：2026-12-09（Lumis 2.0 全面焕新：3-Tab 架构 `画廊 / 评论 / 设置` + 全屏沉浸「漫游」层、零残留高速直享、彩色标签与 `HdsColorPicker`、防风控分页评论与原比例缩略图、6 款画册光影与线性/灵动双弹簧）  
> 本文档面向 AI 编程助手与后续开发者，用于在**独立对话**中无缝接手「拾光影」鸿蒙原生客户端的开发、调试与打包工作。  
> **重要说明**：本项目已从原混合仓库 `C:\Workspace\CodeApply\douyin-downloader\harmonyos` 独立拆分至 `C:\Workspace\CodeApply\shiguangying-harmony`，**与 PC 桌面端彻底解耦、独立运行**（无需连接 PC 后端）。

---

## 一、项目基本信息

| 项目项 | 值 / 说明 |
| :--- | :--- |
| **应用名称** | **拾光影 / LumisGlint**（由「抖音下载器」更名而来） |
| **Git 远端** | `origin`：`https://github.com/Mochasu123/LumisGlint-Harmony.git`（主分支 `main`） |
| **Bundle Name** | `com.mochasu.douyindownloader` |
| **项目目录** | `C:\Workspace\CodeApply\shiguangying-harmony` |
| **技术栈** | HarmonyOS NEXT 原生 ArkTS / ArkUI（API `26.0.1`，`UIDesignKit` / `ArkWeb` / `ShareKit` / `AssetStoreKit` / `CryptoArchitectureKit` / `MediaLibraryKit` / `MediaKit` / `ImageKit` / `CoreFileKit` / `NetworkKit`） |
| **入口 Ability** | 主应用 `EntryAbility`（`entryability/EntryAbility.ets`）；系统分享扩展 `ShareAbility`（`shareability/ShareAbility.ets`，`ShareExtensionAbility`） |
| **图标与视觉** | 柔和雾蓝晴空渐变 + 极简白色圆角光圈分层图标 + 288px 超椭圆透明启动图（`AppScope` & `entry`） |
| **外观与动效** | 跟随系统 / 浅色 / 深色（17 组语义化 Token）+ 可选 **「棉纸暖白（Paper）」画册光** + 原生 120Hz **欠阻尼弹簧物理** |
| **真机调试设备** | Huawei Mate 80 Pro（HarmonyOS 7.0.0.130，API 26.0.1；无线调试 `hdc` 部署，签名 HAP：`entry/build/default/outputs/default/entry-default-signed.hap`） |
| **DevEco / SDK 路径** | `C:\Program Files\Huawei\DevEco Studio`（`hdc.exe` 位于 `C:\Program Files\Huawei\DevEco Studio\sdk\default\openharmony\toolchains\hdc.exe`，已从旧路径 `C:\Tools` 迁移） |
| **安全敏感文件** | `build-profile.json5` 内含本机调试签名证书路径与密码，**已写入 `.gitignore`，严禁编辑、暂存或提交到任何仓库**；仓库内提供脱敏模板 `build-profile.example.json5` |

---

## 二、目录与核心源码地图

```text
shiguangying-harmony/
├── .gitignore                        # 屏蔽 build-profile.json5、build/、.hvigor/、oh_modules/
├── build-profile.example.json5       # 构建配置脱敏模板
├── build-profile.json5               # [本地私有] 含真实调试签名配置，严禁改动或提交
├── PROJECT_HANDOFF.md                # 本文档（项目全景交接与调试手册）
├── OPTIMIZATION_NOTES_2026-12-03.md  # 2026-12-03 首轮冷启动/本地优先/查看器重构详录
├── AppScope/
│   ├── app.json5                     # bundleName、versionName
│   └── resources/base/
│       ├── element/string.json       # app_name = "拾光影"
│       └── media/                    # 分层图标 background.png / foreground.png
└── entry/src/main/
    ├── module.json5                  # 权限声明、EntryAbility + ShareAbility (ShareExtensionAbility) 注册
    ├── resources/
    │   ├── base/element/
    │   │   ├── color.json            # 浅色模式 17 项语义配色 Token
    │   │   ├── float.json
    │   │   └── string.json           # EntryAbility_label = "拾光影"
    │   ├── base/media/               # 图标资源 + 288px 圆角 startIcon.png
    │   ├── base/profile/
    │   │   ├── backup_config.json
    │   │   └── main_pages.json       # 页面清单：pages/Index、pages/ShareReceiver
    │   └── dark/element/color.json   # 深色模式 17 项语义配色 Token
    └── ets/
        ├── entryability/
        │   └── EntryAbility.ets      # 应用冷启动、themeMode/paperGlow 同步、Share Want 路由、onBackground 落盘
        ├── entrybackupability/
        │   └── EntryBackupAbility.ets
        ├── shareability/
        │   └── ShareAbility.ets      # ShareExtensionAbility：抖音内「分享 → 拾光影」承载入口（不跳转主 App）
        ├── model/
        │   └── DouyinModels.ets      # 核心模型（AwemeWork 含 tagIds/favorited、GalleryTag、ShareOutcome、StorageSummary、CommentItem、CommentsLoadResult 等）
        ├── pages/
        │   ├── Index.ets             # 主框架（4-Tab HdsTabs `画廊/漫游/评论/设置`、Paper 底层微光、隐藏 ArkWeb 桥、冷启动清理 share_tmp、评论共享磁盘缓存、查看器/作者/标签/存储/灯箱/自适应液态玻璃 Toast）
        │   └── ShareReceiver.ets     # 系统分享扩展页：独立后台解析入库、失败重试/跳转指引、成功直接关闭返回抖音
        ├── components/
        │   ├── ParseView.ets         # 「画廊」Tab 0（6 分类含「收藏」、彩色标签筛选条、2 列画册/3 列纯图切换、纵深视差 Swiper、长按分享/标签/收藏、批量贴标签/直享/缓存/移除、液态玻璃悬浮粘贴胶囊）
        │   ├── DouyinFeedView.ets    # 「漫游」Tab 1（独立一级 Tab 禁外层横滑、双击收藏+120Hz 弹簧红心、长按 2× 倍速、实况内联播放、抖音式底部 66% 评论半屏抽屉+视频顶缩 34%、纯净全屏隐底栏、标签筛选与直享）
        │   ├── CommentPanelContent.ets # 共享评论核心（LazyForEach 虚拟化、`LiquidGlassSegmentBar` 热评/图库丝滑横滑、本地搜词+带图筛选、触底柔和分页、评论图直享/存相册）
        │   ├── CommentsView.ets      # 「评论」Tab 2（画廊封面横滑快切条、折叠搜索框、CommentPanelContent 与支持直享/弹簧缩放的独立灯箱 CommentImageLightbox）
        │   ├── MediaViewerSheet.ets  # 媒体预览页（下拉阻尼回弹关闭、顶部收藏/标签点、底部直享/选存、AVPlayer+XComponent、实况循环/预取、胶片条快跳、BGM 播放与导出）
        │   ├── TagManagerSheet.ets   # 彩色标签与调色器弹窗（单作品/批量贴标/标签库管理、8 枚 iOS 语义色点 + API 26 原生 HdsColorPicker 网格/色谱/滑块）
        │   ├── StorageManageSheet.ets# 存储与本地缓存管理弹窗（替代原「记录」Tab：可视化占用条、视频/图文/失效筛选、搜索、批量清沙箱、清评论缓存、补齐离线缓存）
        │   ├── SettingsView.ets      # 「设置」Tab 3（Apple/HarmonyOS 分组卡片、28vp 彩色图标徽章、可视化主题卡、外观与光影/采集解析/画廊存储/维护重置）
        │   ├── LiquidGlassControls.ets # 共享动效与视觉原语（`computeDepthMotion`、`LiquidGlassSegmentBar`、`SettingsIconBadge`、`ThemeStyleCard`）
        │   ├── AuthorProfileSheet.ets# 作者主页抽屉（资料卡 + 统计 + 3D 弹簧卡片网格 + 分页加载 + 全部导入，完整适配棉纸主题）
        │   └── SpringPaperEffects.ets# 原生静态 PaperAmbientBackdrop 径向微光层 + SpringTouchCard 3D 欠阻尼按压回弹容器
        ├── service/
        │   ├── DouyinWebBridge.ets   # ArkWeb 桌面容器签名桥（含 `runWithCommentGuard` 防风控节流队列：串行并发=1、1.2–2.4s 随机抖动、60s 滑动窗上限、20s 熔断冷却与单页 20 条评论加载）
        │   ├── MediaDownloadService.ets # 下载器（100MB maxLimit、MP4 校验、WebP/HEIC 转 SDR JPEG、60B 实况打包、10s 无损裁帧、直享临时拉取辅助 `downloadSingleAssetToTempDir` / `ensureMergedLivePhotoForShare`）
        │   ├── ShareService.ets      # 系统直享服务（ShareKit 零拷贝共享视频 MP4 / 60B 实况图 / GIF / 静图、与相册保存解耦、cacheDir/share_tmp 三重延时+冷启动自动清零）
        │   ├── SecureCookieStore.ets # 基于 AssetStoreKit 硬件密钥库 + CryptoArchitectureKit AES-256-GCM 的 Cookie 密文存储（旧明文自动迁移清理）
        │   └── StorageService.ets    # 索引/详情拆分存储（持久化 tagIds/favorited、gallery_tags.json、comments_cache/<id>.json 30 作品 24h LRU 磁盘缓存、computeStorageSummary 与跨进程原子写）
        └── utils/
            ├── ArrayDataSource.ets   # LazyForEach 通用 IDataSource 封装
            ├── JsonHelper.ets        # 安全 JSON 提取、sanitizeFileName、sanitizeGalleryTitle（防 401）
            ├── LivePhotoPacker.ets   # 华为/鸿蒙单文件 60B LIVE_ 实况图合并/拆包、MP4 多轨时长解析与纯 ArkTS moov 无损裁帧
            ├── MediaExtractor.ets    # 抖音 JSON 提取（无水印 JPEG/高码率视频过滤、H264 实况优先、配乐/评论/语音统计）
            ├── MediaUrls.ets         # 封面/缩略图/原图 URL 优选、抖音链接过期检测、渐进解码 sourceSize 计算
            ├── ThemeAndSpring.ets    # 棉纸暖白（Paper）语义色板函数 + 原生 120Hz 欠阻尼弹簧曲线与非对称 TransitionEffect 构建器
            └── UrlParser.ets         # 分享口令提取、短链 RCP 重定向解析（带内存缓存）、作品/用户/合集/音乐路由识别
```

---

## 三、核心架构与已验证设计决策

### 1. 抖音签名请求桥接：`DouyinWebBridge` + 隐藏 `<Web>`
- **无服务端纯端上签名**：在 `Index.ets` 最底层挂载延迟初始化的 `<Web src="about:blank">`（冷启动首帧遮罩退出后再挂载，避免阻塞首帧；平常 `zIndex(0)`、`opacity(0)`、`enabled(false)`、`hitTestBehavior(HitTestMode.None)`，UA 设为桌面 Chrome），直连 `https://www.douyin.com/jingxuan`，并在 `onPageBegin` 阶段即启动风控 SDK（`bdms` / `byted_acrawler`）及 `window.fetch` hook 就绪探针，就绪耗时 ~3.5s。
- **传输与稳定性加固**：
  - 64KB 主动分片推送（`onFetchChunk`），避免单次 `runJavaScript` 大返回值截断；
  - 针对冷启动或瞬态网络导致的 `Failed to fetch` / `HTTP 403`，内置 **3 次自动重试**与 `window.fetch` hook 就绪校验，显著降低偶发报错；
  - 非验证码态通过 `onInterceptRequest` 拦截 `douyinvod.com` / `bytevcloud.com` / `.mp4` / `.m4s` / `.flv`，阻止后台 `/jingxuan` 偷跑视频流量与算力；
  - 检测到验证码 `iframe` 时将 `<Web>` 升至 `zIndex(95)` 供用户过滑块，通过后自动复发请求。
- **Cookie 安全与校验策略**：由 `SecureCookieStore.ets` 使用 `AssetStoreKit` + AES-256-GCM 密文落盘 `saved_cookies.enc`（自动迁移并清理历史明文）；校验通过后本地缓存 **15 天**（`COOKIE_REVERIFY_INTERVAL_MS`），避免每次启动打扰。
- **防拖拽劫持四重加固**：`<Web>` 开启 `.fileAccess(false)` + `.allowDrop(null)` + `onLoadIntercept` 拦截 `file://`/`data:`；全应用 `Image` 统一 `.draggable(false)`；桥接层检测到容器偏离 `douyin.com` 自动 `refreshBridge()` 重试。

### 2. 抖音系统分享不跳 App 后台入库：`ShareExtensionAbility`
- **交互链路**：在抖音点击「分享 → 拾光影」时，系统拉起独立扩展进程 `ShareAbility` → `pages/ShareReceiver.ets`，原地静默完成短链解析、作品拉取与离线缓存。
  - **解析成功**：通过 `StorageService` 的跨进程原子写（`writeTextFileAtomicSync`：`tmp` + `renameSync`）写入作品与跨进程同步队列，随后调用 `session.terminateSelfWithResult({ resultCode: systemShare.ShareAbilityResultCode.CLOSE })` **直接关闭整个系统分享面板回到抖音**（不再退回系统分享菜单）；主 App 下次切回前台时在 `Index.ets` 自动回放同步队列刷新画廊。
  - **解析失败**：停留弹窗给出明确错误原因，提供「重试」与「前往拾光影查看」按钮。
- **已知系统边界**：经 SDK `.d.ts` 与真机 `hilog` 验证，HarmonyOS 系统 `SystemShareModalIndex` 强制以外层 `SheetSize.LARGE` 承载 `ShareExtensionAbility`，目前三方扩展无公开 API 将外层系统弹窗高度限制为 `Medium`，属系统框架限制。

### 3. 本地优先存储与实况图（Moving Photo）全链路
- **冷启动加速与永不过期画廊**：
  - 数据拆分为轻量索引 `gallery_index.json`（~107KB，不含 `assets[]`）+ 单作品详情 `works/<awemeId>.json`（按需 `<1ms` 水合）+ 本地永久封面 `covers/<awemeId>.jpg`；首屏冷启动 ~82ms。
  - 默认开启 `解析后自动缓存到本地`（设置页可切换，并提供「一键离线缓存全部未下载作品」），解析即自动后台缓存无水印原图/高码率视频/实况/配乐，彻底消除抖音 CDN 链接过期；同时在画廊卡片上移除了冗余的右下角「已缓存」角标。
- **纯净媒体过滤与静图纠偏**：`MediaExtractor.ets` 剔除 `.webp` 与带水印 URL（`playwm`），仅保留无水印原生 JPEG 与最高清前 1–2 档视频流；实况视频优先 H.264（`preferH264 = true`）。`MediaDownloadService.ets` 统一将 WebP/HEIC 静图转码为标准 SDR JPEG（`quality: 95`、`PackingDynamicRange.SDR`）并对历史误存缓存自动自愈，解决抖音评论区拒收 `image/webp` 问题。
- **单文件 60B 实况打包与 10 秒上限无损裁帧（`LivePhotoPacker.ets`）**：
  - 沙箱单文件 `[JPEG] + [MP4] + [60B ASCII Trailer]`，写入系统相册前拆到 `cacheDir` 通过 `SaveButton` 写入 `PhotoSubtype.MOVING_PHOTO`；
  - `sanitizeGalleryTitle()` 清洗非法标题并在标题类 `401` 时回退纯 ASCII；
  - 针对 HarmonyOS `0 < duration ≤ 10s` 校验：轻微超时（`≤ 10.5s` 或视频轨 `≤ 10s` 且总时长 `≤ 11.5s`）在 `moov` 层纯 ArkTS 无损裁帧至 `≤ 10000ms`（必要时 `9900ms` 重试）；长视频自动回退完整 `PhotoType.VIDEO` 写入相册。

### 4. 核心 UI / 交互架构（Lumis 2.0）
- **3-Tab 极简导航 + 全屏沉浸「漫游」层**：主界面采用 API 26 `HdsTabs`（`0: 画廊 / 1: 评论 / 2: 设置`，原「记录」Tab 退役为设置内「存储与缓存管理」弹窗；`ShareReceiver.ets` 设置跳转同步对齐 `openTab: 2`）。「漫游」（`DouyinFeedView.ets`）保留全部完整功能并作为 `zIndex(30)` 独立全屏层覆盖底栏（从画廊顶栏「漫游」胶囊或长按卡片「从这里开始漫游」进入，顶部极简 `<` 或侧滑退出并完整保留画廊滚动位置），彻底避免嵌套在横向 Tab 容器中与多图横滑抢手势。
- **评论页缩略图原比例防畸变**：HarmonyOS `Image.sourceSize({ width, height })` 会按指定像素强制非等比拉伸解码，因此评论页顶部封面快切条（`CommentsView.ets`）、单条评论/楼中楼配图与 3 列评论图库（`CommentPanelContent.ets`）全部移除固定正方形/定比 `sourceSize`，改用 `.autoResize(true)` + `.objectFit(ImageFit.Cover)`；单图评论配图按 `img.width / img.height` 真实比例自适应容器（0.58–1.65 限幅）；`MediaUrls.ets` 在宽高未知时回退 `NO_RESIZE` 绝不硬拉正方形。
- **零残留高速系统直享（`ShareService.ets`）**：严格按原介质分享（视频→MP4、实况→华为 60B 单文件 Moving Photo JPEG、GIF→GIF、静图→JPEG/PNG）；已缓存文件零拷贝 `fileUri` + 零解码 `thumbnailUri` 走 HarmonyOS `ShareKit`（多图批量自动使用 `SharePreviewMode.DEFAULT` 轻量预览并发准备，加速系统分享面板与应用列表浮出）；未缓存文件落 `cacheDir/share_tmp` 并在 `dismiss`/`shareCompleted` +9s、90s 兜底及冷启动自动清空；完全独立于相册保存。
- **画廊首页（`ParseView.ets`）& 彩色标签系统（`TagManagerSheet.ets`）**：
  - 6 分类（`全部 / 收藏 / 视频 / 图文 / 实况 / 未存`）× 彩色标签组合筛选，支持 2 列画册 / 3 列纯图切换；长按菜单已移除多余「预览作品」，多图分享明确提示批量项数（非压缩打包，而是系统多文件批量分享）；
  - iOS 风格 8 枚语义色点 + API 26 原生 `HdsColorPicker`（网格/色谱/滑块 + 常用色持久化）；
  - 右下悬浮快捷粘贴胶囊采用高不透明磨砂底（`rgba(...,0.95)` + `BlurStyle.COMPONENT_THICK`）配高对比 `#0A59F7` 安全控件 `PasteButton`，彻底避免背景卡片文字透底干扰。
- **一级「漫游」Tab（`DouyinFeedView.ets`）**：
  - 进入自动隐底栏实现真全屏铺满，顶部左上角提供半透玻璃返回钮；**双击画面 = 收藏**（触点 120Hz 弹簧红心），**长按边缘 = 2.0× 倍速**，图文实况内联播放；
  - 点评论弹出抖音式 66% 底部磨砂半屏抽屉，上方视频平滑缩至 34% 并继续播放；AVPlayer `videoScaleType` 在 `prepared` 态设置。
- **防风控评论系统（`DouyinWebBridge.ets` + `CommentPanelContent.ets` + `CommentsView.ets`）**：
  - 单次请求固定 1 页 20 条，`LazyForEach` 虚拟化 + 触底按需翻页；`runWithCommentGuard` 串行队列（并发=1、1.2–2.4s 随机抖动、60s 上限 12 次、20s 冷却熔断）+ 30 作品 / 24h 磁盘共享缓存。
- **媒体查看器（`MediaViewerSheet.ets`）& 设置/存储（`SettingsView.ets` + `StorageManageSheet.ets`）**：
  - 顶栏作者胶囊自适应省略（`layoutWeight(1)`），确保 `[1/N]`、收藏、标签与**「评论」按钮**永不溢出；多图底栏将**「选存」置于缩略图行左侧**、**分辨率置于左下角**、右侧保留分享与保存；
  - 缩略图采用专用 144px 解码上限（`filmstripSourceSize`）+ 拖动期 55ms 节流合并同步 + 停滑后才触发实况加载 + 本地图片消除双层重复解码 + 去除 240ms 人为延迟，弹窗浮出与缩略图拖滑达 120fps 顺滑体验。

### 5. 6 款画册光影质感与原生 120Hz 双弹簧物理
沉淀在 [ThemeAndSpring.ets](entry/src/main/ets/utils/ThemeAndSpring.ets) 与 [SpringPaperEffects.ets](entry/src/main/ets/components/SpringPaperEffects.ets)：
- **6 款画册光影质感（`GalleryAmbientTheme`）**：
  - 在 **设置 → 外观与光影 → 画册光影质感** 2×3 卡片阵中选择：**晴空纯净**（现代雾蓝）、**棉纸暖白**（杏青双角宣纸光）、**雾霭青瓷**（宋瓷冰青冷玉）、**晚樱柔粉**（暮樱丝绸香槟霞）、**暮林松影**（晨雾苔绿麦穗光）、**月光石板**（北欧银蓝美术馆）；全部采用原生静态 GPU 多层 `radialGradient`（静止 0% 空转），联动全应用底色、卡片半透、细线边框、墨色与底栏遮罩；深色模式、查看器与「漫游」始终保持纯色零偏色画布。
- **双弹簧物理模式（`MotionSpringStyle`）**：
  - 在 **设置 → 外观与光影 → 交互弹簧物理** 随时切换 **灵动轻弹**（欠阻尼弹性微回弹）与 **线性弹簧**（临界阻尼平滑直达、零回弹晃动），即时同步覆盖 `SpringTouchCard`、所有 `Swiper`、`LiquidGlassSegmentBar` 与弹窗/抽屉转场。

---

## 四、编译、真机部署与调试 SOP

> **Shell 注意事项**：本机默认终端为 **Windows PowerShell 5.1**，不支持 `&&` / `||`，命令拼接统一用 `;`；且 `devecocli` 会将部分常规信息输出到 stderr，在 PowerShell 5.1 下直接调用易误触发错误中断，务必通过 `cmd /c` 重定向日志。

### 1. 编译签名 HAP 包
```powershell
Set-Location "C:\Workspace\CodeApply\shiguangying-harmony"
cmd /c "devecocli build > build.log 2>&1"
$LASTEXITCODE
Get-Content build.log -Tail 40
```
编译产物：`C:\Workspace\CodeApply\shiguangying-harmony\entry\build\default\outputs\default\entry-default-signed.hap`

### 2. 无线调试连接、安装、拉起与抓日志
> **注意**：直接调用 SDK 的 `hdc.exe`（路径已迁至 `C:\Program Files\Huawei\DevEco Studio\...`），不要用 `devecocli device`/`run`；无线调试易断开，每组命令前建议先执行 `tconn`。将 `<PORT>` 替换为手机当前无线调试端口（最近一次使用为 `192.168.3.4:44487`）。若手机处于锁屏状态，`aa start` 会返回错误码 `10106102`，此时请勿循环重试，提示用户解锁即可。

```powershell
$hdc = "C:\Program Files\Huawei\DevEco Studio\sdk\default\openharmony\toolchains\hdc.exe"
$t = "192.168.3.4:<PORT>"
& $hdc tconn $t
& $hdc -t $t install -r "C:\Workspace\CodeApply\shiguangying-harmony\entry\build\default\outputs\default\entry-default-signed.hap"
& $hdc -t $t shell aa force-stop com.mochasu.douyindownloader
& $hdc -t $t shell hilog -r
& $hdc -t $t shell aa start -a EntryAbility -b com.mochasu.douyindownloader
Start-Sleep -Seconds 3
& $hdc -t $t shell "pidof com.mochasu.douyindownloader"
& $hdc -t $t shell "hilog -x | grep -iE 'DouyinBridge|DouyinMedia|DouyinTabs|DouyinFeed|ShareAbility|ShareReceiver|JS_ERROR|RuntimeError' | tail -n 30"
```

### 3. 截屏与 UI 布局树排查
```powershell
& $hdc -t $t shell "snapshot_display -f /data/local/tmp/check.jpeg"
& $hdc -t $t file recv /data/local/tmp/check.jpeg ".\check.jpeg"
& $hdc -t $t shell "rm -f /data/local/tmp/check.jpeg"
# 如需读取控件坐标树（避免在用户正在操作手机时注入 uitest 点击）：
& $hdc -t $t shell "uitest dumpLayout -p /data/local/tmp/layout.json"
& $hdc -t $t file recv /data/local/tmp/layout.json ".\layout.json"
```

---

## 五、版本演进与后续可推进方向

### 近期已交付里程碑（已推送 `origin/main`）
- **`6cc795c`（2026-12-03）**：本地优先拆分存储、自动后台离线缓存、无水印高码率过滤、`AVPlayer + XComponent` 查看器重构、AssetStoreKit 加密 Cookie、画廊首页升级与冷启动优化（详见 [OPTIMIZATION_NOTES_2026-12-03.md](OPTIMIZATION_NOTES_2026-12-03.md)）。
- **`2f924ad`（2026-12-05）**：新增 `ShareExtensionAbility`（抖音系统分享原地静默解析并自动关窗回抖音、冷启动 3 次自动重试防 403/Failed to fetch）、修复单/多图缩放与逐页动态分辨率、移除画廊右下角「已缓存」角标。
- **`0e8155c`（2026-12-06）**：新增全屏沉浸「刷抖音模式」（覆盖隐藏底部 Tab 栏、视频/图文配乐单击暂停、多图横滑防串页、状态栏文字自适应）、可选「棉纸暖白（Paper）」画册光影主题、原生 120Hz 欠阻尼弹簧物理（卡片 3D 按压回弹 + 全局非对称转场）、柔和切页曲线、记录页三分类左右滑与「多选」按钮防截断修复。

- **`Lumis 2.0`（2026-12-10）**：精简底栏为 3-Tab（`画廊 / 评论 / 设置`）并将原「记录」Tab 重构为设置内 `StorageManageSheet`；新增零残留高速原介质系统直享 `ShareService`；新增画廊彩色标签系统（8 预设 + API 26 `HdsColorPicker`）；完善全屏沉浸「漫游」层（双击收藏红心、长按 2× 倍速、内联实况、`RoamGallerySwiper` 多图顺滑横滑、抖音式底部半屏评论抽屉与无框排版顶栏）；重构防风控单页评论引擎 + 30 作品磁盘缓存 + `LazyForEach` + 原比例评论配图；新增 6 款画册光影质感与线性/灵动双弹簧物理，优化大图预览页布局与 120fps 缩略图、180ms 极速冷启动。

### 后续可推进方向
- 合集 / 音乐页专属解析入口优化与离线单文件实况导入相册工具。
- 若继续维护 Git 仓库，注意每次提交前执行 `git checkout -- oh-package-lock.json5` 丢弃构建工具偶发写入的 `addonSdk: false` 锁文件噪音，且**永远不要改动或提交 `build-profile.json5`**。

---

## 六、新对话开场白模板（可直接复制发给新对话）

> 请将工作目录锁定在独立鸿蒙项目 `C:\Workspace\CodeApply\shiguangying-harmony`，先阅读根目录的 [PROJECT_HANDOFF.md](PROJECT_HANDOFF.md) 了解最新架构、编译与真机调试规范，不要改动或提交 `build-profile.json5`。手机无线调试端口是 `192.168.3.4:<PORT>`，我们这次要做的任务是：……
