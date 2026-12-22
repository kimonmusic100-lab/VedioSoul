import SwiftUI

struct PlayerView: View {
  @Environment(PlayerModel.self) private var model
  @State private var renderedPanel: SidePanel = .playlist
  @State private var isBackHovered = false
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
            model.hasMedia,
            let originID = model.playbackOriginPluginID,
            let originPlugin = model.pluginManager.plugin(for: originID),
            originPlugin.manifest.usesEmbeddedPlayer,
            let originVideo = model.playbackOriginVideo else {
        return nil
      }
      let live = model.pluginManager.liveVideo(id: originVideo.id, pluginID: originID) ?? originVideo
      let primary = model.pluginManager.effectiveItemActions(for: live, plugin: originPlugin)
        .first { $0.destructive != true }
      let isRunning = primary.map { model.pluginManager.runningActionKey == "\(originID)::\(live.id)::\($0.id)" } ?? false
      return EmbeddedStageControls(
        plugin: originPlugin,
        video: live,
        primaryAction: primary,
        badge: live.badge,
        isActionRunning: isRunning
      )
    }()

    ZStack(alignment: .bottom) {
      MPVVideoRepresentable(videoView: model.videoView)
        .frame(maxWidth: .infinity, maxHeight: .infinity)

      if model.usesSwiftUIBilingualOverlay && model.isSubtitleVisible {
        BilingualSubtitleOverlay()
          .zIndex(3)
      }

      if isEmbeddedPluginActive, let plugin = activeChannelPlugin {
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
        let backLabel = model.playbackOriginPluginID
          .flatMap { model.pluginManager.plugin(for: $0)?.manifest.effectiveBrand.displayName }
          ?? "首页"

        VStack(spacing: 0) {
          ZStack(alignment: .topLeading) {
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

            Text(model.title.isEmpty ? "VedioSoul" : model.title)
              .font(.system(size: 13, weight: .medium))
              .foregroundStyle(Theme.onMediaText)
              .lineLimit(1)
              .truncationMode(.middle)
              .padding(.horizontal, model.isFullscreen ? 120 : 96)
              .frame(maxWidth: .infinity)
              .frame(height: model.isFullscreen ? 44 : 28)
              .allowsHitTesting(false)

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
            .padding(.leading, 18)
            .padding(.top, model.isFullscreen ? 14 : 36)
            .onHover { hovering in
              isBackHovered = hovering
              model.setHoveringControls(hovering)
            }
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
        CenterPauseOverlay()
          .zIndex(4)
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
    }
    .ignoresSafeArea()
    .clipped()
    .background(model.hasMedia ? Color.black : Theme.canvas)
    .preferredColorScheme(model.appearanceMode.preferredColorScheme)
    .tint(Theme.accent)
    .animation(.easeInOut(duration: 0.25), value: model.appearanceMode)
    .animation(.spring(response: 0.26, dampingFraction: 0.88), value: model.isPluginURLModalPresented)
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
    .navigationTitle(model.title.isEmpty ? "VedioSoul" : model.title)
  }
}
