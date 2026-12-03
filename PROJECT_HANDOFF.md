# 拾光影（HarmonyOS NEXT 客户端）开发与设计交接文档

> 本文档面向 AI 编程助手与后续开发者，用于在**独立对话**中无缝接手「拾光影」鸿蒙原生客户端的开发、调试与打包工作。  
> **重要说明**：本项目已从原混合仓库 `C:\Workspace\CodeApply\douyin-downloader\harmonyos` 独立拆分至 `C:\Workspace\CodeApply\shiguangying-harmony`，**与 PC 桌面端彻底解耦、独立运行**（无需连接 PC 后端）。

---

## 一、项目基本信息

| 项目项 | 值 / 说明 |
| :--- | :--- |
| **应用名称** | **拾光影 / LumisGlint**（由「抖音下载器」更名而来） |
| **Git 远端** | `origin`：`https://github.com/Mochasu123/LumisGlint-Harmony.git` |
| **Bundle Name** | `com.mochasu.douyindownloader` |
| **项目目录** | `C:\Workspace\CodeApply\shiguangying-harmony` |
| **技术栈** | HarmonyOS NEXT 原生 ArkTS / ArkUI（API `26.0.0`，`UIDesignKit` / `ArkWeb` / `MediaLibraryKit` / `MediaKit` / `ImageKit` / `CoreFileKit` / `NetworkKit`） |
| **入口 Ability** | `EntryAbility`（位于 `entry/src/main/ets/entryability/EntryAbility.ets`） |
| **图标与视觉** | 柔和雾蓝晴空渐变 + 极简白色圆角光圈分层图标（`AppScope` & `entry` `background.png` / `foreground.png` / `startIcon.png`） |
| **主题模式** | 完整适配浅色 / 深色 / 跟随系统（17 组语义化颜色 Token） |
| **真机调试设备** | Huawei Mate 80 Pro（通过无线调试 `hdc` 部署验证，签名 HAP 位于 `entry/build/default/outputs/default/entry-default-signed.hap`） |
| **安全敏感文件** | `build-profile.json5` 内含本机调试签名证书路径与密码，**已写入 `.gitignore`，严禁提交到任何仓库**；仓库内提供脱敏模板 `build-profile.example.json5` |

---

## 二、目录与核心源码地图

```text
shiguangying-harmony/
├── .gitignore                        # 屏蔽 build-profile.json5、build/、.hvigor/、oh_modules/
├── build-profile.example.json5       # 构建配置脱敏模板
├── build-profile.json5               # [本地私有] 含真实调试签名配置，严禁提交
├── AppScope/
│   ├── app.json5                     # bundleName、versionName
│   └── resources/base/
│       ├── element/string.json       # app_name = "拾光影"
│       └── media/                    # 分层图标 background.png / foreground.png
└── entry/src/main/
    ├── module.json5                  # INTERNET、GET_NETWORK_INFO 权限，ArkUI UIMaterial 开启
    ├── resources/
    │   ├── base/element/
    │   │   ├── color.json            # 浅色模式 17 项语义配色 Token
    │   │   └── string.json           # EntryAbility_label = "拾光影"
    │   ├── base/media/               # 图标资源 + startIcon.png
    │   └── dark/element/color.json   # 深色模式 17 项语义配色 Token
    └── ets/
        ├── entryability/
        │   └── EntryAbility.ets      # 应用初始化、themeMode 加载、onConfigurationUpdate 深浅色与状态栏联动
        ├── model/
        │   └── DouyinModels.ets      # 数据模型（AwemeWork / MediaAssetItem / CommentItem / AuthorProfile / DownloadHistoryRecord 等）
        ├── pages/
        │   └── Index.ets             # 主框架（HdsTabs 沉浸光感浮底栏 + 隐藏 Web 容器 + 全局状态与业务调度）
        ├── components/
        │   ├── ParseView.ets         # 首页（粘贴解析框滚动折叠、4分类滑动 Swiper、工作台网格、音符/评论角标）
        │   ├── MediaViewerSheet.ets  # iOS 风格全屏媒体预览（MovingPhotoView + 胶片条拖动 + 单页/选存 + 已保存按钮态/解锁重存 + BGM 播放/导出 + 作者跳转）
        │   ├── AuthorProfileSheet.ets# 作者主页弹窗（资料卡 + 粉丝/获赞/作品统计 + 分页网格 + 全部导入）
        │   ├── CommentsView.ets      # 评论与评论图库（列表/图库左右滑 Swiper + 按需展开楼中楼 + 全屏左右切图弹窗 CommentImageLightbox + 已保存态）
        │   ├── HistoryView.ets       # 下载记录（文件体积、配乐标签、三态相册状态、批量清理含源文件）
        │   └── SettingsView.ets      # Cookie 管理（有效自动折叠、15天被动重验）、外观切换（系统/浅/深）、偏好设置
        ├── service/
        │   ├── DouyinWebBridge.ets   # ArkWeb 桌面容器签名桥、分片回传、验证码透明层拉起、容器漂移自愈
        │   ├── MediaDownloadService.ets # 下载器（100MB maxLimit、MP4 ftyp校验、WebP/HEIC转SDR JPG与旧缓存自愈、60B实况打包、超10s无损裁帧/视频回退、SaveButton写入、MP3导出）
        │   └── StorageService.ets    # JSON 持久化、旧版本地缓存字段兼容水合、文件存在性/大小核算
        └── utils/
            ├── JsonHelper.ets        # 安全 JSON 提取、sanitizeFileName、sanitizeGalleryTitle（防401）
            ├── LivePhotoPacker.ets   # 华为/鸿蒙单文件 60B LIVE_ 实况图合并/拆包、MP4 多轨时长解析（readMp4DurationInfo）与纯 ArkTS moov 无损裁帧（trimMp4DurationBuffer）
            ├── MediaExtractor.ets    # 抖音 JSON 提取（图文/视频/H264实况/配乐/评论/语音统计）
            └── UrlParser.ets         # 分享口令提取、短链 RCP 重定向解析、作品/用户/合集/音乐路由识别
```

---

## 三、核心架构与已验证设计决策

### 1. 抖音签名请求桥接：`DouyinWebBridge` + 隐藏 `<Web>`
- **无服务端纯端上请求方案**：在 `Index.ets` 最底层放置全屏 `<Web src="about:blank">`（平常 `zIndex(0)`、`opacity(0)`、`enabled(false)`、`hitTestBehavior(HitTestMode.None)`，UA 设为桌面 Chrome），加载 `https://www.douyin.com/` 完成风控 SDK（`bdms` / `byted_acrawler`）初始化后，通过 `runJavaScript` 执行带 `credentials: 'include'` 的相对路径 `fetch()`，经 `javaScriptProxy`（`__dyNativeBridge`）分片（`FETCH_CHUNK_SIZE = 16000`）回传给 ArkTS。
- **验证码交互兜底**：JS 轮询检测页面验证码 `iframe`（`verifycenter/captcha`、`captcha/v2`），一旦触发则将 `<Web>` 提升至 `zIndex(95)` 与用户交互层让用户手动过滑块；过验后自动重新发包。
- **Cookie 校验策略**：设置页导入 PC Cookie 后持久化并在本地缓存已验证状态 **15 天**（`COOKIE_REVERIFY_INTERVAL_MS`），避免每次冷启动都弹窗扰民；支持 6 个月以上长期可用态下仅过期或用户点「重测」才被动复检。
- **防拖拽劫持四重加固**（已踩坑修复）：ArkUI `Image` 默认开启系统拖拽，曾导致长按图片将 `file://` URI 拖进隐藏 `<Web>` 引发容器跳离 `douyin.com`、所有接口报错。现已加固：
  1. `<Web>` 设置 `.fileAccess(false)` 与 `.allowDrop(null)`；
  2. `<Web>` 增加 `onLoadIntercept` 拦截一切 `file://` 与 `data:` 导航；
  3. `ParseView`、`MediaViewerSheet`、`AuthorProfileSheet`、`CommentsView`（含 `CommentImageLightbox`）内所有 `Image` 均显式 `.draggable(false)`；
  4. `DouyinWebBridge` 的 `onPageFinished` 与 `fetchJsonDetailed` 检测容器 URL 偏离 `douyin.com` 时自动 `refreshBridge()` 并等待就绪重试。

### 2. 实况图（Moving Photo）全链路与系统相册导出
- **流选择**：在 `MediaExtractor.ets` 对图集实况与评论实况视频启用 `preferH264 = true`（优先 `play_addr_h264` 及非 `h265/hevc` 码率流），规避系统相册对 H.265 短视频长按不播放的问题。
- **静图格式纠偏与旧缓存自愈**（已修复抖音评论区提示「暂不支持该素材上传」）：
  - 抖音图集静图 CDN 虽带 `.jpg` 但常返回 WebP 字节流。曾因 `detectImageExtFromBytes()` 将 `'WEBP'` 魔数误写为 `'WEPP'`（`0x50` 误代 `0x42`），导致静图与实况静帧以原始 `image/webp` 字节伪装 `.jpg` 入库，系统相册选择器报 `unsupported mime type = image/webp`、抖音评论上传拒绝该素材。
  - 现已修正 `'WEBP'` 魔数并补充 `HEIC`/`AVIF` 检测，`transcodeToJpeg()` 统一输出标准 SDR JPEG（`quality: 95`、`bufferSize: 25MB`、`PackingDynamicRange.SDR`），并在 `saveSingleImageToGallery()`、`extractLiveSlideForViewer()`、`downloadSingleFileLivePhoto()` 中对沙箱内历史误存的 WebP 静图及单文件实况静帧自动转码覆写自愈。
- **下载校验**：`MediaDownloadService.ets` 请求固定传 `maxLimit: 100 * 1024 * 1024`（默认仅 5MB 极易截断视频），同时校验 HTTP `200..299` 与 MP4 `ftyp` 魔数（`isValidMp4Buffer`）。
- **单文件打包与纯 ArkTS 无损裁帧（`LivePhotoPacker.ets`）**：
  - 沙箱内只存 1 个 `.jpg` 实况文件，格式为 `[JPEG] + [MP4] + [60B ASCII Trailer]`（`v6_f0` + `0:<durationMs>` + `LIVE_<videoSize + 20>`），兼容 60B / 40B / 20B 拆包。
  - 提供 `readMp4DurationInfo()`（联合检查 `mvhd`/`tkhd`/`mdhd`/`elst`/`stts` 各轨真实最大时长）与 `trimMp4DurationBuffer()`（纯 `moov` 层无损尾帧裁剪，支持 `ctts` B 帧安全边界、`stts`/`stsz`/`stss`/`stsc`/`stco`/`co64`/`sbgp`/`elst` 更新及 `moov` 前后置偏移修正，不重编码、零画质损失）。
- **系统图库写入（已修复 `401 displayName` 与 `401 moving photo duration >10s`）**：
  - 使用安全控件 `SaveButton` 获权；写入实况先将单文件拆成临时 JPEG 与 MP4 到 `cacheDir`，再通过 `fileUri.getUriFromPath(...)` 分别注入 `IMAGE_RESOURCE` 和 `VIDEO_RESOURCE`（`subtype: PhotoSubtype.MOVING_PHOTO`）。
  - **标题合法性修复**：统一使用 `JsonHelper.sanitizeGalleryTitle()`（仅保留中英文数字 `_-` 并限长 32 字符），并在 `submitGalleryAsset()` 中仅针对标题类 `401` 自动回退纯 ASCII `dy_<时间戳>_<随机数>` 重试（收窄 `isDisplayNameError()`，避免把视频时长 `401` 误判为标题错误）。
  - **实况 10 秒上限适配**：HarmonyOS `MediaLibraryKit` 严格校验 `PhotoSubtype.MOVING_PHOTO` 视频时长满足 `0 < duration ≤ 10s`（常见 10.000s 视频因 AAC 分帧对齐总时长达 `10.032s`）。导出时分场景处理：
    - 轻微超时（`≤ 10.5s`，或视频轨 `≤ 10s` 且总时长 `≤ 11.5s`）：对临时 MP4 无损裁帧至 `≤ 10000ms` 后按原生实况写入（若系统舍入仍报时长 `401`，自动以 `9900ms` 重试一次），沙箱原文件保持无损；
    - 明显超时（`> 10.5s` 的图文混排长视频片段）：避免截断后半段内容，自动回退按完整视频（`PhotoType.VIDEO`）写入相册并 Toast 告知；0ms 异常视频降级保存静图。

### 3. UI / 交互架构设计
- **主导航与光感材质**：采用 API 26 `HdsTabs`（`barOverlap(true)`、`scrollable(true)`、`barFloatingStyle` 适配 `hdsMaterial.MaterialType.IMMERSIVE`），支持横向手势与底部悬浮胶囊切换 `解析 / 评论 / 记录 / 设置`。
- **首页（`ParseView.ets`）**：
  - 链接解析成功后监听 `parseSuccessTick` 自动清空输入框；去除冗余提示与“解析并下载”多余按钮，统一为「解析」；支持列表下划时输入框平滑折叠为顶部单行横条。
  - **4 分类串联滑动**：`全部 → 视频 → 图文 → 实况` 包裹在带 `EdgeEffect.Spring` 与 `SwiperNestedScrollMode.SELF_FIRST` 的 `Swiper` 中：最左向右滑呈弹簧回弹，向右顺滑切换 4 个分类后继续左滑可衔接进入外层「评论」Tab。
  - 卡片右上角用 `sys.symbol.music_fill`（音符图标）标识含配乐图文；展示评论总数而不提前抓详情；支持点击 `@作者名` 打开 `AuthorProfileSheet`。
- **iOS 风格预览页（`MediaViewerSheet.ets`）**：
  - **浅色/深色画布自适应**：浅色模式 + 显示顶底栏时使用纯白画布（`#FFFFFF`）与浅色毛玻璃顶/底栏，深色模式或单击沉浸隐藏控制栏时切为纯黑画布（`#000000`）。
  - **原生实况**：采用原生 `MovingPhotoView` + `MovingPhotoViewController` + `MediaAssetManager.loadMovingPhoto`，左上角提供简约 `实况` 状态胶囊与静音按钮，支持直接长按播放/点按切换；对实况预加载做 `220ms` 防抖，主图用 `.alt(...)` 复用封面秒开。
  - **零延迟居中胶片条**：底部胶片缩略图采用固定尺寸 + GPU `scale` + `thumbUrl` 轻图，主 `Swiper` `onAnimationStart` 实时居中同步；直接在缩略图条左右拖动通过 `contentStartOffset` + `onScrollIndex` 实时无动画切页。
  - **按需保存、已保存态与配乐**：移除旧“重新缓存沙箱”按钮；`SaveButton` 默认仅保存当前页，旁设 `选存` 多选面板并记录 `savedAssetIndices`；当前页保存成功后主按钮切换为绿色状态胶囊（`已保存这张图片` / `已保存这张实况图` / `已保存该视频`），轻点绿色胶囊可解锁切回 `SaveButton` 重新保存；`onWorkUpdated()` 仅在切换不同 `awemeId` 时重置页码；有图文背景音乐时内置 `AVPlayer` 播放条与 `DocumentViewPicker` 导出 MP3 按钮。
- **评论与评论图库（`CommentsView.ets` + `CommentImageLightbox`）**：
  - **左右滑切换子页**：`评论列表` 与 `评论图库` 包裹在带 `EdgeEffect.Spring` + `SwiperNestedScrollMode.SELF_FIRST` 的 `Swiper` 中，支持左右手势互切并在边缘衔接外层 `HdsTabs`。
  - **按需楼中楼**：进入评论页仅拉取一级评论与回复总数，点击某条评论下方的 `展开 N 条回复 ∨` 才按需分页调用 `/aweme/v1/web/comment/list/reply/`，支持继续加载更多或收起。
  - **可左右切换的评论大图查看器**：点击评论图库或评论列表图片打开独立全屏组件 `CommentImageLightbox`（挂载于 `Index.ets` 顶层 `zIndex(55)` 避免被悬浮底栏遮挡，系统返回键优先关闭），支持左右滑动浏览全部评论图、双指缩放、双击放大、页码显示与底部单图入相册；评论图库网格与大图保存按钮均同步显示「已存 / 已保存这张图片 / 已保存所选图片」状态并支持点击解锁重存。
- **下载记录（`HistoryView.ets`）**：去掉大“保存至图库”按钮及冗余沙箱有效状态，直观展示媒体类型、体积、`配乐` 标签、评论数与三态相册状态（`全部已入相册` / `部分入相册 X/Y` / `未入相册`）。
- **深浅模式（`EntryAbility.ets` + `SettingsView.ets`）**：应用级配置持久化 `themeMode`（`system` / `light` / `dark`），实时同步 `setColorMode`、状态栏前景色与 `$r('app.color.*')` 资源切换。

---

## 四、编译、真机部署与调试 SOP

> **Shell 注意事项**：本机默认终端为 **Windows PowerShell 5.1**，不支持 `&&`，命令拼接请统一用 `;`。

### 1. 编译 HAP 包
```powershell
Push-Location "C:\Workspace\CodeApply\shiguangying-harmony"
try {
    devecocli build
} finally {
    Pop-Location
}
```
编译产物：`C:\Workspace\CodeApply\shiguangying-harmony\entry\build\default\outputs\default\entry-default-signed.hap`

### 2. 无线调试连接、安装、拉起与抓日志
> **注意**：直接调用 SDK 的 `hdc.exe`（不要使用 `devecocli device`/`run`），且无线调试易断开，每条命令前建议附带 `tconn`。将 `<PORT>` 替换为手机无线调试当前端口（最近一次使用为 `192.168.3.4:44487`）。

```powershell
$hdc = "C:\Tools\DevEco Studio\sdk\default\openharmony\toolchains\hdc.exe"
$t = "192.168.3.4:<PORT>"
& $hdc tconn $t
& $hdc -t $t install -r "C:\Workspace\CodeApply\shiguangying-harmony\entry\build\default\outputs\default\entry-default-signed.hap"
& $hdc -t $t shell aa force-stop com.mochasu.douyindownloader
& $hdc -t $t shell hilog -r
& $hdc -t $t shell aa start -a EntryAbility -b com.mochasu.douyindownloader
Start-Sleep -Seconds 3
& $hdc -t $t shell "pidof com.mochasu.douyindownloader"
& $hdc -t $t shell "hilog -x | grep -iE 'DouyinBridge|DouyinMedia|DouyinTabs|JS_ERROR|RuntimeError' | tail -n 30"
```

### 3. 截屏排查 UI
```powershell
& $hdc -t $t shell "snapshot_display -f /data/local/tmp/check.jpeg"
& $hdc -t $t file recv /data/local/tmp/check.jpeg ".\check.jpeg"
& $hdc -t $t shell "rm -f /data/local/tmp/check.jpeg"
```

---

## 五、后续可推进方向

> **2026-12-03 性能/UX 大改**：涉及启动遮罩、解析提速、查看器懒加载/缩放、选存、清除入库记录、大图黑白背景、画廊 LazyForEach。每项的思路、改动的文件、已验证和未验证项见 [OPTIMIZATION_NOTES_2026-12-03.md](OPTIMIZATION_NOTES_2026-12-03.md)。

- 实操验收本轮改动：重新保存此前作品的静图与实况图并验证在抖音评论区可正常上传；验证评论区列表/图库左右滑切换、图库大图左右滑动查看及保存后绿色「已保存这张图片/实况图」状态切换与点击重存。确认无误后将本次改动提交并推送至 `origin/main`（切勿提交 `build-profile.json5`）。
- 可拓展功能：合集/音乐页专属入口优化、离线单文件实况导入相册工具、作品本地排序（按点赞/发布时间/入库时间）。

---

## 六、新对话开场白模板（可直接复制发给新对话）

> 请将工作目录锁定在独立鸿蒙项目 `C:\Workspace\CodeApply\shiguangying-harmony`，先阅读根目录的 [PROJECT_HANDOFF.md](PROJECT_HANDOFF.md) 了解架构、构建与调试规范，不要改动或提交 `build-profile.json5`。手机无线调试端口是 `192.168.3.4:<PORT>`，我们这次要做的任务是：……
