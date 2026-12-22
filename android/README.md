# VedioSoul · Android 平板版

VedioSoul 的原生 Android 平板客户端，面向 OPPO Pad mini 等 8–13 英寸 Android 平板优化。沿用 macOS 版的设计语言：孔雀墨青 × 旧绢米、深/浅双主题、液态玻璃胶囊与 28 条丝绸能量波浪背景。

## 功能

- **本地媒体库**：自动读取 MediaStore 中的视频，按 16:9 卡片网格展示；支持「打开本地视频」（可多选）与「选择文件夹」（SAF 持久授权，递归扫描）。
- **播放器**：基于 AndroidX Media3 / ExoPlayer（硬件解码 + HLS），支持 MKV / MP4 / MOV / WebM / TS 等格式。
  - 单行悬浮控制胶囊：播放/暂停、上一集/下一集、能量渐变进度条、倍速、字幕、旋转、播放列表、设置。
  - 手势：单击显隐控制、双击两侧快进/快退、双击中间播放/暂停、左右滑动调节进度、左侧上下滑动调亮度、右侧上下滑动调音量、双指缩放画面、放大后单指拖动平移。
  - 画面：顺时针 90° 旋转、适应 / 填充 / 裁剪、缩放平移重置、画中画（PiP）。
  - 音轨与字幕：内嵌音轨切换、内嵌字幕切换、外挂字幕（SRT / VTT / ASS / SSA / TTML）、字幕字号。
  - 播放列表：同目录视频自动入列，点击切换。
  - 循环（不循环 / 单集 / 列表）、睡眠定时（15 / 30 / 60 分钟或播完当前）。
- **历史与续播**：自动记录播放进度，支持断点续播、继续观看横排、历史搜索与清空。
- **完整插件系统**：见下文。
- **设置**：外观（跟随系统 / 深色 / 浅色）、自动续播、自动下一集、屏幕常亮、双击跳转秒数、手势开关、字幕字号、插件管理。
- **系统集成**：从文件管理器「打开方式」或分享菜单直接播放视频；沉浸式全屏；画中画。

## 插件系统

插件沿用 macOS 版协议与 `manifest.json`，入口改为 Android 可执行的 JavaScript（CommonJS）。运行在应用内置的 Rhino 引擎中，无需安装 Node.js。

### 导入与管理

- 「设置 → 插件 → 导入插件」选择 `.zip` 压缩包，或「导入文件夹」选择包含 `manifest.json` 的目录。
- 导入后插件自动出现在首页底部 Dock（`channel` 能力）与「全部插件」面板；可在面板或设置中启用、停用、移除。
- 启用 `urlOpener` 能力后，首页右上角出现链接入口，可粘贴链接由插件解析。
- 移动端插件的运行目录：`files/plugins/<id>/`，数据目录：`files/plugin_data/<id>/`。

### manifest.json

与 macOS 版一致（`id / name / version / description / capabilities / executable / brand / filters / embeddedPlayer / layout / channelActions / statusAction / refreshAction / clearAction / folderAction / itemActions / urlPlaceholder` 等）。差异：

- `executable` 必须指向 `.js`（或 `.cjs` / `.mjs`）文件。
- `capabilities` 支持 `channel` 与 `urlOpener`。
- `filters` 支持 `parent` 二级过滤；`filters[].mode` 可为 `stage` 或 `list`。
- Action 支持 `confirmation`（`title / message / confirmTitle / checkboxTitle / checkboxDefault / checkboxDisabled / checkboxParamKey`）。

### 协议

入口脚本必须导出处理函数（同步返回普通对象，返回结果会被 `JSON.stringify`，也可返回 Promise 以外的同步值）：

```js
function handle(request) {
  if (request.action === "listVideos") {
    return { videos: [ /* ... */ ], statusText: "就绪", statusActive: true };
  }
  if (request.action === "resolvePlayback") {
    return { streamURL: "https://example.com/video.mp4", title: "标题" };
  }
  if (request.action === "resolveURL") {
    return { streamURL: "https://example.com/video.mp4", title: "标题" };
  }
  if (request.action === "runAction") {
    return { ok: true, message: "完成", refreshFeed: true };
  }
  return { error: "未知请求" };
}
exports.handle = handle;   // 也可 module.exports = handle 或 exports.onRequest = ...
```

请求 / 响应字段与 macOS 版完全相同：

- `listVideos`：`{action,filterID,cursor}` → `{videos,nextCursor,hasNextPage,totalCount,statusText,statusActive,statusAction,channelActions,folderAction,refreshAction,clearAction,settings,settingsActions,pollInterval,error}`
- `resolvePlayback`：`{action,video}` → `{streamURL,localPath,title,referrer,userAgent,proxy,error}`
- `resolveURL`：`{action,url}` → 同上
- `runAction`：`{action,actionID,filterID,video?,params?}` → `{ok,message,refreshFeed,revealPath,playVideo,clearLocalHistory,error}`

`localPath` 可为插件数据目录内的相对路径或应用可访问的绝对路径；`streamURL` 支持 HTTP(S) / HLS，可附带 `referrer` 与 `userAgent`。

### Android JS 运行时 API

- 模块：CommonJS `require("./module.js")`；内置别名 `require("fs" | "http" | "path" | "vediosoul")`。不支持 Node.js 原生模块与 `import/export` 语法，请使用 CommonJS。
- 全局：`console.log/warn/error`、`PLUGIN_DIR`、`DATA_DIR`、`CACHE_DIR`、`env(name)`、`sleep(ms)`、`now()`、`hash("md5|sha1|sha256|sha512", text)`、`base64Encode/base64Decode`
- `fs`：`readText / writeText / appendText / exists / list / mkdirs / remove / readBase64 / writeBase64 / download(url, dest, {headers, timeoutMs}) / dataPath(...) / join / basename / dirname / extname`（相对路径基于 `DATA_DIR`；仅允许访问应用私有目录）
- `http`：`request({method,url,headers,body,timeoutMs}) → {status,headers,body}`、`get / post / getJSON`、`download(url, dest, opts)`。请求同步执行，超时抛出错误。

### 与 macOS 桌面插件的差异

macOS 版插件（Shell/Node 脚本，部分依赖桌面应用、系统代理或 macOS 专用命令）无法原样在平板运行，需要按上述 Android JS 运行时 API 适配后再导入；Android 主程序在执行层保持完全通用与中立。

## 构建

需要 JDK 17、Android SDK（Platform 35、Build-Tools 35.0.0）与 Gradle 8.9+。

```bash
cd android
./gradlew :app:assembleRelease
# 或
gradle :app:assembleRelease
```

产物位于 `app/build/outputs/apk/release/app-release.apk`（Release 已开启 R8 压缩，签名使用本机 debug keystore，可直接侧载安装）。

## 安装到 OPPO Pad mini

1. 平板「设置 → 关于本机 → 版本信息」连续点击版本号开启开发者模式。
2. 「设置 → 系统设置 → 开发者选项」打开 **USB 调试**（或无线调试并配对）。
3. 用 USB 连接电脑，执行：

```bash
adb install -r app/build/outputs/apk/release/app-release.apk
```

或直接把 APK 拷贝到平板点击安装（需允许「安装未知应用」）。

首次启动会请求「照片和视频」媒体读取权限；拒绝后仍可通过「打开本地视频 / 选择文件夹」使用系统文件选择器播放。
