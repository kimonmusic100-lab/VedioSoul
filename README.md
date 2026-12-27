# VedioSoul v0.1.3

基于 SwiftUI、AppKit 与精简版 `libmpv` 的极致轻量原生 macOS 本地视频播放器（最低支持 macOS 14，arm64）。软件核心完全纯净中立，不含任何内置视频网站、网页解析器或网络下载器；所有扩展能力均通过可选本地插件由用户自行决定是否导入。

## 界面预览

<table>
  <tr>
    <td align="center" width="50%">
      <img src="docs/screenshots/home.png" alt="VedioSoul 深色能量首页（默认）" width="100%">
      <br>
      <sub>深色能量首页（默认）</sub>
    </td>
    <td align="center" width="50%">
      <img src="docs/screenshots/home-light.png" alt="VedioSoul 浅色能量首页（⇧⌘T 一键切换）" width="100%">
      <br>
      <sub>浅色能量首页（<code>⇧⌘T</code> 一键切换）</sub>
    </td>
  </tr>
  <tr>
    <td align="center" width="50%">
      <img src="docs/screenshots/player.png" alt="沉浸播放、单行悬浮控制胶囊与双语字幕" width="100%">
      <br>
      <sub>沉浸播放、单行悬浮控制胶囊与双语字幕</sub>
    </td>
    <td align="center" width="50%">
      <img src="docs/screenshots/settings.png" alt="通透磨砂设置面板（外观 / 音轨 / 按键 / 常规 / 插件）" width="100%">
      <br>
      <sub>通透磨砂设置面板（外观 / 音轨 / 按键 / 常规 / 插件）</sub>
    </td>
  </tr>
</table>

## 主要特性

- **双主题能量美学与通透磨砂界面**：全新深/浅双色动态能量视觉语言，支持通过首页右上角图标、设置或 `⇧⌘T` 即时切换并自动记忆；采用 macOS Dock 级高通透磨砂材质、单行悬浮控制胶囊（悬停展开垂直音量滑块）、画面中央暂停与左右边缘切集交互，并支持自动隐藏标题栏与光标、丝滑全屏及手势/快捷键自定义。
- **固定默认窗口与画面控制**：默认窗口尺寸 `1080×680`（启动、退出全屏与结束播放自动恢复居中）；支持顺时针 90° 旋转（`⌘R`）、`Command + 滚轮 / 双指上下` 画面缩放（到达 100% 自动停顿吸附）及 `Command + 鼠标左键拖动 / 三指移动` 画面平移。
- **开放本地插件架构**：默认仅呈现纯净本地播放器界面（拖放文件、点击打开，或从首页底部展开已安装插件平铺面板）；支持在「设置 → 插件」一键导入 `.zip` 压缩包或本地插件目录，按需扩展 `channel`（首页 Dock / Cover Flow 频道预览与分类/沉浸式舞台浏览）或 `urlOpener`（链接解析入口）能力，随时一键启用、停用或移除。
- **v0.1.3 新增能力**：
  - **Cover Flow 首页频道预览**：支持双指左右滑动浏览插件频道封面（无边框海报与宽幅 Logo 自动适配）。
  - **AudioStage 音频舞台**：专为纯音频内容设计的动态背景与同步滚动逐字稿视图。
  - **内嵌受限网页舞台**：按域名自动隔离外链并默认网页原生播放；检测到未加密视频时顶栏按需提供「原生播放」一键切入，并支持深/浅主题自适应与 `…` 菜单自动接管开关。
  - **快捷字幕与实时翻译**：顶栏一键循环 `中文 / 英文 / 中/英 / 关闭`，支持流式字幕缓存、本地转录会话对接与多引擎实时翻译。
  - **本地媒体代理与原生导入协议**：内置回环代理服务器转发系统代理直链流，并在插件动作中支持原生文件/文件夹选择导入（`filePicker`）。
- **极致体积精简**：采用自编译纯播放精简版 `libmpv` + `FFmpeg` 内核（仅 7 个必需动态库，启用 Apple VideoToolbox / AudioToolbox 硬件加速），离线安装包控制在 **10 MB 以内**。
- **播放列表与记录管理**：同目录剧集自动入列、断点续播、播放历史搜索与章节导航。
- **音轨与双语字幕**：支持音轨/字幕延迟与样式微调、外挂字幕匹配、中英双语紧凑叠显与 macOS 系统字体无乱码渲染。
- **进度条预览与系统集成**：FFmpeg 本地抽帧缩略图预览、防休眠、系统媒体键 & AirPods 控制、窗口比例自适应及 Finder 默认播放器关联。

## 本地插件协议（`manifest.json`）

插件存放于 `~/Library/Application Support/VedioSoul/Plugins/<plugin-id>/`（或通过「设置 → 插件 → 导入插件…」直接选择 `.zip` 压缩包或插件文件夹一键导入）：

```json
{
  "id": "example.plugin",
  "name": "Example",
  "version": "1.0.0",
  "description": "可选简介",
  "capabilities": ["channel", "urlOpener"],
  "executable": "plugin.py",
  "brand": {
    "displayName": "Example",
    "wordmark": "Example",
    "primaryHex": "#D9D0C3",
    "secondaryHex": "#1F363C"
  },
  "filters": [
    { "id": "default", "title": "全部", "mode": "stage" },
    { "id": "saved", "title": "已保存", "mode": "list" }
  ],
  "embeddedPlayer": true,
  "layout": "list",
  "listSectionTitle": "历史视频",
  "channelActions": [
    { "id": "refresh_state", "title": "同步", "icon": "arrow.triangle.2.circlepath" }
  ],
  "statusAction": { "id": "toggle_status", "title": "状态切换", "icon": "circle.fill" },
  "refreshAction": { "id": "refresh_current", "title": "刷新", "icon": "arrow.clockwise" },
  "clearAction": { "id": "clear_history", "title": "清空记录", "icon": "trash", "destructive": true },
  "folderAction": { "id": "open_folder", "title": "打开目录", "icon": "folder" },
  "itemActions": [
    { "id": "reveal_item", "title": "在 Finder 显示", "icon": "folder" }
  ],
  "urlPlaceholder": "输入需要由插件解析的链接…"
}
```

VedioSoul 通过标准输入向 `executable` 传入单行 JSON，并从标准输出读取 JSON 响应（环境变量 `VEDIOSOUL_PLUGIN_DIR` 指向插件目录，`VEDIOSOUL_DATA_DIR` 指向持久化数据目录）：

- **`listVideos`**（`channel` 能力）：请求 `{"action":"listVideos","filterID":"...","cursor":"..."}`，返回 `{"videos":[{"id","title","presenter","duration","thumbnailURL","heroImageURL","canonicalURL","summary","context","topics","badge","itemActions"}],"nextCursor","hasNextPage","totalCount","statusText","statusActive","statusAction","channelActions","settings","settingsActions","pollInterval"}`
  - **v0.1.1 扩展**：支持 `embeddedPlayer` 沉浸式播放舞台、`filters[].mode`（`"stage"` / `"list"`）、`layout`（`"grid"` / `"list"`）、顶部 `statusAction` / `refreshAction`、工具栏 `clearAction` / `folderAction`、插件独立播放历史及独立设置面板（`settings` / `settingsActions`）。
- **`resolvePlayback`**（`channel` 能力）：请求 `{"action":"resolvePlayback","video":{...}}`，返回 `{"streamURL","localPath","title","referrer","userAgent","proxy"}`
- **`resolveURL`**（`urlOpener` 能力）：请求 `{"action":"resolveURL","url":"..."}`，返回 `{"streamURL","localPath","title","referrer","userAgent","proxy"}`
- **`runAction`**（可选通用动作）：请求 `{"action":"runAction","actionID":"...","filterID":"...","video":{...},"params":{...}}`，返回 `{"ok","message","refreshFeed","revealPath","playVideo","clearLocalHistory","error"}`（动作可附带 `confirmation` 声明确认弹窗与可选项）。

## 构建与安装

需要 Xcode Command Line Tools（Swift 5.10+ / macOS SDK 14+）。

```bash
# 1. 编译极致精简版 arm64 libmpv + FFmpeg 依赖（推荐，支持 < 10 MB 打包）
./scripts/build_minimal_deps.sh

# 2. 编译 Debug 并运行
./scripts/run.sh /path/to/video.mp4

# 3. 打包 Release 并一键安装到 /Applications（可选 --dmg 生成安装包）
./scripts/bundle.sh release --install --dmg
```

## Android 平板版

仓库的 `android/` 目录提供原生 Android 平板客户端（Kotlin + Jetpack Compose + Media3 / ExoPlayer，最低 Android 8.0，arm64-v8a），针对 OPPO Pad mini 等平板优化，沿用同一套深/浅双主题与玻璃视觉语言：

- 本地媒体库（MediaStore 自动发现、网格缩略图、最近/名称排序）、多选「打开本地视频」、SAF「选择文件夹」。
- 播放器：单行悬浮控制胶囊、能量渐变进度条、倍速、旋转 90°、适应 / 填充 / 裁剪、画中画、同目录播放列表、循环与睡眠定时、手势（双击快进快退、滑动进度 / 亮度 / 音量、双指缩放平移）、外挂字幕（SRT / VTT / ASS / SSA / TTML 中常用格式）与内嵌音轨 / 字幕切换。
- 播放历史、断点续播与「继续观看」、历史搜索与清空。
- 设置：外观、自动续播、自动下一集、屏幕常亮、双击跳转秒数、手势开关、字幕字号。
- 完整本地插件框架：支持导入 `.zip` / 文件夹、启用停用移除、首页 Dock 与「全部插件」面板、频道过滤 / 网格与列表切换 / 搜索 / 加载更多、插件设置与频道操作、确认弹窗（含可勾选参数）、单集动作、URL 解析入口（首页链接打开）、内嵌播放舞台、每插件独立播放历史与续播；内置 Rhino JavaScript 运行时（CommonJS，同步 `handle(request)` 协议），保持主程序法律中立与纯净体积。
- 系统集成：文件管理器打开方式 / 分享菜单可直接播放；沉浸全屏；画中画。

> Android 版沿用 macOS 版 `manifest.json` 与 `listVideos / resolvePlayback / resolveURL / runAction` 协议，但插件入口需为 Android JS 脚本（macOS 桌面 Shell/Node 插件需适配移植）；播放内核使用系统 MediaCodec + Media3，Release 包约 3.2 MB。插件编写与导入说明见 [`android/README.md`](android/README.md)。

构建与安装说明见 [`android/README.md`](android/README.md)：

```bash
cd android
./gradlew :app:assembleRelease
adb install -r app/build/outputs/apk/release/app-release.apk
```

## 致谢与许可证

- 本项目完全独立开发，基于 [GPL-3.0](LICENSE) 协议开源。
- 播放与解码内核基于上游开源项目 [mpv](https://github.com/mpv-player/mpv)（`libmpv`）、[FFmpeg](https://ffmpeg.org/)、[libass](https://github.com/libass/libass)、[libplacebo](https://code.videolan.org/videolan/libplacebo)、[dav1d](https://code.videolan.org/videolan/dav1d)、FreeType、HarfBuzz、FriBidi、libunibreak、libpng 与 xxHash 构建。
