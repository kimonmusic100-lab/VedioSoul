import AppKit
import Foundation
import Observation
import CMPV

enum SidePanel: Equatable {
  case none
  case playlist
  case settings
}

enum PlaylistTab: Equatable {
  case playlist
  case history
  case chapters
}

enum SettingsTab: Equatable {
  case tracks
  case keys
  case gestures
  case plugins
}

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

struct OSDMessage: Equatable {
  let icon: String
  let text: String
}

@Observable
final class PlayerModel: MPVControllerDelegate {
  static let shared = PlayerModel()
  static let defaultWindowSize = NSSize(width: 1080, height: 680)

  var isPaused: Bool = true
  var isLoadingMedia: Bool = false
  var position: Double = 0
  var duration: Double = 0
  var volume: Double = 100
  var isMuted: Bool = false
  var title: String = ""
  var hasMedia: Bool = false {
    didSet {
      if !hasMedia {
        hoveredVideoEdge = .none
      }
      syncWindowChromeVisibility(animated: true)
    }
  }
  var isSeeking: Bool = false
  var controlsVisible: Bool = true {
    didSet {
      if !controlsVisible {
        hoveredVideoEdge = .none
      }
      syncWindowChromeVisibility(animated: true)
    }
  }
  var isInFullscreenTransition: Bool = false {
    didSet {
      syncWindowChromeVisibility(animated: true)
    }
  }
  var isFullscreen: Bool = false
  var isPluginURLModalPresented: Bool = false
  var playlist: [PlaylistItem] = []
  var playlistPos: Int = -1
  var loopMode: LoopMode = .none
  var playlistTab: PlaylistTab = .playlist
  var settingsTab: SettingsTab = .tracks {
    didSet {
      if settingsTab != .keys {
        recordingBindingID = nil
      }
    }
  }
  var activePanel: SidePanel = .none {
    didSet {
      if activePanel != .settings {
        recordingBindingID = nil
      }
      if activePanel != .none {
        hoveredVideoEdge = .none
      }
      if activePanel == .none {
        isHoveringSidePanel = false
        updateControlsHoldState()
      }
    }
  }
  var isPlaylistVisible: Bool { activePanel == .playlist }
  var isSettingsVisible: Bool { activePanel == .settings }

  var speed: Double = 1.0
  var osdMessage: OSDMessage? = nil
  var recordingBindingID: UUID? = nil
  var inputConfig: InputConfig
  let thumbnailService = ThumbnailService()

  var enableThumbnailPreview: Bool {
    inputConfig.enableThumbnailPreview
  }

  var audioTracks: [TrackItem] = []
  var subtitleTracks: [TrackItem] = []
  var selectedAudioTrackId: Int? = nil
  var selectedSubtitleTrackId: Int? = nil
  var selectedSecondarySubtitleTrackId: Int? = nil
  var primarySubText: String = ""
  var secondarySubText: String = ""
  var isSubtitleVisible: Bool = true
  var subDelay: Double = 0
  var audioDelay: Double = 0
  var subtitleStyle: SubtitleStyle
  var history: [HistoryItem] = []

  var chapters: [ChapterItem] = []
  var currentChapterIndex: Int = -1
  var videoDisplayWidth: Int = 0
  var videoDisplayHeight: Int = 0
  var hasVideoTrack: Bool = false
  var videoRotation: Int = 0
  var videoZoom: Double = 0
  var videoPanX: Double = 0
  var videoPanY: Double = 0

  var videoZoomPercent: Int {
    Int((pow(2.0, videoZoom) * 100).rounded())
  }

  var isVideoTransformed: Bool {
    abs(videoZoom) > 0.005 || abs(videoPanX) > 0.005 || abs(videoPanY) > 0.005
  }

  var autoLoadSameDirectory: Bool {
    didSet { UserDefaults.standard.set(autoLoadSameDirectory, forKey: "autoLoadSameDirectory") }
  }
  var resumePlayback: Bool {
    didSet {
      UserDefaults.standard.set(resumePlayback, forKey: "resumePlayback")
      mpv.setResumePlayback(resumePlayback)
    }
  }
  var autoResizeWindowToVideo: Bool {
    didSet {
      UserDefaults.standard.set(autoResizeWindowToVideo, forKey: "autoResizeWindowToVideo")
      if autoResizeWindowToVideo {
        fitWindowToVideoAspect(animated: true)
      } else if let window = videoView.window ?? NSApp.keyWindow {
        window.resizeIncrements = NSSize(width: 1, height: 1)
      }
    }
  }
  var autoHideTitlebar: Bool {
    didSet {
      UserDefaults.standard.set(autoHideTitlebar, forKey: "autoHideTitlebar")
      syncWindowChromeVisibility(animated: true)
    }
  }
  var bilingualSubtitlesEnabled: Bool {
    didSet {
      UserDefaults.standard.set(bilingualSubtitlesEnabled, forKey: "bilingualSubtitlesEnabled")
      handleBilingualSettingChanged()
    }
  }
  var appearanceMode: AppAppearanceMode {
    didSet {
      UserDefaults.standard.set(appearanceMode.rawValue, forKey: "appearanceMode")
      applyWindowAppearance()
    }
  }

  var isStreamPath: Bool {
    currentFilePath?.contains("://") ?? false
  }

  var isPlayingInEmbeddedPluginStage: Bool {
    !isFullscreen && pluginManager.activeChannelPlugin?.manifest.usesEmbeddedPlayer == true
  }

  var isHoveringControls: Bool = false
  var isHoveringSidePanel: Bool = false
  var isMouseInsideWindow: Bool = false
  var hoveredVideoEdge: VideoEdgeHover = .none
  var lastCursorHideMouseLocation: NSPoint? = nil
  var hideTimer: Timer?
  let autoHideDelay: TimeInterval = 3.0
  var openTicket: Int = 0
  var loopFileRaw: String = "no"
  var loopPlaylistRaw: String = "no"
  var currentFilePath: String?
  var lastHistoryDiskSaveTime: TimeInterval = 0
  let pluginManager = PluginManager()
  var lockedMediaTitle: String? = nil
  var playbackOriginPluginID: String? = nil
  var playbackOriginVideo: PluginVideoItem? = nil
  var pluginPlayTicket: Int = 0
  private var osdTimer: Timer?
  var scrollSeekAccumulator: Double = 0
  var lastScrollSeekTime: TimeInterval = 0
  var zoomLockedAtOriginal: Bool = false
  var zoomLockLastEventTime: TimeInterval = 0
  var didAutoResizeForCurrentFile: Bool = false
  var didApplyLaunchWindowSize: Bool = false
  var didRequestArtworkForPath: String?
  let sleepPreventer = SleepPreventer()
  let nowPlaying = NowPlayingController()
  var pendingLocalBilingualAutoSub: Bool = false

  var canAutoHide: Bool {
    hasMedia
      && !isPaused
      && !isSeeking
      && !isHoveringControls
      && !isHoveringSidePanel
      && !isPluginURLModalPresented
      && !pluginManager.isStageHistoryExpanded
      && pluginManager.activeChannelPanel == .none
      && pluginManager.pendingActionConfirmation == nil
  }

  var canPlayPrevious: Bool {
    playlist.count > 1 && (playlistPos > 0 || loopMode == .playlist)
  }

  var canPlayNext: Bool {
    playlist.count > 1 && ((playlistPos >= 0 && playlistPos < playlist.count - 1) || loopMode == .playlist)
  }

  let mpv: MPVController
  let videoView: MPVVideoView

  private init() {
    let ud = UserDefaults.standard
    self.autoLoadSameDirectory = (ud.object(forKey: "autoLoadSameDirectory") as? Bool) ?? true
    self.resumePlayback = (ud.object(forKey: "resumePlayback") as? Bool) ?? true
    self.autoResizeWindowToVideo = (ud.object(forKey: "autoResizeWindowToVideo") as? Bool) ?? true
    self.autoHideTitlebar = (ud.object(forKey: "autoHideTitlebar") as? Bool) ?? true
    self.bilingualSubtitlesEnabled = (ud.object(forKey: "bilingualSubtitlesEnabled") as? Bool) ?? false
    self.appearanceMode = ud.string(forKey: "appearanceMode")
      .flatMap(AppAppearanceMode.init(rawValue:)) ?? .dark
    self.subtitleStyle = SubtitleStyle.load()
    self.history = HistoryStore.load()
    self.inputConfig = InputConfig.load()

    let controller = MPVController()
    self.mpv = controller
    self.videoView = MPVVideoView(controller: controller)
    controller.delegate = self
    controller.applySubtitleStyle(self.subtitleStyle)
    controller.setResumePlayback(self.resumePlayback)

    self.nowPlaying.onPlay = { [weak self] in
      guard let self, self.hasMedia, self.isPaused else { return }
      self.mpv.setFlag("pause", false)
    }
    self.nowPlaying.onPause = { [weak self] in
      guard let self, self.hasMedia, !self.isPaused else { return }
      self.mpv.setFlag("pause", true)
    }
    self.nowPlaying.onTogglePlayPause = { [weak self] in self?.togglePause() }
    self.nowPlaying.onNextTrack = { [weak self] in self?.playNext() }
    self.nowPlaying.onPreviousTrack = { [weak self] in self?.playPrevious() }
    self.nowPlaying.onSeekToTime = { [weak self] time in self?.seek(to: time, exact: true) }
    self.nowPlaying.setupRemoteCommands()

    self.videoView.onMouseActivity = { [weak self] in self?.handleMouseActivity() }
    self.videoView.onMouseExitedWindow = { [weak self] in self?.handleMouseExited() }
    self.videoView.onEdgeHoverChanged = { [weak self] edge in self?.hoveredVideoEdge = edge }
    self.videoView.onSingleClick = { [weak self] in self?.handleVideoSingleClick() }
    self.videoView.onDoubleClick = { [weak self] in self?.handleVideoDoubleClick() }
    self.videoView.onHorizontalScroll = { [weak self] delta in self?.handleHorizontalScroll(delta: delta) }
    self.videoView.onVerticalScroll = { [weak self] delta in self?.handleVerticalScroll(delta: delta) }
    self.videoView.onPanVideo = { [weak self] dx, dy in self?.handlePanVideo(dx: dx, dy: dy) }
    self.videoView.onPinchFullscreen = { [weak self] entering in self?.handlePinch(enteringFullscreen: entering) }
    self.videoView.onFullscreenTransitionChanged = { [weak self] active in self?.isInFullscreenTransition = active }
    self.videoView.onAttachedToWindow = { [weak self] in
      guard let self else { return }
      self.applyWindowAppearance()
      self.syncWindowChromeVisibility(animated: false)
      if self.autoResizeWindowToVideo,
         !self.didAutoResizeForCurrentFile,
         self.videoDisplayWidth > 0,
         self.videoDisplayHeight > 0 {
        self.fitWindowToVideoAspect(animated: false)
      } else {
        self.ensureFixedLaunchWindowSize()
      }
    }
    self.videoView.onFullscreenStateChanged = { [weak self] active in
      guard let self else { return }
      self.isFullscreen = active
      self.syncWindowChromeVisibility(animated: false)
      if active && self.hasMedia {
        self.isMouseInsideWindow = true
        self.scheduleHideTimer()
      } else if !active {
        DispatchQueue.main.async { [weak self] in
          self?.applyDefaultWindowSize(animated: true, center: true)
        }
      }
    }
    syncMPVSubtitleVisibility()
    DispatchQueue.main.async { [weak self] in
      self?.applyWindowAppearance()
    }
  }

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

  func open(
    _ urls: [URL],
    savePreviousWatchLater: Bool = true,
    preferredTitle: String? = nil,
    originPluginID: String? = nil,
    originVideo: PluginVideoItem? = nil,
    referrer: String? = nil,
    userAgent: String? = nil,
    proxy: String? = nil
  ) {
    let subURLs = urls.filter { DirectoryScanner.isSubtitleURL($0) }
    let mediaInputs = urls.filter { !DirectoryScanner.isSubtitleURL($0) }

    if mediaInputs.isEmpty && !subURLs.isEmpty && hasMedia {
      loadExternalSubtitles(subURLs)
      return
    }

    let expanded = DirectoryScanner.expandURLs(mediaInputs)
    let validPaths = expanded.map { $0.isFileURL ? $0.path : $0.absoluteString }.filter { !$0.isEmpty }
    guard let first = validPaths.first else { return }

    if savePreviousWatchLater {
      persistWatchLaterIfNeeded()
    }
    recordCurrentFileInHistory(forceSave: true)
    thumbnailService.reset()

    openTicket += 1
    let ticket = openTicket

    let trimmedPreferredTitle = preferredTitle?.trimmingCharacters(in: .whitespacesAndNewlines)
    let resolvedPreferredTitle = (trimmedPreferredTitle?.isEmpty == false) ? trimmedPreferredTitle : nil

    position = 0
    duration = 0
    isPaused = false
    isLoadingMedia = true
    hasMedia = true
    currentFilePath = first
    lockedMediaTitle = resolvedPreferredTitle
    playbackOriginPluginID = originPluginID
    playbackOriginVideo = originVideo
    pluginManager.resolvingVideoID = nil
    if let resolvedPreferredTitle {
      title = resolvedPreferredTitle
    } else if let firstURL = expanded.first {
      title = firstURL.isFileURL ? firstURL.lastPathComponent : (firstURL.host ?? firstURL.absoluteString)
    } else {
      title = ""
    }
    chapters = []
    currentChapterIndex = -1
    videoDisplayWidth = 0
    videoDisplayHeight = 0
    didAutoResizeForCurrentFile = false
    didRequestArtworkForPath = nil
    nowPlaying.resetArtwork()
    selectedSecondarySubtitleTrackId = nil
    primarySubText = ""
    secondarySubText = ""
    mpv.setString("secondary-sid", "no")
    resetVideoRotation()
    resetVideoZoom(showFeedback: false)
    resetVideoPan()
    syncMPVSubtitleVisibility()

    mpv.setNetworkProxy(proxy)
    mpv.setNetworkHeaders(referrer: referrer, userAgent: userAgent)
    mpv.setString("sid", "auto")
    pendingLocalBilingualAutoSub = bilingualSubtitlesEnabled

    mpv.setFlag("pause", false)
    mpv.command(["loadfile", first, "replace"])
    for extra in validPaths.dropFirst() {
      mpv.command(["loadfile", extra, "append"])
    }
    if !subURLs.isEmpty {
      loadExternalSubtitles(subURLs)
    }
    showControlsTemporarily()

    if mediaInputs.count == 1,
       expanded.count == 1,
       let singleURL = expanded.first,
       singleURL.isFileURL,
       autoLoadSameDirectory {
      let expectedPath = singleURL.standardizedFileURL.path
      DispatchQueue.global(qos: .userInitiated).async { [weak self] in
        let (before, after) = DirectoryScanner.siblingFiles(for: singleURL)
        guard !before.isEmpty || !after.isEmpty else { return }
        DispatchQueue.main.async {
          guard let self, self.openTicket == ticket else { return }
          self.mpv.enqueueSiblings(before: before, after: after, expectedCurrentPath: expectedPath)
        }
      }
    }
  }

  func togglePause() {
    guard hasMedia else { return }
    isLoadingMedia = false
    mpv.command(["cycle", "pause"])
    showControlsTemporarily()
  }

  func stopPlaybackAndReturn() {
    hideTimer?.invalidate()
    hideTimer = nil
    persistWatchLaterIfNeeded()
    recordCurrentFileInHistory(forceSave: true)
    openTicket += 1
    pluginPlayTicket += 1
    pendingLocalBilingualAutoSub = false
    thumbnailService.reset()

    pluginManager.activeChannelPluginID = playbackOriginPluginID
    mpv.command(["stop"])

    hasMedia = false
    isPaused = true
    isLoadingMedia = false
    isHoveringControls = false
    isHoveringSidePanel = false
    hoveredVideoEdge = .none
    activePanel = .none
    title = ""
    lockedMediaTitle = nil
    playbackOriginPluginID = nil
    playbackOriginVideo = nil
    currentFilePath = nil
    primarySubText = ""
    secondarySubText = ""
    position = 0
    duration = 0
    chapters = []
    currentChapterIndex = -1
    resetVideoRotation()
    resetVideoZoom(showFeedback: false)
    resetVideoPan()
    controlsVisible = true
    if !isFullscreen {
      applyDefaultWindowSize(animated: true, center: true)
    } else {
      (videoView.window ?? NSApp.keyWindow)?.resizeIncrements = NSSize(width: 1, height: 1)
    }
    updateSleepAssertion()
    pushNowPlaying(force: true)
  }

  func leaveChannelToHome() {
    if hasMedia {
      hideTimer?.invalidate()
      hideTimer = nil
      persistWatchLaterIfNeeded()
      recordCurrentFileInHistory(forceSave: true)
      openTicket += 1
      pluginPlayTicket += 1
      pendingLocalBilingualAutoSub = false
      thumbnailService.reset()
      mpv.command(["stop"])
      hasMedia = false
      isPaused = true
      isLoadingMedia = false
      isHoveringControls = false
      isHoveringSidePanel = false
      hoveredVideoEdge = .none
      activePanel = .none
      title = ""
      lockedMediaTitle = nil
      playbackOriginPluginID = nil
      playbackOriginVideo = nil
      currentFilePath = nil
      primarySubText = ""
      secondarySubText = ""
      position = 0
      duration = 0
      chapters = []
      currentChapterIndex = -1
      resetVideoRotation()
      resetVideoZoom(showFeedback: false)
      resetVideoPan()
      controlsVisible = true
      if !isFullscreen {
        applyDefaultWindowSize(animated: true, center: true)
      }
      updateSleepAssertion()
      pushNowPlaying(force: true)
    }
    pluginManager.returnHome()
  }

  func seek(to target: Double, exact: Bool) {
    guard hasMedia else { return }
    let upper = duration > 0 ? duration : max(target, 0)
    let clamped = max(0, min(target, upper))
    position = clamped
    let mode = exact ? "absolute" : "absolute+keyframes"
    mpv.command(["seek", String(format: "%.3f", clamped), mode])
    if exact {
      pushNowPlaying(force: true)
    }
  }

  func seekRelative(_ seconds: Double) {
    guard hasMedia else { return }
    mpv.command(["seek", String(format: "%.3f", seconds), "relative"])
    showControlsTemporarily()
  }

  func setVolume(_ newVolume: Double) {
    let clamped = max(0, min(100, newVolume))
    volume = clamped
    mpv.setDouble("volume", clamped)
    if clamped > 0 && isMuted {
      mpv.setFlag("mute", false)
    }
    showControlsTemporarily()
  }

  func toggleMute() {
    mpv.command(["cycle", "mute"])
    showControlsTemporarily()
  }

  func adjustSpeed(by delta: Double) {
    let next = min(max(((speed + delta) * 100).rounded() / 100, 0.25), 4.0)
    speed = next
    mpv.setDouble("speed", next)
    showOSD(icon: "gauge.medium", text: String(format: "%.2gx", next))
    showControlsTemporarily()
  }

  func resetSpeed() {
    speed = 1.0
    mpv.setDouble("speed", 1.0)
    showOSD(icon: "gauge.medium", text: "1x")
    showControlsTemporarily()
  }

  func showOSD(icon: String, text: String) {
    osdMessage = OSDMessage(icon: icon, text: text)
    osdTimer?.invalidate()
    osdTimer = Timer.scheduledTimer(withTimeInterval: 1.1, repeats: false) { [weak self] _ in
      self?.osdMessage = nil
    }
  }

  func shutdown() {
    hideTimer?.invalidate()
    hideTimer = nil
    osdTimer?.invalidate()
    osdTimer = nil
    sleepPreventer.release()
    nowPlaying.teardown()
    thumbnailService.shutdown()
    recordCurrentFileInHistory(forceSave: true)
    let shouldDelete = hasMedia && resumePlayback && isCurrentVideoFinished
    mpv.shutdown(deleteWatchLaterOnQuit: shouldDelete)
  }

  // MARK: - MPVControllerDelegate

  func mpvDidUpdateProperty(_ name: String, value: MPVPropertyValue) {
    switch (name, value) {
    case ("pause", .flag(let paused)):
      isPaused = paused
      updateSleepAssertion()
      pushNowPlaying(force: true)
      if paused {
        hideTimer?.invalidate()
        hideTimer = nil
        controlsVisible = true
        persistWatchLaterIfNeeded()
        recordCurrentFileInHistory(forceSave: true)
      } else {
        scheduleHideTimer()
      }
    case ("time-pos", .double(let pos)):
      if !isSeeking {
        position = max(0, pos)
        recordCurrentFileInHistory(forceSave: false)
        pushNowPlaying(force: false)
      }
    case ("duration", .double(let dur)):
      duration = max(0, dur)
      recordCurrentFileInHistory(forceSave: false)
      pushNowPlaying(force: true)
      maybeFetchNowPlayingArtwork()
    case ("volume", .double(let vol)):
      volume = vol
    case ("mute", .flag(let muted)):
      isMuted = muted
    case ("media-title", .string(let mediaTitle)):
      if lockedMediaTitle == nil && !mediaTitle.isEmpty {
        title = mediaTitle
        recordCurrentFileInHistory(forceSave: false)
        pushNowPlaying(force: true)
      }
    case ("eof-reached", .flag(let eof)):
      if eof && resumePlayback {
        mpv.deleteWatchLater()
        recordCurrentFileInHistory(forceSave: true)
      }
    case ("idle-active", .flag(let idle)):
      let wasPlaying = hasMedia
      hasMedia = !idle
      if idle {
        isLoadingMedia = false
        primarySubText = ""
        secondarySubText = ""
      }
      syncMPVSubtitleVisibility()
      updateControlsHoldState()
      updateSleepAssertion()
      pushNowPlaying(force: true)
      if idle {
        if wasPlaying && !isFullscreen {
          applyDefaultWindowSize(animated: true, center: true)
        } else if let window = videoView.window ?? NSApp.keyWindow {
          window.resizeIncrements = NSSize(width: 1, height: 1)
        }
      }
    case ("playlist", .node(.array(let entries))):
      playlist = entries.enumerated().compactMap { idx, entry in
        guard let map = entry.mapValue,
              let filename = map["filename"]?.stringValue else {
          return nil
        }
        return PlaylistItem(
          id: map["id"]?.intValue ?? idx,
          index: idx,
          filename: filename,
          title: map["title"]?.stringValue,
          isCurrent: map["current"]?.boolValue ?? false,
          isPlaying: map["playing"]?.boolValue ?? false
        )
      }
      pushNowPlaying(force: true)
    case ("playlist-pos", .int64(let pos)):
      playlistPos = Int(pos)
      pushNowPlaying(force: true)
    case ("loop-file", .string(let val)):
      loopFileRaw = val
      syncLoopMode()
    case ("loop-playlist", .string(let val)):
      loopPlaylistRaw = val
      syncLoopMode()
    case ("path", .string(let path)):
      currentFilePath = path
      primarySubText = ""
      secondarySubText = ""
      didAutoResizeForCurrentFile = false
      videoDisplayWidth = 0
      videoDisplayHeight = 0
      didRequestArtworkForPath = nil
      nowPlaying.resetArtwork()
      chapters = []
      currentChapterIndex = -1
      if playlistTab == .chapters {
        playlistTab = .playlist
      }
      syncMPVSubtitleVisibility()
    case ("track-list", .node(.array(let entries))):
      let tracks = entries.compactMap { TrackItem(node: $0) }
      hasVideoTrack = tracks.contains { $0.type == .video }
      audioTracks = tracks.filter { $0.type == .audio }
      subtitleTracks = tracks.filter { $0.type == .sub }
      selectedAudioTrackId = audioTracks.first(where: { $0.isSelected })?.id
      selectedSubtitleTrackId = subtitleTracks.first(where: { $0.isSelected && ($0.mainSelection ?? 0) == 0 })?.id
      selectedSecondarySubtitleTrackId = subtitleTracks.first(where: { $0.isSelected && $0.mainSelection == 1 })?.id
      handleTrackListUpdated()
    case ("aid", .string(let value)):
      selectedAudioTrackId = Int(value)
    case ("sid", .string(let value)):
      selectedSubtitleTrackId = Int(value)
    case ("secondary-sid", .string(let value)):
      selectedSecondarySubtitleTrackId = Int(value)
    case ("sub-visibility", .flag(let visible)):
      if !usesSwiftUIBilingualOverlay {
        isSubtitleVisible = visible
      }
    case ("sub-text", .string(let text)):
      primarySubText = text
    case ("sub-text", .none):
      primarySubText = ""
    case ("secondary-sub-text", .string(let text)):
      secondarySubText = text
    case ("secondary-sub-text", .none):
      secondarySubText = ""
    case ("sub-delay", .double(let delay)):
      subDelay = delay
    case ("audio-delay", .double(let delay)):
      audioDelay = delay
    case ("speed", .double(let newSpeed)):
      speed = newSpeed
      pushNowPlaying(force: true)
    case ("chapter-list", .node(.array(let entries))):
      chapters = entries.enumerated().compactMap { idx, entry in
        ChapterItem(index: idx, node: entry)
      }
      if chapters.isEmpty && playlistTab == .chapters {
        playlistTab = .playlist
      }
    case ("chapter", .int64(let idx)):
      currentChapterIndex = Int(idx)
    case ("paused-for-cache", .flag(let buffering)):
      if buffering && isStreamPath {
        showOSD(icon: "network", text: "正在缓冲…")
      }
    case ("dwidth", .int64(let w)):
      videoDisplayWidth = Int(w)
      if autoResizeWindowToVideo && !didAutoResizeForCurrentFile && videoDisplayWidth > 0 && videoDisplayHeight > 0 {
        fitWindowToVideoAspect(animated: true)
      }
    case ("dheight", .int64(let h)):
      videoDisplayHeight = Int(h)
      if autoResizeWindowToVideo && !didAutoResizeForCurrentFile && videoDisplayWidth > 0 && videoDisplayHeight > 0 {
        fitWindowToVideoAspect(animated: true)
      }
    default:
      break
    }
  }

  private func syncLoopMode() {
    if loopFileRaw != "no" && loopFileRaw != "0" {
      loopMode = .file
    } else if loopPlaylistRaw != "no" && loopPlaylistRaw != "0" {
      loopMode = .playlist
    } else {
      loopMode = .none
    }
  }

  func mpvDidLoadFile() {
    isLoadingMedia = false
    hasMedia = true
    recordCurrentFileInHistory(forceSave: true)
    guard let currentPath = currentFilePath,
          !currentPath.contains("://") else {
      return
    }
    let fileURL = URL(fileURLWithPath: currentPath)
    let expectedPath = fileURL.standardizedFileURL.path
    DispatchQueue.global(qos: .userInitiated).async { [weak self] in
      let matches = DirectoryScanner.matchingExternalSubtitles(for: fileURL)
      guard !matches.isEmpty else { return }
      DispatchQueue.main.async {
        guard let self,
              let latest = self.currentFilePath,
              URL(fileURLWithPath: latest).standardizedFileURL.path == expectedPath else {
          return
        }
        self.mpv.addExternalSubtitlesIfMissing(matches, expectedCurrentPath: expectedPath)
      }
    }
  }

  func mpvDidEndFile(reason: mpv_end_file_reason) {
    isLoadingMedia = false
    if reason == MPV_END_FILE_REASON_ERROR {
      Log.error("Playback ended with error")
      showOSD(icon: "exclamationmark.triangle", text: "无法加载媒体文件")
    }
  }

  func mpvDidShutdown() {
    hasMedia = false
  }
}
