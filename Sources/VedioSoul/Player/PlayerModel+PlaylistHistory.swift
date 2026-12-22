import AppKit
import Foundation

extension PlayerModel {
  // MARK: - Playlist

  func appendToPlaylist(_ urls: [URL]) {
    let expanded = DirectoryScanner.expandURLs(urls)
    let validPaths = expanded.map { $0.isFileURL ? $0.path : $0.absoluteString }.filter { !$0.isEmpty }
    guard !validPaths.isEmpty else { return }

    if !hasMedia {
      open(expanded)
      return
    }
    openTicket += 1
    for path in validPaths {
      mpv.command(["loadfile", path, "append"])
    }
    showControlsTemporarily()
  }

  func playItem(at index: Int) {
    guard index >= 0 && index < playlist.count else { return }
    persistWatchLaterIfNeeded()
    recordCurrentFileInHistory(forceSave: true)
    mpv.setInt("playlist-pos", Int64(index))
    isPaused = false
    mpv.setFlag("pause", false)
    showControlsTemporarily()
  }

  func playNext() {
    guard canPlayNext else { return }
    persistWatchLaterIfNeeded()
    recordCurrentFileInHistory(forceSave: true)
    mpv.command(["playlist-next", "weak"])
    showControlsTemporarily()
  }

  func playPrevious() {
    guard canPlayPrevious else { return }
    persistWatchLaterIfNeeded()
    recordCurrentFileInHistory(forceSave: true)
    mpv.command(["playlist-prev", "weak"])
    showControlsTemporarily()
  }

  func removePlaylistItem(at index: Int) {
    guard index >= 0 && index < playlist.count else { return }
    mpv.command(["playlist-remove", "\(index)"])
  }

  func movePlaylistItems(fromOffsets source: IndexSet, toOffset destination: Int) {
    var oldIndexOffset = 0
    var newIndexOffset = 0
    for oldIndex in source {
      if oldIndex < destination {
        mpv.command(["playlist-move", "\(oldIndex + oldIndexOffset)", "\(destination)"])
        oldIndexOffset -= 1
      } else {
        mpv.command(["playlist-move", "\(oldIndex)", "\(destination + newIndexOffset)"])
        newIndexOffset += 1
      }
    }
  }

  func clearPlaylist() {
    mpv.command(["playlist-clear"])
  }

  func shufflePlaylist() {
    mpv.command(["playlist-shuffle"])
  }

  func cycleLoopMode() {
    let next = loopMode.next
    loopMode = next
    loopFileRaw = next == .file ? "inf" : "no"
    loopPlaylistRaw = next == .playlist ? "inf" : "no"
    mpv.setString("loop-file", loopFileRaw)
    mpv.setString("loop-playlist", loopPlaylistRaw)
    showControlsTemporarily()
  }

  // MARK: - Chapters

  var chapterMarkerFractions: [Double] {
    guard duration > 0 else { return [] }
    return chapters
      .map { $0.time / duration }
      .filter { $0 > 0.005 && $0 < 0.995 }
  }

  func chapterTitle(at seconds: Double) -> String? {
    chapters.last(where: { $0.time <= seconds + 0.5 })?.title
  }

  func selectChapter(at index: Int) {
    guard index >= 0 && index < chapters.count else { return }
    mpv.setInt("chapter", Int64(index))
    showOSD(icon: "book", text: chapters[index].title)
    showControlsTemporarily()
  }

  func nextChapter() {
    guard !chapters.isEmpty else { return }
    let nextIdx = min(max(currentChapterIndex + 1, 0), chapters.count - 1)
    mpv.command(["add", "chapter", "1"])
    showOSD(icon: "book", text: chapters[nextIdx].title)
    showControlsTemporarily()
  }

  func previousChapter() {
    guard !chapters.isEmpty else { return }
    let prevIdx = max(currentChapterIndex - 1, 0)
    mpv.command(["add", "chapter", "-1"])
    showOSD(icon: "book", text: chapters[prevIdx].title)
    showControlsTemporarily()
  }

  // MARK: - History & Watch Later

  func playHistoryItem(_ item: HistoryItem, fromBeginning: Bool = false) {
    guard item.fileExists else { return }
    guard let url = item.isStreamPath
      ? URL(string: item.path)
      : URL(fileURLWithPath: item.path) else {
      return
    }
    if fromBeginning {
      mpv.deleteWatchLater(for: item.path)
    }
    let trimmedTitle = item.title.trimmingCharacters(in: .whitespacesAndNewlines)
    let preferredTitle = trimmedTitle.isEmpty ? nil : trimmedTitle
    let originID = pluginManager.activeChannelPluginID

    open(
      [url],
      savePreviousWatchLater: !fromBeginning,
      preferredTitle: preferredTitle,
      originPluginID: originID
    )
  }

  func removeHistoryItem(_ item: HistoryItem) {
    history.removeAll { $0.path == item.path }
    HistoryStore.save(history)
    mpv.deleteWatchLater(for: item.path)
  }

  func clearHistory() {
    history.removeAll()
    HistoryStore.save(history)
    HistoryStore.clearWatchLaterDirectory()
  }

  func revealInFinder(_ item: HistoryItem) {
    guard !item.isStreamPath, item.fileExists else { return }
    NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: item.path)])
  }

  var isCurrentVideoFinished: Bool {
    duration > 15 && (position >= duration - 5 || (duration > 0 && position / duration >= 0.96))
  }

  func persistWatchLaterIfNeeded() {
    guard hasMedia, resumePlayback else { return }
    if isCurrentVideoFinished {
      mpv.deleteWatchLater()
    } else if position > 2 {
      mpv.saveWatchLater()
    }
  }

  func recordCurrentFileInHistory(forceSave: Bool) {
    if let pluginID = playbackOriginPluginID, let originVideo = playbackOriginVideo {
      pluginManager.recordPluginPlayback(
        pluginID: pluginID,
        video: originVideo,
        position: position,
        duration: duration,
        forceSave: forceSave
      )
      return
    }
    guard let rawPath = currentFilePath, !rawPath.isEmpty else { return }
    let normalized = rawPath.contains("://")
      ? rawPath
      : URL(fileURLWithPath: rawPath).standardizedFileURL.path

    let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
    let resolvedTitle = trimmedTitle.isEmpty
      ? URL(fileURLWithPath: normalized).lastPathComponent
      : trimmedTitle

    let now = Date()
    if let idx = history.firstIndex(where: { $0.path == normalized }) {
      var item = history.remove(at: idx)
      item.title = resolvedTitle
      item.lastPosition = position
      if duration > 0 {
        item.duration = duration
      }
      item.lastPlayedAt = now
      history.insert(item, at: 0)
    } else {
      let item = HistoryItem(
        path: normalized,
        title: resolvedTitle,
        lastPosition: position,
        duration: duration,
        lastPlayedAt: now
      )
      history.insert(item, at: 0)
      if history.count > HistoryStore.maxItems {
        history.removeLast(history.count - HistoryStore.maxItems)
      }
    }

    let uptime = ProcessInfo.processInfo.systemUptime
    if forceSave || uptime - lastHistoryDiskSaveTime >= 5.0 {
      lastHistoryDiskSaveTime = uptime
      HistoryStore.save(history)
    }
  }

  // MARK: - Plugins

  func presentPluginURLOpener() {
    guard pluginManager.hasEnabledURLOpener else { return }
    activePanel = .none
    isPluginURLModalPresented = true
    controlsVisible = true
  }

  func openPluginResolved(
    _ target: PluginResolvedPlayback,
    fallbackURL: String? = nil,
    fallbackTitle: String? = nil,
    originPluginID: String? = nil,
    originVideo: PluginVideoItem? = nil
  ) {
    let url: URL?
    if let localPath = target.localPath?.trimmingCharacters(in: .whitespacesAndNewlines),
       !localPath.isEmpty {
      url = URL(fileURLWithPath: localPath)
    } else {
      let rawStream = target.streamURL?.trimmingCharacters(in: .whitespacesAndNewlines)
      let resolvedString = (rawStream?.isEmpty == false ? rawStream : nil) ?? fallbackURL
      if let resolvedString {
        url = resolvedString.hasPrefix("/")
          ? URL(fileURLWithPath: resolvedString)
          : URL(string: resolvedString)
      } else {
        url = nil
      }
    }
    guard let url else {
      showOSD(icon: "exclamationmark.triangle", text: "插件未返回有效的播放地址")
      return
    }
    let titleText = (target.title?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false)
      ? target.title
      : fallbackTitle
    open(
      [url],
      preferredTitle: titleText,
      originPluginID: originPluginID,
      originVideo: originVideo,
      referrer: target.referrer,
      userAgent: target.userAgent,
      proxy: target.proxy
    )
  }

  func runPluginAction(
    _ action: PluginAction,
    plugin: InstalledPlugin,
    video: PluginVideoItem? = nil,
    params: [String: Any]? = nil,
    skipConfirmation: Bool = false
  ) {
    if !skipConfirmation, let confirmation = action.confirmation {
      pluginManager.pendingActionConfirmation = PendingPluginActionConfirmation(
        plugin: plugin,
        action: action,
        video: video,
        confirmation: confirmation
      )
      return
    }

    let actionKey = "\(plugin.id)::\(video?.id ?? "channel")::\(action.id)"
    guard pluginManager.runningActionKey == nil else { return }
    pluginManager.runningActionKey = actionKey

    Task { @MainActor [weak self] in
      defer { self?.pluginManager.runningActionKey = nil }
      guard let self else { return }
      do {
        let result = try await self.pluginManager.runAction(
          actionID: action.id,
          plugin: plugin,
          video: video,
          params: params
        )
        if let revealPath = result.revealPath?.trimmingCharacters(in: .whitespacesAndNewlines),
           !revealPath.isEmpty {
          var isDir: ObjCBool = false
          let exists = FileManager.default.fileExists(atPath: revealPath, isDirectory: &isDir)
          let targetURL = URL(fileURLWithPath: revealPath)
          if exists && isDir.boolValue {
            NSWorkspace.shared.open(targetURL)
          } else if exists {
            NSWorkspace.shared.activateFileViewerSelecting([targetURL])
          }
        }
        if let message = result.message?.trimmingCharacters(in: .whitespacesAndNewlines),
           !message.isEmpty {
          self.showOSD(icon: action.icon ?? "checkmark.circle", text: message)
        }
        if result.clearLocalHistory == true {
          self.pluginManager.clearPluginHistory(for: plugin.id)
        }
        if result.refreshFeed == true {
          self.pluginManager.refresh(pluginID: plugin.id)
        }
        if let videoToPlay = result.playVideo {
          if let stageID = self.pluginManager.stageFilterID(for: plugin) {
            self.pluginManager.selectFilter(stageID, for: plugin.id)
          }
          self.pluginManager.isStageHistoryExpanded = false
          self.playPluginVideo(videoToPlay, from: plugin)
        }
      } catch {
        self.showOSD(icon: "exclamationmark.triangle", text: error.localizedDescription)
      }
    }
  }

  func runPluginActionID(
    _ actionID: String,
    plugin: InstalledPlugin,
    params: [String: Any]? = nil,
    icon: String? = nil
  ) {
    let action = PluginAction(
      id: actionID,
      title: "",
      icon: icon,
      destructive: false,
      confirmation: nil
    )
    runPluginAction(action, plugin: plugin, video: nil, params: params, skipConfirmation: true)
  }

  func pickDirectoryAndRunPluginAction(actionID: String, plugin: InstalledPlugin) {
    let panel = NSOpenPanel()
    panel.allowsMultipleSelection = false
    panel.canChooseDirectories = true
    panel.canChooseFiles = false
    panel.canCreateDirectories = true
    panel.prompt = "选择"
    if panel.runModal() == .OK, let url = panel.url {
      runPluginActionID(actionID, plugin: plugin, params: ["path": url.path], icon: "folder")
    }
  }

  func playPluginHistoryItem(_ item: PluginHistoryItem, from plugin: InstalledPlugin) {
    let video = pluginManager.feedState(for: plugin.id).videos.first(where: { $0.id == item.videoID })
      ?? PluginVideoItem(
        id: item.videoID,
        title: item.title,
        presenter: item.presenter,
        duration: item.duration > 0 ? item.duration : nil,
        thumbnailURL: item.thumbnailURL,
        heroImageURL: item.thumbnailURL,
        canonicalURL: item.canonicalURL,
        summary: nil,
        context: nil,
        topics: nil,
        badge: nil,
        itemActions: nil
      )
    playPluginVideo(video, from: plugin)
  }

  func playPluginVideo(_ video: PluginVideoItem, from plugin: InstalledPlugin) {
    pluginManager.closeChannelPanel()
    if plugin.manifest.usesEmbeddedPlayer {
      if let stageID = pluginManager.stageFilterID(for: plugin) {
        pluginManager.selectFilter(stageID, for: plugin.id)
      }
      pluginManager.isStageHistoryExpanded = false
    }
    pluginPlayTicket += 1
    let ticket = pluginPlayTicket
    pluginManager.resolvingVideoID = video.id
    showOSD(icon: "play.tv", text: "正在通过 \(plugin.manifest.name) 解析…")

    Task { @MainActor [weak self] in
      guard let self else { return }
      do {
        let resolved = try await self.pluginManager.resolvePlayback(for: video, plugin: plugin)
        guard self.pluginPlayTicket == ticket else { return }
        self.pluginManager.resolvingVideoID = nil
        self.openPluginResolved(
          resolved,
          fallbackURL: video.canonicalURL,
          fallbackTitle: video.title,
          originPluginID: plugin.id,
          originVideo: video
        )
      } catch {
        guard self.pluginPlayTicket == ticket else { return }
        self.pluginManager.resolvingVideoID = nil
        if let fallbackURL = URL(string: video.canonicalURL) {
          self.open(
            [fallbackURL],
            preferredTitle: video.title,
            originPluginID: plugin.id,
            originVideo: video
          )
        } else {
          self.showOSD(icon: "exclamationmark.triangle", text: error.localizedDescription)
        }
      }
    }
  }
}
