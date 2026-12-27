import AppKit
import Foundation
import Observation

enum ChannelSidePanel: Equatable {
  case none
  case history
  case settings
}

struct PendingPluginActionConfirmation: Identifiable, Equatable {
  let id = UUID()
  let plugin: InstalledPlugin
  let action: PluginAction
  let video: PluginVideoItem?
  let confirmation: PluginActionConfirmation
}

struct PendingPluginActionInput: Identifiable, Equatable {
  let id = UUID()
  let plugin: InstalledPlugin
  let action: PluginAction
  let video: PluginVideoItem?
  let prompt: PluginActionInputPrompt
}

@MainActor
@Observable
final class PluginManager {
  struct FeedState: Equatable {
    var videos: [PluginVideoItem] = []
    var nextCursor: String? = nil
    var hasNextPage: Bool = false
    var totalCount: Int? = nil
    var statusText: String? = nil
    var statusActive: Bool? = nil
    var statusAction: PluginAction? = nil
    var channelActions: [PluginAction]? = nil
    var folderAction: PluginAction? = nil
    var refreshAction: PluginAction? = nil
    var clearAction: PluginAction? = nil
    var settings: [PluginSettingField] = []
    var settingsActions: [PluginAction] = []
    var pollInterval: Double? = nil
    var header: PluginFeedHeader? = nil
    var hideHero: Bool = false
    var layoutOverride: PluginFeedLayout? = nil
    var isLoading: Bool = false
    var isLoadingMore: Bool = false
    var errorMessage: String? = nil
    var loadedAt: Date? = nil
  }

  private static let disabledKey = "disabledPluginIDs"
  private static let layoutOverridesKey = "pluginLayoutOverrides"
  private static let maxPluginHistoryItems = 200

  var plugins: [InstalledPlugin] = []
  var activeChannelPluginID: String? = nil
  var activeChannelPanel: ChannelSidePanel = .none
  var isHomePluginsExpanded: Bool = false
  var isStageHistoryExpanded: Bool = false
  var pendingActionConfirmation: PendingPluginActionConfirmation? = nil
  var pendingActionInput: PendingPluginActionInput? = nil
  var selectedHomePluginID: String? = nil
  var selectedFilterByPlugin: [String: String] = [:]
  var searchQueryByPlugin: [String: String] = [:]
  var layoutOverrides: [String: PluginFeedLayout] = [:]
  var pluginHistories: [String: [PluginHistoryItem]] = [:]
  var resolvingVideoID: String? = nil
  var runningActionKey: String? = nil

  private var feeds: [String: FeedState] = [:]
  private var homePreviewFeeds: [String: [PluginVideoItem]] = [:]
  private var loadGeneration: [String: Int] = [:]
  private var lastPluginHistorySaveTime: [String: TimeInterval] = [:]
  private var disabledIDs: Set<String>

  nonisolated static var pluginsDirectory: URL {
    let dir = HistoryStore.appSupportDir.appendingPathComponent("Plugins", isDirectory: true)
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return dir
  }

  nonisolated static func isValidPluginID(_ rawID: String) -> Bool {
    let id = rawID.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !id.isEmpty, id.count <= 128, id != ".", id != "..", !id.contains("..") else {
      return false
    }
    return id.range(of: #"^[A-Za-z0-9][A-Za-z0-9._-]*$"#, options: .regularExpression) != nil
  }

  nonisolated static func pluginDataDirectory(for pluginID: String) -> URL {
    let safe = isValidPluginID(pluginID) ? pluginID : "invalid_plugin"
    let base = HistoryStore.appSupportDir.appendingPathComponent("PluginData", isDirectory: true)
    let dir = base.appendingPathComponent(safe, isDirectory: true)
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return dir
  }

  nonisolated private static func validateNoEscapingSymlinks(in rootURL: URL) -> Bool {
    let fm = FileManager.default
    let resolvedRoot = rootURL.resolvingSymlinksInPath().standardizedFileURL.path
    let rootPrefix = resolvedRoot.hasSuffix("/") ? resolvedRoot : resolvedRoot + "/"
    guard let enumerator = fm.enumerator(
      at: rootURL,
      includingPropertiesForKeys: [.isSymbolicLinkKey],
      options: []
    ) else {
      return true
    }
    for case let itemURL as URL in enumerator {
      let isSymlink = (try? itemURL.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) ?? false
      if isSymlink {
        let resolvedTarget = itemURL.resolvingSymlinksInPath().standardizedFileURL.path
        if resolvedTarget != resolvedRoot && !resolvedTarget.hasPrefix(rootPrefix) {
          return false
        }
      }
    }
    return true
  }

  init() {
    let saved = UserDefaults.standard.stringArray(forKey: Self.disabledKey) ?? []
    self.disabledIDs = Set(saved)
    if let rawLayouts = UserDefaults.standard.dictionary(forKey: Self.layoutOverridesKey) as? [String: String] {
      var parsed: [String: PluginFeedLayout] = [:]
      for (key, value) in rawLayouts {
        if let layout = PluginFeedLayout(rawValue: value) {
          parsed[key] = layout
        }
      }
      self.layoutOverrides = parsed
    }
    reload()
  }

  var enabledChannelPlugins: [InstalledPlugin] {
    plugins.filter { $0.isEnabled && $0.manifest.capabilities.contains(.channel) }
  }

  var enabledURLOpenerPlugins: [InstalledPlugin] {
    plugins.filter { $0.isEnabled && $0.manifest.capabilities.contains(.urlOpener) }
  }

  var hasEnabledURLOpener: Bool { !enabledURLOpenerPlugins.isEmpty }

  var activeChannelPlugin: InstalledPlugin? {
    guard let activeChannelPluginID else { return nil }
    return enabledChannelPlugins.first { $0.id == activeChannelPluginID }
  }

  func plugin(for id: String) -> InstalledPlugin? {
    plugins.first { $0.id == id }
  }

  func reload() {
    let fm = FileManager.default
    let root = Self.pluginsDirectory
    guard let dirs = try? fm.contentsOfDirectory(
      at: root,
      includingPropertiesForKeys: [.isDirectoryKey],
      options: [.skipsHiddenFiles]
    ) else {
      plugins = []
      return
    }

    var loaded: [InstalledPlugin] = []
    for dir in dirs {
      var isDir: ObjCBool = false
      guard fm.fileExists(atPath: dir.path, isDirectory: &isDir), isDir.boolValue else { continue }
      let manifestURL = dir.appendingPathComponent("manifest.json")
      guard let data = try? Data(contentsOf: manifestURL),
            let manifest = try? JSONDecoder().decode(PluginManifest.self, from: data),
            Self.isValidPluginID(manifest.id),
            !manifest.executable.isEmpty else {
        continue
      }
      let resolvedDir = dir.resolvingSymlinksInPath().standardizedFileURL
      let execURL = dir.appendingPathComponent(manifest.executable).resolvingSymlinksInPath().standardizedFileURL
      guard execURL.path.hasPrefix(resolvedDir.path + "/"),
            fm.fileExists(atPath: execURL.path) else {
        continue
      }
      loaded.append(
        InstalledPlugin(
          manifest: manifest,
          directoryURL: dir,
          executableURL: execURL,
          isEnabled: !disabledIDs.contains(manifest.id)
        )
      )
    }

    plugins = loaded.sorted {
      $0.manifest.name.localizedStandardCompare($1.manifest.name) == .orderedAscending
    }
    syncSelectionState()
  }

  @discardableResult
  func importPlugin(from sourceURL: URL) throws -> InstalledPlugin {
    let isDir = (try? sourceURL.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
    if isDir {
      return try importPluginFolder(from: sourceURL)
    }

    guard sourceURL.pathExtension.lowercased() == "zip" else {
      throw PluginError.invalidArchive
    }

    let fm = FileManager.default
    let tempDir = fm.temporaryDirectory.appendingPathComponent("VedioSoul-PluginImport-\(UUID().uuidString)", isDirectory: true)
    try fm.createDirectory(at: tempDir, withIntermediateDirectories: true)
    defer { try? fm.removeItem(at: tempDir) }

    let proc = Process()
    proc.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
    proc.arguments = ["-xk", sourceURL.path, tempDir.path]
    proc.standardOutput = FileHandle.nullDevice
    proc.standardError = FileHandle.nullDevice
    do {
      try proc.run()
      proc.waitUntilExit()
    } catch {
      throw PluginError.invalidArchive
    }
    guard proc.terminationStatus == 0 else {
      throw PluginError.invalidArchive
    }

    let rootManifest = tempDir.appendingPathComponent("manifest.json")
    let pluginRoot: URL
    if fm.fileExists(atPath: rootManifest.path) {
      pluginRoot = tempDir
    } else if let entries = try? fm.contentsOfDirectory(
      at: tempDir,
      includingPropertiesForKeys: [.isDirectoryKey],
      options: [.skipsHiddenFiles]
    ), let found = entries.first(where: { entry in
      guard entry.lastPathComponent != "__MACOSX" else { return false }
      let entryIsDir = (try? entry.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
      return entryIsDir && fm.fileExists(atPath: entry.appendingPathComponent("manifest.json").path)
    }) {
      pluginRoot = found
    } else {
      throw PluginError.invalidManifest
    }

    let stdTemp = tempDir.resolvingSymlinksInPath().standardizedFileURL.path
    let stdRoot = pluginRoot.resolvingSymlinksInPath().standardizedFileURL.path
    guard stdRoot == stdTemp || stdRoot.hasPrefix(stdTemp + "/") else {
      throw PluginError.invalidManifest
    }

    return try importPluginFolder(from: pluginRoot)
  }

  private func importPluginFolder(from folderURL: URL) throws -> InstalledPlugin {
    let fm = FileManager.default
    let manifestURL = folderURL.appendingPathComponent("manifest.json")
    guard let data = try? Data(contentsOf: manifestURL),
          let manifest = try? JSONDecoder().decode(PluginManifest.self, from: data),
          Self.isValidPluginID(manifest.id),
          !manifest.capabilities.isEmpty,
          !manifest.executable.isEmpty else {
      throw PluginError.invalidManifest
    }

    guard Self.validateNoEscapingSymlinks(in: folderURL) else {
      throw PluginError.invalidManifest
    }

    let resolvedFolder = folderURL.resolvingSymlinksInPath().standardizedFileURL
    let sourceExec = folderURL.appendingPathComponent(manifest.executable).resolvingSymlinksInPath().standardizedFileURL
    guard sourceExec.path.hasPrefix(resolvedFolder.path + "/"),
          fm.fileExists(atPath: sourceExec.path) else {
      throw PluginError.missingExecutable
    }

    let pluginsRoot = Self.pluginsDirectory.resolvingSymlinksInPath().standardizedFileURL
    let destDir = pluginsRoot.appendingPathComponent(manifest.id, isDirectory: true).standardizedFileURL
    guard destDir.path.hasPrefix(pluginsRoot.path + "/"), destDir.path != pluginsRoot.path else {
      throw PluginError.invalidManifest
    }
    if fm.fileExists(atPath: destDir.path) {
      try fm.removeItem(at: destDir)
    }
    try fm.copyItem(at: folderURL, to: destDir)

    let resolvedDest = destDir.resolvingSymlinksInPath().standardizedFileURL
    let destExec = destDir.appendingPathComponent(manifest.executable).resolvingSymlinksInPath().standardizedFileURL
    if destExec.path.hasPrefix(resolvedDest.path + "/") {
      try? fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: destExec.path)
    }

    disabledIDs.remove(manifest.id)
    saveDisabledIDs()
    reload()

    guard let installed = plugin(for: manifest.id) else {
      throw PluginError.invalidManifest
    }
    if installed.manifest.capabilities.contains(.channel) {
      selectedHomePluginID = installed.id
    }
    return installed
  }

  func setEnabled(_ enabled: Bool, for id: String) {
    if enabled {
      disabledIDs.remove(id)
    } else {
      disabledIDs.insert(id)
    }
    saveDisabledIDs()
    reload()
  }

  func removePlugin(id: String) {
    if let installed = plugin(for: id) {
      let pluginsRoot = Self.pluginsDirectory.resolvingSymlinksInPath().standardizedFileURL.path + "/"
      let target = installed.directoryURL.resolvingSymlinksInPath().standardizedFileURL
      if target.path.hasPrefix(pluginsRoot) {
        try? FileManager.default.removeItem(at: target)
      }
    }
    disabledIDs.remove(id)
    saveDisabledIDs()
    let prefix = "\(id)::"
    feeds = feeds.filter { !$0.key.hasPrefix(prefix) }
    for key in loadGeneration.keys where key.hasPrefix(prefix) {
      loadGeneration[key] = (loadGeneration[key] ?? 0) + 1
    }
    homePreviewFeeds.removeValue(forKey: id)
    if pendingActionConfirmation?.plugin.id == id {
      pendingActionConfirmation = nil
    }
    if pendingActionInput?.plugin.id == id {
      pendingActionInput = nil
    }
    if activeChannelPluginID == id {
      activeChannelPanel = .none
    }
    selectedFilterByPlugin.removeValue(forKey: id)
    searchQueryByPlugin.removeValue(forKey: id)
    reload()
  }

  private func saveDisabledIDs() {
    UserDefaults.standard.set(Array(disabledIDs), forKey: Self.disabledKey)
  }

  private func syncSelectionState() {
    let enabledIDs = Set(enabledChannelPlugins.map(\.id))
    if let active = activeChannelPluginID, !enabledIDs.contains(active) {
      activeChannelPluginID = nil
    }
    if let selected = selectedHomePluginID, !enabledIDs.contains(selected) {
      selectedHomePluginID = nil
    }
  }

  // MARK: - Channel Feeds

  func effectiveChannelActions(for plugin: InstalledPlugin) -> [PluginAction] {
    feedState(for: plugin.id).channelActions ?? plugin.manifest.channelActions ?? []
  }

  func effectiveStatusAction(for plugin: InstalledPlugin) -> PluginAction? {
    feedState(for: plugin.id).statusAction ?? plugin.manifest.statusAction
  }

  func effectiveFolderAction(for plugin: InstalledPlugin) -> PluginAction? {
    feedState(for: plugin.id).folderAction ?? plugin.manifest.folderAction
  }

  func effectiveRefreshAction(for plugin: InstalledPlugin) -> PluginAction? {
    feedState(for: plugin.id).refreshAction ?? plugin.manifest.refreshAction
  }

  func effectiveClearAction(for plugin: InstalledPlugin) -> PluginAction? {
    feedState(for: plugin.id).clearAction ?? plugin.manifest.clearAction
  }

  func selectedFilterMode(for plugin: InstalledPlugin) -> String? {
    let selected = selectedFilterID(for: plugin.id)
    return plugin.manifest.effectiveFilters.first { $0.id == selected }?.mode
  }

  func stageFilterID(for plugin: InstalledPlugin) -> String? {
    plugin.manifest.effectiveFilters.first { $0.mode == "stage" }?.id
  }

  func liveVideo(id: String, pluginID: String) -> PluginVideoItem? {
    let activeKey = feedKey(pluginID: pluginID, filterID: selectedFilterID(for: pluginID))
    if let activeFound = feeds[activeKey]?.videos.first(where: { $0.id == id }) {
      return activeFound
    }
    let prefix = "\(pluginID)::"
    for (key, state) in feeds where key.hasPrefix(prefix) && key != activeKey {
      if let found = state.videos.first(where: { $0.id == id }) {
        return found
      }
    }
    return nil
  }

  func syncItemActionToggleLocally(
    pluginID: String,
    videoID: String,
    actionID: String,
    oldIcon: String,
    newIcon: String,
    newTitle: String
  ) {
    let prefix = "\(pluginID)::"
    for key in Array(feeds.keys) where key.hasPrefix(prefix) {
      guard var state = feeds[key] else { continue }
      var changed = false
      let updatedVideos = state.videos.map { item -> PluginVideoItem in
        guard item.id == videoID, let actions = item.itemActions else { return item }
        var actionChanged = false
        let newActions = actions.map { act -> PluginAction in
          guard act.id == actionID, act.icon == oldIcon || act.icon == newIcon else { return act }
          actionChanged = true
          return act.replacing(title: newTitle, icon: newIcon)
        }
        guard actionChanged else { return item }
        changed = true
        return item.replacingItemActions(newActions)
      }
      if changed {
        state.videos = updatedVideos
        feeds[key] = state
      }
    }
  }

  func effectiveItemActions(for video: PluginVideoItem, plugin: InstalledPlugin) -> [PluginAction] {
    video.itemActions ?? plugin.manifest.itemActions ?? []
  }

  func effectiveListSectionTitle(for plugin: InstalledPlugin) -> String {
    plugin.manifest.effectiveListSectionTitle
  }

  func effectiveLayout(for plugin: InstalledPlugin) -> PluginFeedLayout {
    feedState(for: plugin.id).layoutOverride ?? layoutOverrides[plugin.id] ?? plugin.manifest.effectiveLayout
  }

  func setLayout(_ layout: PluginFeedLayout, for pluginID: String) {
    layoutOverrides[pluginID] = layout
    let encoded = layoutOverrides.mapValues(\.rawValue)
    UserDefaults.standard.set(encoded, forKey: Self.layoutOverridesKey)
  }

  func toggleChannelPanel(_ panel: ChannelSidePanel) {
    activeChannelPanel = (activeChannelPanel == panel) ? .none : panel
  }

  func closeChannelPanel() {
    activeChannelPanel = .none
  }

  func selectedFilterID(for pluginID: String) -> String {
    guard let plugin = plugin(for: pluginID) else { return "default" }
    if let selected = selectedFilterByPlugin[pluginID],
       plugin.manifest.effectiveFilters.contains(where: { $0.id == selected }) {
      return selected
    }
    if let preferred = plugin.manifest.defaultFilterID,
       plugin.manifest.effectiveFilters.contains(where: { $0.id == preferred }) {
      return preferred
    }
    return plugin.manifest.effectiveFilters.first?.id ?? "default"
  }

  func feedState(for pluginID: String, filterID: String? = nil) -> FeedState {
    let resolved = filterID ?? selectedFilterID(for: pluginID)
    return feeds[feedKey(pluginID: pluginID, filterID: resolved)] ?? FeedState()
  }

  func filteredVideos(for pluginID: String) -> [PluginVideoItem] {
    let videos = feedState(for: pluginID).videos
    let query = (searchQueryByPlugin[pluginID] ?? "")
      .trimmingCharacters(in: .whitespacesAndNewlines)
      .lowercased()
    guard !query.isEmpty else { return videos }
    return videos.filter { video in
      video.title.lowercased().contains(query)
        || video.resolvedPresenter.lowercased().contains(query)
        || (video.context?.lowercased().contains(query) ?? false)
        || (video.topics?.contains { $0.lowercased().contains(query) } ?? false)
    }
  }

  func searchQuery(for pluginID: String) -> String {
    searchQueryByPlugin[pluginID] ?? ""
  }

  func setSearchQuery(_ query: String, for pluginID: String) {
    searchQueryByPlugin[pluginID] = query
  }

  func selectHomePlugin(_ id: String) {
    selectedHomePluginID = id
    if let plugin = plugin(for: id), plugin.manifest.effectiveHomePreviewStyle == .coverFlow {
      loadHomePreview(for: id)
    } else {
      loadIfNeeded(pluginID: id)
    }
  }

  func homePreviewItems(for plugin: InstalledPlugin) -> [PluginVideoItem] {
    homePreviewFeeds[plugin.id] ?? []
  }

  func loadHomePreview(for pluginID: String) {
    guard let plugin = enabledChannelPlugins.first(where: { $0.id == pluginID }) else { return }
    let filterID = plugin.manifest.homePreviewFilterID ?? selectedFilterID(for: pluginID)
    let payload: [String: Any] = [
      "action": "listVideos",
      "filterID": filterID,
      "purpose": "homePreview"
    ]
    Task { @MainActor [weak self] in
      guard let self else { return }
      do {
        let data = try await Self.runPlugin(plugin, payload: payload, timeout: 15)
        let page = try JSONDecoder().decode(PluginFeedPage.self, from: data)
        self.homePreviewFeeds[pluginID] = page.videos
      } catch {
        // Keep existing preview state silently on error.
      }
    }
  }

  func openChannel(_ id: String, resetBrowse: Bool = true) {
    activeChannelPluginID = id
    activeChannelPanel = .none
    isHomePluginsExpanded = false
    isStageHistoryExpanded = false
    pendingActionConfirmation = nil
    pendingActionInput = nil
    selectedHomePluginID = id
    if resetBrowse {
      loadPage(pluginID: id, filterID: selectedFilterID(for: id), cursor: nil, append: false, resetBrowse: true)
    } else {
      loadIfNeeded(pluginID: id)
    }
  }

  func returnHome() {
    activeChannelPluginID = nil
    activeChannelPanel = .none
    isStageHistoryExpanded = false
    pendingActionConfirmation = nil
    pendingActionInput = nil
  }

  // MARK: - Isolated Per-Plugin History

  private func pluginHistoryURL(for pluginID: String) -> URL {
    Self.pluginDataDirectory(for: pluginID).appendingPathComponent("playback_history.json")
  }

  private func ensurePluginHistoryLoaded(for pluginID: String) -> [PluginHistoryItem] {
    if let existing = pluginHistories[pluginID] {
      return existing
    }
    let url = pluginHistoryURL(for: pluginID)
    guard let data = try? Data(contentsOf: url) else {
      pluginHistories[pluginID] = []
      return []
    }
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    let items = ((try? decoder.decode([PluginHistoryItem].self, from: data)) ?? [])
      .sorted { $0.lastPlayedAt > $1.lastPlayedAt }
    pluginHistories[pluginID] = items
    return items
  }

  private func savePluginHistory(_ items: [PluginHistoryItem], for pluginID: String) {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    encoder.dateEncodingStrategy = .iso8601
    guard let data = try? encoder.encode(items) else { return }
    try? data.write(to: pluginHistoryURL(for: pluginID), options: .atomic)
  }

  func pluginHistory(for pluginID: String) -> [PluginHistoryItem] {
    ensurePluginHistoryLoaded(for: pluginID)
  }

  func pluginHistoryItem(for videoID: String, pluginID: String) -> PluginHistoryItem? {
    ensurePluginHistoryLoaded(for: pluginID).first { $0.videoID == videoID }
  }

  func recordPluginPlayback(
    pluginID: String,
    video: PluginVideoItem,
    position: Double,
    duration: Double,
    forceSave: Bool
  ) {
    var items = ensurePluginHistoryLoaded(for: pluginID)
    let now = Date()
    let trimmedTitle = video.title.trimmingCharacters(in: .whitespacesAndNewlines)
    let effectiveTitle = trimmedTitle.isEmpty ? "视频" : trimmedTitle
    let effectiveDuration = duration > 0 ? duration : (video.duration ?? 0)

    if let idx = items.firstIndex(where: { $0.videoID == video.id }) {
      var existing = items.remove(at: idx)
      existing.title = effectiveTitle
      if let presenter = video.presenter, !presenter.isEmpty {
        existing.presenter = presenter
      }
      if let thumb = video.thumbnailURL, !thumb.isEmpty {
        existing.thumbnailURL = thumb
      }
      existing.lastPosition = max(0, position)
      if effectiveDuration > 0 {
        existing.duration = effectiveDuration
      }
      existing.lastPlayedAt = now
      items.insert(existing, at: 0)
    } else {
      let created = PluginHistoryItem(
        videoID: video.id,
        canonicalURL: video.canonicalURL,
        title: effectiveTitle,
        presenter: video.presenter,
        thumbnailURL: video.thumbnailURL,
        lastPosition: max(0, position),
        duration: max(0, effectiveDuration),
        lastPlayedAt: now
      )
      items.insert(created, at: 0)
      if items.count > Self.maxPluginHistoryItems {
        items.removeLast(items.count - Self.maxPluginHistoryItems)
      }
    }

    pluginHistories[pluginID] = items
    let uptime = ProcessInfo.processInfo.systemUptime
    let lastSave = lastPluginHistorySaveTime[pluginID] ?? 0
    if forceSave || uptime - lastSave >= 5.0 {
      lastPluginHistorySaveTime[pluginID] = uptime
      savePluginHistory(items, for: pluginID)
    }
  }

  func removePluginHistoryItem(videoID: String, pluginID: String) {
    var items = ensurePluginHistoryLoaded(for: pluginID)
    items.removeAll { $0.videoID == videoID }
    pluginHistories[pluginID] = items
    savePluginHistory(items, for: pluginID)
  }

  func clearPluginHistory(for pluginID: String) {
    pluginHistories[pluginID] = []
    savePluginHistory([], for: pluginID)
  }

  func selectFilter(_ filterID: String, for pluginID: String) {
    selectedFilterByPlugin[pluginID] = filterID
    loadPage(pluginID: pluginID, filterID: filterID, cursor: nil, append: false, resetBrowse: true)
  }

  func refresh(pluginID: String) {
    let activeFilter = selectedFilterID(for: pluginID)
    let activeState = feedState(for: pluginID, filterID: activeFilter)
    loadPage(pluginID: pluginID, filterID: activeFilter, cursor: nil, append: false)
    if let plugin = plugin(for: pluginID) {
      if plugin.manifest.effectiveHomePreviewStyle == .coverFlow {
        loadHomePreview(for: pluginID)
      }
      for filter in plugin.manifest.effectiveFilters where filter.id != activeFilter {
        let key = feedKey(pluginID: pluginID, filterID: filter.id)
        if feeds[key] != nil {
          if activeState.header != nil {
            feeds[key]?.loadedAt = nil
          } else {
            loadPage(pluginID: pluginID, filterID: filter.id, cursor: nil, append: false, quiet: true)
          }
        }
      }
    }
  }

  func refreshQuietly(pluginID: String) {
    let filterID = selectedFilterID(for: pluginID)
    let state = feedState(for: pluginID, filterID: filterID)
    if state.isLoading || state.isLoadingMore { return }
    loadPage(pluginID: pluginID, filterID: filterID, cursor: nil, append: false, quiet: true)
  }

  func loadIfNeeded(pluginID: String) {
    let filterID = selectedFilterID(for: pluginID)
    let state = feedState(for: pluginID, filterID: filterID)
    if state.isLoading { return }
    if let loadedAt = state.loadedAt,
       !state.videos.isEmpty,
       Date().timeIntervalSince(loadedAt) < 300 {
      return
    }
    loadPage(pluginID: pluginID, filterID: filterID, cursor: nil, append: false)
  }

  func loadMore(pluginID: String) {
    let filterID = selectedFilterID(for: pluginID)
    let state = feedState(for: pluginID, filterID: filterID)
    guard state.hasNextPage, !state.isLoading, !state.isLoadingMore else { return }
    loadPage(pluginID: pluginID, filterID: filterID, cursor: state.nextCursor, append: true)
  }

  private func feedKey(pluginID: String, filterID: String) -> String {
    "\(pluginID)::\(filterID)"
  }

  private func loadPage(
    pluginID: String,
    filterID: String,
    cursor: String?,
    append: Bool,
    quiet: Bool = false,
    resetBrowse: Bool = false
  ) {
    guard let plugin = enabledChannelPlugins.first(where: { $0.id == pluginID }) else { return }
    let key = feedKey(pluginID: pluginID, filterID: filterID)
    let nextGen = (loadGeneration[key] ?? 0) + 1
    loadGeneration[key] = nextGen

    if !quiet {
      var state = feeds[key] ?? FeedState()
      if append {
        state.isLoadingMore = true
      } else {
        state.isLoading = true
        state.errorMessage = nil
      }
      feeds[key] = state
    }

    var payload: [String: Any] = [
      "action": "listVideos",
      "filterID": filterID,
      "cursor": cursor as Any
    ]
    if resetBrowse {
      payload["resetBrowse"] = true
    }

    Task { @MainActor [weak self] in
      guard let self else { return }
      do {
        let data = try await Self.runPlugin(plugin, payload: payload, timeout: 25)
        let page = try JSONDecoder().decode(PluginFeedPage.self, from: data)
        if let err = page.error, !err.isEmpty, page.videos.isEmpty {
          throw PluginError.pluginMessage(err)
        }
        guard self.loadGeneration[key] == nextGen else { return }
        var updated = self.feeds[key] ?? FeedState()
        if append {
          var seen = Set(updated.videos.map(\.id))
          updated.videos.append(contentsOf: page.videos.filter { seen.insert($0.id).inserted })
        } else {
          updated.videos = page.videos
        }
        updated.nextCursor = page.nextCursor
        updated.hasNextPage = page.hasNextPage ?? false
        updated.totalCount = page.totalCount
        updated.statusText = page.statusText
        updated.statusActive = page.statusActive
        updated.statusAction = page.statusAction
        updated.channelActions = page.channelActions
        updated.folderAction = page.folderAction
        updated.refreshAction = page.refreshAction
        updated.clearAction = page.clearAction
        updated.settings = page.settings ?? []
        updated.settingsActions = page.settingsActions ?? []
        updated.pollInterval = page.pollInterval
        updated.header = page.header
        updated.hideHero = page.hideHero ?? false
        updated.layoutOverride = page.layout
        updated.isLoading = false
        updated.isLoadingMore = false
        updated.errorMessage = nil
        updated.loadedAt = Date()
        self.feeds[key] = updated
      } catch {
        guard self.loadGeneration[key] == nextGen else { return }
        var failed = self.feeds[key] ?? FeedState()
        failed.isLoading = false
        failed.isLoadingMore = false
        if !quiet {
          failed.errorMessage = error.localizedDescription
        }
        self.feeds[key] = failed
      }
    }
  }

  // MARK: - Playback & URL Resolution

  func resolvePlayback(for video: PluginVideoItem, plugin: InstalledPlugin) async throws -> PluginResolvedPlayback {
    let videoData = try JSONEncoder().encode(video)
    let videoObj = (try? JSONSerialization.jsonObject(with: videoData)) ?? [:]
    let payload: [String: Any] = [
      "action": "resolvePlayback",
      "video": videoObj
    ]
    let outData = try await Self.runPlugin(plugin, payload: payload, timeout: 20)
    let resolved = try JSONDecoder().decode(PluginResolvedPlayback.self, from: outData)
    if let err = resolved.error, !err.isEmpty {
      throw PluginError.pluginMessage(err)
    }
    return resolved
  }

  func resolveURL(_ rawURL: String, using plugin: InstalledPlugin) async throws -> PluginResolvedPlayback {
    let payload: [String: Any] = [
      "action": "resolveURL",
      "url": rawURL
    ]
    let outData = try await Self.runPlugin(plugin, payload: payload, timeout: 25)
    let resolved = try JSONDecoder().decode(PluginResolvedPlayback.self, from: outData)
    if let err = resolved.error, !err.isEmpty {
      throw PluginError.pluginMessage(err)
    }
    return resolved
  }

  func runAction(
    actionID: String,
    plugin: InstalledPlugin,
    video: PluginVideoItem? = nil,
    params: [String: Any]? = nil
  ) async throws -> PluginActionResult {
    var payload: [String: Any] = [
      "action": "runAction",
      "actionID": actionID,
      "filterID": selectedFilterID(for: plugin.id)
    ]
    if let video {
      let videoData = try JSONEncoder().encode(video)
      if let videoObj = try? JSONSerialization.jsonObject(with: videoData) {
        payload["video"] = videoObj
      }
    }
    if let params, !params.isEmpty {
      payload["params"] = params
    }
    let outData = try await Self.runPlugin(plugin, payload: payload, timeout: 30)
    let result = try JSONDecoder().decode(PluginActionResult.self, from: outData)
    if let err = result.error, !err.isEmpty {
      throw PluginError.pluginMessage(err)
    }
    if result.ok == false {
      throw PluginError.pluginMessage(result.message ?? "操作未能完成")
    }
    return result
  }

  private final class RunState: @unchecked Sendable {
    private let lock = NSLock()
    private var cancelled = false
    private var timedOut = false
    private var process: Process?

    func attach(_ proc: Process) -> Bool {
      lock.lock()
      defer { lock.unlock() }
      if cancelled {
        return false
      }
      process = proc
      return true
    }

    func markCancelled() {
      lock.lock()
      cancelled = true
      let proc = process
      lock.unlock()
      if let proc, proc.isRunning {
        proc.terminate()
      }
    }

    func markTimedOut() {
      lock.lock()
      timedOut = true
      let proc = process
      lock.unlock()
      if let proc, proc.isRunning {
        proc.terminate()
      }
    }

    var isCancelled: Bool {
      lock.lock()
      defer { lock.unlock() }
      return cancelled
    }

    var didTimeOut: Bool {
      lock.lock()
      defer { lock.unlock() }
      return timedOut
    }
  }

  nonisolated private static func runPlugin(
    _ plugin: InstalledPlugin,
    payload: [String: Any],
    timeout: TimeInterval
  ) async throws -> Data {
    let cleanPayload = payload.compactMapValues { value -> Any? in
      value is NSNull ? nil : value
    }
    let inputData = try JSONSerialization.data(withJSONObject: cleanPayload)
    let execURL = plugin.executableURL
    let dirURL = plugin.directoryURL
    let dataDirURL = Self.pluginDataDirectory(for: plugin.id)

    let runState = RunState()

    return try await withTaskCancellationHandler {
      try await withCheckedThrowingContinuation { continuation in
        DispatchQueue.global(qos: .userInitiated).async {
          if runState.isCancelled {
            continuation.resume(throwing: CancellationError())
            return
          }

          let process = Process()
          process.executableURL = execURL
          process.currentDirectoryURL = dirURL

          var env = ProcessInfo.processInfo.environment
          let currentPath = env["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin"
          var pathParts = currentPath.split(separator: ":").map(String.init)
          for extra in ["/opt/homebrew/bin", "/usr/local/bin"] where !pathParts.contains(extra) {
            pathParts.append(extra)
          }
          env["PATH"] = pathParts.joined(separator: ":")
          env["VEDIOSOUL_PLUGIN_DIR"] = dirURL.path
          env["VEDIOSOUL_DATA_DIR"] = dataDirURL.path
          process.environment = env

          let stdinPipe = Pipe()
          let stdoutPipe = Pipe()
          let stderrPipe = Pipe()
          process.standardInput = stdinPipe
          process.standardOutput = stdoutPipe
          process.standardError = stderrPipe

          guard runState.attach(process) else {
            continuation.resume(throwing: CancellationError())
            return
          }

          do {
            try process.run()
          } catch {
            continuation.resume(throwing: error)
            return
          }

          try? stdinPipe.fileHandleForWriting.write(contentsOf: inputData)
          try? stdinPipe.fileHandleForWriting.close()

          let timeoutItem = DispatchWorkItem {
            runState.markTimedOut()
          }
          DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + timeout, execute: timeoutItem)

          let group = DispatchGroup()
          var outData = Data()
          var errData = Data()
          let readLock = NSLock()

          group.enter()
          DispatchQueue.global(qos: .userInitiated).async {
            let data = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
            readLock.lock()
            outData = data
            readLock.unlock()
            group.leave()
          }

          group.enter()
          DispatchQueue.global(qos: .utility).async {
            let data = stderrPipe.fileHandleForReading.readDataToEndOfFile()
            readLock.lock()
            errData = data
            readLock.unlock()
            group.leave()
          }

          group.wait()
          process.waitUntilExit()
          timeoutItem.cancel()

          if runState.isCancelled {
            continuation.resume(throwing: CancellationError())
          } else if runState.didTimeOut && outData.isEmpty {
            continuation.resume(throwing: PluginError.pluginMessage("插件执行超时"))
          } else if process.terminationStatus != 0 && outData.isEmpty {
            let errText = String(data: errData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
            continuation.resume(throwing: PluginError.pluginMessage(errText?.isEmpty == false ? errText! : "插件执行失败"))
          } else if outData.isEmpty {
            continuation.resume(throwing: PluginError.invalidOutput)
          } else {
            continuation.resume(returning: outData)
          }
        }
      }
    } onCancel: {
      runState.markCancelled()
    }
  }
}
