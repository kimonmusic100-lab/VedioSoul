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
    originPluginID: String? = nil
  ) {
    let rawStream = target.streamURL?.trimmingCharacters(in: .whitespacesAndNewlines)
    let resolvedString = (rawStream?.isEmpty == false ? rawStream : nil) ?? fallbackURL
    guard let resolvedString, let url = URL(string: resolvedString) else {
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
      referrer: target.referrer,
      userAgent: target.userAgent,
      proxy: target.proxy
    )
  }

  func historyItem(for video: PluginVideoItem) -> HistoryItem? {
    history.first { $0.path == video.canonicalURL }
  }

  func playPluginVideo(_ video: PluginVideoItem, from plugin: InstalledPlugin) {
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
          originPluginID: plugin.id
        )
      } catch {
        guard self.pluginPlayTicket == ticket else { return }
        self.pluginManager.resolvingVideoID = nil
        if let fallbackURL = URL(string: video.canonicalURL) {
          self.open(
            [fallbackURL],
            preferredTitle: video.title,
            originPluginID: plugin.id
          )
        } else {
          self.showOSD(icon: "exclamationmark.triangle", text: error.localizedDescription)
        }
      }
    }
  }
}
