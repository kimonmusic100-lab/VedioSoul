# VedioSoul v0.1.0

基于 SwiftUI、AppKit 与精简版 `libmpv` 的极致轻量原生 macOS 本地视频播放器（最低支持 macOS 14，arm64）。软件核心完全纯净中立，不含任何内置视频网站、网页解析器或网络下载器；所有扩展能力均通过可选本地插件由用户自行决定是否导入。

## 界面预览

<p align="center">
  <img src="docs/screenshots/home.png" alt="VedioSoul 纯净首页（孔雀墨青 × 旧绢米 丝绸律动背景）" width="100%">
</p>

<table>
  <tr>
    <td align="center" width="50%">
      <img src="docs/screenshots/player.png" alt="沉浸播放与中英双语字幕" width="100%">
      <br>
      <sub>沉浸播放、液态玻璃控制栏与双语字幕</sub>
    </td>
    <td align="center" width="50%">
      <img src="docs/screenshots/settings.png" alt="液态玻璃设置与手势控制面板" width="100%">
      <br>
      <sub>液态玻璃设置面板（音轨 / 快捷键 / 手势 / 插件）</sub>
    </td>
  </tr>
</table>

## 主要特性

- **极简纯净本地播放**：孔雀墨青 × 旧绢米 液态玻璃主题、自动隐藏标题栏与控制栏、全屏自动隐藏鼠标光标、丝滑全屏与双指/鼠标手势及快捷键自定义。
- **开放本地插件架构**：默认仅呈现纯净本地播放器界面（拖放文件或点击打开）；支持在「设置 → 插件」导入包含 `manifest.json` 的本地插件目录，按需扩展 `channel`（首页 Dock 频道卡片 + 分类浏览）或 `urlOpener`（链接解析入口）能力，随时一键启用、停用或移除。
- **极致体积精简**：采用自编译纯播放精简版 `libmpv` + `FFmpeg` 内核（仅 7 个必需动态库，启用 Apple VideoToolbox / AudioToolbox 硬件加速），离线安装包控制在 **10 MB 以内**。
- **播放列表与记录管理**：同目录剧集自动入列、断点续播、播放历史搜索与章节导航。
- **音轨与双语字幕**：支持音轨/字幕延迟与样式微调、外挂字幕匹配、中英双语紧凑叠显与 macOS 系统字体无乱码渲染。
- **进度条预览与系统集成**：FFmpeg 本地抽帧缩略图预览、防休眠、系统媒体键 & AirPods 控制、窗口比例自适应及 Finder 默认播放器关联。

## 本地插件协议（`manifest.json`）

插件存放于 `~/Library/Application Support/VedioSoul/Plugins/<plugin-id>/`（或通过「设置 → 插件 → 导入插件…」直接选择文件夹导入）：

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
    { "id": "default", "title": "全部" }
  ],
  "urlPlaceholder": "输入需要由插件解析的链接…"
}
```

VedioSoul 通过标准输入向 `executable` 传入单行 JSON，并从标准输出读取 JSON 响应：

- **`listVideos`**（`channel` 能力）：请求 `{"action":"listVideos","filterID":"...","cursor":"..."}`，返回 `{"videos":[{"id","title","presenter","duration","thumbnailURL","heroImageURL","canonicalURL","summary","context","topics"}],"nextCursor","hasNextPage","totalCount"}`
- **`resolvePlayback`**（`channel` 能力）：请求 `{"action":"resolvePlayback","video":{...}}`，返回 `{"streamURL","title","referrer","userAgent","proxy"}`
- **`resolveURL`**（`urlOpener` 能力）：请求 `{"action":"resolveURL","url":"..."}`，返回 `{"streamURL","title","referrer","userAgent","proxy"}`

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

## 致谢与许可证

- 本项目完全独立开发，基于 [GPL-3.0](LICENSE) 协议开源。
- 播放与解码内核基于上游开源项目 [mpv](https://github.com/mpv-player/mpv)（`libmpv`）、[FFmpeg](https://ffmpeg.org/)、[libass](https://github.com/libass/libass)、[libplacebo](https://code.videolan.org/videolan/libplacebo)、[dav1d](https://code.videolan.org/videolan/dav1d)、FreeType、HarfBuzz、FriBidi、libunibreak、libpng 与 xxHash 构建。
