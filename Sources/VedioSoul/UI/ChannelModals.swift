import SwiftUI

struct PluginActionInputModalHost: View {
  @Environment(PlayerModel.self) private var model
  let pending: PendingPluginActionInput

  var body: some View {
    PluginActionInputModal(pending: pending) { inputValue in
      model.pluginManager.pendingActionInput = nil
      let key = (pending.prompt.inputParamKey?.trimmingCharacters(in: .whitespacesAndNewlines))
        .flatMap { $0.isEmpty ? nil : $0 } ?? "input"
      model.runPluginAction(
        pending.action,
        plugin: pending.plugin,
        video: pending.video,
        params: [key: inputValue],
        skipConfirmation: true
      )
    } onAuxiliary: {
      guard let auxID = pending.prompt.auxiliaryActionID else { return }
      let targetPlugin = pending.plugin
      model.pluginManager.pendingActionInput = nil
      model.runPluginAuxiliaryAction(actionID: auxID, plugin: targetPlugin)
    } onCancel: {
      model.pluginManager.pendingActionInput = nil
    }
  }
}

struct PluginActionInputModal: View {
  let pending: PendingPluginActionInput
  let onSubmit: (String) -> Void
  let onAuxiliary: () -> Void
  let onCancel: () -> Void

  @State private var inputText = ""
  @FocusState private var isFieldFocused: Bool

  private var trimmedInput: String {
    inputText.trimmingCharacters(in: .whitespacesAndNewlines)
  }

  var body: some View {
    let prompt = pending.prompt
    let cardShape = RoundedRectangle(cornerRadius: 24, style: .continuous)
    let fieldShape = RoundedRectangle(cornerRadius: 12, style: .continuous)

    ZStack {
      Theme.modalScrim
        .ignoresSafeArea()
        .onTapGesture {
          onCancel()
        }

      VStack(alignment: .leading, spacing: 14) {
        Text(prompt.title)
          .font(.headline)
          .foregroundStyle(Theme.primaryText)

        HStack(spacing: 8) {
          TextField(prompt.placeholder ?? "", text: $inputText)
            .textFieldStyle(.plain)
            .font(.callout)
            .foregroundStyle(Theme.primaryText)
            .focused($isFieldFocused)
            .onSubmit {
              submitIfValid()
            }

          if let auxID = prompt.auxiliaryActionID, !auxID.isEmpty {
            Button(action: onAuxiliary) {
              Image(systemName: prompt.auxiliaryIcon ?? "plus")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.primaryText)
                .frame(width: 26, height: 26)
                .background(Circle().fill(Theme.surfaceHigh))
                .overlay(Circle().stroke(Theme.surfaceBorder, lineWidth: 0.75))
                .contentShape(Circle())
            }
            .buttonStyle(SnappyButtonStyle())
            .pointerCursor()
            .help(prompt.auxiliaryTooltip ?? "")
          }
        }
        .padding(.leading, 12)
        .padding(.trailing, 7)
        .frame(height: 40)
        .background(fieldShape.fill(Theme.surface))
        .overlay(
          fieldShape.stroke(
            isFieldFocused ? Theme.accent.opacity(0.75) : Theme.surfaceBorder,
            lineWidth: isFieldFocused ? 1.2 : 0.75
          )
        )

        HStack(spacing: 8) {
          Spacer()
          EnergyActionButton(title: "取消", action: onCancel)
            .keyboardShortcut(.cancelAction)
          EnergyPrimaryButton(title: prompt.confirmTitle ?? "确定", disabled: trimmedInput.isEmpty) {
            submitIfValid()
          }
        }
        .padding(.top, 2)
      }
      .padding(20)
      .frame(width: 420)
      .energySurface(cardShape, style: .floating)
      .overlay(
        cardShape.stroke(Theme.surfaceBorderStrong, lineWidth: 1)
      )
      .shadow(color: Theme.shadowColor, radius: 18, y: 8)
    }
    .onAppear {
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
        isFieldFocused = true
      }
    }
  }

  private func submitIfValid() {
    guard !trimmedInput.isEmpty else { return }
    onSubmit(trimmedInput)
  }
}

struct PluginActionConfirmModal: View {
  let pending: PendingPluginActionConfirmation
  let onConfirm: ([String: Any]?) -> Void
  let onCancel: () -> Void

  @State private var checkboxValue: Bool

  init(
    pending: PendingPluginActionConfirmation,
    onConfirm: @escaping ([String: Any]?) -> Void,
    onCancel: @escaping () -> Void
  ) {
    self.pending = pending
    self.onConfirm = onConfirm
    self.onCancel = onCancel
    self._checkboxValue = State(initialValue: pending.confirmation.checkboxDefault ?? false)
  }

  var body: some View {
    let conf = pending.confirmation
    let cardShape = RoundedRectangle(cornerRadius: 24, style: .continuous)
    let isCheckboxDisabled = conf.checkboxDisabled == true

    ZStack {
      Theme.modalScrim
        .ignoresSafeArea()
        .onTapGesture {
          onCancel()
        }

      VStack(alignment: .leading, spacing: 14) {
        Text(conf.title)
          .font(.headline)
          .foregroundStyle(Theme.primaryText)

        if let message = conf.message?.trimmingCharacters(in: .whitespacesAndNewlines), !message.isEmpty {
          Text(message)
            .font(.callout)
            .foregroundStyle(Theme.secondaryText)
            .lineLimit(2)
            .truncationMode(.tail)
        }

        if let checkboxTitle = conf.checkboxTitle, !checkboxTitle.isEmpty {
          Button {
            guard !isCheckboxDisabled else { return }
            checkboxValue.toggle()
          } label: {
            HStack(spacing: 8) {
              Image(systemName: checkboxValue && !isCheckboxDisabled ? "checkmark.square.fill" : "square")
                .font(.system(size: 14))
                .foregroundStyle(
                  isCheckboxDisabled
                    ? Theme.mutedIcon
                    : (checkboxValue ? Theme.accent : Theme.secondaryText)
                )
              Text(isCheckboxDisabled ? "\(checkboxTitle)（未下载）" : checkboxTitle)
                .font(.callout)
                .foregroundStyle(isCheckboxDisabled ? Theme.mutedIcon : Theme.primaryText)
              Spacer()
            }
            .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
          .disabled(isCheckboxDisabled)
          .pointerCursor(!isCheckboxDisabled)
          .padding(.top, 2)
        }

        HStack(spacing: 8) {
          Spacer()
          EnergyActionButton(title: "取消", action: onCancel)
            .keyboardShortcut(.cancelAction)

          EnergyPrimaryButton(title: conf.confirmTitle ?? "确认") {
            var params: [String: Any]? = nil
            if let key = conf.checkboxParamKey, !key.isEmpty {
              params = [key: !isCheckboxDisabled && checkboxValue]
            }
            onConfirm(params)
          }
        }
        .padding(.top, 4)
      }
      .padding(20)
      .frame(width: 396)
      .energySurface(cardShape, style: .panel)
      .clipShape(cardShape)
      .overlay(
        cardShape.stroke(Theme.surfaceBorderStrong, lineWidth: 1)
      )
      .shadow(color: Theme.shadowColor, radius: 14, x: 0, y: 5)
    }
  }
}
