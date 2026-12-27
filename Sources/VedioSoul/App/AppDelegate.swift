import Cocoa

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
  private var keyMonitor: Any?
  private var magnifyMonitor: Any?
  private var scrollWheelMonitor: Any?
  private var pinchAccumulated: CGFloat = 0
  private var pinchTriggered: Bool = false

  func applicationDidFinishLaunching(_ notification: Notification) {
    NSApp.setActivationPolicy(.regular)
    PlayerModel.shared.applyWindowAppearance()
    NSApp.activate(ignoringOtherApps: true)

    installKeyMonitor()
    installMagnifyMonitor()
    installScrollWheelMonitor()
    openCommandLineArguments()
    if !PlayerModel.shared.hasMedia {
      DispatchQueue.main.async {
        PlayerModel.shared.ensureFixedLaunchWindowSize()
      }
    }
  }

  func application(_ sender: NSApplication, open urls: [URL]) {
    PlayerModel.shared.open(urls)
    NSApp.activate(ignoringOtherApps: true)
    PlayerModel.shared.videoView.window?.makeKeyAndOrderFront(nil)
  }

  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    true
  }

  func applicationWillTerminate(_ notification: Notification) {
    if let keyMonitor {
      NSEvent.removeMonitor(keyMonitor)
      self.keyMonitor = nil
    }
    if let magnifyMonitor {
      NSEvent.removeMonitor(magnifyMonitor)
      self.magnifyMonitor = nil
    }
    if let scrollWheelMonitor {
      NSEvent.removeMonitor(scrollWheelMonitor)
      self.scrollWheelMonitor = nil
    }
    PlayerModel.shared.shutdown()
  }

  private func openCommandLineArguments() {
    let urls = CommandLine.arguments.dropFirst().compactMap { arg -> URL? in
      guard !arg.hasPrefix("-") else { return nil }
      if FileManager.default.fileExists(atPath: arg) {
        return URL(fileURLWithPath: arg)
      }
      if arg.contains("://"), let url = URL(string: arg), !url.isFileURL {
        return url
      }
      return nil
    }
    if !urls.isEmpty {
      PlayerModel.shared.open(urls)
    }
  }

  private func installKeyMonitor() {
    keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
      let model = PlayerModel.shared

      if let recordingID = model.recordingBindingID {
        if event.keyCode == 53 {
          model.recordingBindingID = nil
          return nil
        }
        if let captured = KeyCodeHelper.keyString(from: event) {
          model.updateInputConfig { config in
            if let idx = config.keyBindings.firstIndex(where: { $0.id == recordingID }) {
              config.keyBindings[idx].key = captured
            }
          }
          model.recordingBindingID = nil
          return nil
        }
        return nil
      }

      if model.isPluginURLModalPresented {
        if event.keyCode == 53 {
          model.isPluginURLModalPresented = false
          return nil
        }
        return event
      }

      if let setupPlugin = model.pendingPluginInstallSetup {
        if event.keyCode == 53 {
          if let setup = setupPlugin.manifest.installSetup {
            let defaultID = setup.defaultValue ?? setup.options.first?.id ?? ""
            if !defaultID.isEmpty {
              model.runPluginActionID(setup.actionID, plugin: setupPlugin, params: [setup.paramKey ?? "value": defaultID], icon: "waveform")
            }
          }
          model.pendingPluginInstallSetup = nil
          return nil
        }
        return event
      }

      if model.pluginManager.pendingActionInput != nil {
        if event.keyCode == 53 {
          model.pluginManager.pendingActionInput = nil
          return nil
        }
        return event
      }

      if model.pluginManager.pendingActionConfirmation != nil {
        if event.keyCode == 53 {
          model.pluginManager.pendingActionConfirmation = nil
          return nil
        }
        return nil
      }

      if model.isWebStageVisible {
        return event
      }

      if let responder = NSApp.keyWindow?.firstResponder, responder is NSTextView {
        return event
      }

      if let keyStr = KeyCodeHelper.keyString(from: event),
         let binding = model.inputConfig.keyBindings.first(where: { $0.key == keyStr }) {
        if model.hasMedia || Self.isActionAvailableWithoutMedia(binding.action) {
          model.perform(binding.action)
          return nil
        }
        return event
      }

      let mods = event.modifierFlags.intersection([.command, .option, .control])
      if mods.isEmpty && event.keyCode == 53 {
        if model.pluginManager.pendingActionConfirmation != nil {
          model.pluginManager.pendingActionConfirmation = nil
          return nil
        }
        if model.pluginManager.pendingActionInput != nil {
          model.pluginManager.pendingActionInput = nil
          return nil
        }
        if let window = NSApp.keyWindow, window.styleMask.contains(.fullScreen) {
          window.toggleFullScreen(nil)
          return nil
        }
        if (!model.hasMedia || model.isPlayingInEmbeddedPluginStage) && model.pluginManager.activeChannelPanel != .none {
          model.pluginManager.closeChannelPanel()
          return nil
        }
        if model.isPlayingInEmbeddedPluginStage && model.pluginManager.isStageHistoryExpanded {
          model.pluginManager.isStageHistoryExpanded = false
          return nil
        }
        if !model.hasMedia && model.pluginManager.activeChannelPluginID == nil && model.pluginManager.isHomePluginsExpanded {
          model.pluginManager.isHomePluginsExpanded = false
          return nil
        }
        if model.activePanel != .none {
          model.closeSidePanel()
          return nil
        }
        if (!model.hasMedia || model.isPlayingInEmbeddedPluginStage) && model.pluginManager.activeChannelPluginID != nil {
          model.leaveChannelToHome()
          return nil
        }
      }

      return event
    }
  }

  private static func isActionAvailableWithoutMedia(_ action: InputAction) -> Bool {
    switch action {
    case .toggleFullscreen, .volumeUp, .volumeDown, .toggleMute,
         .togglePlaylist, .toggleTracks, .toggleHistory:
      return true
    default:
      return false
    }
  }

  private func installMagnifyMonitor() {
    magnifyMonitor = NSEvent.addLocalMonitorForEvents(matching: .magnify) { [weak self] event in
      guard let self else { return event }
      let model = PlayerModel.shared
      guard !model.hasMedia else { return event }

      if event.phase == .began {
        self.pinchAccumulated = 0
        self.pinchTriggered = false
      }
      self.pinchAccumulated += event.magnification
      if !self.pinchTriggered {
        if self.pinchAccumulated >= 0.18 {
          self.pinchTriggered = true
          model.handlePinch(enteringFullscreen: true)
        } else if self.pinchAccumulated <= -0.18 {
          self.pinchTriggered = true
          model.handlePinch(enteringFullscreen: false)
        }
      }
      if event.phase == .ended || event.phase == .cancelled {
        self.pinchAccumulated = 0
        self.pinchTriggered = false
      }
      return event
    }
  }

  private func installScrollWheelMonitor() {
    scrollWheelMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { event in
      let model = PlayerModel.shared
      if event.phase == .ended || event.phase == .cancelled {
        model.endZoomScrollGesture()
      }

      guard model.hasMedia,
            !model.isWebStageVisible,
            !model.isHoveringSidePanel,
            !model.isPluginURLModalPresented,
            event.modifierFlags.contains(.command) else {
        return event
      }

      if !event.momentumPhase.isEmpty {
        return nil
      }

      if event.phase == .began {
        model.endZoomScrollGesture()
      }

      let dy = event.isDirectionInvertedFromDevice ? -event.scrollingDeltaY : event.scrollingDeltaY
      if abs(dy) > 0.01 {
        model.handleZoomScroll(
          delta: dy,
          isPrecise: event.hasPreciseScrollingDeltas,
          isGestureBegan: event.phase == .began
        )
      }
      return nil
    }
  }
}
