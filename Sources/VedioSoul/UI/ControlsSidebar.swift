import SwiftUI

struct ControlsSidebar: View {
  @Environment(PlayerModel.self) private var model
  @State private var showRawCommandEditor = false
  @State private var rawKeyInput = ""
  @State private var rawCommandInput = ""

  var body: some View {
    VStack(spacing: 0) {
      header
      Divider()
      switch model.settingsTab {
      case .tracks:
        TracksTabView()
      case .keys:
        keysTab
      case .gestures:
        gesturesTab
      case .plugins:
        PluginsTabView()
      }
    }
    .frame(width: 340)
    .frame(maxHeight: .infinity)
    .contentShape(Rectangle())
    .dropDestination(for: URL.self) { urls, _ in
      let subs = urls.filter { DirectoryScanner.isSubtitleURL($0) }
      guard !subs.isEmpty else { return false }
      model.loadExternalSubtitles(subs)
      return true
    }
    .onHover { hovering in
      model.setHoveringSidePanel(hovering)
    }
  }

  private var header: some View {
    VStack(spacing: 8) {
      HStack {
        Text("设置")
          .font(.headline)
          .foregroundStyle(Theme.primaryText)
        Spacer()
      }
      .frame(height: 22)

      HStack(spacing: 6) {
        MonochromeTabPill(title: "音轨", active: model.settingsTab == .tracks) {
          model.recordingBindingID = nil
          model.settingsTab = .tracks
        }
        MonochromeTabPill(title: "按键", active: model.settingsTab == .keys) {
          model.settingsTab = .keys
        }
        MonochromeTabPill(title: "常规", active: model.settingsTab == .gestures) {
          model.recordingBindingID = nil
          model.settingsTab = .gestures
        }
        MonochromeTabPill(title: "插件", active: model.settingsTab == .plugins) {
          model.recordingBindingID = nil
          model.settingsTab = .plugins
        }
      }
    }
    .padding(.horizontal, 12)
    .padding(.vertical, 10)
  }

  // MARK: - Keys Tab

  private var keysTab: some View {
    VStack(spacing: 0) {
      ScrollView {
        LazyVStack(spacing: 6) {
          ForEach(model.inputConfig.keyBindings) { binding in
            KeyBindingRowView(
              binding: binding,
              isRecording: model.recordingBindingID == binding.id,
              onStartRecording: {
                if model.recordingBindingID == binding.id {
                  model.recordingBindingID = nil
                } else {
                  model.recordingBindingID = binding.id
                }
              },
              onRemove: {
                if model.recordingBindingID == binding.id {
                  model.recordingBindingID = nil
                }
                model.updateInputConfig { config in
                  config.keyBindings.removeAll { $0.id == binding.id }
                }
              }
            )
          }

          if showRawCommandEditor {
            rawCommandBox
          }
        }
        .padding(10)
      }

      Divider()

      HStack(spacing: 8) {
        Menu {
          ForEach(InputAction.presetActions, id: \.self) { action in
            Button(action.displayName) {
              let item = KeyBinding(key: "k", action: action)
              model.updateInputConfig { $0.keyBindings.append(item) }
              model.recordingBindingID = item.id
            }
          }
          Divider()
          Button("自定义 mpv 命令…") {
            rawKeyInput = ""
            rawCommandInput = ""
            showRawCommandEditor.toggle()
          }
        } label: {
          Label("添加", systemImage: "plus")
            .font(.caption.weight(.medium))
            .foregroundStyle(Theme.primaryText)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(
              RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color.white.opacity(0.10))
            )
        }
        .menuStyle(.borderlessButton)
        .fixedSize()

        Spacer()

        MonochromeActionButton(title: "导入") {
          model.importInputConfPanel()
        }
        MonochromeActionButton(title: "导出") {
          model.exportInputConfPanel()
        }
        MonochromeActionButton(title: "恢复默认") {
          model.resetKeyBindings()
        }
      }
      .padding(.horizontal, 12)
      .padding(.vertical, 8)
    }
  }

  private var rawCommandBox: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text("添加自定义 mpv 命令")
        .font(.caption.weight(.semibold))
        .foregroundStyle(Theme.primaryText)

      TextField("按键名（如 s 或 Meta+1）", text: $rawKeyInput)
        .textFieldStyle(.plain)
        .font(.caption)
        .foregroundStyle(Theme.primaryText)
        .padding(6)
        .background(
          RoundedRectangle(cornerRadius: 6, style: .continuous)
            .fill(Color.white.opacity(0.08))
            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).stroke(Theme.surfaceBorder, lineWidth: 1))
        )

      TextField("mpv 命令（如 screenshot）", text: $rawCommandInput)
        .textFieldStyle(.plain)
        .font(.caption)
        .foregroundStyle(Theme.primaryText)
        .padding(6)
        .background(
          RoundedRectangle(cornerRadius: 6, style: .continuous)
            .fill(Color.white.opacity(0.08))
            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).stroke(Theme.surfaceBorder, lineWidth: 1))
        )

      HStack {
        Spacer()
        MonochromeActionButton(title: "取消") {
          showRawCommandEditor = false
        }
        MonochromeActionButton(title: "确定") {
          let key = rawKeyInput.trimmingCharacters(in: .whitespacesAndNewlines)
          let cmd = rawCommandInput.trimmingCharacters(in: .whitespacesAndNewlines)
          if !key.isEmpty, let action = InputAction.fromMPVCommandLine(cmd) {
            model.updateInputConfig { $0.keyBindings.append(KeyBinding(key: key, action: action)) }
            showRawCommandEditor = false
          }
        }
      }
    }
    .padding(10)
    .background(
      RoundedRectangle(cornerRadius: 8, style: .continuous)
        .fill(Color.white.opacity(0.06))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Theme.surfaceBorder, lineWidth: 1))
    )
  }

  // MARK: - Gestures Tab

  private var gesturesTab: some View {
    VStack(spacing: 0) {
      ScrollView {
        VStack(alignment: .leading, spacing: 16) {
          gestureOptionRow(
            title: "双指左右滑动",
            options: ScrollGestureAction.allCases,
            selected: model.inputConfig.gestures.horizontalScroll,
            label: { $0.label }
          ) { val in
            model.updateInputConfig { $0.gestures.horizontalScroll = val }
          }

          gestureOptionRow(
            title: "双指上下滑动",
            options: ScrollGestureAction.allCases,
            selected: model.inputConfig.gestures.verticalScroll,
            label: { $0.label }
          ) { val in
            model.updateInputConfig { $0.gestures.verticalScroll = val }
          }

          gestureOptionRow(
            title: "双指捏合 / 张开",
            options: PinchGestureAction.allCases,
            selected: model.inputConfig.gestures.pinch,
            label: { $0.label }
          ) { val in
            model.updateInputConfig { $0.gestures.pinch = val }
          }

          gestureOptionRow(
            title: "单击画面",
            options: ClickGestureAction.allCases,
            selected: model.inputConfig.gestures.singleClick,
            label: { $0.label }
          ) { val in
            model.updateInputConfig { $0.gestures.singleClick = val }
          }

          gestureOptionRow(
            title: "双击画面",
            options: DoubleClickGestureAction.allCases,
            selected: model.inputConfig.gestures.doubleClick,
            label: { $0.label }
          ) { val in
            model.updateInputConfig { $0.gestures.doubleClick = val }
          }

          Divider().opacity(0.4)

          VStack(alignment: .leading, spacing: 4) {
            HStack {
              Text("滑动灵敏度")
                .font(.caption)
                .foregroundStyle(Theme.secondaryText)
              Spacer()
              Text(String(format: "%.1fx", model.inputConfig.gestures.scrollSensitivity))
                .font(.caption.monospacedDigit())
                .foregroundStyle(Theme.primaryText)
            }
            ScrubSlider(
              value: model.inputConfig.gestures.scrollSensitivity,
              range: 0.5...2.0
            ) { val in
              let snapped = (val * 10).rounded() / 10
              model.updateInputConfig { $0.gestures.scrollSensitivity = snapped }
            }
          }

          HStack {
            Text("反转滑动方向")
              .font(.caption)
              .foregroundStyle(Theme.secondaryText)
            Spacer()
            HStack(spacing: 4) {
              MonochromeChoicePill(title: "标准", selected: !model.inputConfig.gestures.invertScrollDirection) {
                model.updateInputConfig { $0.gestures.invertScrollDirection = false }
              }
              MonochromeChoicePill(title: "反转", selected: model.inputConfig.gestures.invertScrollDirection) {
                model.updateInputConfig { $0.gestures.invertScrollDirection = true }
              }
            }
          }

          HStack {
            Text("进度条缩略图预览")
              .font(.caption)
              .foregroundStyle(Theme.secondaryText)
            Spacer()
            HStack(spacing: 4) {
              MonochromeChoicePill(title: "关", selected: !model.inputConfig.enableThumbnailPreview) {
                model.updateInputConfig { $0.enableThumbnailPreview = false }
              }
              MonochromeChoicePill(title: "开", selected: model.inputConfig.enableThumbnailPreview) {
                model.updateInputConfig { $0.enableThumbnailPreview = true }
              }
            }
          }

          HStack {
            Text("窗口自适应视频比例")
              .font(.caption)
              .foregroundStyle(Theme.secondaryText)
            Spacer()
            HStack(spacing: 4) {
              MonochromeChoicePill(title: "关", selected: !model.autoResizeWindowToVideo) {
                model.autoResizeWindowToVideo = false
              }
              MonochromeChoicePill(title: "开", selected: model.autoResizeWindowToVideo) {
                model.autoResizeWindowToVideo = true
              }
            }
          }

          HStack {
            Text("播放时自动隐藏标题栏")
              .font(.caption)
              .foregroundStyle(Theme.secondaryText)
            Spacer()
            HStack(spacing: 4) {
              MonochromeChoicePill(title: "关", selected: !model.autoHideTitlebar) {
                model.autoHideTitlebar = false
              }
              MonochromeChoicePill(title: "开", selected: model.autoHideTitlebar) {
                model.autoHideTitlebar = true
              }
            }
          }

          HStack {
            Text("默认视频播放器")
              .font(.caption)
              .foregroundStyle(Theme.secondaryText)
            Spacer()
            MonochromeActionButton(title: "设为默认") {
              model.setAsDefaultVideoPlayer()
            }
          }
        }
        .padding(12)
      }

      Divider()

      HStack {
        Spacer()
        MonochromeActionButton(title: "恢复默认手势") {
          model.resetGestures()
        }
      }
      .padding(.horizontal, 12)
      .padding(.vertical, 8)
    }
  }

  // MARK: - Helpers

  private func gestureOptionRow<T: Equatable & Hashable>(
    title: String,
    options: [T],
    selected: T,
    label: @escaping (T) -> String,
    onSelect: @escaping (T) -> Void
  ) -> some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(title)
        .font(.caption)
        .foregroundStyle(Theme.secondaryText)
      HStack(spacing: 6) {
        ForEach(options, id: \.self) { option in
          MonochromeChoicePill(title: label(option), selected: option == selected) {
            onSelect(option)
          }
        }
      }
    }
  }
}

private struct KeyBindingRowView: View {
  let binding: KeyBinding
  let isRecording: Bool
  let onStartRecording: () -> Void
  let onRemove: () -> Void
  @State private var isHovered = false

  var body: some View {
    HStack(spacing: 8) {
      Text(binding.action.displayName)
        .font(.caption)
        .foregroundStyle(Theme.primaryText)
        .lineLimit(1)
        .frame(maxWidth: .infinity, alignment: .leading)

      Button(action: onStartRecording) {
        Text(isRecording ? "请按键…" : KeyCodeHelper.displayLabel(for: binding.key))
          .font(.caption.monospaced().weight(.semibold))
          .foregroundStyle(isRecording ? Theme.accent : Theme.primaryText)
          .padding(.horizontal, 8)
          .padding(.vertical, 4)
          .frame(minWidth: 52)
          .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
              .fill(isRecording ? Theme.activeBadgeBg : Color.white.opacity(0.10))
              .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                  .stroke(isRecording ? Theme.accent : Theme.surfaceBorder, lineWidth: 1)
              )
          )
      }
      .buttonStyle(.plain)
      .help("点击修改快捷键")

      if isHovered {
        Button(action: onRemove) {
          Image(systemName: "xmark.circle.fill")
            .font(.system(size: 13))
            .foregroundStyle(Theme.secondaryText)
        }
        .buttonStyle(.plain)
        .help("删除快捷键")
      }
    }
    .padding(.horizontal, 8)
    .padding(.vertical, 6)
    .background(
      RoundedRectangle(cornerRadius: 7, style: .continuous)
        .fill(isHovered ? Color.white.opacity(0.06) : Color.clear)
    )
    .onHover { hovering in
      isHovered = hovering
    }
  }
}
