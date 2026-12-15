import AppKit
import Foundation
import Observation

@Observable
final class PluginManager {
  struct FeedState: Equatable {
    var videos: [PluginVideoItem] = []
    var nextCursor: String? = nil
    var hasNextPage: Bool = false
    var totalCount: Int? = nil
    var isLoading: Bool = false
    var isLoadingMore: Bool = false
    var errorMessage: String? = nil
    var loadedAt: Date? = nil
  }

  private static let disabledKey = "disabledPluginIDs"

  var plugins: [InstalledPlugin] = []
  var activeChannelPluginID: String? = nil
  var selectedHomePluginID: String? = nil
  var selectedFilterByPlugin: [String: String] = [:]
  var searchQueryByPlugin: [String: String] = [:]
  var resolvingVideoID: String? = nil

  private var feeds: [String: FeedState] = [:]
  private var loadGeneration: [String: Int] = [:]
  private var disabledIDs: Set<String>

  static var pluginsDirectory: URL {
    let dir = HistoryStore.appSupportDir.appendingPathComponent("Plugins", isDirectory: true)
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return dir
  }

  init() {
    let saved = UserDefaults.standard.stringArray(forKey: Self.disabledKey) ?? []
    self.disabledIDs = Set(saved)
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
            !manifest.id.isEmpty,
            !manifest.executable.isEmpty else {
        continue
      }
      let execURL = dir.appendingPathComponent(manifest.executable).standardizedFileURL
      guard execURL.path.hasPrefix(dir.standardizedFileURL.path + "/"),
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
  func importPlugin(from folderURL: URL) throws -> InstalledPlugin {
    let fm = FileManager.default
    let manifestURL = folderURL.appendingPathComponent("manifest.json")
    guard let data = try? Data(contentsOf: manifestURL),
          let manifest = try? JSONDecoder().decode(PluginManifest.self, from: data),
          !manifest.id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
          !manifest.capabilities.isEmpty,
          !manifest.executable.isEmpty else {
      throw PluginError.invalidManifest
    }

    let sourceExec = folderURL.appendingPathComponent(manifest.executable).standardizedFileURL
    guard sourceExec.path.hasPrefix(folderURL.standardizedFileURL.path + "/"),
          fm.fileExists(atPath: sourceExec.path) else {
      throw PluginError.missingExecutable
    }

    let safeFolderName = manifest.id.replacingOccurrences(of: "/", with: "_")
    let destDir = Self.pluginsDirectory.appendingPathComponent(safeFolderName, isDirectory: true)
    if fm.fileExists(atPath: destDir.path) {
      try fm.removeItem(at: destDir)
    }
    try fm.copyItem(at: folderURL, to: destDir)

    let destExec = destDir.appendingPathComponent(manifest.executable)
    try? fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: destExec.path)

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
      try? FileManager.default.removeItem(at: installed.directoryURL)
    }
    disabledIDs.remove(id)
    saveDisabledIDs()
    let prefix = "\(id)::"
    feeds = feeds.filter { !$0.key.hasPrefix(prefix) }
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

  func selectedFilterID(for pluginID: String) -> String {
    if let selected = selectedFilterByPlugin[pluginID] {
      return selected
    }
    return plugin(for: pluginID)?.manifest.effectiveFilters.first?.id ?? "default"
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
    loadIfNeeded(pluginID: id)
  }

  func openChannel(_ id: String) {
    activeChannelPluginID = id
    selectedHomePluginID = id
    loadIfNeeded(pluginID: id)
  }

  func returnHome() {
    activeChannelPluginID = nil
  }

  func selectFilter(_ filterID: String, for pluginID: String) {
    selectedFilterByPlugin[pluginID] = filterID
    loadIfNeeded(pluginID: pluginID)
  }

  func refresh(pluginID: String) {
    loadPage(pluginID: pluginID, filterID: selectedFilterID(for: pluginID), cursor: nil, append: false)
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

  private func loadPage(pluginID: String, filterID: String, cursor: String?, append: Bool) {
    guard let plugin = enabledChannelPlugins.first(where: { $0.id == pluginID }) else { return }
    let key = feedKey(pluginID: pluginID, filterID: filterID)
    let nextGen = (loadGeneration[key] ?? 0) + 1
    loadGeneration[key] = nextGen

    var state = feeds[key] ?? FeedState()
    if append {
      state.isLoadingMore = true
    } else {
      state.isLoading = true
      state.errorMessage = nil
    }
    feeds[key] = state

    let payload: [String: Any] = [
      "action": "listVideos",
      "filterID": filterID,
      "cursor": cursor as Any
    ]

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
        failed.errorMessage = error.localizedDescription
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

  private static func runPlugin(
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

    return try await withTaskCancellationHandler {
      let process = Process()
      process.executableURL = execURL
      process.currentDirectoryURL = dirURL

      let stdinPipe = Pipe()
      let stdoutPipe = Pipe()
      let stderrPipe = Pipe()
      process.standardInput = stdinPipe
      process.standardOutput = stdoutPipe
      process.standardError = stderrPipe

      return try await withCheckedThrowingContinuation { continuation in
        DispatchQueue.global(qos: .userInitiated).async {
          do {
            try process.run()
          } catch {
            continuation.resume(throwing: error)
            return
          }

          stdinPipe.fileHandleForWriting.write(inputData)
          try? stdinPipe.fileHandleForWriting.close()

          let timeoutItem = DispatchWorkItem {
            if process.isRunning {
              process.terminate()
            }
          }
          DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: timeoutItem)

          let outData = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
          let errData = stderrPipe.fileHandleForReading.readDataToEndOfFile()
          process.waitUntilExit()
          timeoutItem.cancel()

          if Task.isCancelled {
            continuation.resume(throwing: CancellationError())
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
      // Cancellation ends the waiting task; process terminates naturally or on timeout.
    }
  }
}
