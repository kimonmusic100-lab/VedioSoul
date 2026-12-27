import AppKit
import Foundation
import UniformTypeIdentifiers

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
    if let queue = activePluginPlaybackQueue {
      let nextIndex = queue.currentIndex + 1 < queue.videos.count ? queue.currentIndex + 1 : 0
      playPluginVideo(queue.videos[nextIndex], from: queue.plugin)
      return
    }
    persistWatchLaterIfNeeded()
    recordCurrentFileInHistory(forceSave: true)
    mpv.command(["playlist-next", "weak"])
    showControlsTemporarily()
  }

  func playPrevious() {
    guard canPlayPrevious else { return }
    if let queue = activePluginPlaybackQueue {
      let prevIndex = queue.currentIndex > 0 ? queue.currentIndex - 1 : queue.videos.count - 1
      playPluginVideo(queue.videos[prevIndex], from: queue.plugin)
      return
    }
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
    let titleText = (target.title?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false)
      ? target.title
      : fallbackTitle

    if let rawWeb = target.webURL?.trimmingCharacters(in: .whitespacesAndNewlines),
       !rawWeb.isEmpty,
       let webURL = URL(string: rawWeb),
       let scheme = webURL.scheme?.lowercased(),
       scheme == "http" || scheme == "https" {
      openWebStage(
        url: webURL,
        title: titleText,
        originPluginID: originPluginID,
        allowedHosts: target.webAllowedHosts
      )
      return
    }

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
    let artworkURL = target.artworkURL
      .flatMap { URL(string: $0.trimmingCharacters(in: .whitespacesAndNewlines)) }
      ?? originVideo?.parsedHeroImageURL
    let showNotes = (target.showNotes?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false)
      ? target.showNotes
      : originVideo?.summary
    let transcriptURL = target.transcriptURL
      .flatMap { URL(string: $0.trimmingCharacters(in: .whitespacesAndNewlines)) }

    let openResolved: (URL) -> Void = { [weak self] resolvedURL in
      self?.open(
        [resolvedURL],
        preferredTitle: titleText,
        originPluginID: originPluginID,
        originVideo: originVideo,
        referrer: target.referrer,
        userAgent: target.userAgent,
        proxy: target.proxy,
        mediaType: target.mediaType,
        artworkURL: artworkURL,
        showNotes: showNotes,
        transcriptURL: transcriptURL,
        presenter: originVideo?.presenter,
        publishedDate: originVideo?.resolvedPublishedAt,
        transcriptSession: target.transcriptSession,
        transcriptMode: target.transcriptMode
      )
    }

    if HLSStreamResolver.isHLSURL(url), !url.isFileURL {
      openTicket += 1
      let expectedTicket = openTicket
      activePanel = .none
      let resolvedTitle = titleText ?? (url.host ?? url.absoluteString)
      self.title = resolvedTitle
      hasMedia = true
      isLoadingMedia = true
      isPaused = false
      playbackOriginPluginID = originPluginID
      playbackOriginVideo = originVideo
      activeWebHandoffMainStreamURL = url.absoluteString
      activeWebHandoffPageURL = originVideo?.canonicalURL ?? target.referrer
      activeWebHandoffPosterURL = artworkURL?.absoluteString
      Task { @MainActor [weak self] in
        let resolved = await HLSStreamResolver.resolveStream(
          url: url,
          referrer: target.referrer,
          userAgent: target.userAgent
        )
        guard !Task.isCancelled, let self, self.openTicket == expectedTicket else { return }
        self.activeWebHandoffAudioURL = resolved.audioRenditionURL?.absoluteString
        openResolved(resolved.playbackURL)
        if !resolved.subtitleTracks.isEmpty {
          let newTicket = self.openTicket
          let expectedPath = LocalMediaProxyServer.shared.originalURL(for: resolved.playbackURL.absoluteString)
            ?? url.absoluteString
          self.loadHLSSubtitleTracksAsync(
            resolved.subtitleTracks,
            referrer: target.referrer,
            userAgent: target.userAgent,
            expectedPath: expectedPath,
            ticket: newTicket
          )
        }
      }
      return
    }

    openResolved(url)
  }

  struct ActivePluginFavoriteState {
    let plugin: InstalledPlugin
    let video: PluginVideoItem
    let action: PluginAction
    let isFavorited: Bool
    let isRunning: Bool
  }

  var activePluginFavoriteState: ActivePluginFavoriteState? {
    guard let originID = playbackOriginPluginID,
          let originPlugin = pluginManager.plugin(for: originID),
          let originVideo = playbackOriginVideo else {
      return nil
    }
    let live = pluginManager.liveVideo(id: originVideo.id, pluginID: originID) ?? originVideo
    guard let starAction = pluginManager.effectiveItemActions(for: live, plugin: originPlugin)
      .first(where: { $0.icon == "star" || $0.icon == "star.fill" }) else {
      return nil
    }
    let isFavorited = starAction.icon == "star.fill"
    let isRunning = pluginManager.runningActionKey == "\(originID)::\(live.id)::\(starAction.id)"
    return ActivePluginFavoriteState(
      plugin: originPlugin,
      video: live,
      action: starAction,
      isFavorited: isFavorited,
      isRunning: isRunning
    )
  }

  var canFavoriteCurrentVideo: Bool {
    if activePluginFavoriteState != nil { return true }
    guard hasMedia, !isAudioOnlyMode,
          let originID = playbackOriginPluginID,
          let plugin = pluginManager.plugin(for: originID) else {
      return false
    }
    return plugin.manifest.webFavoriteActionID?.isEmpty == false
  }

  var isCurrentVideoFavorited: Bool {
    if let fav = activePluginFavoriteState {
      return fav.isFavorited
    }
    return activeWebHandoffIsFavorited
  }

  var isCurrentVideoFavoriteRunning: Bool {
    if let fav = activePluginFavoriteState {
      return fav.isRunning
    }
    return isWebFavoriteRunning
  }

  func toggleCurrentVideoFavorite() {
    if let fav = activePluginFavoriteState {
      runPluginAction(fav.action, plugin: fav.plugin, video: fav.video)
      return
    }
    guard !isWebFavoriteRunning,
          let originID = playbackOriginPluginID,
          let plugin = pluginManager.plugin(for: originID),
          let actionID = plugin.manifest.webFavoriteActionID,
          !actionID.isEmpty else {
      return
    }
    let rawStream = activeWebHandoffMainStreamURL
      ?? currentFilePath.flatMap { LocalMediaProxyServer.shared.originalURL(for: $0) ?? $0 }
      ?? ""
    let pageURL = activeWebHandoffPageURL ?? rawStream
    guard !pageURL.isEmpty || !rawStream.isEmpty else { return }

    var params: [String: Any] = [
      "url": pageURL,
      "streamURL": rawStream,
      "title": title,
      "duration": Int(duration.rounded()),
    ]
    if let poster = activeWebHandoffPosterURL, !poster.isEmpty {
      params["thumbnailURL"] = poster
    }

    isWebFavoriteRunning = true
    Task { @MainActor [weak self] in
      defer { self?.isWebFavoriteRunning = false }
      guard let self else { return }
      do {
        let result = try await self.pluginManager.runAction(
          actionID: actionID,
          plugin: plugin,
          video: nil,
          params: params
        )
        if let favorited = result.isFavorited {
          self.activeWebHandoffIsFavorited = favorited
        } else {
          self.activeWebHandoffIsFavorited.toggle()
        }
        let icon = self.activeWebHandoffIsFavorited ? "star.fill" : "star"
        let msg = result.message?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.showOSD(icon: icon, text: (msg?.isEmpty == false) ? msg! : (self.activeWebHandoffIsFavorited ? "已收藏" : "已取消收藏"))
        if result.refreshFeed == true {
          self.pluginManager.refresh(pluginID: plugin.id)
        }
      } catch {
        self.showOSD(icon: "exclamationmark.triangle", text: error.localizedDescription)
      }
    }
  }

  func runPluginAuxiliaryAction(actionID: String, plugin: InstalledPlugin) {
    let trimmed = actionID.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return }
    let auxAction = PluginAction(id: trimmed, title: "")
    runPluginAction(auxAction, plugin: plugin, skipConfirmation: true)
  }

  func runPluginAction(
    _ action: PluginAction,
    plugin: InstalledPlugin,
    video: PluginVideoItem? = nil,
    params: [String: Any]? = nil,
    skipConfirmation: Bool = false
  ) {
    if !skipConfirmation && params == nil, let picker = action.filePicker {
      let panel = NSOpenPanel()
      panel.allowsMultipleSelection = picker.allowMultiple ?? true
      panel.canChooseFiles = true
      panel.canChooseDirectories = picker.canChooseDirectories ?? true
      if let title = picker.title, !title.isEmpty { panel.message = title }
      if let prompt = picker.prompt, !prompt.isEmpty { panel.prompt = prompt }
      if let exts = picker.allowedExtensions, !exts.isEmpty {
        let types = exts.compactMap { UTType(filenameExtension: $0) }
        if !types.isEmpty { panel.allowedContentTypes = types }
      }
      guard panel.runModal() == .OK else { return }
      let paths = panel.urls.map(\.path)
      guard !paths.isEmpty else { return }
      let key = picker.paramKey ?? "paths"
      runPluginAction(action, plugin: plugin, video: video, params: [key: paths], skipConfirmation: true)
      return
    }
    if !skipConfirmation && params == nil, let inputPrompt = action.inputPrompt {
      pluginManager.pendingActionInput = PendingPluginActionInput(
        plugin: plugin,
        action: action,
        video: video,
        prompt: inputPrompt
      )
      return
    }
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
          if exists && isDir.boolValue && !NSWorkspace.shared.isFilePackage(atPath: revealPath) {
            NSWorkspace.shared.open(targetURL)
          } else if exists {
            NSWorkspace.shared.activateFileViewerSelecting([targetURL])
          }
        }
        var osdIcon = action.icon ?? "checkmark.circle"
        if let targetVideo = video,
           let currentIcon = action.icon,
           currentIcon == "star" || currentIcon == "star.fill" {
          let nextIsFav = (currentIcon == "star")
          let nextIcon = nextIsFav ? "star.fill" : "star"
          let nextTitle = nextIsFav ? "取消收藏" : "收藏"
          osdIcon = nextIcon
          self.pluginManager.syncItemActionToggleLocally(
            pluginID: plugin.id,
            videoID: targetVideo.id,
            actionID: action.id,
            oldIcon: currentIcon,
            newIcon: nextIcon,
            newTitle: nextTitle
          )
          if self.playbackOriginPluginID == plugin.id,
             let origin = self.playbackOriginVideo,
             origin.id == targetVideo.id {
            let baseActions = origin.itemActions ?? targetVideo.itemActions ?? []
            let updatedActions = baseActions.map { act -> PluginAction in
              guard act.id == action.id else { return act }
              return act.replacing(title: nextTitle, icon: nextIcon)
            }
            self.playbackOriginVideo = origin.replacingItemActions(updatedActions)
          }
        }
        if let message = result.message?.trimmingCharacters(in: .whitespacesAndNewlines),
           !message.isEmpty {
          self.showOSD(icon: osdIcon, text: message)
        }
        if result.clearLocalHistory == true {
          self.pluginManager.clearPluginHistory(for: plugin.id)
        }
        let hasWebDestination: Bool = {
          guard let rawWeb = result.webURL?.trimmingCharacters(in: .whitespacesAndNewlines),
                !rawWeb.isEmpty,
                let webURL = URL(string: rawWeb),
                let scheme = webURL.scheme?.lowercased() else {
            return false
          }
          return scheme == "http" || scheme == "https"
        }()

        if result.refreshFeed == true {
          if self.activeWebSession != nil && !hasWebDestination {
            self.closeWebStage()
          }
          self.pluginManager.refresh(pluginID: plugin.id)
        }
        if let videoToPlay = result.playVideo {
          if let stageID = self.pluginManager.stageFilterID(for: plugin) {
            self.pluginManager.selectFilter(stageID, for: plugin.id)
          }
          self.pluginManager.isStageHistoryExpanded = false
          self.playPluginVideo(videoToPlay, from: plugin)
        }
        if hasWebDestination,
           let rawWeb = result.webURL?.trimmingCharacters(in: .whitespacesAndNewlines),
           let webURL = URL(string: rawWeb) {
          self.openWebStage(
            url: webURL,
            title: result.webTitle ?? video?.title,
            originPluginID: plugin.id,
            allowedHosts: result.webAllowedHosts
          )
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
        publishedAt: nil,
        summary: nil,
        context: nil,
        topics: nil,
        badge: nil,
        itemActions: nil
      )
    playPluginVideo(video, from: plugin)
  }

  func openOrPlayPluginItem(_ item: PluginVideoItem, from plugin: InstalledPlugin) {
    if let openID = item.openActionID?.trimmingCharacters(in: .whitespacesAndNewlines),
       !openID.isEmpty {
      let action = PluginAction(id: openID, title: item.title)
      runPluginAction(action, plugin: plugin, video: item, skipConfirmation: true)
      return
    }
    playPluginVideo(item, from: plugin)
  }

  func embeddedStageControls(for plugin: InstalledPlugin) -> EmbeddedStageControls? {
    guard hasMedia,
          let originID = playbackOriginPluginID,
          originID == plugin.id,
          let originVideo = playbackOriginVideo else {
      return nil
    }
    let live = pluginManager.liveVideo(id: originVideo.id, pluginID: originID) ?? originVideo
    let primary = pluginManager.effectiveItemActions(for: live, plugin: plugin)
      .first { $0.destructive != true }
    let isRunning = primary.map {
      pluginManager.runningActionKey == "\(originID)::\(live.id)::\($0.id)"
    } ?? false
    return EmbeddedStageControls(
      plugin: plugin,
      video: live,
      primaryAction: primary,
      badge: live.badge,
      isActionRunning: isRunning
    )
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

  @discardableResult
  func presentImportPluginPanel() -> Result<InstalledPlugin, Error>? {
    let panel = NSOpenPanel()
    panel.allowsMultipleSelection = false
    panel.canChooseDirectories = true
    panel.canChooseFiles = true
    panel.allowedContentTypes = [.zip]
    panel.message = "选择插件 .zip 压缩包或插件文件夹"
    guard panel.runModal() == .OK, let sourceURL = panel.url else { return nil }
    do {
      let installed = try pluginManager.importPlugin(from: sourceURL)
      showOSD(icon: "checkmark.circle.fill", text: "已导入：\(installed.manifest.name)")
      if installed.manifest.installSetup?.options.isEmpty == false {
        activePanel = .none
        pendingPluginInstallSetup = installed
      }
      return .success(installed)
    } catch {
      showOSD(icon: "exclamationmark.triangle", text: error.localizedDescription)
      return .failure(error)
    }
  }
}
