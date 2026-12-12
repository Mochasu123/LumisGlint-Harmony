# 拾光影（HarmonyOS NEXT 客户端）开发与设计交接文档

> **文档最后更新**：2026-12-13（Lumis 2.5 全面焕新：原生 C++17 OpenGL ES 3.0 实时流光与冰水碎裂 NDK 引擎 `libglintshader.so`、全页无边界实时流光底图、2-Tab `画廊 / 评论` + 右上角齿轮「设置」全屏层、画廊三态视图含 120Hz 王者万象棋质感「炫光大卡」+ 音视频自动播 + 真随机洗牌 + 冰水碎裂离场 + 长按 3D 透视抖动菜单、网格 6 维排序含随机、大图「流光背景」画布、隐藏粘贴框开关、4 阶线性马达触感与液态玻璃动效组件库）  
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
| **技术栈** | HarmonyOS NEXT 原生 ArkTS / ArkUI + NDK C++17 / OpenGL ES 3.0 / EGL（API `26.0.1`，`libglintshader.so`、`UIDesignKit` / `ArkWeb` / `ShareKit` / `AssetStoreKit` / `CryptoArchitectureKit` / `MediaLibraryKit` / `MediaKit` / `ImageKit` / `CoreFileKit` / `NetworkKit` / `SensorServiceKit` / `BasicServicesKit`） |
| **入口 Ability** | 主应用 `EntryAbility`（`entryability/EntryAbility.ets`）；系统分享扩展 `ShareAbility`（`shareability/ShareAbility.ets`，`ShareExtensionAbility`） |
| **图标与视觉** | 柔和雾蓝晴空渐变 + 极简白色圆角光圈分层图标 + 288px 超椭圆透明启动图（`AppScope` & `entry`） |
| **外观与动效** | 跟随系统 / 浅色 / 深色（17 组语义 Token）+ 6 款浅/深双套实时 OpenGL ES 3.0 流光 Shader 主题 + 经典实色/透底晶格双卡片模式 + 灵动/线性 120Hz 双弹簧物理 + 4 阶线性马达触觉 |
| **真机调试设备** | Huawei Mate 80 Pro（HarmonyOS 7.0.0.130，API 26.0.1；无线调试 `hdc` 部署，签名 HAP：`entry/build/default/outputs/default/entry-default-signed.hap`） |
| **DevEco / SDK 路径** | `C:\Program Files\Huawei\DevEco Studio`（`hdc.exe` 位于 `C:\Program Files\Huawei\DevEco Studio\sdk\default\openharmony\toolchains\hdc.exe`，已从旧路径 `C:\Tools` 迁移） |
| **安全敏感文件** | 根目录 `build-profile.json5` 内含本机调试签名证书路径与密码，**已写入 `.gitignore`，严禁编辑、暂存或提交到任何仓库**；仓库内提供脱敏模板 `build-profile.example.json5`（注：模块级 `entry/build-profile.json5` 仅含 CMake NDK 与构建选项，不含密钥，正常随仓管理） |

---

## 二、目录与核心源码地图

```text
shiguangying-harmony/
├── .gitignore                        # 屏蔽根 build-profile.json5、build/、.hvigor/、oh_modules/、.cxx/
├── build-profile.example.json5       # 构建配置脱敏模板
├── build-profile.json5               # [本地私有] 含真实调试签名配置，严禁改动或提交
├── PROJECT_HANDOFF.md                # 本文档（项目全景交接与调试手册）
├── OPTIMIZATION_NOTES_2026-12-03.md  # 2026-12-03 首轮冷启动/本地优先/查看器重构详录
├── AppScope/
│   ├── app.json5                     # bundleName、versionName
│   └── resources/base/
│       ├── element/string.json       # app_name = "拾光影"
│       └── media/                    # 分层图标 background.png / foreground.png
└── entry/
    ├── build-profile.json5           # 模块构建配置（externalNativeOptions 指向 CMakeLists.txt，-std=c++17 -O2）
    ├── oh-package.json5              # 模块依赖（注册本地 NDK 类型包 libglintshader.so）
    ├── oh-package-lock.json5         # 模块依赖锁（锁定 libglintshader.so）
    └── src/main/
        ├── module.json5              # 权限声明（含 ohos.permission.VIBRATE）、EntryAbility + ShareAbility 注册
        ├── cpp/                      # 原生 C++17 OpenGL ES 3.0 流光 & 冰水碎裂 NDK 渲染引擎
        │   ├── CMakeLists.txt        # 编译 libglintshader.so（链接 ace_napi / EGL / GLESv3 / native_window / hilog_ndk）
        │   ├── glintshader.cpp       # 单 EGLContext 多 Surface 独立 60fps 渲染线程、6 套浅/深流光着色器、冰水碎裂离场着色器
        │   └── types/libglintshader/
        │       ├── index.d.ts        # N-API ArkTS 类型声明（attachSurface / resize / update / detach / attachShatterSurface / triggerShatter）
        │       └── oh-package.json5
        ├── resources/
        │   ├── base/element/
        │   │   ├── color.json        # 浅色模式 17 项语义配色 Token
        │   │   ├── float.json
        │   │   └── string.json       # EntryAbility_label = "拾光影"
        │   ├── base/media/           # 图标资源 + 288px 圆角 startIcon.png
        │   ├── base/profile/
        │   │   ├── backup_config.json
        │   │   └── main_pages.json   # 页面清单：pages/Index、pages/ShareReceiver
        │   └── dark/element/color.json # 深色模式 17 项语义配色 Token
        └── ets/
            ├── entryability/
            │   └── EntryAbility.ets  # 应用冷启动、themeMode/galleryTheme/translucentCards/hapticFeedback 同步、Share Want 路由、onBackground 落盘
            ├── entrybackupability/
            │   └── EntryBackupAbility.ets
            ├── shareability/
            │   └── ShareAbility.ets  # ShareExtensionAbility：抖音内「分享 → 拾光影」承载入口（不跳转主 App）
            ├── model/
            │   └── DouyinModels.ets  # 核心模型（WorkSortMode 6 维排序、GalleryViewMode 三态、ViewerTheme 含 'shader'、AppPreferences 含 hidePasteCapsule/translucentCards/hapticFeedback）
            ├── pages/
            │   ├── Index.ets         # 主框架（根部 zIndex(0) 全屏 60fps LivingShaderBackdrop、2-Tab 透明底栏 `画廊/评论`、zIndex(30) 漫游层、zIndex(35) 全屏设置层、查看器/作者/标签/存储/灯箱、GlassToasterOverlay）
            │   └── ShareReceiver.ets # 系统分享扩展页：独立后台解析入库、失败重试/跳转指引、成功直接关闭返回抖音
            ├── components/
            │   ├── ParseView.ets     # 「画廊」Tab 0（透明浮顶栏滚动渐隐/展开、右上角设置齿轮+红点、2列/3列/炫光大卡三态切换、6 维排序与大卡顶栏真随机洗牌按钮、GalleryWorkCard 长按 3D 透视抖动菜单、可隐藏的粘贴胶囊）
            │   ├── TalentCardShowcase.ets # 120Hz 王者万象棋质感「炫光大卡」舞台（三槽位纯 GPU 变换、~38vp 左右邻卡探出、纳秒级 Fisher-Yates 真随机洗牌、XComponentType.TEXTURE 视频带声自动播、图文 BGM 自动播、0.34x 截图驱动 GLES 3.0 冰水碎裂离场）
            │   ├── LivingShaderBackdrop.ets # 双轨动态背景组件（'header'/'preview' 走原生 GLES 3.0 XComponent(TEXTURE)，'ambient' 走 taskpool 静态烘焙纹理）
            │   ├── ShaderWorker.ets  # @Concurrent taskpool 后台静帧 GPU 氛围纹理烘焙器（computeGlintShaderBuffer）
            │   ├── GlassMotionKit.ets # 液态玻璃动效组件库（GlassToasterOverlay 含 4s 撤销胶囊、GlassSwapText、GlassReelCounter、GlassCheckbox、GlassSlideToConfirm、GlassConfirmModal、GalleryGlassSearchBar）
            │   ├── DouyinFeedView.ets # 全屏沉浸「漫游」层（双击收藏+120Hz 弹簧红心、长按 2× 倍速、实况内联播、抖音式 66% 评论半屏抽屉、textShadow 无框字形投影）
            │   ├── CommentPanelContent.ets # 共享评论核心（LazyForEach 虚拟化、LiquidGlassSegmentBar、本地搜词+带图筛选、触底分页、评论图直享/存相册）
            │   ├── CommentsView.ets  # 「评论」Tab 1（透明浮顶栏、Row 1 标题+操作与 Row 2 限宽 2 行可展开作品简介防重叠、封面快切条、紧凑磨砂空态卡与灯箱）
            │   ├── MediaViewerSheet.ets # 媒体预览页（4 档画布含 'shader' 透明流光背景、下拉阻尼回弹关闭、顶部收藏/标签/评论、底栏选存/直享/保存、AVPlayer+XComponent、胶片条快跳、BGM 播放导出）
            │   ├── TagManagerSheet.ets # 彩色标签与调色器弹窗（单作品/批量贴标、8 枚 iOS 语义色点 + API 26 原生 HdsColorPicker + 滑动行删除与弹窗确认）
            │   ├── StorageManageSheet.ets # 存储与本地缓存管理弹窗（可视化占用条、筛选搜索、批量清沙箱、清评论缓存、补齐离线缓存、弹窗内嵌确认框）
            │   ├── SettingsView.ets  # 全屏「设置」层（由画廊右上角齿轮进入，顶部 `<` 返回 + Lumis 2.5 徽标、6 款实时 GLES 主题预览卡、晶格卡片/触觉/4 档大图画布/隐藏粘贴框开关、滑动确认危险操作）
            │   ├── LiquidGlassControls.ets # 共享动效与视觉原语（computeDepthMotion、LiquidGlassSegmentBar、SettingsIconBadge、ThemeStyleCard 实时 GLES 预览、SwipeableGlassRow）
            │   ├── AuthorProfileSheet.ets # 作者主页全屏抽屉（透明承接底层全屏流光、资料卡 + 统计 + 3D 弹簧卡片网格 + 分页加载 + 全部导入）
            │   └── SpringPaperEffects.ets # 原生静态径向微光回退层 + SpringTouchCard 3D 欠阻尼按压回弹容器
            ├── service/
            │   ├── DouyinWebBridge.ets # ArkWeb 桌面容器签名桥（含 runWithCommentGuard 防风控节流队列、64KB 分片传输、3 次自动重试、验证码自动提层）
            │   ├── MediaDownloadService.ets # 下载器（100MB maxLimit、MP4 校验、WebP/HEIC 转 SDR JPEG、60B 实况打包、10s 无损裁帧、直享临时拉取）
            │   ├── ShareService.ets  # 系统直享服务（ShareKit 零拷贝共享视频 MP4 / 60B 实况图 / GIF / 静图、cacheDir/share_tmp 三重自动清零）
            │   ├── SecureCookieStore.ets # 基于 AssetStoreKit 硬件密钥库 + CryptoArchitectureKit AES-256-GCM 的 Cookie 密文存储
            │   └── StorageService.ets # 索引/详情拆分存储（持久化 tagIds/favorited、galleryViewMode/translucentCards/hapticFeedback/hidePasteCapsule、30 作品 24h 评论缓存与跨进程原子写）
            └── utils/
                ├── ArrayDataSource.ets # LazyForEach 通用 IDataSource 封装
                ├── HapticHelper.ets  # 4 阶线性马达触觉反馈引擎（tick / light / medium / heavy，遵循 hapticFeedback 开关）
                ├── JsonHelper.ets    # 安全 JSON 提取、sanitizeFileName、sanitizeGalleryTitle（防 401）
                ├── LivePhotoPacker.ets # 华为/鸿蒙单文件 60B LIVE_ 实况图合并/拆包、MP4 多轨时长解析与纯 ArkTS moov 无损裁帧
                ├── MediaExtractor.ets # 抖音 JSON 提取（无水印 JPEG/高码率视频过滤、H264 实况优先、配乐/评论/语音统计）
                ├── MediaUrls.ets     # 封面/缩略图/原图 URL 优选、抖音链接过期检测、渐进解码 sourceSize 计算
                ├── ThemeAndSpring.ets # 6 款浅/深光影语义色板、TalentFoilPalette 炫光金属渐变、themeOnShaderInk、双弹簧物理与非对称转场
                └── UrlParser.ets     # 分享口令提取、短链 RCP 重定向解析、作品/用户/合集/音乐路由识别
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

### 4. 核心 UI / 交互架构（Lumis 2.5）
- **全页底层实时流光 + 2-Tab 极简底栏 + 右上角「设置」全屏层**：
  - `Index.ets` 在根部 `zIndex(0)` 铺满单一 60fps `LivingShaderBackdrop`（与所有页面共用同一 EGL Surface，零重复开销），主界面底栏精简为 **2-Tab** API 26 `HdsTabs`（`0: 画廊 / 1: 评论`，透明 `maskColor: '#00000000'`）；画廊、评论、作者主页、设置及大图查看器（`shader` 模式）中未被作品/控件占据的区域全部自然透出流动光影。
  - 原「设置」Tab 迁出为 `zIndex(35)` 全屏独立覆层（从画廊顶栏右上角齿轮 `sys.symbol.gearshape_fill` 进入，带 Cookie 未验琥珀色小点；`ShareReceiver.ets` 跳转 `openTab >= 2` 自动打开设置层），「漫游」（`DouyinFeedView.ets`）继续作为 `zIndex(30)` 独立全屏层覆盖底栏。
- **画廊三态视图与「炫光大卡」（`ParseView.ets` + `TalentCardShowcase.ets`）**：
  - 支持 **2 列画册（`album`）→ 3 列纯图（`compact`）→ 1 卡「炫光大卡」（`card`）** 循环切换，顶栏悬浮透明随滚动渐变折展。
  - **2/3 列网格增强**：支持 6 维排序（入库时间倒序/正序、发布时间倒序/正序、点赞优先、**随机排列 `random`**）；独立 `GalleryWorkCard` 组件在长按时触发 **3 拍 3D 透视抖动动画（~210ms）** 后再弹出上下文菜单；设置中新增 **「隐藏首页右下角粘贴框」（`hidePasteCapsule`）** 开关，隐藏时同步自动居中大卡底部导航胶囊。
  - **120Hz 王者万象棋质感「炫光大卡」（`TalentCardShowcase.ets`）**：
    - 采用三槽位响应式 `@Component` 舞台（`TalentPeekCard` + `TalentHeroCard` + `TalentCardDeckView`），左右相邻卡探出 ~38vp，拖拽与翻页仅做纯 GPU 属性变换（`translate` / `scale` / `rotateY` / `opacity`），彻底消除父级 `@State` 重绘渐变/阴影导致的掉帧；大卡周遭底层仅叠加柔和影院暗角（`0.11–0.24`），保留流光层次与主题墨色一致的状态栏。
    - **真随机洗牌**：每次切入大卡或点击顶栏 `🔀` 按钮（大卡模式下替换排序按钮位）均使用 `systemDateTime.getTime(true)` 纳秒熵 + Xorshift + `Math.random()` 执行 Fisher-Yates 洗牌，且避开与上次首卡重复。
    - **音视频自动播放**：视频卡使用 `XComponentType.TEXTURE` 内联自动带声播放（自适应横/竖屏缩放，切卡时严格 `await pendingVideoRelease` 释放旧 `AVPlayer` 杜绝 `5400102` 报错）；图文卡自动带声播放背景配乐并支持右下角静音切换。
    - **原生 GLES 3.0 冰水碎裂离场特效**：静默预捕获活跃卡片 `0.34x` `componentSnapshot`（BGRA→RGBA 通道换序），划走或点击 `<`/`>` 翻页时直接送入 `libglintshader.so` 的 `triggerShatter`，在透明 `XComponent(TEXTURE)` 覆层上将卡片实时碎裂成带色散的 Voronoi 冰晶并融化为冰水顺着滑动方向流走（0.76s + Reinhard 高光柔和压制防过曝）。
- **大图预览页（`MediaViewerSheet.ets`）& 4 档查看画布**：
  - 设置 → 大图查看画布扩展为 **4 档**：`跟随外观（auto）/ 流光背景（shader）/ 纯黑影院（dark）/ 纯白留白（light）`。选择 **流光背景** 时，主舞台透明隐藏底层 Tab 栏以无损透出根部实时流光，顶栏与底栏切换高可读半透磨砂胶囊；其余保持 120fps 缩略图节流、顶栏 `layoutWeight(1)` 防溢出与底栏「选存/分辨率/分享/保存」布局。
- **评论页（`CommentsView.ets` + `CommentPanelContent.ets`）& 漫游层（`DouyinFeedView.ets`）精修**：
  - 评论页顶栏透明承接全屏流光，并将 **Row 1（标题+操作按钮）** 与 **Row 2（独立限宽多行作品简介，最多 2 行折叠并配 `展开/收起` 胶囊）** 分行布局，彻底解决长标题与右上角按钮重叠问题；空态卡改用紧凑磨砂卡片，评论缩略图延续 `.autoResize(true)` + 原比例防畸变策略与 `runWithCommentGuard` 防风控节流队列（30 作品 / 24h 磁盘缓存）。
  - 漫游层将所有 `Text.shadow()` 替换为紧贴字形的 `.textShadow()`，并移除裸 `SymbolGlyph` 上的 `.shadow()`，彻底消除文字与图标外圈矩形方框；保留双击收藏 120Hz 红心、长按 2× 倍速、实况内联播与 66% 底部评论半屏抽屉。
- **液态玻璃动效组件库（`GlassMotionKit.ets`）& 4 阶线性马达触感（`HapticHelper.ets`）**：
  - 沉淀 `GlassToasterOverlay`（4 秒撤销胶囊 + `GlassToastBus`）、`GlassSwapText`、`GlassReelCounter`、`GlassCheckbox`、`GlassSlideToConfirm`（危险操作滑动确认）、`GlassConfirmModal`、`GalleryGlassSearchBar`；全链路接入 `HapticHelper` 4 阶震感（`tick / light / medium / heavy`，支持设置页一键关闭）。
- **零残留高速系统直享（`ShareService.ets`）& 彩色标签（`TagManagerSheet.ets`）**：
  - 严格按原介质分享（视频→MP4、实况→华为 60B 单文件 Moving Photo JPEG、GIF→GIF、静图→JPEG/PNG）；已缓存零拷贝 `fileUri` 走 `ShareKit`，未缓存落 `cacheDir/share_tmp` 三重自动清零；8 枚 iOS 语义色点 + API 26 `HdsColorPicker` + `SwipeableGlassRow` 左滑删除。

### 5. 原生 C++17 OpenGL ES 3.0 流光引擎、冰水碎裂 Shader 与 120Hz 双弹簧
沉淀在 [glintshader.cpp](entry/src/main/cpp/glintshader.cpp)、[LivingShaderBackdrop.ets](entry/src/main/ets/components/LivingShaderBackdrop.ets)、[ShaderWorker.ets](entry/src/main/ets/components/ShaderWorker.ets) 与 [ThemeAndSpring.ets](entry/src/main/ets/utils/ThemeAndSpring.ets)：
- **原生 NDK `libglintshader.so` 渲染架构**：
  - 单 `EGLContext` + 多 `EGLSurface` 独立 C++ 渲染线程（60fps、`eglSwapInterval(0)`），前台背景与设置页预览卡复用同一上下文；当无活跃动画或切后台时通过 `std::condition_variable::wait` 彻底休眠（**0% 静止 CPU/GPU 功耗**）；画布分辨率按真实竖屏比例上限 `≤ 1280px` 缩放避免拉伸畸变。
  - **6 款浅/深双套实时流光着色器（`GalleryAmbientTheme`）**：`0: sky（晴空纯净）`、`1: paper（流光宣纸）`、`2: celadon（雾光玉青）`、`3: blossom（丝绒绯红）`、`4: sage（树影年轮）`、`5: slate（月光石板）`。搭配设置内 **「透底晶格卡片」（`translucentCards`）**（纯 GPU 无 `backdropBlur` 零掉帧）与 **灵动轻弹 / 线性弹簧（`MotionSpringStyle`）** 双物理曲线。
  - **双轨回退**：`'header'` / `'preview'` 走原生 GLES 3.0 `XComponent(TEXTURE)`；`'ambient'` 走 `@Concurrent` `taskpool` 后台静帧烘焙 `PixelMap`（`ShaderWorker.ets`）。
- **已真机验证的鸿蒙 ArkUI / NDK 关键避坑记录**：
  1. **3D 变换内播放视频黑屏**：`XComponentType.SURFACE` 独立挖洞图层在 `rotateY` + `borderRadius` + `clip(true)` 下会渲染黑屏且无法被 `componentSnapshot` 截获；凡需 3D 动效/圆角裁切/截图的场景一律使用 `XComponentType.TEXTURE`。
  2. **ArkUI V1 `@Builder` 值参不响应更新**：`@Builder` 直接传递对象值参数（如 `w: AwemeWork`）时，父状态替换对象引用不会驱动子视图刷新；卡片舞台等动态槽位务必拆分为独立 `@Component` 并用 `@Prop` 绑定父 `@State`。
  3. **深色/视频浮层文字方框**：在透明底 `Text` 上调用通用 `.shadow()` 会为组件矩形外框投射阴影方框，务必改用 `.textShadow({ radius, color, offsetX, offsetY })`，且不要对裸 `SymbolGlyph` 加矩形 `.shadow()`。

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
> **注意**：直接调用 SDK 的 `hdc.exe`（路径已迁至 `C:\Program Files\Huawei\DevEco Studio\...`），不要用 `devecocli device`/`run`；无线调试易断开，每组命令前建议先执行 `tconn`。将 `<PORT>` 替换为手机当前无线调试端口（最近一次使用为 `192.168.3.4:33681`）。若手机处于锁屏状态，`aa start` 会返回错误码 `10106102`，此时请勿循环重试，提示用户解锁即可。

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
& $hdc -t $t shell "hilog -x | grep -iE 'GlintShaderGL|TalentCard|DouyinBridge|DouyinMedia|DouyinTabs|DouyinFeed|ShareAbility|ShareReceiver|JS_ERROR|RuntimeError' | tail -n 30"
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
- **`630ae06` / `Lumis 2.0`（2026-12-10）**：精简底栏为 3-Tab（`画廊 / 评论 / 设置`）并将原「记录」Tab 重构为设置内 `StorageManageSheet`；新增零残留高速原介质系统直享 `ShareService`；新增画廊彩色标签系统（8 预设 + API 26 `HdsColorPicker`）；完善全屏沉浸「漫游」层（双击收藏红心、长按 2× 倍速、内联实况、`RoamGallerySwiper` 多图顺滑横滑、抖音式底部半屏评论抽屉与无框排版顶栏）；重构防风控单页评论引擎 + 30 作品磁盘缓存 + `LazyForEach` + 原比例评论配图；新增 6 款画册光影质感与线性/灵动双弹簧物理，优化大图预览页布局与 120fps 缩略图、180ms 极速冷启动。
- **`Lumis 2.5`（2026-12-13）**：自研原生 C++17 OpenGL ES 3.0 流光与冰水碎裂 NDK 引擎 `libglintshader.so`（6 套浅/深实时流光着色器 + 0% 静止功耗休眠 + 透明冰水碎裂离场着色器）；全页底层铺满单一 60fps 实时流光背景；底栏精简为 2-Tab（`画廊 / 评论`）并将「设置」移至画廊右上角齿轮进入的全屏层；新增画廊第三态 120Hz 王者万象棋质感「炫光大卡」（三槽位纯 GPU 变换、纳秒级 Fisher-Yates 真随机洗牌、`XComponentType.TEXTURE` 视频带声自动播、图文 BGM 自动播、0.34x 截图驱动 GLES 3.0 冰水碎裂滑走特效）；网格 2/3 列新增入库/发布正倒序与随机排序，新增卡片长按 3D 透视抖动菜单与隐藏右下角粘贴胶囊开关；大图查看画布新增「流光背景（`shader`）」选项；沉淀 `GlassMotionKit` 液态玻璃组件库与 `HapticHelper` 4 阶线性马达触感；修复评论顶栏标题重叠（2 行折叠简介）与漫游文字/图标方框投影（`textShadow`）。

### 后续可推进方向
- 合集 / 音乐页专属解析入口优化与离线单文件实况导入相册工具。
- 若继续维护 Git 仓库，注意每次提交前执行 `git checkout -- oh-package-lock.json5` 丢弃构建工具偶发写入的 `addonSdk: false` 锁文件噪音，且**永远不要改动或提交根目录 `build-profile.json5`**。

---

## 六、新对话开场白模板（可直接复制发给新对话）

> 请将工作目录锁定在独立鸿蒙项目 `C:\Workspace\CodeApply\shiguangying-harmony`，先阅读根目录的 [PROJECT_HANDOFF.md](PROJECT_HANDOFF.md) 了解最新架构、编译与真机调试规范，不要改动或提交 `build-profile.json5`。手机无线调试端口是 `192.168.3.4:<PORT>`，我们这次要做的任务是：……
