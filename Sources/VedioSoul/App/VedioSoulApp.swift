import SwiftUI
import AppKit

@main
struct VedioSoulApp: App {
  @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
  private var model = PlayerModel.shared

  var body: some Scene {
    Window("VedioSoul", id: "main") {
      PlayerView()
        .environment(model)
    }
    .windowStyle(.hiddenTitleBar)
    .defaultSize(width: 1080, height: 680)
    .handlesExternalEvents(matching: ["*"])
    .commands {
      CommandGroup(replacing: .appSettings) {
        Button("设置…") {
          model.toggleSettings()
        }
        .keyboardShortcut(",", modifiers: .command)

        Divider()

        Button(model.appearanceMode == .dark ? "切换浅色外观" : "切换深色外观") {
          model.toggleAppearanceMode(showOSD: model.hasMedia)
        }
        .keyboardShortcut("t", modifiers: [.command, .shift])
      }

      CommandGroup(replacing: .newItem) {
        Button("打开…") {
          model.presentOpenPanel(append: false)
        }
        .keyboardShortcut("o", modifiers: .command)

        Button("添加到播放列表…") {
          model.presentOpenPanel(append: true)
        }
        .keyboardShortcut("o", modifiers: [.command, .shift])

        if model.pluginManager.hasEnabledURLOpener {
          Button("通过插件打开链接…") {
            model.presentPluginURLOpener()
          }
          .keyboardShortcut("u", modifiers: [.command, .shift])
        }

        Divider()

        Button("插件管理…") {
          model.togglePlugins()
        }
      }

      CommandMenu("播放") {
        Button("停止并返回") {
          if model.hasMedia {
            model.stopPlaybackAndReturn()
          } else if model.activeWebSession != nil {
            model.closeWebStage()
          }
        }
        .keyboardShortcut("h", modifiers: [.command, .shift])
        .disabled(!model.hasMedia && model.activeWebSession == nil)

        Divider()

        Button("上一个") {
          model.playPrevious()
        }
        .keyboardShortcut(.leftArrow, modifiers: .command)
        .disabled(!model.canPlayPrevious)

        Button("下一个") {
          model.playNext()
        }
        .keyboardShortcut(.rightArrow, modifiers: .command)
        .disabled(!model.canPlayNext)

        Button("上一章") {
          model.previousChapter()
        }
        .disabled(model.chapters.isEmpty)

        Button("下一章") {
          model.nextChapter()
        }
        .disabled(model.chapters.isEmpty)

        Divider()

        Button("适应视频比例") {
          model.fitWindowToVideoAspect(animated: true)
        }
        .keyboardShortcut("0", modifiers: .command)
        .disabled(!model.hasMedia)

        Button("重置默认窗口尺寸") {
          model.applyDefaultWindowSize(animated: true, center: true)
        }

        Toggle(
          "窗口自适应视频比例",
          isOn: Binding(
            get: { model.autoResizeWindowToVideo },
            set: { model.autoResizeWindowToVideo = $0 }
          )
        )

        Divider()

        Button("顺时针旋转 90°") {
          model.rotateVideoClockwise()
        }
        .keyboardShortcut("r", modifiers: .command)
        .disabled(!model.hasMedia)

        Button("重置画面缩放与位置") {
          model.resetVideoZoom()
        }
        .disabled(!model.hasMedia || !model.isVideoTransformed)

        Divider()

        Button("显示/隐藏播放列表") {
          model.togglePlaylist()
        }
        .keyboardShortcut("l", modifiers: .command)

        Button("显示/隐藏播放历史") {
          model.toggleHistory()
        }
        .keyboardShortcut("y", modifiers: .command)

        Button("循环模式：\(model.loopMode.label)") {
          model.cycleLoopMode()
        }

        Divider()

        Toggle(
          "同目录视频自动入列",
          isOn: Binding(
            get: { model.autoLoadSameDirectory },
            set: { model.autoLoadSameDirectory = $0 }
          )
        )

        Toggle(
          "自动断点续播",
          isOn: Binding(
            get: { model.resumePlayback },
            set: { model.resumePlayback = $0 }
          )
        )
      }

      CommandMenu("字幕与音轨") {
        Button("音轨与字幕面板") {
          model.toggleTracks()
        }
        .keyboardShortcut("s", modifiers: [.command, .shift])

        Button("加载外挂字幕…") {
          model.presentOpenSubtitlePanel()
        }
        .keyboardShortcut("o", modifiers: [.command, .option])
        .disabled(!model.hasMedia)

        Divider()

        Button("显示/隐藏字幕 (V)") {
          model.toggleSubtitleVisibility()
        }
        .disabled(!model.hasMedia)

        ForEach(SubtitleDisplayMode.allCases, id: \.self) { mode in
          Button(mode.title) {
            model.applySubtitleDisplayMode(mode, userInitiated: true)
          }
          .disabled(!model.hasMedia || !model.isSubtitleModeAvailable(mode))
        }

        Button("切换音轨") {
          model.cycleAudioTrack()
        }
        .disabled(!model.hasMedia)

        Button("切换字幕轨") {
          model.cycleSubtitleTrack()
        }
        .disabled(!model.hasMedia)
      }
    }
  }
}
