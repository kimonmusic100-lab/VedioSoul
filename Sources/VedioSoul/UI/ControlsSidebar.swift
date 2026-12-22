import SwiftUI

struct ControlsSidebar: View {
  @Environment(PlayerModel.self) private var model
  @State private var showRawCommandEditor = false
  @State private var rawKeyInput = ""
  @State private var rawCommandInput = ""

  var body: some View {
    VStack(spacing: 0) {
      header
      Rectangle()
        .fill(Theme.surfaceBorder)
        .frame(height: 1)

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
    .frame(width: 344)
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
    VStack(spacing: 10) {
      HStack {
        Text("设置")
          .font(.system(size: 16, weight: .semibold))
          .foregroundStyle(Theme.primaryText)
        Spacer()
      }
      .frame(height: 22)

      HStack(spacing: 2) {
        EnergySegmentPill(title: "音轨", active: model.settingsTab == .tracks) {
          model.recordingBindingID = nil
          model.settingsTab = .tracks
        }
        EnergySegmentPill(title: "按键", active: model.settingsTab == .keys) {
          model.settingsTab = .keys
        }
        EnergySegmentPill(title: "常规", active: model.settingsTab == .gestures) {
          model.recordingBindingID = nil
          model.settingsTab = .gestures
        }
        EnergySegmentPill(title: "插件", active: model.settingsTab == .plugins) {
          model.recordingBindingID = nil
          model.settingsTab = .plugins
        }
      }
      .padding(3)
      .background(Capsule(style: .continuous).fill(Theme.surfaceHigh.opacity(0.65)))
    }
    .padding(.horizontal, 14)
    .padding(.vertical, 12)
  }

  // MARK: - Keys Tab

  private var keysTab: some View {
    VStack(spacing: 0) {
      ScrollView {
        LazyVStack(spacing: 4) {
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

      Rectangle()
        .fill(Theme.surfaceBorder)
        .frame(height: 1)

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
            .padding(.horizontal, 11)
            .padding(.vertical, 5.5)
            .background(
              Capsule(style: .continuous)
                .fill(Theme.surfaceHigh)
                .overlay(Capsule(style: .continuous).stroke(Theme.surfaceBorder, lineWidth: 1))
            )
        }
        .menuStyle(.borderlessButton)
        .fixedSize()

        Spacer()

        EnergyActionButton(title: "导入") {
          model.importInputConfPanel()
        }
        EnergyActionButton(title: "导出") {
          model.exportInputConfPanel()
        }
        EnergyActionButton(title: "恢复默认") {
          model.resetKeyBindings()
        }
      }
      .padding(.horizontal, 12)
      .padding(.vertical, 10)
    }
  }

  private var rawCommandBox: some View {
    let boxShape = RoundedRectangle(cornerRadius: 12, style: .continuous)
    let inputShape = RoundedRectangle(cornerRadius: 8, style: .continuous)

    return VStack(alignment: .leading, spacing: 8) {
      Text("添加自定义 mpv 命令")
        .font(.caption.weight(.semibold))
        .foregroundStyle(Theme.primaryText)

      TextField("按键名（如 s 或 Meta+1）", text: $rawKeyInput)
        .textFieldStyle(.plain)
        .font(.caption)
        .foregroundStyle(Theme.primaryText)
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .background(
          inputShape
            .fill(Theme.surfaceHigh)
            .overlay(inputShape.stroke(Theme.surfaceBorder, lineWidth: 1))
        )

      TextField("mpv 命令（如 screenshot）", text: $rawCommandInput)
        .textFieldStyle(.plain)
        .font(.caption)
        .foregroundStyle(Theme.primaryText)
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .background(
          inputShape
            .fill(Theme.surfaceHigh)
            .overlay(inputShape.stroke(Theme.surfaceBorder, lineWidth: 1))
        )

      HStack {
        Spacer()
        EnergyActionButton(title: "取消") {
          showRawCommandEditor = false
        }
        EnergyPrimaryButton(title: "确定") {
          let key = rawKeyInput.trimmingCharacters(in: .whitespacesAndNewlines)
          let cmd = rawCommandInput.trimmingCharacters(in: .whitespacesAndNewlines)
          if !key.isEmpty, let action = InputAction.fromMPVCommandLine(cmd) {
            model.updateInputConfig { $0.keyBindings.append(KeyBinding(key: key, action: action)) }
            showRawCommandEditor = false
          }
        }
      }
    }
    .padding(12)
    .background(
      boxShape
        .fill(Theme.surface)
        .overlay(boxShape.stroke(Theme.surfaceBorder, lineWidth: 1))
    )
  }

  // MARK: - Gestures Tab

  private var gesturesTab: some View {
    VStack(spacing: 0) {
      ScrollView {
        VStack(alignment: .leading, spacing: 16) {
          HStack {
            Text("外观主题")
              .font(.caption)
              .foregroundStyle(Theme.secondaryText)
            Spacer()
            HStack(spacing: 4) {
              ForEach(AppAppearanceMode.allCases, id: \.self) { mode in
                EnergyChoicePill(title: mode.label, selected: model.appearanceMode == mode) {
                  withAnimation(.easeInOut(duration: 0.25)) {
                    model.appearanceMode = mode
                  }
                }
              }
            }
          }

          Rectangle()
            .fill(Theme.surfaceBorder)
            .frame(height: 1)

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

          Rectangle()
            .fill(Theme.surfaceBorder)
            .frame(height: 1)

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
              range: 0.5...2.0,
              isEnergy: false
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
              EnergyChoicePill(title: "标准", selected: !model.inputConfig.gestures.invertScrollDirection) {
                model.updateInputConfig { $0.gestures.invertScrollDirection = false }
              }
              EnergyChoicePill(title: "反转", selected: model.inputConfig.gestures.invertScrollDirection) {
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
              EnergyChoicePill(title: "关", selected: !model.inputConfig.enableThumbnailPreview) {
                model.updateInputConfig { $0.enableThumbnailPreview = false }
              }
              EnergyChoicePill(title: "开", selected: model.inputConfig.enableThumbnailPreview) {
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
              EnergyChoicePill(title: "关", selected: !model.autoResizeWindowToVideo) {
                model.autoResizeWindowToVideo = false
              }
              EnergyChoicePill(title: "开", selected: model.autoResizeWindowToVideo) {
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
              EnergyChoicePill(title: "关", selected: !model.autoHideTitlebar) {
                model.autoHideTitlebar = false
              }
              EnergyChoicePill(title: "开", selected: model.autoHideTitlebar) {
                model.autoHideTitlebar = true
              }
            }
          }

          HStack {
            Text("默认视频播放器")
              .font(.caption)
              .foregroundStyle(Theme.secondaryText)
            Spacer()
            EnergyActionButton(title: "设为默认") {
              model.setAsDefaultVideoPlayer()
            }
          }
        }
        .padding(14)
      }

      Rectangle()
        .fill(Theme.surfaceBorder)
        .frame(height: 1)

      HStack {
        Spacer()
        EnergyActionButton(title: "恢复默认手势") {
          model.resetGestures()
        }
      }
      .padding(.horizontal, 12)
      .padding(.vertical, 10)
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
          EnergyChoicePill(title: label(option), selected: option == selected) {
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
    let badgeShape = RoundedRectangle(cornerRadius: 8, style: .continuous)
    let rowShape = RoundedRectangle(cornerRadius: 10, style: .continuous)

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
          .padding(.horizontal, 9)
          .padding(.vertical, 4)
          .frame(minWidth: 52)
          .background(
            badgeShape
              .fill(isRecording ? Theme.energyContainer : Theme.surfaceHigh)
              .overlay(
                badgeShape
                  .stroke(isRecording ? Theme.energySky : Theme.surfaceBorder, lineWidth: 1)
              )
          )
          .shadow(color: isRecording ? Theme.energyBlue.opacity(0.35) : Color.clear, radius: 6)
      }
      .buttonStyle(.plain)
      .pointerCursor()
      .help("点击修改快捷键")

      if isHovered {
        Button(action: onRemove) {
          Image(systemName: "xmark.circle.fill")
            .font(.system(size: 13))
            .foregroundStyle(Theme.secondaryText)
        }
        .buttonStyle(.plain)
        .pointerCursor()
        .help("删除快捷键")
      }
    }
    .padding(.horizontal, 10)
    .padding(.vertical, 6)
    .background(
      rowShape.fill(isHovered ? Theme.pillBg : Color.clear)
    )
    .onHover { hovering in
      isHovered = hovering
    }
  }
}
