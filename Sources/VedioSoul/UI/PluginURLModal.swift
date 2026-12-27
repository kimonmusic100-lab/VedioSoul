import AppKit
import SwiftUI

struct PluginURLModal: View {
  @Environment(PlayerModel.self) private var model
  @State private var urlInput: String = ""
  @State private var selectedPluginID: String = ""
  @State private var errorMessage: String? = nil
  @State private var isResolving: Bool = false
  @State private var resolveTask: Task<Void, Never>? = nil
  @FocusState private var isInputFocused: Bool

  private var openerPlugins: [InstalledPlugin] {
    model.pluginManager.enabledURLOpenerPlugins
  }

  private var activePlugin: InstalledPlugin? {
    openerPlugins.first { $0.id == selectedPluginID } ?? openerPlugins.first
  }

  var body: some View {
    let cardShape = RoundedRectangle(cornerRadius: 24, style: .continuous)
    let inputShape = RoundedRectangle(cornerRadius: 14, style: .continuous)

    ZStack {
      Theme.modalScrim
        .ignoresSafeArea()
        .onTapGesture {
          dismiss()
        }

      VStack(spacing: 0) {
        if isResolving {
          EnergyShimmerLine(height: 2.5)
        }

        VStack(alignment: .leading, spacing: 14) {
          HStack {
            Image(systemName: "puzzlepiece.extension")
              .font(.system(size: 14, weight: .semibold))
              .foregroundStyle(Theme.accent)
            Text("通过插件打开链接")
              .font(.headline)
              .foregroundStyle(Theme.primaryText)
            Spacer()
            Button {
              dismiss()
            } label: {
              Image(systemName: "xmark")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(Theme.secondaryText)
                .frame(width: 24, height: 24)
                .background(Circle().fill(Theme.pillBg))
                .contentShape(Circle())
            }
            .buttonStyle(SnappyButtonStyle())
            .pointerCursor()
            .help("关闭 (Esc)")
          }

          if openerPlugins.count > 1 {
            ScrollView(.horizontal, showsIndicators: false) {
              HStack(spacing: 6) {
                ForEach(openerPlugins) { plugin in
                  EnergyChoicePill(
                    title: plugin.manifest.name,
                    selected: activePlugin?.id == plugin.id
                  ) {
                    selectedPluginID = plugin.id
                  }
                }
              }
            }
          }

          HStack(spacing: 8) {
            TextField(activePlugin?.manifest.urlPlaceholder ?? "粘贴需要由插件解析播放的链接…", text: $urlInput)
              .textFieldStyle(.plain)
              .focusEffectDisabled()
              .font(.callout)
              .foregroundStyle(Theme.primaryText)
              .focused($isInputFocused)
              .disabled(isResolving)
              .onChange(of: urlInput) { _, _ in
                if errorMessage != nil { errorMessage = nil }
              }
              .onSubmit {
                submit()
              }

            if !urlInput.isEmpty && !isResolving {
              Button {
                urlInput = ""
                errorMessage = nil
              } label: {
                Image(systemName: "xmark.circle.fill")
                  .font(.system(size: 13))
                  .foregroundStyle(Theme.mutedIcon)
              }
              .buttonStyle(.plain)
              .pointerCursor()
              .help("清空")
            }

            Button {
              pasteFromClipboard()
            } label: {
              Image(systemName: "doc.on.clipboard")
                .font(.system(size: 12.5))
                .foregroundStyle(Theme.secondaryText)
                .frame(width: 26, height: 26)
                .background(Circle().fill(Theme.pillBg))
                .contentShape(Circle())
            }
            .buttonStyle(SnappyButtonStyle())
            .disabled(isResolving)
            .pointerCursor(!isResolving)
            .help("粘贴剪贴板")
          }
          .padding(.horizontal, 12)
          .padding(.vertical, 9)
          .background(inputShape.fill(Theme.surfaceHigh))
          .overlay(
            inputShape.stroke(
              isInputFocused ? Theme.energySky.opacity(0.55) : Theme.surfaceBorder,
              lineWidth: 1
            )
          )

          if isResolving {
            HStack(spacing: 8) {
              ProgressView().controlSize(.small)
              Text("正在调用插件解析…")
                .font(.caption)
                .foregroundStyle(Theme.secondaryText)
            }
          } else if let errorMessage {
            HStack(spacing: 6) {
              Image(systemName: "exclamationmark.circle").font(.caption)
              Text(errorMessage).font(.caption)
            }
            .foregroundStyle(Theme.destructiveTint)
          } else if let plugin = activePlugin {
            Text("当前使用插件：\(plugin.manifest.name)（v\(plugin.manifest.version)）")
              .font(.caption2)
              .foregroundStyle(Theme.secondaryText)
          }

          HStack(spacing: 8) {
            Spacer()

            EnergyActionButton(title: "取消") {
              dismiss()
            }

            EnergyPrimaryButton(
              title: isResolving ? "解析中…" : "播放",
              isLoading: isResolving,
              disabled: activePlugin == nil || urlInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ) {
              submit()
            }
          }
        }
        .padding(20)
      }
      .frame(width: 468)
      .energySurface(cardShape, style: .panel)
      .clipShape(cardShape)
      .overlay(
        cardShape.stroke(Theme.surfaceBorderStrong, lineWidth: 1)
      )
      .shadow(color: Theme.shadowColor, radius: 14, x: 0, y: 5)
    }
    .onAppear {
      if selectedPluginID.isEmpty, let first = openerPlugins.first {
        selectedPluginID = first.id
      }
      if urlInput.isEmpty,
         let clip = NSPasteboard.general.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines),
         clip.contains("://") {
        urlInput = clip
      }
      isInputFocused = true
    }
    .onDisappear {
      resolveTask?.cancel()
      resolveTask = nil
    }
  }

  private func dismiss() {
    resolveTask?.cancel()
    resolveTask = nil
    isResolving = false
    model.isPluginURLModalPresented = false
  }

  private func pasteFromClipboard() {
    guard let clip = NSPasteboard.general.string(forType: .string) else { return }
    urlInput = clip.trimmingCharacters(in: .whitespacesAndNewlines)
    errorMessage = nil
    isInputFocused = true
  }

  private func submit() {
    let trimmed = urlInput.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty, !isResolving, let plugin = activePlugin else { return }

    errorMessage = nil
    isResolving = true
    resolveTask?.cancel()
    resolveTask = Task { @MainActor in
      do {
        let resolved = try await model.pluginManager.resolveURL(trimmed, using: plugin)
        guard !Task.isCancelled else { return }
        isResolving = false
        model.isPluginURLModalPresented = false
        model.openPluginResolved(resolved, fallbackURL: trimmed, originPluginID: plugin.id)
      } catch is CancellationError {
        isResolving = false
      } catch {
        guard !Task.isCancelled else { return }
        isResolving = false
        errorMessage = error.localizedDescription
      }
    }
  }
}
