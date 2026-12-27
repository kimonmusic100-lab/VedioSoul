import AppKit
import Foundation

enum AppAppearanceMode: String, CaseIterable, Equatable {
  case dark
  case light

  var label: String {
    switch self {
    case .dark: "深色"
    case .light: "浅色"
    }
  }

  var toggleTooltip: String {
    switch self {
    case .dark: "切换浅色外观 (⇧⌘T)"
    case .light: "切换深色外观 (⇧⌘T)"
    }
  }

  var toggleIcon: String {
    switch self {
    case .dark: "sun.max"
    case .light: "moon.stars"
    }
  }

  var nsAppearanceName: NSAppearance.Name {
    switch self {
    case .dark: .darkAqua
    case .light: .aqua
    }
  }
}

extension PlayerModel {
  func applyWindowAppearance() {
    let appearance = NSAppearance(named: appearanceMode.nsAppearanceName)
    NSApp?.appearance = appearance
    (videoView.window ?? NSApp?.keyWindow)?.appearance = appearance
  }

  func toggleAppearanceMode(showOSD: Bool = false) {
    appearanceMode = (appearanceMode == .dark) ? .light : .dark
    if showOSD {
      self.showOSD(
        icon: appearanceMode == .dark ? "moon.stars.fill" : "sun.max.fill",
        text: appearanceMode == .dark ? "深色外观" : "浅色外观"
      )
    }
  }

  // MARK: - Window Chrome & Auto-Resize

  func syncWindowChromeVisibility(animated: Bool = true) {
    if isInFullscreenTransition || isFullscreen { return }
    let visible = !autoHideTitlebar || !hasMedia || controlsVisible || isWebStageVisible
    videoView.setWindowChromeVisible(visible, animated: animated)
  }

  func fitWindowToVideoAspect(animated: Bool = true) {
    guard !isPlayingInEmbeddedPluginStage,
          !isAudioOnlyMode,
          videoDisplayWidth > 0,
          videoDisplayHeight > 0,
          let window = videoView.window ?? NSApp.keyWindow,
          !window.styleMask.contains(.fullScreen),
          !isInFullscreenTransition else {
      return
    }

    didAutoResizeForCurrentFile = true

    let aspect = min(max(Double(videoDisplayWidth) / Double(videoDisplayHeight), 0.25), 4.0)
    let visibleFrame = (window.screen ?? NSScreen.main)?.visibleFrame
      ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
    let currentContent = window.contentView?.bounds ?? window.contentLayoutRect
    let chromeHeight = max(0, window.frame.height - currentContent.height)

    let maxW = visibleFrame.width * 0.85
    let maxH = max(320, (visibleFrame.height - chromeHeight) * 0.85)

    let curW = max(currentContent.width, 640)
    let curH = max(currentContent.height, 360)
    let targetArea = max(curW * curH, 960 * 540)

    var targetH = sqrt(targetArea / aspect)
    var targetW = targetH * aspect

    if targetW > maxW {
      targetW = maxW
      targetH = targetW / aspect
    }
    if targetH > maxH {
      targetH = maxH
      targetW = targetH * aspect
    }
    if targetW < 420 && maxW >= 420 && (420.0 / aspect) <= maxH {
      targetW = 420
      targetH = targetW / aspect
    }

    targetW = targetW.rounded()
    targetH = targetH.rounded()

    window.contentAspectRatio = NSSize(width: videoDisplayWidth, height: videoDisplayHeight)

    guard abs(currentContent.width - targetW) > 2 || abs(currentContent.height - targetH) > 2 else {
      return
    }

    let desiredContent = NSRect(x: 0, y: 0, width: targetW, height: targetH)
    var newFrame = window.frameRect(forContentRect: desiredContent)
    let oldFrame = window.frame
    newFrame.origin.x = oldFrame.midX - newFrame.width / 2
    newFrame.origin.y = oldFrame.midY - newFrame.height / 2

    if newFrame.maxX > visibleFrame.maxX { newFrame.origin.x = visibleFrame.maxX - newFrame.width }
    if newFrame.minX < visibleFrame.minX { newFrame.origin.x = visibleFrame.minX }
    if newFrame.maxY > visibleFrame.maxY { newFrame.origin.y = visibleFrame.maxY - newFrame.height }
    if newFrame.minY < visibleFrame.minY { newFrame.origin.y = visibleFrame.minY }

    window.setFrame(newFrame, display: true, animate: animated)
  }

  func applyDefaultWindowSize(animated: Bool = false, center: Bool = true) {
    guard let window = videoView.window ?? NSApp.windows.first(where: { $0.isVisible }) ?? NSApp.keyWindow,
          !window.styleMask.contains(.fullScreen),
          !isInFullscreenTransition else {
      return
    }

    window.isRestorable = false
    window.setFrameAutosaveName("")
    window.minSize = NSSize(width: 640, height: 420)
    window.resizeIncrements = NSSize(width: 1, height: 1)

    let visibleFrame = (window.screen ?? NSScreen.main)?.visibleFrame
      ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
    let currentContent = window.contentView?.bounds ?? window.contentLayoutRect
    let chromeHeight = max(0, window.frame.height - currentContent.height)

    let maxW = max(640, visibleFrame.width * 0.9)
    let maxH = max(420, (visibleFrame.height - chromeHeight) * 0.9)
    let clampedSize = NSSize(
      width: min(Self.defaultWindowSize.width, maxW).rounded(),
      height: min(Self.defaultWindowSize.height, maxH).rounded()
    )

    var newFrame = window.frameRect(forContentRect: NSRect(origin: .zero, size: clampedSize))
    if center {
      newFrame.origin.x = (visibleFrame.midX - newFrame.width / 2).rounded()
      newFrame.origin.y = (visibleFrame.midY - newFrame.height / 2).rounded()
    } else {
      let oldFrame = window.frame
      newFrame.origin.x = (oldFrame.midX - newFrame.width / 2).rounded()
      newFrame.origin.y = (oldFrame.midY - newFrame.height / 2).rounded()
    }

    if newFrame.maxX > visibleFrame.maxX { newFrame.origin.x = visibleFrame.maxX - newFrame.width }
    if newFrame.minX < visibleFrame.minX { newFrame.origin.x = visibleFrame.minX }
    if newFrame.maxY > visibleFrame.maxY { newFrame.origin.y = visibleFrame.maxY - newFrame.height }
    if newFrame.minY < visibleFrame.minY { newFrame.origin.y = visibleFrame.minY }

    window.setFrame(newFrame, display: true, animate: animated)
  }

  func ensureFixedLaunchWindowSize() {
    guard !didApplyLaunchWindowSize,
          !hasMedia,
          !isFullscreen,
          let window = videoView.window ?? NSApp.windows.first(where: { $0.isVisible }) ?? NSApp.keyWindow else {
      return
    }
    didApplyLaunchWindowSize = true
    applyDefaultWindowSize(animated: false, center: true)

    // Re-check once after SwiftUI's initial layout/restoration pass settles.
    DispatchQueue.main.async { [weak self, weak window] in
      guard let self, let window, !self.hasMedia, !self.isFullscreen else { return }
      let content = window.contentView?.bounds.size ?? window.contentLayoutRect.size
      if abs(content.width - Self.defaultWindowSize.width) > 2 ||
         abs(content.height - Self.defaultWindowSize.height) > 2 {
        self.applyDefaultWindowSize(animated: false, center: true)
      }
    }
  }
}
