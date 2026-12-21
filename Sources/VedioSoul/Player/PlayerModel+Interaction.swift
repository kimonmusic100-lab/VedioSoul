import AppKit
import Foundation
import UniformTypeIdentifiers

extension PlayerModel {
  // MARK: - Side Panels

  func togglePlaylist() {
    if !hasMedia && pluginManager.activeChannelPluginID != nil {
      pluginManager.toggleChannelPanel(.history)
      return
    }
    activePanel = (activePanel == .playlist) ? .none : .playlist
    showControlsTemporarily()
  }

  func openPlaylistTab(_ tab: PlaylistTab) {
    if activePanel == .playlist && playlistTab == tab {
      activePanel = .none
    } else {
      playlistTab = tab
      activePanel = .playlist
    }
    showControlsTemporarily()
  }

  func toggleTracks() {
    if activePanel == .settings && settingsTab == .tracks {
      activePanel = .none
    } else {
      settingsTab = .tracks
      activePanel = .settings
    }
    showControlsTemporarily()
  }

  func toggleHistory() {
    if !hasMedia && pluginManager.activeChannelPluginID != nil {
      pluginManager.toggleChannelPanel(.history)
      return
    }
    openPlaylistTab(.history)
  }

  func toggleSettings() {
    if !hasMedia && pluginManager.activeChannelPluginID != nil {
      pluginManager.toggleChannelPanel(.settings)
      return
    }
    activePanel = (activePanel == .settings) ? .none : .settings
    showControlsTemporarily()
  }

  func togglePlugins() {
    if activePanel == .settings && settingsTab == .plugins {
      activePanel = .none
    } else {
      settingsTab = .plugins
      activePanel = .settings
    }
    showControlsTemporarily()
  }

  func closeSidePanel() {
    activePanel = .none
  }

  // MARK: - Window Chrome & Auto-Resize

  func syncWindowChromeVisibility(animated: Bool = true) {
    if isInFullscreenTransition || isFullscreen { return }
    let visible = !autoHideTitlebar || !hasMedia || controlsVisible
    videoView.setWindowChromeVisible(visible, animated: animated)
  }

  func fitWindowToVideoAspect(animated: Bool = true) {
    guard !isPlayingInEmbeddedPluginStage,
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

  // MARK: - Video Rotation

  func rotateVideoClockwise() {
    videoRotation = (videoRotation + 90) % 360
    mpv.setInt("video-rotate", Int64(videoRotation))
    showOSD(
      icon: "rotate.right",
      text: videoRotation == 0 ? "画面已恢复" : "旋转 \(videoRotation)°"
    )
    showControlsTemporarily()
  }

  func resetVideoRotation() {
    videoRotation = 0
    mpv.setInt("video-rotate", 0)
  }

  // MARK: - Video Zoom

  func endZoomScrollGesture() {
    zoomLockedAtOriginal = false
  }

  func handleZoomScroll(delta: CGFloat, isPrecise: Bool, isGestureBegan: Bool = false) {
    guard hasMedia else { return }
    let now = ProcessInfo.processInfo.systemUptime

    if isGestureBegan {
      zoomLockedAtOriginal = false
    } else if zoomLockedAtOriginal {
      let zoomUnlockInterval: TimeInterval = 0.38
      if now - zoomLockLastEventTime < zoomUnlockInterval {
        zoomLockLastEventTime = now
        return
      }
      zoomLockedAtOriginal = false
    }

    let step: Double
    if isPrecise {
      step = Double(delta) * 0.0045
    } else {
      let clampedNotch = max(-3.0, min(3.0, Double(delta)))
      step = clampedNotch * 0.08
    }
    guard abs(step) > 0.0001 else { return }

    let oldZoom = videoZoom
    var next = min(max(oldZoom + step, -1.0), 2.0)

    let crossedOrReachedZero = (oldZoom < 0 && next >= 0) || (oldZoom > 0 && next <= 0)
    let snappedToZero = oldZoom != 0 && abs(next) < 0.015 && abs(next) < abs(oldZoom)
    if crossedOrReachedZero || snappedToZero {
      next = 0
      zoomLockedAtOriginal = true
      zoomLockLastEventTime = now
      NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
    }

    videoZoom = next
    mpv.setDouble("video-zoom", next)

    let icon = abs(next) < 0.001
      ? "viewfinder"
      : (step >= 0 ? "plus.magnifyingglass" : "minus.magnifyingglass")
    showOSD(icon: icon, text: "\(videoZoomPercent)%")
  }

  func resetVideoZoom(showFeedback: Bool = true) {
    let hadZoom = abs(videoZoom) > 0.005
    let hadPan = abs(videoPanX) > 0.005 || abs(videoPanY) > 0.005
    zoomLockedAtOriginal = false
    videoZoom = 0
    videoPanX = 0
    videoPanY = 0
    mpv.setDouble("video-zoom", 0)
    mpv.setDouble("video-pan-x", 0)
    mpv.setDouble("video-pan-y", 0)
    if showFeedback {
      if hadZoom {
        showOSD(icon: "viewfinder", text: "100%")
      } else if hadPan {
        showOSD(icon: "viewfinder", text: "画面已居中")
      } else {
        showOSD(icon: "viewfinder", text: "100%")
      }
      showControlsTemporarily()
    }
  }

  func resetVideoPan() {
    videoPanX = 0
    videoPanY = 0
    mpv.setDouble("video-pan-x", 0)
    mpv.setDouble("video-pan-y", 0)
  }

  func handlePanVideo(dx: CGFloat, dy: CGFloat) {
    guard hasMedia else { return }
    let viewW = max(Double(videoView.bounds.width), 320)
    let viewH = max(Double(videoView.bounds.height), 240)

    let rotated = (videoRotation == 90 || videoRotation == 270)
    let rawW = Double(rotated ? videoDisplayHeight : videoDisplayWidth)
    let rawH = Double(rotated ? videoDisplayWidth : videoDisplayHeight)

    let baseW: Double
    let baseH: Double
    if rawW > 0 && rawH > 0 {
      let fitScale = min(viewW / rawW, viewH / rawH)
      baseW = rawW * fitScale
      baseH = rawH * fitScale
    } else {
      baseW = viewW
      baseH = viewH
    }

    let scale = pow(2.0, videoZoom)
    let scaledW = max(baseW * scale, 120)
    let scaledH = max(baseH * scale, 120)

    // AppKit +dy is up; libmpv +video-pan-y shifts image down.
    videoPanX = min(max(videoPanX + Double(dx) / scaledW, -1.5), 1.5)
    videoPanY = min(max(videoPanY - Double(dy) / scaledH, -1.5), 1.5)
    mpv.setDouble("video-pan-x", videoPanX)
    mpv.setDouble("video-pan-y", videoPanY)
  }

  // MARK: - Pointer, Gestures & Auto-Hide

  func showControlsTemporarily() {
    controlsVisible = true
    scheduleHideTimer()
  }

  func handleMouseActivity() {
    isMouseInsideWindow = true
    lastCursorHideMouseLocation = nil
    NSCursor.setHiddenUntilMouseMoves(false)
    showControlsTemporarily()
  }

  func handleVideoSingleClick() {
    guard hasMedia, !isHoveringSidePanel, !isHoveringControls else { return }
    if activePanel != .none {
      activePanel = .none
      if hasMedia {
        hideTimer?.invalidate()
        hideTimer = nil
        controlsVisible = false
        hideCursorIfNeeded()
      }
      return
    }
    switch inputConfig.gestures.singleClick {
    case .hideUI:
      guard hasMedia else {
        handleMouseActivity()
        return
      }
      hideTimer?.invalidate()
      hideTimer = nil
      controlsVisible = false
      hideCursorIfNeeded()
    case .togglePause:
      togglePause()
    case .none:
      handleMouseActivity()
    }
  }

  func handleVideoDoubleClick() {
    switch inputConfig.gestures.doubleClick {
    case .toggleFullscreen:
      (videoView.window ?? NSApp.keyWindow)?.toggleFullScreen(nil)
    case .togglePause:
      guard hasMedia else { return }
      togglePause()
    case .none:
      break
    }
  }

  func handleHorizontalScroll(delta: CGFloat) {
    guard hasMedia else { return }
    performScrollGesture(inputConfig.gestures.horizontalScroll, delta: delta)
  }

  func handleVerticalScroll(delta: CGFloat) {
    guard hasMedia else { return }
    performScrollGesture(inputConfig.gestures.verticalScroll, delta: delta)
  }

  private func performScrollGesture(_ action: ScrollGestureAction, delta: CGFloat) {
    let dir: Double = inputConfig.gestures.invertScrollDirection ? -1.0 : 1.0
    let scaled = Double(delta) * inputConfig.gestures.scrollSensitivity * dir
    switch action {
    case .seek:
      guard hasMedia else { return }
      scrollSeekAccumulator += scaled * 0.16
      let now = ProcessInfo.processInfo.systemUptime
      if abs(scrollSeekAccumulator) >= 0.5 && now - lastScrollSeekTime >= 0.06 {
        let step = scrollSeekAccumulator
        scrollSeekAccumulator = 0
        lastScrollSeekTime = now
        seekRelative(step)
        let previewPos = min(max(position + step, 0), max(duration, 0))
        showOSD(
          icon: step >= 0 ? "goforward" : "gobackward",
          text: TimeFormat.string(from: previewPos)
        )
      }
    case .volume:
      let step = scaled * 0.45
      guard abs(step) >= 0.2 else { return }
      setVolume(volume + step)
      showOSD(
        icon: volume <= 0 ? "speaker.slash.fill" : "speaker.wave.2.fill",
        text: "\(Int(volume.rounded()))%"
      )
    case .none:
      break
    }
  }

  func handlePinch(enteringFullscreen: Bool) {
    guard inputConfig.gestures.pinch == .toggleFullscreen else { return }
    guard let window = videoView.window ?? NSApp.keyWindow else { return }
    let isFullscreen = window.styleMask.contains(.fullScreen)
    if enteringFullscreen != isFullscreen {
      window.toggleFullScreen(nil)
    }
  }

  func handleMouseExited() {
    isMouseInsideWindow = false
    hideTimer?.invalidate()
    hideTimer = nil
    if canAutoHide {
      controlsVisible = false
    }
  }

  func setHoveringControls(_ hovering: Bool) {
    isHoveringControls = hovering
    updateControlsHoldState()
  }

  func setHoveringSidePanel(_ hovering: Bool) {
    isHoveringSidePanel = hovering
    updateControlsHoldState()
  }

  func setSeeking(_ seeking: Bool) {
    isSeeking = seeking
    updateControlsHoldState()
  }

  func updateControlsHoldState() {
    if !canAutoHide {
      hideTimer?.invalidate()
      hideTimer = nil
      controlsVisible = true
    } else {
      scheduleHideTimer()
    }
  }

  func hideCursorIfNeeded() {
    guard hasMedia, !controlsVisible, NSApp.isActive else { return }
    let window = videoView.window ?? NSApp.keyWindow
    let mouseInWindow = isFullscreen
      || isMouseInsideWindow
      || (window?.frame.contains(NSEvent.mouseLocation) ?? false)
    guard mouseInWindow else { return }
    let loc = NSEvent.mouseLocation
    lastCursorHideMouseLocation = loc
    NSCursor.setHiddenUntilMouseMoves(true)
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { [weak self] in
      guard let self,
            self.hasMedia,
            !self.controlsVisible,
            NSApp.isActive,
            let saved = self.lastCursorHideMouseLocation else {
        return
      }
      let current = NSEvent.mouseLocation
      if hypot(current.x - saved.x, current.y - saved.y) < 2 {
        NSCursor.setHiddenUntilMouseMoves(true)
      }
    }
  }

  func scheduleHideTimer() {
    hideTimer?.invalidate()
    hideTimer = nil
    guard canAutoHide else {
      controlsVisible = true
      return
    }
    hideTimer = Timer.scheduledTimer(withTimeInterval: autoHideDelay, repeats: false) { [weak self] _ in
      guard let self, self.canAutoHide, !self.videoView.isCursorInTitlebarZone else { return }
      self.controlsVisible = false
      self.hideCursorIfNeeded()
    }
  }

  // MARK: - Shortcuts, Thumbnails, Panels & System

  func requestThumbnail(
    at seconds: Double,
    completion: @escaping (Double, NSImage?) -> Void
  ) {
    guard inputConfig.enableThumbnailPreview,
          let path = currentFilePath,
          !path.contains("://"),
          duration > 0 else {
      completion(seconds, nil)
      return
    }
    thumbnailService.requestThumbnail(for: path, at: seconds, duration: duration, completion: completion)
  }

  func updateInputConfig(_ transform: (inout InputConfig) -> Void) {
    transform(&inputConfig)
    inputConfig.save()
  }

  func resetKeyBindings() {
    recordingBindingID = nil
    updateInputConfig { $0.keyBindings = InputConfig.defaultKeyBindings }
  }

  func resetGestures() {
    updateInputConfig {
      $0.gestures = GestureConfig()
      $0.enableThumbnailPreview = true
    }
  }

  func importInputConfPanel() {
    let panel = NSOpenPanel()
    panel.allowsMultipleSelection = false
    panel.canChooseDirectories = false
    panel.canChooseFiles = true
    if let confType = UTType(filenameExtension: "conf") {
      panel.allowedContentTypes = [confType, .plainText]
    }
    if panel.runModal() == .OK, let url = panel.url,
       let text = try? String(contentsOf: url, encoding: .utf8) {
      let imported = InputConfig.importInputConf(text)
      if !imported.isEmpty {
        updateInputConfig { $0.keyBindings = imported }
        showOSD(icon: "keyboard", text: "已导入 \(imported.count) 条快捷键")
      }
    }
  }

  func exportInputConfPanel() {
    let panel = NSSavePanel()
    panel.nameFieldStringValue = "input.conf"
    if panel.runModal() == .OK, let url = panel.url {
      try? inputConfig.exportInputConf().write(to: url, atomically: true, encoding: .utf8)
      showOSD(icon: "keyboard", text: "已导出快捷键配置")
    }
  }

  func perform(_ action: InputAction) {
    switch action {
    case .togglePause:
      let willPause = !isPaused
      togglePause()
      if hasMedia {
        showOSD(icon: willPause ? "pause.fill" : "play.fill", text: willPause ? "暂停" : "播放")
      }
    case .seekBackward(let sec):
      seekRelative(-sec)
      if hasMedia { showOSD(icon: "gobackward", text: "-\(Int(sec.rounded()))s") }
    case .seekForward(let sec):
      seekRelative(sec)
      if hasMedia { showOSD(icon: "goforward", text: "+\(Int(sec.rounded()))s") }
    case .volumeUp(let step):
      setVolume(volume + step)
      showOSD(icon: "speaker.wave.2.fill", text: "\(Int(volume.rounded()))%")
    case .volumeDown(let step):
      setVolume(volume - step)
      showOSD(icon: volume <= 0 ? "speaker.slash.fill" : "speaker.wave.2.fill", text: "\(Int(volume.rounded()))%")
    case .toggleMute:
      let willMute = !isMuted
      toggleMute()
      showOSD(icon: willMute ? "speaker.slash.fill" : "speaker.wave.2.fill", text: willMute ? "静音" : "取消静音")
    case .toggleFullscreen:
      (videoView.window ?? NSApp.keyWindow)?.toggleFullScreen(nil)
    case .toggleSubtitleVisibility:
      let next = !isSubtitleVisible
      toggleSubtitleVisibility()
      if hasMedia { showOSD(icon: "captions.bubble", text: next ? "字幕显示" : "字幕隐藏") }
    case .subDelayBackward:
      adjustSubDelay(by: -0.1)
      if hasMedia { showOSD(icon: "captions.bubble", text: String(format: "字幕延迟 %+.1fs", subDelay)) }
    case .subDelayForward:
      adjustSubDelay(by: 0.1)
      if hasMedia { showOSD(icon: "captions.bubble", text: String(format: "字幕延迟 %+.1fs", subDelay)) }
    case .previousPlaylistItem: playPrevious()
    case .nextPlaylistItem: playNext()
    case .previousChapter: previousChapter()
    case .nextChapter: nextChapter()
    case .speedDown: if hasMedia { adjustSpeed(by: -0.25) }
    case .speedUp: if hasMedia { adjustSpeed(by: 0.25) }
    case .speedReset: if hasMedia { resetSpeed() }
    case .cycleAudioTrack: cycleAudioTrack()
    case .cycleSubtitleTrack: cycleSubtitleTrack()
    case .togglePlaylist: togglePlaylist()
    case .toggleTracks: toggleTracks()
    case .toggleHistory: toggleHistory()
    case .rotateVideoClockwise: if hasMedia { rotateVideoClockwise() }
    case .rawMPV(let cmd):
      let args = cmd.split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
      if !args.isEmpty { mpv.command(args) }
    }
  }

  func presentOpenPanel(append: Bool) {
    let panel = NSOpenPanel()
    panel.allowsMultipleSelection = true
    panel.canChooseDirectories = true
    panel.canChooseFiles = true
    panel.allowedContentTypes = [.movie, .audiovisualContent, .audio]
    if panel.runModal() == .OK {
      if append {
        appendToPlaylist(panel.urls)
      } else {
        open(panel.urls)
      }
    }
  }

  func setAsDefaultVideoPlayer() {
    let appURL = Bundle.main.bundleURL
    guard appURL.pathExtension == "app" else {
      showOSD(icon: "info.circle", text: "请运行 VedioSoul.app 后再设为默认")
      return
    }

    var candidateTypes: [UTType] = [
      .mpeg4Movie,
      .quickTimeMovie,
      .avi,
      .mpeg,
      .mpeg2Video,
      .mpeg2TransportStream
    ]
    for ext in ["m4v", "mkv", "webm", "flv", "ts", "wmv", "rmvb"] {
      if let utType = UTType(filenameExtension: ext) {
        candidateTypes.append(utType)
      }
    }

    var seen = Set<String>()
    let uniqueTypes = candidateTypes.filter { seen.insert($0.identifier).inserted }

    Task { @MainActor [weak self] in
      var count = 0
      for type in uniqueTypes {
        do {
          try await NSWorkspace.shared.setDefaultApplication(at: appURL, toOpen: type)
          count += 1
        } catch {
          Log.warn("Failed to set default app for \(type.identifier): \(error.localizedDescription)")
        }
      }
      if count > 0 {
        self?.showOSD(icon: "checkmark.circle", text: "已设为默认视频播放器")
      } else {
        self?.showOSD(icon: "exclamationmark.triangle", text: "设为默认失败，请在访达中手动设置")
      }
    }
  }

  func updateSleepAssertion() {
    sleepPreventer.update(isPlaying: hasMedia && !isPaused, hasVideo: hasVideoTrack)
  }

  func pushNowPlaying(force: Bool) {
    nowPlaying.update(
      title: title,
      duration: duration,
      position: position,
      speed: speed,
      isPaused: isPaused,
      hasMedia: hasMedia,
      canPlayNext: canPlayNext,
      canPlayPrevious: canPlayPrevious,
      force: force
    )
  }

  func maybeFetchNowPlayingArtwork() {
    guard hasMedia,
          hasVideoTrack,
          duration > 0,
          let path = currentFilePath,
          !path.contains("://"),
          didRequestArtworkForPath != path else {
      return
    }
    didRequestArtworkForPath = path
    let sampleTime = min(10.0, max(duration * 0.1, 1.0))
    thumbnailService.requestThumbnail(for: path, at: sampleTime, duration: duration) { [weak self] _, image in
      guard let self, self.currentFilePath == path else { return }
      self.nowPlaying.updateArtwork(image)
      self.pushNowPlaying(force: true)
    }
  }
}
