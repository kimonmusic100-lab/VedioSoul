import SwiftUI
#if canImport(Translation)
import Translation
#endif

struct PlayerView: View {
  @Environment(PlayerModel.self) private var model
  @State private var renderedPanel: SidePanel = .playlist
  @State private var isBackHovered = false
  @State private var isSubtitleBtnHovered = false
  @State private var isFavoriteBtnHovered = false
  @State private var isDropTargeted = false

  var body: some View {
    let isPanelOpen = model.activePanel != .none
    let currentPanel = isPanelOpen ? model.activePanel : renderedPanel
    let panelWidth: CGFloat = 344
    let activeChannelPlugin = model.pluginManager.activeChannelPlugin
    let isEmbeddedPluginActive = !model.isFullscreen && activeChannelPlugin?.manifest.usesEmbeddedPlayer == true
    let showControls = !isEmbeddedPluginActive && model.hasMedia && model.controlsVisible && !model.isInFullscreenTransition
    let cardShape = RoundedRectangle(cornerRadius: 22, style: .continuous)

    let embeddedFullscreenControls: EmbeddedStageControls? = {
      guard model.isFullscreen,
            let originID = model.playbackOriginPluginID,
            let originPlugin = model.pluginManager.plugin(for: originID),
            originPlugin.manifest.usesEmbeddedPlayer else {
        return nil
      }
      return model.embeddedStageControls(for: originPlugin)
    }()

    ZStack(alignment: .bottom) {
      MPVVideoRepresentable(videoView: model.videoView)
        .frame(maxWidth: .infinity, maxHeight: .infinity)

      if model.hasMedia && !model.isAudioOnlyMode && !isEmbeddedPluginActive && model.isLoadingMedia {
        ZStack {
          Color.black
          ProgressView()
            .controlSize(.regular)
            .colorScheme(.dark)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .zIndex(2.5)
        .transition(.opacity)
      }

      if model.hasMedia && model.isAudioOnlyMode && !isEmbeddedPluginActive {
        AudioStageView()
          .frame(maxWidth: .infinity, maxHeight: .infinity)
          .zIndex(1.5)
          .transition(.opacity)
      }

      if ((model.usesSwiftUIBilingualOverlay && model.isSubtitleVisible) || model.usesVideoLiveSubtitleOverlay) && !model.isAudioOnlyMode {
        BilingualSubtitleOverlay()
          .zIndex(3.5)
      }

      if let webSession = model.activeWebSession {
        PluginWebStageView(session: webSession, isHidden: model.hasMedia)
          .frame(maxWidth: .infinity, maxHeight: .infinity)
          .opacity(model.hasMedia ? 0 : 1)
          .allowsHitTesting(!model.hasMedia)
          .zIndex(3)
          .transition(.opacity)
      } else if isEmbeddedPluginActive, let plugin = activeChannelPlugin {
        ChannelDetailView(plugin: plugin)
          .frame(maxWidth: .infinity, maxHeight: .infinity)
          .zIndex(2)
          .transition(.opacity)
      } else if !model.hasMedia {
        Group {
          if let plugin = activeChannelPlugin {
            ChannelDetailView(plugin: plugin)
          } else {
            HomeView(isDropTargeted: isDropTargeted)
          }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .zIndex(2)
        .transition(.opacity)
      }

      if model.hasMedia && !isEmbeddedPluginActive {
        let showTitlebar = model.isFullscreen
          ? showControls
          : (!model.autoHideTitlebar || showControls)
        let backLabel: String = {
          if model.activeWebSession != nil {
            return "返回"
          }
          return model.playbackOriginPluginID
            .flatMap { model.pluginManager.plugin(for: $0)?.manifest.effectiveBrand.displayName }
            ?? "首页"
        }()

        VStack(spacing: 0) {
          ZStack(alignment: .topLeading) {
            if !model.isAudioOnlyMode {
              LinearGradient(
                colors: [
                  Theme.mediaScrim.opacity(0.76),
                  Theme.mediaScrim.opacity(0.24),
                  Color.clear
                ],
                startPoint: .top,
                endPoint: .bottom
              )
              .frame(height: model.isFullscreen ? 72 : 88)
              .allowsHitTesting(false)
            }

            Text(model.title.isEmpty ? "VedioSoul" : model.title)
              .font(.system(size: 13, weight: .medium))
              .foregroundStyle(model.isAudioOnlyMode ? Theme.primaryText : Theme.onMediaText)
              .lineLimit(1)
              .truncationMode(.middle)
              .padding(.horizontal, model.isFullscreen ? 120 : 96)
              .frame(maxWidth: .infinity)
              .frame(height: model.isFullscreen ? 44 : 28)
              .allowsHitTesting(false)

            HStack(spacing: 8) {
              Button {
                model.stopPlaybackAndReturn()
              } label: {
                let capsule = Capsule(style: .continuous)
                HStack(spacing: 5) {
                  Image(systemName: "chevron.left")
                    .font(.system(size: 11, weight: .semibold))
                  Text(backLabel)
                    .font(.system(size: 12, weight: .medium))
                }
                .foregroundStyle(isBackHovered ? Theme.brightText : Theme.primaryText)
                .padding(.horizontal, 12)
                .padding(.vertical, 5.5)
                .energySurface(capsule, style: .floating)
                .background(
                  capsule.fill(isBackHovered ? Theme.pillHoverBg : Color.clear)
                )
                .overlay(
                  capsule.stroke(isBackHovered ? Theme.surfaceBorderStrong : Theme.surfaceBorder, lineWidth: 1)
                )
                .contentShape(capsule)
                .animation(.easeOut(duration: 0.12), value: isBackHovered)
              }
              .buttonStyle(SnappyButtonStyle())
              .pointerCursor()
              .help("停止播放并返回 (⇧⌘H)")
              .onHover { hovering in
                isBackHovered = hovering
                model.setHoveringControls(hovering)
              }

              if !model.isAudioOnlyMode {
                let subMode = model.videoQuickSubtitleMode
                let isSubOn = subMode != .off
                let subLabel: String = {
                  switch subMode {
                  case .off: return ""
                  case .chinese: return "中文"
                  case .english: return "英文"
                  case .bilingual: return "中/英"
                  }
                }()
                let subHelp: String = {
                  switch subMode {
                  case .off: return "开启中文字幕（无字幕时自动本地转录）"
                  case .chinese: return "切换为英文字幕"
                  case .english: return "切换为中/英双语字幕"
                  case .bilingual: return "关闭字幕"
                  }
                }()

                Button {
                  model.cycleVideoQuickSubtitleMode()
                } label: {
                  let capsule = Capsule(style: .continuous)
                  HStack(spacing: 4) {
                    if isSubOn && ((model.isStartingVideoTranscription && model.transcriptCues.isEmpty) || model.isTranslatingActiveSubtitle) {
                      ProgressView()
                        .controlSize(.mini)
                    } else if !isSubOn {
                      Image(systemName: "captions.bubble")
                        .font(.system(size: 11.5, weight: .medium))
                    }
                    if !subLabel.isEmpty {
                      Text(subLabel)
                        .font(.system(size: 12, weight: .semibold))
                    }
                  }
                  .foregroundStyle(
                    isSubOn
                      ? Theme.brightText
                      : (isSubtitleBtnHovered ? Theme.primaryText : Theme.secondaryText.opacity(0.68))
                  )
                  .padding(.horizontal, isSubOn ? 11 : 9)
                  .frame(height: 27)
                  .energySurface(capsule, style: .floating)
                  .background(
                    capsule.fill(
                      isSubOn
                        ? Theme.accent.opacity(isSubtitleBtnHovered ? 0.34 : 0.24)
                        : (isSubtitleBtnHovered ? Theme.pillHoverBg : Color.clear)
                    )
                  )
                  .overlay(
                    capsule.stroke(
                      isSubOn
                        ? Theme.accent.opacity(0.68)
                        : (isSubtitleBtnHovered ? Theme.surfaceBorderStrong : Theme.surfaceBorder.opacity(0.75)),
                      lineWidth: 1
                    )
                  )
                  .contentShape(capsule)
                  .animation(.easeOut(duration: 0.14), value: subMode)
                  .animation(.easeOut(duration: 0.12), value: isSubtitleBtnHovered)
                }
                .buttonStyle(SnappyButtonStyle())
                .pointerCursor()
                .help(subHelp)
                .onHover { hovering in
                  isSubtitleBtnHovered = hovering
                  model.setHoveringControls(hovering)
                }
              }

              Spacer(minLength: 12)

              if model.canFavoriteCurrentVideo {
                let isFav = model.isCurrentVideoFavorited
                let isFavBusy = model.isCurrentVideoFavoriteRunning
                Button {
                  model.toggleCurrentVideoFavorite()
                } label: {
                  let capsule = Capsule(style: .continuous)
                  HStack(spacing: 5) {
                    if isFavBusy {
                      ProgressView()
                        .controlSize(.mini)
                    } else {
                      Image(systemName: isFav ? "star.fill" : "star")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(isFav ? Color(hex: 0xF5B82E) : (isFavoriteBtnHovered ? Theme.brightText : Theme.primaryText))
                    }
                    Text(isFav ? "已收藏" : "收藏")
                      .font(.system(size: 12, weight: .medium))
                  }
                  .foregroundStyle(isFavoriteBtnHovered ? Theme.brightText : Theme.primaryText)
                  .padding(.horizontal, 11)
                  .frame(height: 27)
                  .energySurface(capsule, style: .floating)
                  .background(
                    capsule.fill(isFavoriteBtnHovered ? Theme.pillHoverBg : Color.clear)
                  )
                  .overlay(
                    capsule.stroke(
                      isFav
                        ? Color(hex: 0xF5B82E).opacity(0.55)
                        : (isFavoriteBtnHovered ? Theme.surfaceBorderStrong : Theme.surfaceBorder),
                      lineWidth: 1
                    )
                  )
                  .contentShape(capsule)
                  .animation(.easeOut(duration: 0.12), value: isFavoriteBtnHovered)
                }
                .buttonStyle(SnappyButtonStyle())
                .disabled(isFavBusy)
                .pointerCursor(!isFavBusy)
                .help(isFav ? "取消收藏" : "收藏此演讲")
                .onHover { hovering in
                  isFavoriteBtnHovered = hovering
                  model.setHoveringControls(hovering)
                }
              }
            }
            .padding(.horizontal, 18)
            .padding(.top, model.isFullscreen ? 14 : 36)
          }
          Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .opacity(showTitlebar ? 1 : 0)
        .allowsHitTesting(showTitlebar)
        .zIndex(4)
        .animation(.easeInOut(duration: 0.22), value: showTitlebar)
      }

      if model.hasMedia && !isEmbeddedPluginActive && !model.isInFullscreenTransition {
        if !model.isAudioOnlyMode {
          CenterPauseOverlay()
            .zIndex(4)
        }
        EdgeNavigationOverlay()
          .zIndex(4)
      }

      if model.hasMedia && !isEmbeddedPluginActive {
        HStack(spacing: 0) {
          Spacer(minLength: 0)
          ControlBar(embeddedStage: embeddedFullscreenControls)
            .frame(maxWidth: 860)
          Spacer(minLength: 0)
        }
        .padding(.leading, 20)
        .padding(.trailing, isPanelOpen ? panelWidth + 24 : 20)
        .padding(.bottom, 18)
        .offset(y: showControls ? 0 : 14)
        .opacity(showControls ? 1 : 0)
        .allowsHitTesting(showControls)
        .zIndex(5)
        .animation(.spring(response: 0.30, dampingFraction: 0.88), value: showControls)
        .animation(.spring(response: 0.34, dampingFraction: 0.86), value: model.activePanel)
      }

      if isPanelOpen {
        Color.black.opacity(0.001)
          .frame(maxWidth: .infinity, maxHeight: .infinity)
          .contentShape(Rectangle())
          .onTapGesture {
            model.closeSidePanel()
            if model.hasMedia {
              model.hideTimer?.invalidate()
              model.hideTimer = nil
              model.controlsVisible = false
              model.hideCursorIfNeeded()
            }
          }
          .zIndex(9)
      }

      HStack(spacing: 0) {
        Spacer()
        Group {
          switch currentPanel {
          case .settings:
            ControlsSidebar()
          case .playlist, .none:
            PlaylistSidebar()
          }
        }
        .energySurface(cardShape, style: .panel)
        .clipShape(cardShape)
        .overlay(
          cardShape.stroke(Theme.surfaceBorder, lineWidth: 0.75)
        )
        .shadow(color: Theme.shadowColor, radius: 12, x: 0, y: 4)
        .padding(.top, model.isFullscreen ? 14 : 38)
        .padding(.bottom, 14)
        .padding(.trailing, 14)
        .offset(x: isPanelOpen ? 0 : panelWidth + 44)
        .scaleEffect(isPanelOpen ? 1.0 : 0.95, anchor: .trailing)
        .opacity(isPanelOpen ? 1 : 0)
        .allowsHitTesting(isPanelOpen)
      }
      .zIndex(10)
      .animation(.spring(response: 0.34, dampingFraction: 0.86), value: model.activePanel)

      VStack {
        OSDOverlay(message: model.osdMessage)
          .padding(.top, 38)
        Spacer()
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .allowsHitTesting(false)
      .zIndex(15)

      if model.isPluginURLModalPresented {
        PluginURLModal()
          .zIndex(25)
          .transition(.opacity.combined(with: .scale(scale: 0.96)))
      }

      if let setupPlugin = model.pendingPluginInstallSetup {
        PluginInstallSetupModal(plugin: setupPlugin)
          .zIndex(26)
          .transition(.opacity.combined(with: .scale(scale: 0.96)))
      }
    }
    .ignoresSafeArea()
    .clipped()
    .background(model.hasMedia ? (model.isAudioOnlyMode ? Theme.canvas : Color.black) : Theme.canvas)
    .preferredColorScheme(model.appearanceMode.preferredColorScheme)
    .tint(Theme.accent)
    .animation(.easeInOut(duration: 0.25), value: model.appearanceMode)
    .animation(.easeOut(duration: 0.18), value: model.isLoadingMedia)
    .animation(.spring(response: 0.26, dampingFraction: 0.88), value: model.isPluginURLModalPresented)
    .animation(.spring(response: 0.26, dampingFraction: 0.88), value: model.pendingPluginInstallSetup?.id)
    .onChange(of: model.activePanel) { _, newPanel in
      if newPanel != .none {
        renderedPanel = newPanel
      }
    }
    .dropDestination(for: URL.self) { urls, _ in
      guard !urls.isEmpty else { return false }
      model.open(urls)
      return true
    } isTargeted: { targeted in
      isDropTargeted = targeted
    }
    .navigationTitle(model.isWebStageVisible ? (model.activeWebSession?.title ?? "VedioSoul") : (model.title.isEmpty ? "VedioSoul" : model.title))
    .modifier(VideoSubtitleTranslationHostModifier())
  }
}

private struct VideoSubtitleTranslationHostModifier: ViewModifier {
  func body(content: Content) -> some View {
    #if canImport(Translation)
    if #available(macOS 15.0, *) {
      content.modifier(VideoSubtitleTranslationModifier())
    } else {
      content.modifier(FallbackSubtitleTranslationModifier())
    }
    #else
    content.modifier(FallbackSubtitleTranslationModifier())
    #endif
  }
}

private struct FallbackSubtitleTranslationModifier: ViewModifier {
  @Environment(PlayerModel.self) private var model

  func body(content: Content) -> some View {
    content.onChange(of: model.translationRequestToken) { _, _ in
      if !model.pendingTranslationToChinese.isEmpty {
        let batch = model.pendingTranslationToChinese
        model.pendingTranslationToChinese = []
        model.handleNativeTranslationFailure(items: batch, sourceLang: "en", targetLang: "zh-Hans")
      }
      if !model.pendingTranslationToEnglish.isEmpty {
        let batch = model.pendingTranslationToEnglish
        model.pendingTranslationToEnglish = []
        model.handleNativeTranslationFailure(items: batch, sourceLang: "zh-Hans", targetLang: "en")
      }
    }
  }
}

#if canImport(Translation)
@available(macOS 15.0, *)
private struct VideoSubtitleTranslationModifier: ViewModifier {
  private enum NativeTranslationStatus {
    case checking
    case installed
    case unavailable
  }

  @Environment(PlayerModel.self) private var model
  @State private var toZHConfig: TranslationSession.Configuration? = nil
  @State private var toENConfig: TranslationSession.Configuration? = nil
  @State private var toZHQueue: [(cueID: String, text: String)] = []
  @State private var toENQueue: [(cueID: String, text: String)] = []
  @State private var nativeZHStatus: NativeTranslationStatus = .checking
  @State private var nativeENStatus: NativeTranslationStatus = .checking
  @State private var isRunningNativeZH = false
  @State private var isRunningNativeEN = false

  func body(content: Content) -> some View {
    content
      .task {
        await checkAvailability(isZH: true)
        await checkAvailability(isZH: false)
      }
      .onChange(of: model.translationRequestToken) { _, _ in
        if !model.pendingTranslationToChinese.isEmpty {
          let batch = model.pendingTranslationToChinese
          model.pendingTranslationToChinese = []
          toZHQueue.append(contentsOf: batch)
          dispatchQueue(isZH: true)
        }
        if !model.pendingTranslationToEnglish.isEmpty {
          let batch = model.pendingTranslationToEnglish
          model.pendingTranslationToEnglish = []
          toENQueue.append(contentsOf: batch)
          dispatchQueue(isZH: false)
        }
      }
      .translationTask(toZHConfig) { session in
        await runNativeLoop(session: session, isZH: true)
      }
      .translationTask(toENConfig) { session in
        await runNativeLoop(session: session, isZH: false)
      }
  }

  @MainActor
  private func checkAvailability(isZH: Bool) async {
    let source = Locale.Language(identifier: isZH ? "en" : "zh-Hans")
    let target = Locale.Language(identifier: isZH ? "zh-Hans" : "en")
    let availability = LanguageAvailability()
    let status = await availability.status(from: source, to: target)
    let resolved: NativeTranslationStatus = (status == .installed) ? .installed : .unavailable
    if isZH {
      nativeZHStatus = resolved
    } else {
      nativeENStatus = resolved
    }
  }

  @MainActor
  private func dispatchQueue(isZH: Bool) {
    let status = isZH ? nativeZHStatus : nativeENStatus
    let sourceLang = isZH ? "en" : "zh-Hans"
    let targetLang = isZH ? "zh-Hans" : "en"

    switch status {
    case .unavailable:
      let pending = isZH ? toZHQueue : toENQueue
      if isZH {
        toZHQueue.removeAll()
      } else {
        toENQueue.removeAll()
      }
      if !pending.isEmpty {
        model.handleNativeTranslationFailure(items: pending, sourceLang: sourceLang, targetLang: targetLang)
      }

    case .checking:
      Task { @MainActor in
        await checkAvailability(isZH: isZH)
        dispatchQueue(isZH: isZH)
      }

    case .installed:
      let isRunning = isZH ? isRunningNativeZH : isRunningNativeEN
      guard !isRunning else { return }
      if isZH {
        if toZHConfig == nil {
          toZHConfig = TranslationSession.Configuration(
            source: Locale.Language(identifier: "en"),
            target: Locale.Language(identifier: "zh-Hans")
          )
        } else {
          toZHConfig?.invalidate()
        }
      } else {
        if toENConfig == nil {
          toENConfig = TranslationSession.Configuration(
            source: Locale.Language(identifier: "zh-Hans"),
            target: Locale.Language(identifier: "en")
          )
        } else {
          toENConfig?.invalidate()
        }
      }
    }
  }

  private func runNativeLoop(session: TranslationSession, isZH: Bool) async {
    let sourceLang = isZH ? "en" : "zh-Hans"
    let targetLang = isZH ? "zh-Hans" : "en"

    await MainActor.run {
      if isZH {
        isRunningNativeZH = true
      } else {
        isRunningNativeEN = true
      }
    }
    defer {
      Task { @MainActor in
        if isZH {
          isRunningNativeZH = false
        } else {
          isRunningNativeEN = false
        }
      }
    }

    while true {
      let batch = await MainActor.run { () -> [(cueID: String, text: String)] in
        if isZH {
          guard !toZHQueue.isEmpty else { return [] }
          let count = min(20, toZHQueue.count)
          let slice = Array(toZHQueue.prefix(count))
          toZHQueue.removeFirst(count)
          return slice
        } else {
          guard !toENQueue.isEmpty else { return [] }
          let count = min(20, toENQueue.count)
          let slice = Array(toENQueue.prefix(count))
          toENQueue.removeFirst(count)
          return slice
        }
      }
      guard !batch.isEmpty else { break }

      do {
        let requests = batch.map { TranslationSession.Request(sourceText: $0.text, clientIdentifier: $0.cueID) }
        let responses = try await session.translations(from: requests)
        var resolvedIDs = Set<String>()
        var pairs: [(String, String)] = []
        for resp in responses {
          if let id = resp.clientIdentifier {
            resolvedIDs.insert(id)
            pairs.append((id, resp.targetText))
          }
        }
        let unresolved = batch.filter { !resolvedIDs.contains($0.cueID) }
        await MainActor.run {
          for (id, text) in pairs {
            model.applyLiveSubtitleTranslation(cueID: id, targetLang: targetLang, text: text)
          }
          if !unresolved.isEmpty {
            model.handleNativeTranslationFailure(items: unresolved, sourceLang: sourceLang, targetLang: targetLang)
          }
          model.enqueuePendingTranslationsForCurrentMode()
        }
      } catch is CancellationError {
        await MainActor.run {
          model.releaseInFlightTranslations(cueIDs: batch.map(\.cueID), targetLang: targetLang)
        }
        break
      } catch {
        await MainActor.run {
          let remaining: [(cueID: String, text: String)]
          if isZH {
            nativeZHStatus = .unavailable
            remaining = toZHQueue
            toZHQueue.removeAll()
          } else {
            nativeENStatus = .unavailable
            remaining = toENQueue
            toENQueue.removeAll()
          }
          model.handleNativeTranslationFailure(items: batch + remaining, sourceLang: sourceLang, targetLang: targetLang)
        }
        break
      }
    }
  }
}
#endif
