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

struct OSDMessage: Equatable {
  let icon: String
  let text: String
}

enum WebHostPolicy {
  static func normalizePatterns(_ raw: [String]) -> [String] {
    var seen = Set<String>()
    var result: [String] = []
    for item in raw {
      var normalized = item.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
      while normalized.hasSuffix(".") {
        normalized.removeLast()
      }
      guard !normalized.isEmpty, !seen.contains(normalized) else { continue }
      seen.insert(normalized)
      result.append(normalized)
    }
    return result
  }

  static func fallbackPatterns(for url: URL) -> [String] {
    guard var host = url.host?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
          !host.isEmpty else {
      return []
    }
    while host.hasSuffix(".") { host.removeLast() }
    if host == "localhost" || isIPAddress(host) {
      return [host]
    }
    if host.hasPrefix("www."), host.count > 4 {
      let stripped = String(host.dropFirst(4))
      return [host, stripped, "*.\(stripped)"]
    }
    return [host, "*.\(host)"]
  }

  static func isAllowed(_ url: URL, patterns: [String]) -> Bool {
    guard let scheme = url.scheme?.lowercased(),
          scheme == "http" || scheme == "https",
          var host = url.host?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
          !host.isEmpty else {
      return false
    }
    while host.hasSuffix(".") { host.removeLast() }

    for rawPattern in patterns {
      var pattern = rawPattern.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
      while pattern.hasSuffix(".") { pattern.removeLast() }
      guard !pattern.isEmpty else { continue }
      if pattern.hasPrefix("*.") {
        let suffix = String(pattern.dropFirst(2))
        if !suffix.isEmpty && (host == suffix || host.hasSuffix(".\(suffix)")) {
          return true
        }
      } else if host == pattern || host == "www.\(pattern)" {
        return true
      }
    }
    return false
  }

  private static func isIPAddress(_ host: String) -> Bool {
    if host.contains(":") { return true }
    let parts = host.split(separator: ".")
    guard parts.count == 4 else { return false }
    return parts.allSatisfy { part in
      if let val = Int(part), val >= 0 && val <= 255 { return true }
      return false
    }
  }
}

struct PluginWebSession: Equatable {
  let initialURL: URL
  let title: String?
  let originPluginID: String?
  let allowedHosts: [String]
}

@MainActor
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
  var activeWebSession: PluginWebSession? = nil {
    didSet {
      syncWindowChromeVisibility(animated: true)
    }
  }
  var activeWebHandoffURL: String? = nil
  var activeWebHandoffIsLikelyAd: Bool = false
  var activeWebHandoffAppendedCompanion: Bool = false
  var activeWebHandoffRemainingItems: Int = 0
  var activeWebHandoffMainStreamURL: String? = nil
  var activeWebHandoffAudioURL: String? = nil
  var activeWebHandoffPageURL: String? = nil
  var activeWebHandoffPosterURL: String? = nil
  var activeWebHandoffIsFavorited: Bool = false
  var isWebFavoriteRunning: Bool = false
  var isWebSubscribeRunning: Bool = false
  var webHandoffFallbackEvent: (id: UUID, url: String)? = nil
  var webStageReturnToListEvent: UUID? = nil
  private var webHandoffResolveTask: Task<Void, Never>? = nil
  private var hlsSubtitleLoadTask: Task<Void, Never>? = nil
  var isWebStageVisible: Bool {
    activeWebSession != nil && !hasMedia
  }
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
  var hasLoadedTrackList: Bool = false
  var resolvedMediaType: String? = nil
  var audioStageMetadata: AudioStageMetadata? = nil
  var localAudioArtworkImage: NSImage? = nil
  var transcriptCues: [TranscriptCue] = []
  var activeTranscriptCueID: String? = nil
  var isLoadingTranscript: Bool = false
  var transcriptLoadTask: Task<Void, Never>? = nil
  var activeTranscriptSession: PluginTranscriptSession? = nil
  var transcriptStreamTask: Task<Void, Never>? = nil
  var transcriptFocusDebounceTask: Task<Void, Never>? = nil
  var lastTranscriptFocusSec: Double? = nil
  var videoQuickSubtitleMode: SubtitleDisplayMode = .off
  var isStartingVideoTranscription: Bool = false
  var liveSubtitleChineseByCueID: [String: String] = [:]
  var liveSubtitleEnglishByCueID: [String: String] = [:]
  var inFlightTranslationCueIDs: Set<String> = []
  var failedTranslationCueIDs: Set<String> = []
  var pendingTranslationToChinese: [(cueID: String, text: String)] = []
  var pendingTranslationToEnglish: [(cueID: String, text: String)] = []
  var translationRequestToken: Int = 0
  var isTranslatingActiveSubtitle: Bool {
    guard !isAudioOnlyMode, videoQuickSubtitleMode != .off else { return false }
    let cueID = activeTranscriptCueID ?? TranscriptCue.activeCueID(in: transcriptCues, at: position)
    guard let cueID else { return false }
    switch videoQuickSubtitleMode {
    case .off:
      return false
    case .chinese:
      if let zh = liveSubtitleChineseByCueID[cueID], !zh.isEmpty { return false }
      return inFlightTranslationCueIDs.contains("zh-Hans::\(cueID)")
    case .english:
      if let en = liveSubtitleEnglishByCueID[cueID], !en.isEmpty { return false }
      return inFlightTranslationCueIDs.contains("en::\(cueID)")
    case .bilingual:
      let waitingZH = (liveSubtitleChineseByCueID[cueID] ?? "").isEmpty && inFlightTranslationCueIDs.contains("zh-Hans::\(cueID)")
      let waitingEN = (liveSubtitleEnglishByCueID[cueID] ?? "").isEmpty && inFlightTranslationCueIDs.contains("en::\(cueID)")
      return waitingZH || waitingEN
    }
  }
  var pendingPluginInstallSetup: InstalledPlugin? = nil
  var activeTranscriptMode: String? = nil
  var activeStreamLoadPath: String? = nil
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
  var webVideoHandoffEnabled: Bool {
    didSet {
      UserDefaults.standard.set(webVideoHandoffEnabled, forKey: "webAutoHandoffEnabled")
    }
  }
  var bilingualSubtitlesEnabled: Bool {
    didSet {
      UserDefaults.standard.set(bilingualSubtitlesEnabled, forKey: "bilingualSubtitlesEnabled")
      handleBilingualSettingChanged()
    }
  }
  var preferredSubtitleMode: SubtitleDisplayMode {
    didSet {
      UserDefaults.standard.set(preferredSubtitleMode.rawValue, forKey: "preferredSubtitleMode")
    }
  }
  private static let secretsURL: URL = HistoryStore.appSupportDir.appendingPathComponent("secrets.json")

  private static func loadSecrets() -> [String: String] {
    guard let data = try? Data(contentsOf: secretsURL),
          let dict = try? JSONDecoder().decode([String: String].self, from: data) else {
      return [:]
    }
    return dict
  }

  private func persistSecrets() {
    let payload: [String: String] = [
      "groqAPIKey": groqAPIKey,
      "deepgramAPIKey": deepgramAPIKey
    ]
    guard let data = try? JSONEncoder().encode(payload) else { return }
    let url = Self.secretsURL
    try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try? data.write(to: url, options: .atomic)
    try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
  }

  var groqAPIKey: String {
    didSet {
      persistSecrets()
    }
  }
  var deepgramAPIKey: String {
    didSet {
      persistSecrets()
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
  var isWaitingForInitialTranscript: Bool = false
  var initialTranscriptWaitTask: Task<Void, Never>? = nil
  var pendingLocalBilingualAutoSub: Bool = false
  var userDidSelectSubtitleModeForCurrentFile: Bool = false
  var audioTranscriptTasks: [String: Task<Void, Never>] = [:]

  var canAutoHide: Bool {
    hasMedia
      && !isPaused
      && !isSeeking
      && !isHoveringControls
      && !isHoveringSidePanel
      && !isPluginURLModalPresented
      && pendingPluginInstallSetup == nil
      && !pluginManager.isStageHistoryExpanded
      && pluginManager.activeChannelPanel == .none
      && pluginManager.pendingActionConfirmation == nil
      && pluginManager.pendingActionInput == nil
  }

  var activePluginPlaybackQueue: (plugin: InstalledPlugin, videos: [PluginVideoItem], currentIndex: Int)? {
    guard hasMedia,
          let pluginID = playbackOriginPluginID,
          let originVideo = playbackOriginVideo,
          let plugin = pluginManager.plugin(for: pluginID) else {
      return nil
    }

    let primaryFilterID: String? = plugin.manifest.usesEmbeddedPlayer
      ? pluginManager.stageFilterID(for: plugin)
      : pluginManager.selectedFilterID(for: pluginID)

    let primaryVideos = pluginManager.feedState(for: pluginID, filterID: primaryFilterID).videos
    if let idx = primaryVideos.firstIndex(where: { $0.id == originVideo.id }) {
      return (plugin, primaryVideos, idx)
    }

    let activeVideos = pluginManager.feedState(for: pluginID).videos
    if let idx = activeVideos.firstIndex(where: { $0.id == originVideo.id }) {
      return (plugin, activeVideos, idx)
    }

    return nil
  }

  var canPlayPrevious: Bool {
    if let queue = activePluginPlaybackQueue {
      return queue.videos.count > 1 && (queue.currentIndex > 0 || loopMode == .playlist)
    }
    return playlist.count > 1 && (playlistPos > 0 || loopMode == .playlist)
  }

  var canPlayNext: Bool {
    if let queue = activePluginPlaybackQueue {
      return queue.videos.count > 1 && (queue.currentIndex < queue.videos.count - 1 || loopMode == .playlist)
    }
    return playlist.count > 1 && ((playlistPos >= 0 && playlistPos < playlist.count - 1) || loopMode == .playlist)
  }

  let mpv: MPVController
  let videoView: MPVVideoView

  private init() {
    let ud = UserDefaults.standard
    self.autoLoadSameDirectory = (ud.object(forKey: "autoLoadSameDirectory") as? Bool) ?? true
    self.resumePlayback = (ud.object(forKey: "resumePlayback") as? Bool) ?? true
    self.autoResizeWindowToVideo = (ud.object(forKey: "autoResizeWindowToVideo") as? Bool) ?? true
    self.autoHideTitlebar = (ud.object(forKey: "autoHideTitlebar") as? Bool) ?? true
    self.webVideoHandoffEnabled = (ud.object(forKey: "webAutoHandoffEnabled") as? Bool) ?? false
    self.bilingualSubtitlesEnabled = (ud.object(forKey: "bilingualSubtitlesEnabled") as? Bool) ?? false
    self.preferredSubtitleMode = ud.string(forKey: "preferredSubtitleMode")
      .flatMap(SubtitleDisplayMode.init(rawValue:)) ?? .bilingual
    let secrets = Self.loadSecrets()
    let legacyGroq = ud.string(forKey: "groqAPIKey") ?? ""
    let legacyDeepgram = ud.string(forKey: "deepgramAPIKey") ?? ""
    let resolvedGroq = secrets["groqAPIKey"] ?? legacyGroq
    let resolvedDeepgram = secrets["deepgramAPIKey"] ?? legacyDeepgram
    self.groqAPIKey = resolvedGroq
    self.deepgramAPIKey = resolvedDeepgram
    if !legacyGroq.isEmpty || !legacyDeepgram.isEmpty {
      ud.removeObject(forKey: "groqAPIKey")
      ud.removeObject(forKey: "deepgramAPIKey")
      if secrets["groqAPIKey"] == nil && secrets["deepgramAPIKey"] == nil {
        let migrated = ["groqAPIKey": resolvedGroq, "deepgramAPIKey": resolvedDeepgram]
        if let data = try? JSONEncoder().encode(migrated) {
          let url = Self.secretsURL
          try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
          try? data.write(to: url, options: .atomic)
          try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        }
      }
    }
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

  private func proxiedDirectStreamPathIfNeeded(
    _ path: String,
    explicitProxy: String?,
    userAgent: String?,
    referrer: String?
  ) -> String {
    let lower = path.lowercased()
    guard (lower.hasPrefix("http://") || lower.hasPrefix("https://")),
          !LocalMediaProxyServer.isLoopbackURL(path) else {
      return path
    }
    let trimmedProxy = explicitProxy?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    if !trimmedProxy.isEmpty {
      return LocalMediaProxyServer.shared.register(
        urlString: path,
        proxy: trimmedProxy,
        userAgent: userAgent,
        referrer: referrer
      ) ?? path
    }
    if LocalMediaProxyServer.hasActiveSystemProxy(),
       let url = URL(string: path),
       !HLSStreamResolver.isHLSURL(url) {
      return LocalMediaProxyServer.shared.register(
        urlString: path,
        proxy: LocalMediaProxyServer.systemProxySentinel,
        userAgent: userAgent,
        referrer: referrer
      ) ?? path
    }
    return path
  }

  func open(
    _ urls: [URL],
    savePreviousWatchLater: Bool = true,
    preferredTitle: String? = nil,
    originPluginID: String? = nil,
    originVideo: PluginVideoItem? = nil,
    referrer: String? = nil,
    userAgent: String? = nil,
    proxy: String? = nil,
    mediaType: String? = nil,
    artworkURL: URL? = nil,
    showNotes: String? = nil,
    transcriptURL: URL? = nil,
    presenter: String? = nil,
    publishedDate: String? = nil,
    transcriptSession: PluginTranscriptSession? = nil,
    transcriptMode: String? = nil,
    preserveWebSession: Bool = false
  ) {
    if hasMedia && isAudioOnlyMode && !urls.isEmpty && urls.allSatisfy({ Self.isAudioTranscriptURL($0) }) {
      if let firstTranscript = urls.first {
        loadTranscriptFromLocalFile(firstTranscript)
      }
      let subInputs = urls.filter { DirectoryScanner.isSubtitleURL($0) }
      if !subInputs.isEmpty {
        loadExternalSubtitles(subInputs)
      }
      return
    }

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
    if !preserveWebSession {
      clearWebHandoffState(clearSession: true)
    }
    recordCurrentFileInHistory(forceSave: true)
    thumbnailService.reset()

    openTicket += 1
    let ticket = openTicket
    userDidSelectSubtitleModeForCurrentFile = false
    videoQuickSubtitleMode = .off

    let trimmedPreferredTitle = preferredTitle?.trimmingCharacters(in: .whitespacesAndNewlines)
    let resolvedPreferredTitle = (trimmedPreferredTitle?.isEmpty == false) ? trimmedPreferredTitle : nil

    resetAudioStageState()
    resolvedMediaType = mediaType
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
    let trimmedPresenter = presenter?.trimmingCharacters(in: .whitespacesAndNewlines)
    let trimmedDate = publishedDate?.trimmingCharacters(in: .whitespacesAndNewlines)
    let trimmedNotes = showNotes?.trimmingCharacters(in: .whitespacesAndNewlines)
    audioStageMetadata = AudioStageMetadata(
      artworkURL: artworkURL,
      title: title,
      presenter: (trimmedPresenter?.isEmpty == false) ? trimmedPresenter : nil,
      publishedDate: (trimmedDate?.isEmpty == false) ? trimmedDate : nil,
      showNotes: (trimmedNotes?.isEmpty == false) ? trimmedNotes : nil,
      transcriptURL: transcriptURL
    )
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

    let loadPaths = validPaths.map { path -> String in
      proxiedDirectStreamPathIfNeeded(
        path,
        explicitProxy: proxy,
        userAgent: userAgent,
        referrer: referrer
      )
    }
    let loadFirst = loadPaths[0]

    mpv.setNetworkProxy(nil)
    mpv.setNetworkHeaders(referrer: referrer, userAgent: userAgent)
    mpv.setString("sid", "auto")
    pendingLocalBilingualAutoSub = bilingualSubtitlesEnabled

    let isExpectedAudio: Bool = {
      if let mt = mediaType?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        if mt == "video" { return false }
        if mt == "audio" { return true }
      }
      if let first = expanded.first {
        return DirectoryScanner.audioExtensions.contains(first.pathExtension.lowercased())
      }
      return false
    }()
    let wantsLocalTranscript = isExpectedAudio && (transcriptSession != nil) && (transcriptURL == nil)
    let wantsAPITranscript = isExpectedAudio && (transcriptMode == "api") && (transcriptURL == nil) && hasAnyTranscriptAPIKey
    let shouldWaitForTranscript = wantsLocalTranscript || wantsAPITranscript
    initialTranscriptWaitTask?.cancel()
    initialTranscriptWaitTask = nil
    isWaitingForInitialTranscript = shouldWaitForTranscript

    mpv.setFlag("pause", shouldWaitForTranscript)
    mpv.command(["loadfile", loadFirst, "replace"])
    if shouldWaitForTranscript {
      let waitTicket = ticket
      let timeoutNs: UInt64 = wantsAPITranscript ? 45_000_000_000 : 25_000_000_000
      initialTranscriptWaitTask = Task { @MainActor [weak self] in
        try? await Task.sleep(nanoseconds: timeoutNs)
        guard !Task.isCancelled,
              let self,
              self.openTicket == waitTicket,
              self.isWaitingForInitialTranscript else { return }
        self.isWaitingForInitialTranscript = false
        self.initialTranscriptWaitTask = nil
        self.mpv.setFlag("pause", false)
      }
    }
    for extra in loadPaths.dropFirst() {
      mpv.command(["loadfile", extra, "append"])
    }
    if !subURLs.isEmpty {
      loadExternalSubtitles(subURLs)
    }
    showControlsTemporarily()

    let localAudioURL = expanded.first?.isFileURL == true ? expanded.first : nil
    activeTranscriptSession = transcriptSession
    activeTranscriptMode = transcriptMode
    activeStreamLoadPath = loadFirst
    loadAudioStageAssetsIfNeeded(ticket: ticket, localURL: localAudioURL)
    if let transcriptSession {
      startTranscriptSessionStream(transcriptSession, ticket: ticket)
    }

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
    if isWaitingForInitialTranscript {
      initialTranscriptWaitTask?.cancel()
      initialTranscriptWaitTask = nil
      isWaitingForInitialTranscript = false
    }
    isLoadingMedia = false
    mpv.command(["cycle", "pause"])
    showControlsTemporarily()
  }

  func openWebStage(
    url: URL,
    title: String? = nil,
    originPluginID: String? = nil,
    allowedHosts: [String]? = nil
  ) {
    guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else {
      showOSD(icon: "exclamationmark.triangle", text: "仅支持打开 HTTP/HTTPS 网页")
      return
    }
    let manifestHosts = originPluginID.flatMap { pluginManager.plugin(for: $0)?.manifest.webAllowedHosts } ?? []
    let explicit = WebHostPolicy.normalizePatterns(manifestHosts + (allowedHosts ?? []))
    if !explicit.isEmpty && !WebHostPolicy.isAllowed(url, patterns: explicit) {
      showOSD(icon: "hand.raised", text: "仅支持打开当前频道允许的网页")
      return
    }
    let effective = explicit.isEmpty ? WebHostPolicy.fallbackPatterns(for: url) : explicit

    if hasMedia {
      stopActivePlayback()
    }
    activePanel = .none
    pluginManager.closeChannelPanel()
    isPluginURLModalPresented = false
    clearWebHandoffState(clearSession: true, clearEvents: true)
    if let originPluginID {
      pluginManager.activeChannelPluginID = originPluginID
    }
    activeWebSession = PluginWebSession(
      initialURL: url,
      title: title,
      originPluginID: originPluginID,
      allowedHosts: effective
    )
  }

  func openWebHandoffVideo(
    urls: [URL],
    title: String?,
    referrer: String?,
    userAgent: String?,
    subtitleURLs: [URL] = [],
    isLikelyAd: Bool = false,
    posterURL: String? = nil
  ) {
    let validURLs = urls.filter { url in
      guard let scheme = url.scheme?.lowercased() else { return false }
      return scheme == "http" || scheme == "https"
    }
    guard let firstURL = validURLs.first, let session = activeWebSession else { return }

    webHandoffResolveTask?.cancel()
    webHandoffResolveTask = nil
    hlsSubtitleLoadTask?.cancel()
    hlsSubtitleLoadTask = nil

    let mainStreamURL = (validURLs.count >= 2 ? validURLs[1] : firstURL).absoluteString
    activeWebHandoffMainStreamURL = mainStreamURL
    activeWebHandoffAudioURL = nil
    activeWebHandoffPageURL = referrer
    activeWebHandoffPosterURL = posterURL
    activeWebHandoffIsFavorited = isURLInPluginFavorites(
      pluginID: session.originPluginID,
      pageURL: referrer,
      streamURL: mainStreamURL
    )

    if validURLs.count >= 2 {
      let extraURLs = Array(validURLs.dropFirst())
      activeWebHandoffURL = firstURL.absoluteString
      activeWebHandoffIsLikelyAd = isLikelyAd
      activeWebHandoffAppendedCompanion = true
      activeWebHandoffRemainingItems = validURLs.count
      openWebHandoffPlayback(
        mediaURL: firstURL,
        subtitleURLs: subtitleURLs,
        title: title,
        session: session,
        referrer: referrer,
        userAgent: userAgent
      )
      let ticket = openTicket
      webHandoffResolveTask = Task { @MainActor [weak self] in
        for extra in extraURLs {
          guard !Task.isCancelled, let self else { return }
          await self.resolveAndAppendWebHandoffStream(
            url: extra,
            referrer: referrer,
            userAgent: userAgent,
            ticket: ticket
          )
        }
      }
      return
    }

    if HLSStreamResolver.isHLSURL(firstURL) {
      openTicket += 1
      let expectedTicket = openTicket
      activePanel = .none
      activeWebHandoffURL = firstURL.absoluteString
      activeWebHandoffIsLikelyAd = isLikelyAd
      activeWebHandoffAppendedCompanion = false
      activeWebHandoffRemainingItems = 1
      let trimmedTitle = title?.trimmingCharacters(in: .whitespacesAndNewlines)
      self.title = (trimmedTitle?.isEmpty == false) ? trimmedTitle! : (firstURL.host ?? firstURL.absoluteString)
      hasMedia = true
      isLoadingMedia = true
      isPaused = false
      webHandoffResolveTask = Task { @MainActor [weak self] in
        let resolved = await HLSStreamResolver.resolveStream(
          url: firstURL,
          referrer: referrer,
          userAgent: userAgent
        )
        guard !Task.isCancelled,
              let self,
              self.openTicket == expectedTicket,
              self.activeWebSession != nil else {
          return
        }
        self.activeWebHandoffAudioURL = resolved.audioRenditionURL?.absoluteString
        self.openWebHandoffPlayback(
          mediaURL: resolved.playbackURL,
          subtitleURLs: subtitleURLs,
          title: title,
          session: session,
          referrer: referrer,
          userAgent: userAgent
        )
        if !resolved.subtitleTracks.isEmpty {
          let newTicket = self.openTicket
          let expectedPath = LocalMediaProxyServer.shared.originalURL(for: resolved.playbackURL.absoluteString)
            ?? firstURL.absoluteString
          self.loadHLSSubtitleTracksAsync(
            resolved.subtitleTracks,
            referrer: referrer,
            userAgent: userAgent,
            expectedPath: expectedPath,
            ticket: newTicket
          )
        }
      }
      return
    }

    activeWebHandoffURL = firstURL.absoluteString
    activeWebHandoffIsLikelyAd = isLikelyAd
    activeWebHandoffAppendedCompanion = false
    activeWebHandoffRemainingItems = 1
    openWebHandoffPlayback(
      mediaURL: firstURL,
      subtitleURLs: subtitleURLs,
      title: title,
      session: session,
      referrer: referrer,
      userAgent: userAgent
    )
  }

  func loadHLSSubtitleTracksAsync(
    _ tracks: [(lang: String, title: String, playlistURL: URL)],
    referrer: String?,
    userAgent: String?,
    expectedPath: String,
    ticket: Int
  ) {
    hlsSubtitleLoadTask?.cancel()
    hlsSubtitleLoadTask = Task { @MainActor [weak self] in
      for track in tracks {
        guard !Task.isCancelled else { return }
        guard let vttURL = await HLSStreamResolver.fetchHLSSubtitleVTT(
          playlistURL: track.playlistURL,
          referrer: referrer,
          userAgent: userAgent
        ) else {
          continue
        }
        guard !Task.isCancelled, let self, self.openTicket == ticket, self.hasMedia else {
          return
        }
        self.mpv.addExternalSubtitle(
          path: vttURL.path,
          title: track.title,
          lang: track.lang,
          expectedCurrentPath: expectedPath
        )
      }
    }
  }

  func isURLInPluginFavorites(pluginID: String?, pageURL: String?, streamURL: String?) -> Bool {
    guard let pluginID else { return false }
    let favorites = pluginManager.feedState(for: pluginID, filterID: "favorites").videos
    let normPage = pageURL?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    let normStream = streamURL?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    return favorites.contains { item in
      let itemURL = item.canonicalURL.trimmingCharacters(in: .whitespacesAndNewlines)
      if !normPage.isEmpty && itemURL == normPage { return true }
      if !normStream.isEmpty && itemURL == normStream { return true }
      return false
    }
  }

  func appendWebHandoffCompanionIfNeeded(
    url: URL,
    referrer: String? = nil,
    userAgent: String? = nil
  ) {
    guard activeWebSession != nil,
          hasMedia,
          activeWebHandoffIsLikelyAd,
          !activeWebHandoffAppendedCompanion,
          let scheme = url.scheme?.lowercased(),
          scheme == "http" || scheme == "https",
          url.absoluteString != activeWebHandoffURL else {
      return
    }
    activeWebHandoffAppendedCompanion = true
    activeWebHandoffRemainingItems += 1
    activeWebHandoffMainStreamURL = url.absoluteString
    let ticket = openTicket
    Task { @MainActor [weak self] in
      guard let self else { return }
      await self.resolveAndAppendWebHandoffStream(
        url: url,
        referrer: referrer,
        userAgent: userAgent,
        ticket: ticket
      )
    }
  }

  func handleWebHandoffLoadFailureIfNeeded() -> Bool {
    guard activeWebSession != nil,
          let failedURL = activeWebHandoffURL else {
      return false
    }
    if activeWebHandoffRemainingItems > 1 {
      activeWebHandoffRemainingItems -= 1
      return true
    }
    guard !hasLoadedTrackList else {
      return false
    }
    clearWebHandoffState(clearSession: false)
    stopActivePlayback(saveHistory: false)
    webHandoffFallbackEvent = (UUID(), failedURL)
    showOSD(icon: "safari", text: "已切换回网页播放")
    return true
  }

  func closeWebStage() {
    if let originID = activeWebSession?.originPluginID {
      pluginManager.activeChannelPluginID = originID
    }
    clearWebHandoffState(clearSession: true, clearEvents: true)
  }

  func stopPlaybackAndReturn() {
    if activeWebSession != nil {
      if hasMedia {
        clearWebHandoffState(clearSession: false)
        stopActivePlayback()
        webStageReturnToListEvent = UUID()
      } else {
        closeWebStage()
      }
      return
    }
    webHandoffResolveTask?.cancel()
    webHandoffResolveTask = nil
    let originID = playbackOriginPluginID
    stopActivePlayback()
    pluginManager.activeChannelPluginID = originID
  }

  func leaveChannelToHome() {
    clearWebHandoffState(clearSession: true, clearEvents: true)
    if hasMedia {
      stopActivePlayback()
    }
    pluginManager.returnHome()
  }

  private func clearWebHandoffState(clearSession: Bool, clearEvents: Bool = false) {
    webHandoffResolveTask?.cancel()
    webHandoffResolveTask = nil
    hlsSubtitleLoadTask?.cancel()
    hlsSubtitleLoadTask = nil
    activeWebHandoffURL = nil
    activeWebHandoffIsLikelyAd = false
    activeWebHandoffAppendedCompanion = false
    activeWebHandoffRemainingItems = 0
    if clearSession {
      activeWebSession = nil
      activeWebHandoffMainStreamURL = nil
      activeWebHandoffAudioURL = nil
      activeWebHandoffPageURL = nil
      activeWebHandoffPosterURL = nil
      activeWebHandoffIsFavorited = false
    }
    if clearEvents {
      webHandoffFallbackEvent = nil
      webStageReturnToListEvent = nil
    }
  }

  private func stopActivePlayback(saveHistory: Bool = true) {
    hideTimer?.invalidate()
    hideTimer = nil
    if saveHistory {
      persistWatchLaterIfNeeded()
      recordCurrentFileInHistory(forceSave: true)
    }
    mpv.command(["stop"])
    resetPlaybackState()
  }

  private func openWebHandoffPlayback(
    mediaURL: URL,
    subtitleURLs: [URL],
    title: String?,
    session: PluginWebSession,
    referrer: String?,
    userAgent: String?
  ) {
    open(
      [mediaURL] + subtitleURLs,
      preferredTitle: title,
      originPluginID: session.originPluginID,
      referrer: referrer,
      userAgent: userAgent,
      mediaType: "video",
      preserveWebSession: true
    )
  }

  private func resolveAndAppendWebHandoffStream(
    url: URL,
    referrer: String?,
    userAgent: String?,
    ticket: Int
  ) async {
    let resolved = await HLSStreamResolver.resolveStream(
      url: url,
      referrer: referrer,
      userAgent: userAgent
    )
    guard !Task.isCancelled,
          openTicket == ticket,
          hasMedia else {
      return
    }
    if let audioURL = resolved.audioRenditionURL {
      activeWebHandoffAudioURL = audioURL.absoluteString
    }
    let appendPath = proxiedDirectStreamPathIfNeeded(
      resolved.playbackURL.absoluteString,
      explicitProxy: nil,
      userAgent: userAgent,
      referrer: referrer
    )
    mpv.command(["loadfile", appendPath, "append"])
    if !resolved.subtitleTracks.isEmpty {
      loadHLSSubtitleTracksAsync(
        resolved.subtitleTracks,
        referrer: referrer,
        userAgent: userAgent,
        expectedPath: url.absoluteString,
        ticket: ticket
      )
    }
  }

  private func resetPlaybackState() {
    openTicket += 1
    pluginPlayTicket += 1
    userDidSelectSubtitleModeForCurrentFile = false
    pendingLocalBilingualAutoSub = false
    thumbnailService.reset()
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
    resetAudioStageState()
    primarySubText = ""
    secondarySubText = ""
    videoQuickSubtitleMode = .off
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

  func seek(to target: Double, exact: Bool) {
    guard hasMedia else { return }
    let upper = duration > 0 ? duration : max(target, 0)
    let clamped = max(0, min(target, upper))
    position = clamped
    syncActiveTranscriptCue(at: clamped)
    if exact, let session = activeTranscriptSession {
      notifyTranscriptSessionFocus(session, currentSec: clamped)
    }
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
      Task { @MainActor [weak self] in
        self?.osdMessage = nil
      }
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
    resetAudioStageState()
    recordCurrentFileInHistory(forceSave: true)
    let shouldDelete = hasMedia && resumePlayback && isCurrentVideoFinished
    mpv.shutdown(deleteWatchLaterOnQuit: shouldDelete)
  }
}
