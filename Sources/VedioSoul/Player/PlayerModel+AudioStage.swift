import AppKit
import AVFoundation
import Foundation

extension PlayerModel {
  private static let audioTranscriptExtensions: Set<String> = [
    "vtt", "srt", "lrc", "json"
  ]

  static func isAudioTranscriptURL(_ url: URL) -> Bool {
    audioTranscriptExtensions.contains(url.pathExtension.lowercased())
  }

  var hasDeepgramAPIKey: Bool {
    !deepgramAPIKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
  }

  var hasAnyTranscriptAPIKey: Bool {
    hasDeepgramAPIKey || !groqAPIKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
  }

  var currentAudioTranscriptCacheKey: String {
    if isAudioOnlyMode, let path = currentFilePath, !path.isEmpty {
      return path
    }
    return currentSubtitleCacheKey
  }

  var isAudioOnlyMode: Bool {
    guard hasMedia else { return false }
    if let mediaType = resolvedMediaType?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
      if mediaType == "video" { return false }
      if mediaType == "audio" { return true }
    }
    if hasLoadedTrackList {
      return !hasVideoTrack
    }
    guard let currentFilePath else { return false }
    let ext: String
    if currentFilePath.contains("://"), let url = URL(string: currentFilePath) {
      ext = url.pathExtension.lowercased()
    } else {
      ext = URL(fileURLWithPath: currentFilePath).pathExtension.lowercased()
    }
    return DirectoryScanner.audioExtensions.contains(ext)
  }

  nonisolated private static let localTranscriptURLSession: URLSession = {
    let config = URLSessionConfiguration.ephemeral
    config.connectionProxyDictionary = [:]
    config.waitsForConnectivity = false
    config.timeoutIntervalForResource = 3600
    return URLSession(configuration: config)
  }()

  func syncActiveTranscriptCue(at time: Double) {
    if let session = activeTranscriptSession, time >= 0 {
      if lastTranscriptFocusSec == nil || abs(time - (lastTranscriptFocusSec ?? 0)) >= 25.0 {
        notifyTranscriptSessionFocus(session, currentSec: time)
      }
    }
    guard !transcriptCues.isEmpty else {
      if activeTranscriptCueID != nil {
        activeTranscriptCueID = nil
      }
      return
    }
    let nextID = TranscriptCue.activeCueID(in: transcriptCues, at: time)
    if nextID != activeTranscriptCueID {
      activeTranscriptCueID = nextID
    }
    if !isAudioOnlyMode && videoQuickSubtitleMode != .off {
      enqueuePendingTranslationsForCurrentMode()
    }
  }

  func resetAudioStageState() {
    if let session = activeTranscriptSession {
      cancelTranscriptSessionRemote(session)
    }
    for task in audioTranscriptTasks.values {
      task.cancel()
    }
    audioTranscriptTasks.removeAll()
    activeTranscriptSession = nil
    activeTranscriptMode = nil
    activeStreamLoadPath = nil
    transcriptStreamTask?.cancel()
    transcriptStreamTask = nil
    transcriptFocusDebounceTask?.cancel()
    transcriptFocusDebounceTask = nil
    initialTranscriptWaitTask?.cancel()
    initialTranscriptWaitTask = nil
    isWaitingForInitialTranscript = false
    lastTranscriptFocusSec = nil
    transcriptLoadTask?.cancel()
    transcriptLoadTask = nil
    hasLoadedTrackList = false
    hasVideoTrack = false
    resolvedMediaType = nil
    audioStageMetadata = nil
    localAudioArtworkImage = nil
    transcriptCues = []
    activeTranscriptCueID = nil
    isLoadingTranscript = false
    isStartingVideoTranscription = false
    liveSubtitleChineseByCueID.removeAll()
    liveSubtitleEnglishByCueID.removeAll()
    inFlightTranslationCueIDs.removeAll()
    failedTranslationCueIDs.removeAll()
    pendingTranslationToChinese.removeAll()
    pendingTranslationToEnglish.removeAll()
  }

  private static func isLoopbackHTTPURL(_ url: URL) -> Bool {
    guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else {
      return false
    }
    return LocalMediaProxyServer.isLoopbackURL(url.absoluteString)
  }

  private func releaseInitialTranscriptWait(for ticket: Int) {
    guard isWaitingForInitialTranscript, openTicket == ticket else { return }
    initialTranscriptWaitTask?.cancel()
    initialTranscriptWaitTask = nil
    isWaitingForInitialTranscript = false
    mpv.setFlag("pause", false)
  }

  private struct TranscriptPatchEnvelope: Decodable {
    struct Params: Decodable {
      let mediaId: String?
      let upserts: [TranscriptCue]?
      let deletedIds: [String]?
    }
    let event: String?
    let params: Params?
  }

  func startTranscriptSessionStream(_ session: PluginTranscriptSession, ticket: Int) {
    transcriptStreamTask?.cancel()
    guard let url = URL(string: session.eventsURL), Self.isLoopbackHTTPURL(url) else {
      releaseInitialTranscriptWait(for: ticket)
      return
    }
    let authToken = session.authToken?.trimmingCharacters(in: .whitespacesAndNewlines)

    transcriptStreamTask = Task.detached(priority: .userInitiated) { [weak self] in
      var request = URLRequest(url: url)
      request.timeoutInterval = 3600
      request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
      if let authToken, !authToken.isEmpty {
        request.setValue("Bearer \(authToken)", forHTTPHeaderField: "Authorization")
      }

      do {
        let (bytes, response) = try await Self.localTranscriptURLSession.bytes(for: request)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
          await MainActor.run { [weak self] in
            self?.releaseInitialTranscriptWait(for: ticket)
          }
          return
        }
        guard !Task.isCancelled else { return }
        await MainActor.run { [weak self] in
          guard let self, self.openTicket == ticket else { return }
          self.notifyTranscriptSessionFocus(session, currentSec: max(0, self.position), immediate: true)
        }

        var lineBytes: [UInt8] = []
        var dataLines: [String] = []
        for try await byte in bytes {
          if Task.isCancelled { break }
          if byte == 0x0A {
            if lineBytes.last == 0x0D {
              lineBytes.removeLast()
            }
            let line = String(decoding: lineBytes, as: UTF8.self)
            lineBytes.removeAll(keepingCapacity: true)

            if line.hasPrefix("data:") {
              let chunk = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
              dataLines.append(chunk)
            } else if line.isEmpty && !dataLines.isEmpty {
              let jsonText = dataLines.joined(separator: "\n")
              dataLines.removeAll(keepingCapacity: true)
              let stillValid = await MainActor.run { [weak self] () -> Bool in
                guard let self, self.openTicket == ticket else { return false }
                self.handleTranscriptPatchJSON(jsonText, expectedMediaId: session.mediaId, ticket: ticket)
                return true
              }
              if !stillValid { break }
            }
          } else {
            lineBytes.append(byte)
          }
        }
        // Flush trailing event if stream ended without a terminating blank line.
        if !lineBytes.isEmpty {
          if lineBytes.last == 0x0D { lineBytes.removeLast() }
          let lastLine = String(decoding: lineBytes, as: UTF8.self)
          if lastLine.hasPrefix("data:") {
            dataLines.append(lastLine.dropFirst(5).trimmingCharacters(in: .whitespaces))
          }
        }
        if !dataLines.isEmpty {
          let jsonText = dataLines.joined(separator: "\n")
          await MainActor.run { [weak self] in
            self?.handleTranscriptPatchJSON(jsonText, expectedMediaId: session.mediaId, ticket: ticket)
          }
        }
        await MainActor.run { [weak self] in
          guard let self, self.transcriptCues.isEmpty else { return }
          self.releaseInitialTranscriptWait(for: ticket)
        }
      } catch {
        await MainActor.run { [weak self] in
          self?.releaseInitialTranscriptWait(for: ticket)
        }
      }
    }
  }

  private func handleTranscriptPatchJSON(_ jsonText: String, expectedMediaId: String, ticket: Int) {
    guard openTicket == ticket,
          let data = jsonText.data(using: .utf8),
          let envelope = try? JSONDecoder().decode(TranscriptPatchEnvelope.self, from: data),
          envelope.event == "transcript.patch",
          let params = envelope.params else {
      return
    }
    if let mediaId = params.mediaId, mediaId != expectedMediaId {
      return
    }
    let upserts = params.upserts ?? []
    let deletedIds = params.deletedIds ?? []
    guard !upserts.isEmpty || !deletedIds.isEmpty else { return }

    transcriptCues = TranscriptCue.applyingPatch(
      existing: transcriptCues,
      upserts: upserts,
      deletedIds: deletedIds
    )
    ingestLiveTranscriptCues()
    syncActiveTranscriptCue(at: position)
    if !transcriptCues.isEmpty {
      releaseInitialTranscriptWait(for: ticket)
    }
  }

  func notifyTranscriptSessionFocus(_ session: PluginTranscriptSession, currentSec: Double, immediate: Bool = false) {
    transcriptFocusDebounceTask?.cancel()
    lastTranscriptFocusSec = currentSec
    guard let url = URL(string: session.focusURL), Self.isLoopbackHTTPURL(url) else { return }
    let authToken = session.authToken?.trimmingCharacters(in: .whitespacesAndNewlines)
    let bodyDict: [String: Any] = [
      "mediaId": session.mediaId,
      "sourcePlugin": session.sourcePlugin ?? "",
      "audioPathOrUrl": session.audioPathOrUrl ?? "",
      "currentSec": currentSec,
      "lookaheadSec": 72,
      "chunkSec": 28,
      "overlapSec": 2,
      "mode": session.mode ?? "multi_speaker",
      "modelProfile": session.modelProfile ?? "fast"
    ]
    transcriptFocusDebounceTask = Task { @MainActor in
      if !immediate {
        try? await Task.sleep(nanoseconds: 180_000_000)
        guard !Task.isCancelled else { return }
      }
      var req = URLRequest(url: url)
      req.httpMethod = "POST"
      req.timeoutInterval = 2
      req.setValue("application/json", forHTTPHeaderField: "Content-Type")
      if let authToken, !authToken.isEmpty {
        req.setValue("Bearer \(authToken)", forHTTPHeaderField: "Authorization")
      }
      req.httpBody = try? JSONSerialization.data(withJSONObject: bodyDict)
      _ = try? await Self.localTranscriptURLSession.data(for: req)
    }
  }

  private func cancelTranscriptSessionRemote(_ session: PluginTranscriptSession) {
    guard let url = URL(string: session.cancelURL), Self.isLoopbackHTTPURL(url) else { return }
    let mediaId = session.mediaId
    let authToken = session.authToken?.trimmingCharacters(in: .whitespacesAndNewlines)
    Task.detached(priority: .utility) {
      var req = URLRequest(url: url)
      req.httpMethod = "POST"
      req.timeoutInterval = 1.5
      req.setValue("application/json", forHTTPHeaderField: "Content-Type")
      if let authToken, !authToken.isEmpty {
        req.setValue("Bearer \(authToken)", forHTTPHeaderField: "Authorization")
      }
      req.httpBody = try? JSONSerialization.data(withJSONObject: ["mediaId": mediaId])
      _ = try? await Self.localTranscriptURLSession.data(for: req)
    }
  }

  func handlePlaylistAutoAdvanceToPath(_ newPath: String) {
    let isStream = newPath.contains("://")
    let fileURL = isStream ? nil : URL(fileURLWithPath: newPath)
    let fallbackTitle = fileURL?.lastPathComponent ?? newPath

    resetAudioStageState()
    userDidSelectSubtitleModeForCurrentFile = false
    lockedMediaTitle = nil
    title = fallbackTitle
    audioStageMetadata = AudioStageMetadata(
      artworkURL: nil,
      title: fallbackTitle,
      presenter: nil,
      publishedDate: nil,
      showNotes: nil,
      transcriptURL: nil
    )

    openTicket += 1
    let ticket = openTicket
    loadAudioStageAssetsIfNeeded(ticket: ticket, localURL: fileURL)
  }

  func loadAudioStageAssetsIfNeeded(ticket: Int, localURL: URL?) {
    let remoteTranscriptURL = audioStageMetadata?.transcriptURL
    let hasLocalFile = localURL != nil
    guard hasLocalFile || remoteTranscriptURL != nil || isAudioOnlyMode else { return }

    transcriptLoadTask?.cancel()
    transcriptLoadTask = Task { @MainActor [weak self] in
      guard let self else { return }

      var discoveredTranscriptURL = remoteTranscriptURL

      if let fileURL = localURL {
        let extracted = await Self.extractLocalAudioMetadata(from: fileURL)
        guard !Task.isCancelled, self.openTicket == ticket else { return }

        if let artwork = extracted.artwork {
          self.localAudioArtworkImage = artwork
          self.nowPlaying.updateArtwork(artwork)
          self.pushNowPlaying(force: true)
        }
        if let metaTitle = extracted.title, !metaTitle.isEmpty, self.lockedMediaTitle == nil {
          self.title = metaTitle
          self.audioStageMetadata?.title = metaTitle
        }
        if let artist = extracted.artist, !artist.isEmpty,
           (self.audioStageMetadata?.presenter ?? "").isEmpty {
          self.audioStageMetadata?.presenter = artist
        }

        if discoveredTranscriptURL == nil {
          discoveredTranscriptURL = await Self.findMatchingLocalTranscriptURL(for: fileURL)
        }
      }

      if discoveredTranscriptURL == nil {
        discoveredTranscriptURL = AISubtitleService.cachedTranscriptURL(
          cacheKey: self.currentAudioTranscriptCacheKey,
          localFileURL: localURL
        )
      }

      guard !Task.isCancelled, self.openTicket == ticket else { return }

      if let targetURL = discoveredTranscriptURL {
        self.isLoadingTranscript = true
        let cues = await Self.fetchAndParseTranscript(from: targetURL)
        guard !Task.isCancelled, self.openTicket == ticket else { return }
        self.isLoadingTranscript = false

        if !cues.isEmpty {
          self.transcriptCues = cues
          self.syncActiveTranscriptCue(at: self.position)
          self.releaseInitialTranscriptWait(for: ticket)
          return
        }
      }

      let allowsCloudAPI = (self.activeTranscriptMode == nil || self.activeTranscriptMode == "api")
      if self.isAudioOnlyMode && self.activeTranscriptSession == nil && allowsCloudAPI {
        if self.hasAnyTranscriptAPIKey {
          self.generateAudioTranscript(autoTriggered: true)
        } else if self.activeTranscriptMode == "api" {
          self.showOSD(icon: "key", text: "请在设置中填写 API Key")
        }
      }
    }
  }

  func generateAudioTranscript(autoTriggered: Bool = false, forceDiarize: Bool = false) {
    guard hasMedia, let mediaPath = currentFilePath, !mediaPath.isEmpty else { return }
    let dgKey = deepgramAPIKey.trimmingCharacters(in: .whitespacesAndNewlines)
    let gqKey = groqAPIKey.trimmingCharacters(in: .whitespacesAndNewlines)

    let useDeepgram = !dgKey.isEmpty
    if forceDiarize && dgKey.isEmpty {
      if !autoTriggered {
        settingsTab = .tracks
        activePanel = .settings
        showOSD(icon: "key", text: "请先填写 Deepgram API Key")
      }
      return
    }
    guard useDeepgram || !gqKey.isEmpty else {
      if !autoTriggered {
        settingsTab = .tracks
        activePanel = .settings
        showOSD(icon: "key", text: "请先填写 Deepgram 或 Groq API Key")
      }
      return
    }

    let cacheKey = currentAudioTranscriptCacheKey
    guard audioTranscriptTasks[cacheKey] == nil else { return }
    let sourceMediaPath = activeStreamLoadPath ?? mediaPath

    let ticket = openTicket
    let contextPrompt = [audioStageMetadata?.title, audioStageMetadata?.presenter]
      .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
      .filter { !$0.isEmpty }
      .joined(separator: " ")
    audioTranscriptTasks[cacheKey] = Task { @MainActor [weak self] in
      guard let self else { return }
      defer {
        self.audioTranscriptTasks.removeValue(forKey: cacheKey)
      }

      do {
        let vttURL: URL
        if useDeepgram {
          vttURL = try await AISubtitleService.generateDiarizedTranscript(
            mediaPath: sourceMediaPath,
            cacheKey: cacheKey,
            apiKey: dgKey,
            groqAPIKey: gqKey.isEmpty ? nil : gqKey,
            contextPrompt: contextPrompt.isEmpty ? nil : contextPrompt,
            forceRegenerate: forceDiarize,
            onProgress: { _ in }
          )
        } else {
          vttURL = try await AISubtitleService.generateAudioTranscript(
            mediaPath: sourceMediaPath,
            cacheKey: cacheKey,
            apiKey: gqKey,
            contextPrompt: contextPrompt.isEmpty ? nil : contextPrompt,
            onProgress: { _ in }
          )
        }
        guard !Task.isCancelled else { return }
        guard self.hasMedia, self.openTicket == ticket, self.currentAudioTranscriptCacheKey == cacheKey else {
          return
        }
        let cues = await Self.fetchAndParseTranscript(from: vttURL)
        guard !Task.isCancelled, self.hasMedia, self.openTicket == ticket else { return }
        if !cues.isEmpty {
          self.transcriptCues = cues
          self.syncActiveTranscriptCue(at: self.position)
          self.releaseInitialTranscriptWait(for: ticket)
          let speakerCount = Set(cues.compactMap(\.speakerId)).count
          if speakerCount > 1 {
            self.showOSD(icon: "person.2.wave.2", text: "已生成逐字稿（\(speakerCount) 位说话人，\(cues.count) 句）")
          } else {
            self.showOSD(icon: "text.quote", text: "已生成滚动逐字稿（\(cues.count) 句）")
          }
        } else {
          self.releaseInitialTranscriptWait(for: ticket)
        }
      } catch is CancellationError {
        return
      } catch {
        Log.error("Audio transcript generation failed (\(cacheKey)): \(error.localizedDescription)")
        self.releaseInitialTranscriptWait(for: ticket)
        if !autoTriggered || self.activeTranscriptMode == "api" {
          self.showOSD(icon: "exclamationmark.triangle", text: error.localizedDescription)
        }
      }
    }
  }

  func loadTranscriptFromLocalFile(_ url: URL) {
    guard hasMedia else { return }
    transcriptLoadTask?.cancel()
    isLoadingTranscript = true
    let ticket = openTicket

    transcriptLoadTask = Task { @MainActor [weak self] in
      guard let self else { return }
      let cues = await Self.fetchAndParseTranscript(from: url)
      guard !Task.isCancelled, self.openTicket == ticket else { return }
      self.isLoadingTranscript = false
      if !cues.isEmpty {
        self.transcriptCues = cues
        self.syncActiveTranscriptCue(at: self.position)
        self.showOSD(icon: "text.quote", text: "已加载逐字稿（\(cues.count) 句）")
      } else {
        self.showOSD(icon: "exclamationmark.triangle", text: "未能从文件中解析出逐字稿")
      }
    }
  }

  private struct ExtractedLocalAudioInfo {
    var artwork: NSImage?
    var title: String?
    var artist: String?
  }

  private static func extractLocalAudioMetadata(from fileURL: URL) async -> ExtractedLocalAudioInfo {
    let asset = AVURLAsset(url: fileURL)
    var info = ExtractedLocalAudioInfo()
    guard let commonMetadata = try? await asset.load(.commonMetadata) else {
      return info
    }

    for item in commonMetadata {
      guard let key = item.commonKey else { continue }
      switch key {
      case .commonKeyArtwork:
        if info.artwork == nil,
           let data = try? await item.load(.dataValue),
           let image = NSImage(data: data) {
          info.artwork = image
        }
      case .commonKeyTitle:
        if info.title == nil,
           let value = try? await item.load(.stringValue)?.trimmingCharacters(in: .whitespacesAndNewlines),
           !value.isEmpty {
          info.title = value
        }
      case .commonKeyArtist:
        if info.artist == nil,
           let value = try? await item.load(.stringValue)?.trimmingCharacters(in: .whitespacesAndNewlines),
           !value.isEmpty {
          info.artist = value
        }
      case .commonKeyAlbumName:
        if info.artist == nil,
           let value = try? await item.load(.stringValue)?.trimmingCharacters(in: .whitespacesAndNewlines),
           !value.isEmpty {
          info.artist = value
        }
      default:
        break
      }
    }
    return info
  }

  private static func findMatchingLocalTranscriptURL(for audioURL: URL) async -> URL? {
    await Task.detached(priority: .userInitiated) {
      let folder = audioURL.deletingLastPathComponent()
      let stem = audioURL.deletingPathExtension().lastPathComponent
      let directCandidates = [
        folder.appendingPathComponent("\(stem).transcript.json"),
        folder.appendingPathComponent("\(stem).vtt"),
        folder.appendingPathComponent("\(stem).srt"),
        folder.appendingPathComponent("\(stem).lrc"),
        folder.appendingPathComponent("\(stem).json")
      ]
      for candidate in directCandidates where FileManager.default.fileExists(atPath: candidate.path) {
        return candidate
      }

      let subtitleMatches = DirectoryScanner.matchingExternalSubtitles(for: audioURL)
        .map { URL(fileURLWithPath: $0) }
        .filter { ["vtt", "srt", "lrc"].contains($0.pathExtension.lowercased()) }
      return subtitleMatches.first
    }.value
  }

  private static func fetchAndParseTranscript(from url: URL) async -> [TranscriptCue] {
    let ext = url.pathExtension.lowercased()
    if url.isFileURL {
      return await Task.detached(priority: .userInitiated) {
        guard let data = try? Data(contentsOf: url) else { return [] }
        return TranscriptParser.parse(data: data, fileExtension: ext)
      }.value
    }

    var request = URLRequest(url: url)
    request.timeoutInterval = 15
    request.cachePolicy = .returnCacheDataElseLoad
    guard let (data, response) = try? await URLSession.shared.data(for: request) else {
      return []
    }
    if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
      return []
    }
    return await Task.detached(priority: .userInitiated) {
      TranscriptParser.parse(data: data, fileExtension: ext)
    }.value
  }
}
