import SwiftUI

private struct ChannelPanelCloseButton: View {
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      Image(systemName: "xmark")
        .font(.system(size: 11, weight: .semibold))
        .foregroundStyle(Theme.secondaryText)
        .frame(width: 24, height: 24)
        .background(Circle().fill(Theme.pillBg))
        .contentShape(Circle())
    }
    .buttonStyle(SnappyButtonStyle())
    .pointerCursor()
    .help("关闭 (Esc)")
  }
}

struct PluginHistoryPanel: View {
  @Environment(PlayerModel.self) private var model
  let plugin: InstalledPlugin
  let brand: PluginBrand

  var body: some View {
    let items = model.pluginManager.pluginHistory(for: plugin.id)

    VStack(spacing: 0) {
      HStack {
        Text("\(brand.displayName)播放历史")
          .font(.system(size: 16, weight: .semibold))
          .foregroundStyle(Theme.primaryText)
        Spacer()
        if !items.isEmpty {
          Button {
            model.pluginManager.clearPluginHistory(for: plugin.id)
          } label: {
            Text("清空")
              .font(.caption)
              .foregroundStyle(Theme.secondaryText)
              .padding(.horizontal, 9)
              .padding(.vertical, 3.5)
              .background(Capsule(style: .continuous).fill(Theme.surfaceHigh))
              .contentShape(Capsule(style: .continuous))
          }
          .buttonStyle(SnappyButtonStyle())
          .pointerCursor()
        }
        ChannelPanelCloseButton {
          model.pluginManager.closeChannelPanel()
        }
      }
      .padding(.horizontal, 14)
      .padding(.vertical, 12)

      Rectangle()
        .fill(Theme.surfaceBorder)
        .frame(height: 1)

      if items.isEmpty {
        VStack(spacing: 10) {
          Image(systemName: "clock.arrow.circlepath")
            .font(.system(size: 26, weight: .light))
            .foregroundStyle(Theme.mutedIcon)
          Text("暂无播放记录")
            .font(.callout)
            .foregroundStyle(Theme.secondaryText)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
      } else {
        ScrollView {
          LazyVStack(spacing: 6) {
            ForEach(items) { item in
              PluginHistoryRowView(item: item) {
                model.playPluginHistoryItem(item, from: plugin)
              } onRemove: {
                model.pluginManager.removePluginHistoryItem(videoID: item.videoID, pluginID: plugin.id)
              }
            }
          }
          .padding(10)
        }
      }
    }
  }
}

struct PluginHistoryRowView: View {
  let item: PluginHistoryItem
  let onPlay: () -> Void
  let onRemove: () -> Void

  @State private var isHovered = false

  var body: some View {
    let rowShape = RoundedRectangle(cornerRadius: 12, style: .continuous)
    let thumbShape = RoundedRectangle(cornerRadius: 6, style: .continuous)

    HStack(spacing: 10) {
      Button(action: onPlay) {
        HStack(spacing: 10) {
          PluginImageView(url: item.parsedThumbnailURL)
            .frame(width: 68, height: 38)
            .clipShape(thumbShape)
            .overlay(thumbShape.stroke(Theme.surfaceBorder, lineWidth: 1))

          VStack(alignment: .leading, spacing: 3) {
            Text(item.title)
              .font(.caption.weight(.medium))
              .foregroundStyle(Theme.primaryText)
              .lineLimit(1)

            Text(subtitleText)
              .font(.caption2.monospacedDigit())
              .foregroundStyle(Theme.secondaryText)
              .lineLimit(1)

            if item.progress > 0.01 && !item.isFinished {
              GeometryReader { geo in
                ZStack(alignment: .leading) {
                  Capsule().fill(Theme.sliderTrack)
                  Capsule()
                    .fill(Theme.energyBeamGradient)
                    .frame(width: max(4, geo.size.width * item.progress))
                }
              }
              .frame(height: 2.5)
            }
          }
          .frame(maxWidth: .infinity, alignment: .leading)
        }
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .pointerCursor()

      if isHovered {
        Button(action: onRemove) {
          Image(systemName: "xmark")
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(Theme.secondaryText)
            .frame(width: 22, height: 22)
            .background(Circle().fill(Theme.pillHoverBg))
            .contentShape(Circle())
        }
        .buttonStyle(SnappyButtonStyle())
        .pointerCursor()
        .help("移除此记录")
      }
    }
    .padding(8)
    .background(rowShape.fill(isHovered ? Theme.pillHoverBg : Theme.pillBg))
    .onHover { isHovered = $0 }
  }

  private var subtitleText: String {
    if item.isFinished { return "已看完" }
    if item.duration > 0 {
      return "\(TimeFormat.string(from: item.lastPosition)) / \(TimeFormat.string(from: item.duration))"
    }
    return "上次至 \(TimeFormat.string(from: item.lastPosition))"
  }
}

struct PluginSettingsPanel: View {
  @Environment(PlayerModel.self) private var model
  let plugin: InstalledPlugin
  let brand: PluginBrand
  let feed: PluginManager.FeedState

  var body: some View {
    VStack(spacing: 0) {
      HStack {
        Text("\(brand.displayName)设置")
          .font(.system(size: 16, weight: .semibold))
          .foregroundStyle(Theme.primaryText)
        Spacer()
        ChannelPanelCloseButton {
          model.pluginManager.closeChannelPanel()
        }
      }
      .padding(.horizontal, 14)
      .padding(.vertical, 12)

      Rectangle()
        .fill(Theme.surfaceBorder)
        .frame(height: 1)

      ScrollView {
        VStack(alignment: .leading, spacing: 14) {
          if feed.settings.isEmpty && feed.settingsActions.isEmpty {
            Text("当前插件暂无可配置项")
              .font(.callout)
              .foregroundStyle(Theme.secondaryText)
              .frame(maxWidth: .infinity, alignment: .center)
              .padding(.vertical, 36)
          } else {
            ForEach(feed.settings) { field in
              settingFieldView(field)
            }

            if !feed.settingsActions.isEmpty {
              Rectangle()
                .fill(Theme.surfaceBorder)
                .frame(height: 1)
              VStack(spacing: 6) {
                ForEach(feed.settingsActions) { action in
                  let actionKey = "\(plugin.id)::channel::\(action.id)"
                  let isRunning = model.pluginManager.runningActionKey == actionKey
                  let isDisabled = model.pluginManager.runningActionKey != nil && !isRunning
                  PluginSettingsActionRow(
                    action: action,
                    isRunning: isRunning,
                    disabled: isDisabled
                  ) {
                    model.runPluginAction(action, plugin: plugin)
                  }
                }
              }
            }
          }
        }
        .padding(14)
      }
    }
  }

  @ViewBuilder
  private func settingFieldView(_ field: PluginSettingField) -> some View {
    switch field.kind {
    case "select":
      let current = field.stringValue ?? ""
      let options = field.options ?? []
      VStack(alignment: .leading, spacing: 10) {
        HStack {
          Text(field.title)
            .font(.callout)
            .foregroundStyle(Theme.primaryText)
          Spacer()
          HStack(spacing: 4) {
            ForEach(options) { option in
              EnergyChoicePill(title: option.title, selected: current == option.id) {
                if let actionID = field.actionID, current != option.id {
                  model.runPluginActionID(actionID, plugin: plugin, params: ["value": option.id], icon: "waveform")
                }
              }
            }
          }
        }

        if let revealValue = field.revealsAPIKeysForValue, current == revealValue {
          PluginCloudAPIKeysEditor()
            .transition(.opacity.combined(with: .move(edge: .top)))
        }
      }
      .animation(.spring(response: 0.28, dampingFraction: 0.86), value: current)
    case "toggle":
      let current = field.boolValue ?? false
      HStack {
        Text(field.title)
          .font(.callout)
          .foregroundStyle(Theme.primaryText)
        Spacer()
        HStack(spacing: 4) {
          EnergyChoicePill(title: "关", selected: !current) {
            if let actionID = field.actionID, current {
              model.runPluginActionID(actionID, plugin: plugin, params: ["value": false], icon: "switch.2")
            }
          }
          EnergyChoicePill(title: "开", selected: current) {
            if let actionID = field.actionID, !current {
              model.runPluginActionID(actionID, plugin: plugin, params: ["value": true], icon: "switch.2")
            }
          }
        }
      }
    case "path":
      VStack(alignment: .leading, spacing: 6) {
        Text(field.title)
          .font(.callout)
          .foregroundStyle(Theme.primaryText)
        Text(field.stringValue ?? "")
          .font(.caption2)
          .foregroundStyle(Theme.secondaryText)
          .lineLimit(2)
          .truncationMode(.middle)
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(.horizontal, 10)
          .padding(.vertical, 7)
          .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.surfaceHigh))
        HStack(spacing: 8) {
          if let actionID = field.actionID {
            EnergyActionButton(title: field.buttonTitle ?? "打开") {
              model.runPluginActionID(actionID, plugin: plugin, icon: "folder")
            }
          }
          if let secondaryID = field.secondaryActionID {
            EnergyActionButton(title: field.secondaryButtonTitle ?? "更改") {
              model.pickDirectoryAndRunPluginAction(actionID: secondaryID, plugin: plugin)
            }
          }
          Spacer()
        }
      }
    default:
      HStack {
        Text(field.title)
          .font(.callout)
          .foregroundStyle(Theme.secondaryText)
        Spacer()
        Text(field.stringValue ?? "")
          .font(.caption.monospacedDigit())
          .foregroundStyle(Theme.primaryText)
      }
    }
  }
}

struct CloudAPIKeyFieldRow: View {
  let title: String
  let portalURL: String
  let placeholder: String
  @Binding var text: String
  var onSave: (() -> Void)? = nil

  var body: some View {
    let isCompact = onSave != nil
    let inputShape = RoundedRectangle(cornerRadius: isCompact ? 9 : 10, style: .continuous)

    VStack(alignment: .leading, spacing: isCompact ? 4 : 5) {
      HStack {
        Text(title)
          .font(.caption.weight(.medium))
          .foregroundStyle(isCompact ? Theme.secondaryText : Theme.primaryText)
        Spacer()
        Button("获取 Key") {
          if let url = URL(string: portalURL) {
            NSWorkspace.shared.open(url)
          }
        }
        .font(.caption2)
        .foregroundStyle(Theme.accent)
        .buttonStyle(.plain)
        .pointerCursor()
      }

      HStack(spacing: 6) {
        SecureField(placeholder, text: $text)
          .textFieldStyle(.plain)
          .font(.caption)
          .foregroundStyle(Theme.primaryText)
          .onSubmit { onSave?() }
          .padding(.horizontal, isCompact ? 8 : 10)
          .padding(.vertical, isCompact ? 6 : 7.5)
          .background(inputShape.fill(Theme.surfaceHigh))
          .overlay(inputShape.stroke(Theme.surfaceBorder, lineWidth: 1))

        if let onSave {
          EnergyActionButton(title: "保存", action: onSave)
        }
      }
    }
  }
}

struct PluginCloudAPIKeysEditor: View {
  @Environment(PlayerModel.self) private var model
  @State private var groqDraft: String = ""
  @State private var deepgramDraft: String = ""

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      CloudAPIKeyFieldRow(
        title: "Groq API Key",
        portalURL: "https://console.groq.com/keys",
        placeholder: "gsk_…",
        text: $groqDraft,
        onSave: saveGroq
      )

      CloudAPIKeyFieldRow(
        title: "Deepgram API Key",
        portalURL: "https://console.deepgram.com/",
        placeholder: "可选，用于多说话人分离",
        text: $deepgramDraft,
        onSave: saveDeepgram
      )
    }
    .padding(10)
    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.surface))
    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Theme.surfaceBorder, lineWidth: 1))
    .onAppear {
      groqDraft = model.groqAPIKey
      deepgramDraft = model.deepgramAPIKey
    }
    .onChange(of: model.groqAPIKey) { _, val in
      if groqDraft != val { groqDraft = val }
    }
    .onChange(of: model.deepgramAPIKey) { _, val in
      if deepgramDraft != val { deepgramDraft = val }
    }
  }

  private func saveGroq() {
    let trimmed = groqDraft.trimmingCharacters(in: .whitespacesAndNewlines)
    model.groqAPIKey = trimmed
    groqDraft = trimmed
    model.showOSD(icon: "key", text: trimmed.isEmpty ? "已清空 Groq API Key" : "已保存 Groq API Key")
  }

  private func saveDeepgram() {
    let trimmed = deepgramDraft.trimmingCharacters(in: .whitespacesAndNewlines)
    model.deepgramAPIKey = trimmed
    deepgramDraft = trimmed
    model.showOSD(icon: "key", text: trimmed.isEmpty ? "已清空 Deepgram API Key" : "已保存 Deepgram API Key")
  }
}

struct PluginSettingsActionRow: View {
  let action: PluginAction
  let isRunning: Bool
  let disabled: Bool
  let onTrigger: () -> Void

  @State private var isHovered = false

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
    Button(action: onTrigger) {
      HStack(spacing: 8) {
        if isRunning {
          ProgressView().controlSize(.mini)
        } else if let icon = action.icon, !icon.isEmpty {
          Image(systemName: icon)
            .font(.system(size: 12))
            .foregroundStyle(action.destructive == true ? Theme.destructiveTint : Theme.secondaryText)
            .frame(width: 16)
        }
        Text(action.title)
          .font(.caption.weight(.medium))
          .foregroundStyle(action.destructive == true ? Theme.destructiveTint : Theme.primaryText)
        Spacer()
      }
      .padding(.horizontal, 12)
      .padding(.vertical, 8.5)
      .background(shape.fill(isHovered && !disabled ? Theme.surfaceHover : Theme.surface))
      .overlay(shape.stroke(Theme.surfaceBorder, lineWidth: 1))
      .contentShape(shape)
      .animation(.easeOut(duration: 0.12), value: isHovered)
    }
    .buttonStyle(SnappyButtonStyle())
    .disabled(disabled || isRunning)
    .opacity(disabled && !isRunning ? 0.45 : 1.0)
    .pointerCursor(!disabled && !isRunning)
    .onHover { isHovered = $0 }
  }
}
