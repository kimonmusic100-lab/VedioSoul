import AppKit
import SwiftUI

struct PluginInstallSetupModal: View {
  @Environment(PlayerModel.self) private var model
  let plugin: InstalledPlugin

  @State private var selectedOptionID: String = ""
  @State private var groqKeyDraft: String = ""
  @State private var deepgramKeyDraft: String = ""

  private var setup: PluginInstallSetup? {
    plugin.manifest.installSetup
  }

  private var selectedOption: PluginSettingOption? {
    guard let setup else { return nil }
    return setup.options.first { $0.id == selectedOptionID } ?? setup.options.first
  }

  private var showsCloudAPIInputs: Bool {
    selectedOption?.usesCloudAPI == true
  }

  var body: some View {
    let cardShape = RoundedRectangle(cornerRadius: 24, style: .continuous)

    ZStack {
      Theme.modalScrim
        .ignoresSafeArea()
        .onTapGesture {
          dismissWithDefault()
        }

      if let setup {
        VStack(alignment: .leading, spacing: 16) {
          HStack(spacing: 10) {
            PluginLogoView(plugin: plugin, size: 28)

            Text(setup.title)
              .font(.headline)
              .foregroundStyle(Theme.primaryText)

            Spacer()

            Button {
              dismissWithDefault()
            } label: {
              Image(systemName: "xmark")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(Theme.secondaryText)
                .frame(width: 24, height: 24)
                .background(Circle().fill(Theme.pillBg))
                .contentShape(Circle())
            }
            .buttonStyle(SnappyButtonStyle())
            .keyboardShortcut(.cancelAction)
            .pointerCursor()
            .help("关闭 (Esc)")
          }

          VStack(spacing: 8) {
            ForEach(setup.options) { option in
              optionRow(option)
            }
          }

          if showsCloudAPIInputs {
            cloudAPIKeyFields
              .transition(.opacity.combined(with: .move(edge: .top)))
          }

          HStack {
            Spacer()
            EnergyPrimaryButton(title: setup.confirmTitle ?? "完成") {
              confirmSelection(setup)
            }
          }
        }
        .padding(20)
        .frame(width: 448)
        .energySurface(cardShape, style: .panel)
        .clipShape(cardShape)
        .overlay(
          cardShape.stroke(Theme.surfaceBorderStrong, lineWidth: 1)
        )
        .shadow(color: Theme.shadowColor, radius: 14, x: 0, y: 5)
        .animation(.spring(response: 0.28, dampingFraction: 0.86), value: showsCloudAPIInputs)
      }
    }
    .onAppear {
      if let setup {
        selectedOptionID = setup.defaultValue ?? setup.options.first?.id ?? ""
      }
      groqKeyDraft = model.groqAPIKey
      deepgramKeyDraft = model.deepgramAPIKey
    }
  }

  private func optionRow(_ option: PluginSettingOption) -> some View {
    let isSelected = (selectedOption?.id == option.id)
    let rowShape = RoundedRectangle(cornerRadius: 14, style: .continuous)

    return Button {
      withAnimation(.spring(response: 0.26, dampingFraction: 0.84)) {
        selectedOptionID = option.id
      }
    } label: {
      HStack(alignment: .center, spacing: 12) {
        ZStack {
          Circle()
            .stroke(isSelected ? Theme.accent : Theme.surfaceBorderStrong, lineWidth: isSelected ? 1.8 : 1.2)
            .frame(width: 18, height: 18)
          if isSelected {
            Circle()
              .fill(Theme.accent)
              .frame(width: 9, height: 9)
          }
        }

        VStack(alignment: .leading, spacing: 3) {
          HStack(spacing: 6) {
            Text(option.title)
              .font(.callout.weight(.semibold))
              .foregroundStyle(Theme.primaryText)

            if let badge = option.badge, !badge.isEmpty {
              Text(badge)
                .font(.caption2.weight(.medium))
                .foregroundStyle(Theme.accent)
                .padding(.horizontal, 6.5)
                .padding(.vertical, 1.5)
                .background(Capsule(style: .continuous).fill(Theme.energyContainer))
                .overlay(Capsule(style: .continuous).stroke(Theme.energyContainerBorder, lineWidth: 0.75))
            }
          }

          if let subtitle = option.subtitle, !subtitle.isEmpty {
            Text(subtitle)
              .font(.caption)
              .foregroundStyle(Theme.secondaryText)
              .lineLimit(1)
          }
        }

        Spacer(minLength: 0)
      }
      .padding(.horizontal, 14)
      .padding(.vertical, 11)
      .background(rowShape.fill(isSelected ? Theme.energyContainer.opacity(0.62) : Theme.surfaceHigh))
      .overlay(
        rowShape.stroke(
          isSelected ? Theme.accent.opacity(0.75) : Theme.surfaceBorder,
          lineWidth: isSelected ? 1.2 : 1
        )
      )
      .contentShape(rowShape)
    }
    .buttonStyle(SnappyButtonStyle())
    .pointerCursor()
  }

  private var cloudAPIKeyFields: some View {
    VStack(alignment: .leading, spacing: 10) {
      CloudAPIKeyFieldRow(
        title: "Groq API Key",
        portalURL: "https://console.groq.com/keys",
        placeholder: "gsk_…",
        text: $groqKeyDraft
      )

      CloudAPIKeyFieldRow(
        title: "Deepgram API Key",
        portalURL: "https://console.deepgram.com/",
        placeholder: "可选，用于多说话人分离",
        text: $deepgramKeyDraft
      )
    }
    .padding(.top, 2)
  }

  private func confirmSelection(_ setup: PluginInstallSetup) {
    let chosenID = selectedOption?.id ?? setup.defaultValue ?? setup.options.first?.id ?? ""
    if selectedOption?.usesCloudAPI == true {
      model.groqAPIKey = groqKeyDraft.trimmingCharacters(in: .whitespacesAndNewlines)
      model.deepgramAPIKey = deepgramKeyDraft.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    let paramKey = setup.paramKey ?? "value"
    model.runPluginActionID(setup.actionID, plugin: plugin, params: [paramKey: chosenID], icon: "waveform")
    model.pendingPluginInstallSetup = nil
  }

  private func dismissWithDefault() {
    if let setup {
      let defaultID = setup.defaultValue ?? setup.options.first?.id ?? ""
      if !defaultID.isEmpty {
        let paramKey = setup.paramKey ?? "value"
        model.runPluginActionID(setup.actionID, plugin: plugin, params: [paramKey: defaultID], icon: "waveform")
      }
    }
    model.pendingPluginInstallSetup = nil
  }
}
