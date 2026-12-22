# VedioSoul · Android 平板版

VedioSoul 的原生 Android 平板客户端，面向 OPPO Pad mini 等 8–13 英寸 Android 平板优化。沿用 macOS 版的设计语言：孔雀墨青 × 旧绢米、深/浅双主题、液态玻璃胶囊与 28 条丝绸能量波浪背景。

## 功能

- **本地媒体库**：自动读取 MediaStore 中的视频，按 16:9 卡片网格展示；支持「打开本地视频」（可多选）与「选择文件夹」（SAF 持久授权，递归扫描）。
- **播放器**：基于 AndroidX Media3 / ExoPlayer（硬件解码），支持 MKV / MP4 / MOV / WebM / TS 等格式。
  - 单行悬浮控制胶囊：播放/暂停、上一集/下一集、能量渐变进度条、倍速、字幕、旋转、播放列表、设置。
  - 手势：单击显隐控制、双击两侧快进/快退、双击中间播放/暂停、左右滑动调节进度、左侧上下滑动调亮度、右侧上下滑动调音量、双指缩放画面、放大后单指拖动平移。
  - 画面：顺时针 90° 旋转、适应 / 填充 / 裁剪、缩放平移重置、画中画（PiP）。
  - 音轨与字幕：内嵌音轨切换、内嵌字幕切换、外挂字幕（SRT / VTT / ASS / SSA / TTML）、字幕字号。
  - 播放列表：同目录视频自动入列，点击切换。
  - 循环（不循环 / 单集 / 列表）、睡眠定时（15 / 30 / 60 分钟或播完当前）。
- **历史与续播**：自动记录播放进度，支持断点续播、继续观看横排、历史搜索与清空。
- **设置**：外观（跟随系统 / 深色 / 浅色）、自动续播、自动下一集、屏幕常亮、双击跳转秒数、手势开关、字幕字号。
- **系统集成**：从文件管理器「打开方式」或分享菜单直接播放视频；沉浸式全屏（隐藏系统栏）；画中画。

> 说明：macOS 版的本地插件（Python 可执行文件协议）未包含在 Android 版中；Android 版保持纯净的本地播放器定位。播放内核使用系统 MediaCodec + Media3，不内置 libmpv，安装包轻量。

## 构建

需要 JDK 17、Android SDK（Platform 35、Build-Tools 35.0.0）与 Gradle 8.9+。

```bash
cd android
gradle :app:assembleRelease
# 或使用包装脚本
./gradlew :app:assembleRelease
```

产物位于 `app/build/outputs/apk/release/app-release.apk`（Release 已开启 R8 压缩，签名使用本机 debug keystore，可直接侧载安装）。

## 安装到 OPPO Pad mini

1. 平板「设置 → 关于本机 → 版本信息」连续点击版本号开启开发者模式。
2. 「设置 → 系统设置 → 开发者选项」打开 **USB 调试**。
3. 用 USB 连接电脑，执行：

```bash
adb install -r app/build/outputs/apk/release/app-release.apk
```

或直接把 APK 拷贝到平板点击安装（需允许「安装未知应用」）。

首次启动会请求「照片和视频」媒体读取权限；拒绝后仍可通过「打开本地视频 / 选择文件夹」使用系统文件选择器播放。
