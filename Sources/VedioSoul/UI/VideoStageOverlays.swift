import SwiftUI

struct CenterPauseOverlay: View {
  @Environment(PlayerModel.self) private var model
  @State private var isHovered = false

  var body: some View {
    let show = model.hasMedia && model.isPaused && !model.isLoadingMedia

    Button {
      model.togglePause()
    } label: {
      Image(systemName: "pause.fill")
        .font(.system(size: 28, weight: .semibold))
        .foregroundStyle(Color.white.opacity(isHovered ? 0.98 : 0.86))
        .frame(width: 74, height: 74)
        .background(
          MediaGlassCircle(
            materialOpacity: 0.64,
            scrimOpacity: isHovered ? 0.40 : 0.30,
            borderOpacity: isHovered ? 0.34 : 0.22
          )
        )
        .shadow(color: Color.black.opacity(0.22), radius: 14, y: 3)
        .contentShape(Circle())
    }
    .buttonStyle(SnappyButtonStyle())
    .pointerCursor(show)
    .scaleEffect(show ? (isHovered ? 1.04 : 1.0) : 0.82)
    .opacity(show ? 1 : 0)
    .allowsHitTesting(show)
    .animation(.spring(response: 0.25, dampingFraction: 0.82), value: show)
    .animation(.easeOut(duration: 0.14), value: isHovered)
    .onHover { hovering in
      isHovered = hovering
      model.setHoveringControls(hovering)
    }
    .onChange(of: show) { _, visible in
      if !visible && isHovered {
        isHovered = false
        model.setHoveringControls(false)
      }
    }
    .onDisappear {
      if isHovered {
        isHovered = false
        model.setHoveringControls(false)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }
}

struct EdgeNavigationOverlay: View {
  @Environment(PlayerModel.self) private var model
  @State private var isLeftHovered = false
  @State private var isRightHovered = false

  var body: some View {
    let canShowChrome = model.controlsVisible
      && model.activePanel == .none
      && model.pluginManager.activeChannelPanel == .none
      && !model.pluginManager.isStageHistoryExpanded
      && model.pluginManager.pendingActionConfirmation == nil
      && model.pluginManager.pendingActionInput == nil
    let showLeft = model.canPlayPrevious && canShowChrome && (model.hoveredVideoEdge == .left || isLeftHovered)
    let showRight = model.canPlayNext && canShowChrome && (model.hoveredVideoEdge == .right || isRightHovered)

    HStack {
      EdgeNavButton(
        symbol: "chevron.left",
        helpText: "上一个 (⌘←)",
        visible: showLeft,
        hiddenOffsetX: -14,
        isHovered: $isLeftHovered,
        onHoverChanged: { model.setHoveringControls($0) },
        action: { model.playPrevious() }
      )

      Spacer(minLength: 0)

      EdgeNavButton(
        symbol: "chevron.right",
        helpText: "下一个 (⌘→)",
        visible: showRight,
        hiddenOffsetX: 14,
        isHovered: $isRightHovered,
        onHoverChanged: { model.setHoveringControls($0) },
        action: { model.playNext() }
      )
    }
    .padding(.horizontal, 18)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }
}

private struct EdgeNavButton: View {
  let symbol: String
  let helpText: String
  let visible: Bool
  let hiddenOffsetX: CGFloat
  @Binding var isHovered: Bool
  let onHoverChanged: (Bool) -> Void
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      Image(systemName: symbol)
        .font(.system(size: 18, weight: .semibold))
        .foregroundStyle(Color.white.opacity(isHovered ? 0.98 : 0.84))
        .frame(width: 46, height: 46)
        .background(
          MediaGlassCircle(
            materialOpacity: 0.60,
            scrimOpacity: isHovered ? 0.42 : 0.28,
            borderOpacity: isHovered ? 0.34 : 0.20
          )
        )
        .shadow(color: Color.black.opacity(0.20), radius: 10, y: 2)
        .contentShape(Circle())
    }
    .buttonStyle(SnappyButtonStyle())
    .pointerCursor(visible)
    .help(helpText)
    .offset(x: visible ? 0 : hiddenOffsetX)
    .scaleEffect(isHovered ? 1.05 : 1.0)
    .opacity(visible ? 1 : 0)
    .allowsHitTesting(visible)
    .animation(.spring(response: 0.26, dampingFraction: 0.84), value: visible)
    .animation(.easeOut(duration: 0.14), value: isHovered)
    .onHover { hovering in
      isHovered = hovering
      onHoverChanged(hovering)
    }
    .onChange(of: visible) { _, isVisible in
      if !isVisible && isHovered {
        isHovered = false
        onHoverChanged(false)
      }
    }
    .onDisappear {
      if isHovered {
        isHovered = false
        onHoverChanged(false)
      }
    }
  }
}

private struct MediaGlassCircle: View {
  let materialOpacity: Double
  let scrimOpacity: Double
  let borderOpacity: Double

  var body: some View {
    let shape = Circle()
    ZStack {
      shape
        .fill(.ultraThinMaterial)
        .opacity(materialOpacity)
        .environment(\.colorScheme, .dark)
      shape
        .fill(Theme.mediaScrim.opacity(scrimOpacity))
      shape
        .strokeBorder(Color.white.opacity(borderOpacity), lineWidth: 0.75)
    }
  }
}
