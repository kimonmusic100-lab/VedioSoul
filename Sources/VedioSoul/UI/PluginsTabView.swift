import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct PluginsTabView: View {
  @Environment(PlayerModel.self) private var model
  @State private var feedbackMessage: String? = nil

  var body: some View {
    VStack(spacing: 0) {
      ScrollView {
        VStack(alignment: .leading, spacing: 10) {
          if model.pluginManager.plugins.isEmpty {
            VStack(spacing: 10) {
              Image(systemName: "puzzlepiece.extension")
                .font(.system(size: 28, weight: .light))
                .foregroundStyle(Theme.mutedIcon)
              Text("未安装插件")
                .font(.callout.weight(.medium))
                .foregroundStyle(Theme.primaryText)
              Text("支持导入 .zip 压缩包或插件目录")
                .font(.caption2)
                .foregroundStyle(Theme.secondaryText)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 12)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 48)
          } else {
            ForEach(model.pluginManager.plugins) { plugin in
              PluginRowCard(
                plugin: plugin,
                onToggle: { enabled in
                  model.pluginManager.setEnabled(enabled, for: plugin.id)
                },
                onOpenChannel: {
                  model.activePanel = .none
                  model.pluginManager.openChannel(plugin.id)
                },
                onRemove: {
                  model.pluginManager.removePlugin(id: plugin.id)
                }
              )
            }
          }

          if let feedbackMessage {
            Text(feedbackMessage)
              .font(.caption2)
              .foregroundStyle(Theme.secondaryText)
              .padding(.top, 4)
          }
        }
        .padding(12)
      }

      Rectangle()
        .fill(Theme.surfaceBorder)
        .frame(height: 1)

      HStack(spacing: 8) {
        EnergyActionButton(title: "导入插件…") {
          importPluginPanel()
        }
        Spacer()
        EnergyActionButton(title: "刷新") {
          model.pluginManager.reload()
          feedbackMessage = "已重新扫描（共 \(model.pluginManager.plugins.count) 个插件）"
        }
      }
      .padding(.horizontal, 12)
      .padding(.vertical, 10)
    }
  }

  private func importPluginPanel() {
    let panel = NSOpenPanel()
    panel.allowsMultipleSelection = false
    panel.canChooseDirectories = true
    panel.canChooseFiles = true
    panel.allowedContentTypes = [.zip]
    panel.message = "选择插件 .zip 压缩包或插件文件夹"
    guard panel.runModal() == .OK, let sourceURL = panel.url else { return }
    do {
      let installed = try model.pluginManager.importPlugin(from: sourceURL)
      feedbackMessage = "已导入：\(installed.manifest.name)"
    } catch {
      feedbackMessage = error.localizedDescription
    }
  }
}

private struct PluginRowCard: View {
  let plugin: InstalledPlugin
  let onToggle: (Bool) -> Void
  let onOpenChannel: () -> Void
  let onRemove: () -> Void

  var body: some View {
    let cardShape = RoundedRectangle(cornerRadius: 14, style: .continuous)

    VStack(alignment: .leading, spacing: 8) {
      HStack(alignment: .center, spacing: 8) {
        Capsule(style: .continuous)
          .fill(Color(hex: plugin.manifest.effectiveBrand.primaryHex))
          .frame(width: 4, height: 22)

        VStack(alignment: .leading, spacing: 2) {
          HStack(spacing: 6) {
            Text(plugin.manifest.name)
              .font(.callout.weight(.semibold))
              .foregroundStyle(Theme.primaryText)
            Text("v\(plugin.manifest.version)")
              .font(.caption2.monospacedDigit())
              .foregroundStyle(Theme.mutedIcon)
          }
          if let desc = plugin.manifest.description, !desc.isEmpty {
            Text(desc)
              .font(.caption2)
              .foregroundStyle(Theme.secondaryText)
              .lineLimit(2)
          }
        }

        Spacer()

        Button {
          onToggle(!plugin.isEnabled)
        } label: {
          Text(plugin.isEnabled ? "已启用" : "已停用")
            .font(.caption2.weight(.medium))
            .foregroundStyle(plugin.isEnabled ? Theme.accent : Theme.secondaryText)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(
              Capsule(style: .continuous)
                .fill(plugin.isEnabled ? Theme.energyContainer : Theme.pillBg)
            )
            .overlay(
              Capsule(style: .continuous)
                .stroke(plugin.isEnabled ? Theme.energyContainerBorder : Theme.surfaceBorder, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .pointerCursor()
      }

      HStack(spacing: 6) {
        ForEach(plugin.manifest.capabilities, id: \.self) { cap in
          Text(cap == .channel ? "频道" : "链接解析")
            .font(.caption2)
            .foregroundStyle(Theme.secondaryText)
            .padding(.horizontal, 8)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(Theme.surfaceHigh))
        }

        Spacer()

        if plugin.isEnabled && plugin.manifest.capabilities.contains(.channel) {
          Button("打开", action: onOpenChannel)
            .buttonStyle(.plain)
            .font(.caption2.weight(.medium))
            .foregroundStyle(Theme.accent)
            .pointerCursor()
        }

        Button("移除", role: .destructive, action: onRemove)
          .buttonStyle(.plain)
          .font(.caption2)
          .foregroundStyle(Theme.mutedIcon)
          .pointerCursor()
      }
    }
    .padding(12)
    .background(
      cardShape
        .fill(Theme.surface)
        .overlay(
          cardShape.stroke(Theme.surfaceBorder, lineWidth: 1)
        )
    )
  }
}
