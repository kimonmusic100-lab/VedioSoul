import AppKit
import Foundation
import UniformTypeIdentifiers

enum SubtitleDisplayMode: String, CaseIterable, Equatable {
  case off
  case chinese
  case english
  case bilingual

  var title: String {
    switch self {
    case .off: return "无字幕"
    case .chinese: return "中文"
    case .english: return "英文"
    case .bilingual: return "双语"
    }
  }
}

extension PlayerModel {
  private var hasBitmapSubtitleSelected: Bool {
    let bitmapCodecs: Set<String> = ["hdmv_pgs_subtitle", "dvd_subtitle", "dvb_subtitle", "xsub"]
    let activeIds = [selectedSubtitleTrackId, selectedSecondarySubtitleTrackId].compactMap { $0 }
    return subtitleTracks.contains { track in
      activeIds.contains(track.id) && bitmapCodecs.contains(track.codec?.lowercased() ?? "")
    }
  }

  var usesSwiftUIBilingualOverlay: Bool {
    bilingualSubtitlesEnabled && hasMedia && !hasBitmapSubtitleSelected
  }

  func syncMPVSubtitleVisibility() {
    if usesSwiftUIBilingualOverlay {
      mpv.setFlag("sub-visibility", false)
      mpv.setFlag("secondary-sub-visibility", false)
    } else {
      mpv.setFlag("sub-visibility", isSubtitleVisible)
      mpv.setFlag("secondary-sub-visibility", bilingualSubtitlesEnabled && isSubtitleVisible)
    }
  }

  func selectAudioTrack(_ id: Int?) {
    mpv.setString("aid", id.map(String.init) ?? "no")
    showControlsTemporarily()
  }

  func selectSubtitleTrack(_ id: Int?) {
    userDidSelectSubtitleModeForCurrentFile = true
    if id == nil {
      primarySubText = ""
    } else if !isSubtitleVisible {
      isSubtitleVisible = true
    }

    if let id, id == selectedSecondarySubtitleTrackId {
      secondarySubText = ""
      mpv.setString("secondary-sid", "no")
    }

    mpv.setString("sid", id.map(String.init) ?? "no")
    syncMPVSubtitleVisibility()
    if isAudioOnlyMode,
       let id,
       let track = subtitleTracks.first(where: { $0.id == id }),
       track.isExternal,
       let extPath = track.externalFilename {
      let extURL = URL(fileURLWithPath: extPath)
      if Self.isAudioTranscriptURL(extURL) {
        loadTranscriptFromLocalFile(extURL)
      }
    }
    showControlsTemporarily()
  }

  func selectSecondarySubtitleTrack(_ id: Int?) {
    guard id == nil || id != selectedSubtitleTrackId else { return }
    userDidSelectSubtitleModeForCurrentFile = true

    if id == nil {
      secondarySubText = ""
    }

    mpv.setString("secondary-sid", id.map(String.init) ?? "no")
    syncMPVSubtitleVisibility()
    showControlsTemporarily()
  }

  func handleBilingualSettingChanged() {
    if !bilingualSubtitlesEnabled {
      pendingLocalBilingualAutoSub = false
      secondarySubText = ""
      mpv.setString("secondary-sid", "no")
      syncMPVSubtitleVisibility()
      return
    }

    syncMPVSubtitleVisibility()
    if hasMedia,
       selectedSecondarySubtitleTrackId == nil,
       subtitleTracks.count >= 2,
       let secondary = pickComplementarySecondarySubtitleTrack(excluding: selectedSubtitleTrackId) {
      selectSecondarySubtitleTrack(secondary.id)
    }
  }

  var currentSubtitleCacheKey: String {
    if let canonical = playbackOriginVideo?.canonicalURL.trimmingCharacters(in: .whitespacesAndNewlines),
       !canonical.isEmpty {
      return canonical
    }
    return currentFilePath ?? title
  }

  private static func isSimplifiedChineseTrack(_ track: TrackItem) -> Bool {
    let lang = track.lang?.lowercased() ?? ""
    let title = track.title?.lowercased() ?? ""
    let ext = track.externalFilename?.lowercased() ?? ""
    return lang == "zh-cn" || lang == "zh-hans" || lang == "chs"
      || title.contains("简体") || title.contains("zh-cn")
      || ext.contains(".zh-cn.") || ext.contains(".zh-hans.") || ext.contains(".chs.")
  }

  private static func isChineseTrack(_ track: TrackItem) -> Bool {
    let lang = track.lang?.lowercased() ?? ""
    let title = track.title?.lowercased() ?? ""
    let ext = track.externalFilename?.lowercased() ?? ""
    return lang == "zh" || lang == "zho" || lang == "chi" || lang == "chs" || lang == "cht"
      || lang.hasPrefix("zh-")
      || title.contains("中文") || title.contains("简体") || title.contains("繁体")
      || ext.contains(".zh.") || ext.contains(".zh-") || ext.contains(".chs.") || ext.contains(".cht.")
  }

  private static func isEnglishTrack(_ track: TrackItem) -> Bool {
    let lang = track.lang?.lowercased() ?? ""
    let title = track.title?.lowercased() ?? ""
    let ext = track.externalFilename?.lowercased() ?? ""
    return lang == "en" || lang == "eng" || lang.hasPrefix("en-")
      || title.contains("english") || title.contains("英文")
      || ext.contains(".en.") || ext.contains(".eng.")
  }

  var chineseSubtitleTrack: TrackItem? {
    subtitleTracks.first(where: { Self.isSimplifiedChineseTrack($0) && $0.isExternal })
      ?? subtitleTracks.first(where: { Self.isSimplifiedChineseTrack($0) })
      ?? subtitleTracks.first(where: { Self.isChineseTrack($0) && $0.isExternal })
      ?? subtitleTracks.first(where: { Self.isChineseTrack($0) })
  }

  var englishSubtitleTrack: TrackItem? {
    subtitleTracks.first(where: { Self.isEnglishTrack($0) && $0.isExternal })
      ?? subtitleTracks.first(where: { Self.isEnglishTrack($0) })
  }

  var hasChineseSubtitle: Bool { chineseSubtitleTrack != nil }
  var hasEnglishSubtitle: Bool { englishSubtitleTrack != nil }
  var canShowBilingualSubtitle: Bool {
    guard let zh = chineseSubtitleTrack, let en = englishSubtitleTrack else { return false }
    return zh.id != en.id
  }

  func isSubtitleModeAvailable(_ mode: SubtitleDisplayMode) -> Bool {
    switch mode {
    case .off: return true
    case .chinese: return hasChineseSubtitle
    case .english: return hasEnglishSubtitle
    case .bilingual: return canShowBilingualSubtitle
    }
  }

  private func hideNativeSubtitles(syncVisibility: Bool = true) {
    isSubtitleVisible = false
    bilingualSubtitlesEnabled = false
    selectedSubtitleTrackId = nil
    selectedSecondarySubtitleTrackId = nil
    primarySubText = ""
    secondarySubText = ""
    mpv.setString("sid", "no")
    mpv.setString("secondary-sid", "no")
    if syncVisibility {
      syncMPVSubtitleVisibility()
    }
  }

  private func applySingleNativeSubtitleTrack(_ track: TrackItem?, missingText: String, userInitiated: Bool) {
    guard let track else {
      if userInitiated {
        showOSD(icon: "captions.bubble", text: missingText)
      }
      return
    }
    isSubtitleVisible = true
    bilingualSubtitlesEnabled = false
    selectedSubtitleTrackId = track.id
    selectedSecondarySubtitleTrackId = nil
    secondarySubText = ""
    mpv.setString("secondary-sid", "no")
    mpv.setString("sid", "\(track.id)")
    syncMPVSubtitleVisibility()
    if userInitiated { showControlsTemporarily() }
  }

  func applySubtitleDisplayMode(_ mode: SubtitleDisplayMode, userInitiated: Bool = true) {
    if userInitiated {
      preferredSubtitleMode = mode
      userDidSelectSubtitleModeForCurrentFile = true
    }

    switch mode {
    case .off:
      hideNativeSubtitles()
      if userInitiated { showControlsTemporarily() }

    case .chinese:
      applySingleNativeSubtitleTrack(chineseSubtitleTrack, missingText: "当前视频无中文字幕", userInitiated: userInitiated)

    case .english:
      applySingleNativeSubtitleTrack(englishSubtitleTrack, missingText: "当前视频无英文字幕", userInitiated: userInitiated)

    case .bilingual:
      if let zh = chineseSubtitleTrack, let en = englishSubtitleTrack, zh.id != en.id {
        isSubtitleVisible = true
        selectedSubtitleTrackId = zh.id
        selectedSecondarySubtitleTrackId = en.id
        bilingualSubtitlesEnabled = true
        mpv.setString("sid", "\(zh.id)")
        mpv.setString("secondary-sid", "\(en.id)")
        syncMPVSubtitleVisibility()
        if userInitiated { showControlsTemporarily() }
      } else if !userInitiated {
        if hasChineseSubtitle {
          applySubtitleDisplayMode(.chinese, userInitiated: false)
        } else if hasEnglishSubtitle {
          applySubtitleDisplayMode(.english, userInitiated: false)
        }
      } else {
        showOSD(icon: "captions.bubble", text: "需同时具备中英字幕")
      }
    }
  }

  static func containsCJKText(_ string: String) -> Bool {
    for scalar in string.unicodeScalars {
      let v = scalar.value
      if (0x3400...0x9FFF).contains(v) || (0xF900...0xFAFF).contains(v) {
        return true
      }
    }
    return false
  }

  var currentVideoHasNativeTracksForQuickMode: Bool {
    switch videoQuickSubtitleMode {
    case .off: return true
    case .chinese: return hasChineseSubtitle
    case .english: return hasEnglishSubtitle
    case .bilingual: return canShowBilingualSubtitle
    }
  }

  var usesVideoLiveSubtitleOverlay: Bool {
    !isAudioOnlyMode
      && hasMedia
      && videoQuickSubtitleMode != .off
      && !currentVideoHasNativeTracksForQuickMode
      && (activeTranscriptSession != nil || !transcriptCues.isEmpty || isStartingVideoTranscription)
  }

  var liveVideoSubtitleTexts: (primary: String, secondary: String) {
    guard videoQuickSubtitleMode != .off,
          !transcriptCues.isEmpty else {
      return ("", "")
    }
    let cueID = activeTranscriptCueID ?? TranscriptCue.activeCueID(in: transcriptCues, at: position)
    guard let cueID,
          let cue = transcriptCues.first(where: { $0.id == cueID }),
          position <= cue.endSec + 0.5 else {
      return ("", "")
    }
    let zh = liveSubtitleChineseByCueID[cue.id] ?? ""
    let en = liveSubtitleEnglishByCueID[cue.id] ?? ""

    switch videoQuickSubtitleMode {
    case .off:
      return ("", "")
    case .chinese:
      if !zh.isEmpty { return (zh, "") }
      if failedTranslationCueIDs.contains("zh-Hans::\(cue.id)") { return (cue.text, "") }
      return ("", "")
    case .english:
      if !en.isEmpty { return (en, "") }
      if failedTranslationCueIDs.contains("en::\(cue.id)") { return (cue.text, "") }
      return ("", "")
    case .bilingual:
      if !zh.isEmpty && !en.isEmpty { return (zh, en) }
      if !zh.isEmpty { return (zh, "") }
      if !en.isEmpty { return (en, "") }
      return (cue.text, "")
    }
  }

  func cycleVideoQuickSubtitleMode() {
    let next: SubtitleDisplayMode
    switch videoQuickSubtitleMode {
    case .off: next = .chinese
    case .chinese: next = .english
    case .english: next = .bilingual
    case .bilingual: next = .off
    }
    applyVideoQuickSubtitleMode(next)
  }

  func applyVideoQuickSubtitleMode(_ mode: SubtitleDisplayMode) {
    videoQuickSubtitleMode = mode
    if mode == .off {
      applySubtitleDisplayMode(.off, userInitiated: true)
      return
    }
    if currentVideoHasNativeTracksForQuickMode {
      applySubtitleDisplayMode(mode, userInitiated: true)
      return
    }
    // Hide mpv native subtitles to avoid double rendering while live transcription overlay is active.
    hideNativeSubtitles()
    userDidSelectSubtitleModeForCurrentFile = true

    if activeTranscriptSession == nil && transcriptCues.isEmpty {
      if !seedTranscriptCuesFromExternalSubtitleTrack() {
        startVideoLocalTranscriptionIfNeeded()
      }
    } else {
      enqueuePendingTranslationsForCurrentMode()
    }
    showControlsTemporarily()
  }

  private func seedTranscriptCuesFromExternalSubtitleTrack() -> Bool {
    guard let track = (englishSubtitleTrack ?? chineseSubtitleTrack),
          track.isExternal,
          let rawPath = track.externalFilename?.trimmingCharacters(in: .whitespacesAndNewlines),
          !rawPath.isEmpty else {
      return false
    }
    let localPath = rawPath.hasPrefix("file://") ? (URL(string: rawPath)?.path ?? rawPath) : rawPath
    let lower = localPath.lowercased()
    guard lower.hasSuffix(".vtt") || lower.hasSuffix(".srt"),
          FileManager.default.fileExists(atPath: localPath),
          let rawText = try? String(contentsOfFile: localPath, encoding: .utf8) else {
      return false
    }
    let parsed = AISubtitleService.parseSubtitleCues(rawText)
    let rawCues: [TranscriptCue]
    if !parsed.isEmpty {
      rawCues = parsed.enumerated().map { idx, cue in
        TranscriptCue(
          id: "extsub_\(idx)_\(Int((cue.start * 1000).rounded()))",
          startSec: cue.start,
          endSec: cue.end,
          text: cue.text
        )
      }
    } else {
      let ext = URL(fileURLWithPath: localPath).pathExtension
      rawCues = TranscriptParser.parse(text: rawText, fileExtension: ext).enumerated().map { idx, cue in
        TranscriptCue(
          id: "extsub_\(idx)_\(Int((cue.startSec * 1000).rounded()))",
          startSec: cue.startSec,
          endSec: cue.endSec,
          text: cue.text
        )
      }
    }
    guard !rawCues.isEmpty else { return false }
    var deduped: [TranscriptCue] = []
    deduped.reserveCapacity(rawCues.count)
    for cue in rawCues {
      if let last = deduped.last,
         abs(last.startSec - cue.startSec) < 0.01,
         abs(last.endSec - cue.endSec) < 0.01,
         last.text == cue.text {
        continue
      }
      deduped.append(cue)
    }
    transcriptCues = deduped
    ingestLiveTranscriptCues()
    syncActiveTranscriptCue(at: position)
    return true
  }

  func startVideoLocalTranscriptionIfNeeded() {
    guard !isStartingVideoTranscription,
          activeTranscriptSession == nil else {
      return
    }
    let candidatePlugin: (plugin: InstalledPlugin, actionID: String)? = {
      if let originID = playbackOriginPluginID,
         let p = pluginManager.plugin(for: originID),
         let act = p.manifest.webTranscribeActionID, !act.isEmpty {
        return (p, act)
      }
      for p in pluginManager.plugins {
        if let act = p.manifest.webTranscribeActionID, !act.isEmpty {
          return (p, act)
        }
      }
      return nil
    }()
    guard let target = candidatePlugin else {
      showOSD(icon: "captions.bubble", text: "本地转录服务未就绪")
      return
    }

    let originalAudio = activeWebHandoffAudioURL
      ?? currentFilePath.flatMap { LocalMediaProxyServer.shared.originalURL(for: $0) }
      ?? activeWebHandoffMainStreamURL
      ?? currentFilePath
      ?? ""
    guard !originalAudio.isEmpty else {
      showOSD(icon: "captions.bubble", text: "无法获取视频音频地址")
      return
    }

    let rawAudio: String = {
      let lower = originalAudio.lowercased()
      guard (lower.hasPrefix("http://") || lower.hasPrefix("https://")),
            !LocalMediaProxyServer.isLoopbackURL(originalAudio),
            let url = URL(string: originalAudio),
            !HLSStreamResolver.isHLSURL(url),
            LocalMediaProxyServer.hasActiveSystemProxy(),
            let proxied = LocalMediaProxyServer.shared.register(
              urlString: originalAudio,
              proxy: LocalMediaProxyServer.systemProxySentinel,
              userAgent: nil,
              referrer: activeWebHandoffPageURL
            ) else {
        return originalAudio
      }
      return proxied
    }()

    let ticket = openTicket
    isStartingVideoTranscription = true
    let params: [String: Any] = [
      "mediaId": currentSubtitleCacheKey,
      "audioPathOrUrl": rawAudio,
      "currentSec": max(0, position),
      "durationSec": duration,
      "title": title,
    ]
    Task { @MainActor [weak self] in
      defer { self?.isStartingVideoTranscription = false }
      guard let self else { return }
      do {
        let result = try await self.pluginManager.runAction(
          actionID: target.actionID,
          plugin: target.plugin,
          video: self.playbackOriginVideo,
          params: params
        )
        guard !Task.isCancelled, self.openTicket == ticket, self.hasMedia else { return }
        if let session = result.transcriptSession {
          self.activeTranscriptSession = session
          self.startTranscriptSessionStream(session, ticket: ticket)
        } else {
          let msg = result.message?.trimmingCharacters(in: .whitespacesAndNewlines)
          self.showOSD(icon: "captions.bubble", text: (msg?.isEmpty == false) ? msg! : "本地转录服务未就绪")
        }
      } catch {
        self.showOSD(icon: "exclamationmark.triangle", text: error.localizedDescription)
      }
    }
  }

  func ingestLiveTranscriptCues() {
    for cue in transcriptCues {
      let text = cue.text.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !text.isEmpty else { continue }
      if Self.containsCJKText(text) {
        liveSubtitleChineseByCueID[cue.id] = text
      } else {
        liveSubtitleEnglishByCueID[cue.id] = text
      }
    }
    if !isAudioOnlyMode && videoQuickSubtitleMode != .off {
      enqueuePendingTranslationsForCurrentMode()
    }
  }

  func enqueuePendingTranslationsForCurrentMode() {
    guard !isAudioOnlyMode,
          videoQuickSubtitleMode != .off,
          !transcriptCues.isEmpty else {
      return
    }
    let needZH = (videoQuickSubtitleMode == .chinese || videoQuickSubtitleMode == .bilingual)
    let needEN = (videoQuickSubtitleMode == .english || videoQuickSubtitleMode == .bilingual)

    let activeID = activeTranscriptCueID ?? TranscriptCue.activeCueID(in: transcriptCues, at: position)
    let hasInFlightZH = inFlightTranslationCueIDs.contains { $0.hasPrefix("zh-Hans::") }
    let hasInFlightEN = inFlightTranslationCueIDs.contains { $0.hasPrefix("en::") }

    let allowZH: Bool = {
      guard needZH else { return false }
      if !hasInFlightZH { return true }
      guard let activeID,
            liveSubtitleChineseByCueID[activeID] == nil,
            liveSubtitleEnglishByCueID[activeID] != nil else {
        return false
      }
      let key = "zh-Hans::\(activeID)"
      return !inFlightTranslationCueIDs.contains(key) && !failedTranslationCueIDs.contains(key)
    }()

    let allowEN: Bool = {
      guard needEN else { return false }
      if !hasInFlightEN { return true }
      guard let activeID,
            liveSubtitleEnglishByCueID[activeID] == nil,
            liveSubtitleChineseByCueID[activeID] != nil else {
        return false
      }
      let key = "en::\(activeID)"
      return !inFlightTranslationCueIDs.contains(key) && !failedTranslationCueIDs.contains(key)
    }()

    guard allowZH || allowEN else { return }

    let windowStart = max(0, position - 5)
    let windowEnd = position + 90
    let currentPos = position

    let windowCues = transcriptCues
      .filter { $0.endSec >= windowStart && $0.startSec <= windowEnd }
      .sorted { lhs, rhs in
        func priority(_ cue: TranscriptCue) -> Double {
          if cue.startSec <= currentPos && cue.endSec >= currentPos { return -1 }
          if cue.startSec > currentPos { return cue.startSec - currentPos }
          return 1000 + (currentPos - cue.endSec)
        }
        return priority(lhs) < priority(rhs)
      }

    var toZH: [(cueID: String, text: String)] = []
    var toEN: [(cueID: String, text: String)] = []

    for cue in windowCues {
      let text = cue.text.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !text.isEmpty else { continue }
      if allowZH && toZH.count < 20 && liveSubtitleChineseByCueID[cue.id] == nil,
         let src = liveSubtitleEnglishByCueID[cue.id] {
        let key = "zh-Hans::\(cue.id)"
        if !inFlightTranslationCueIDs.contains(key) && !failedTranslationCueIDs.contains(key) {
          inFlightTranslationCueIDs.insert(key)
          toZH.append((cue.id, src))
        }
      }
      if allowEN && toEN.count < 20 && liveSubtitleEnglishByCueID[cue.id] == nil,
         let src = liveSubtitleChineseByCueID[cue.id] {
        let key = "en::\(cue.id)"
        if !inFlightTranslationCueIDs.contains(key) && !failedTranslationCueIDs.contains(key) {
          inFlightTranslationCueIDs.insert(key)
          toEN.append((cue.id, src))
        }
      }
      if (!allowZH || toZH.count >= 20) && (!allowEN || toEN.count >= 20) {
        break
      }
    }

    if !toZH.isEmpty || !toEN.isEmpty {
      pendingTranslationToChinese.append(contentsOf: toZH)
      pendingTranslationToEnglish.append(contentsOf: toEN)
      translationRequestToken &+= 1
    }
  }

  func releaseInFlightTranslations(cueIDs: [String], targetLang: String) {
    for id in cueIDs {
      inFlightTranslationCueIDs.remove("\(targetLang)::\(id)")
    }
  }

  func handleNativeTranslationFailure(
    items: [(cueID: String, text: String)],
    sourceLang: String,
    targetLang: String
  ) {
    guard !items.isEmpty else { return }
    let ticket = openTicket
    let apiKey = groqAPIKey
    Task { @MainActor [weak self] in
      let translated = await AISubtitleService.translateSubtitleCues(
        items,
        sourceLang: sourceLang,
        targetLang: targetLang,
        groqAPIKey: apiKey
      )
      guard let self, self.openTicket == ticket else { return }
      for item in items {
        let key = "\(targetLang)::\(item.cueID)"
        self.inFlightTranslationCueIDs.remove(key)
        if let value = translated[item.cueID], !value.isEmpty {
          self.applyLiveSubtitleTranslation(cueID: item.cueID, targetLang: targetLang, text: value)
        } else {
          self.failedTranslationCueIDs.insert(key)
        }
      }
      if !self.isAudioOnlyMode && self.videoQuickSubtitleMode != .off && !translated.isEmpty {
        self.enqueuePendingTranslationsForCurrentMode()
      }
    }
  }

  func applyLiveSubtitleTranslation(cueID: String, targetLang: String, text: String) {
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return }
    let key = "\(targetLang)::\(cueID)"
    inFlightTranslationCueIDs.remove(key)
    failedTranslationCueIDs.remove(key)
    if targetLang == "zh-Hans" {
      liveSubtitleChineseByCueID[cueID] = trimmed
    } else if targetLang == "en" {
      liveSubtitleEnglishByCueID[cueID] = trimmed
    }
  }

  func handleTrackListUpdated() {
    if !isAudioOnlyMode && videoQuickSubtitleMode != .off {
      if currentVideoHasNativeTracksForQuickMode {
        applySubtitleDisplayMode(videoQuickSubtitleMode, userInitiated: false)
      } else if transcriptCues.isEmpty && activeTranscriptSession == nil {
        _ = seedTranscriptCuesFromExternalSubtitleTrack()
      }
      syncMPVSubtitleVisibility()
      updateSleepAssertion()
      maybeFetchNowPlayingArtwork()
      return
    }
    if !isAudioOnlyMode && !userDidSelectSubtitleModeForCurrentFile
      && videoQuickSubtitleMode == .off
      && (activeWebSession != nil || playbackOriginPluginID != nil) {
      if selectedSubtitleTrackId != nil || selectedSecondarySubtitleTrackId != nil || isSubtitleVisible {
        hideNativeSubtitles(syncVisibility: false)
      }
      syncMPVSubtitleVisibility()
      updateSleepAssertion()
      maybeFetchNowPlayingArtwork()
      return
    }
    if !userDidSelectSubtitleModeForCurrentFile && !subtitleTracks.isEmpty {
      func applySingleIfNeeded(_ mode: SubtitleDisplayMode, track: TrackItem) {
        if selectedSubtitleTrackId != track.id || selectedSecondarySubtitleTrackId != nil || !isSubtitleVisible || bilingualSubtitlesEnabled {
          applySubtitleDisplayMode(mode, userInitiated: false)
        }
      }
      switch preferredSubtitleMode {
      case .off:
        if selectedSubtitleTrackId != nil || isSubtitleVisible {
          applySubtitleDisplayMode(.off, userInitiated: false)
        }
      case .chinese:
        if let zh = chineseSubtitleTrack {
          applySingleIfNeeded(.chinese, track: zh)
        } else if let en = englishSubtitleTrack {
          applySingleIfNeeded(.english, track: en)
        }
      case .english:
        if let en = englishSubtitleTrack {
          applySingleIfNeeded(.english, track: en)
        } else if let zh = chineseSubtitleTrack {
          applySingleIfNeeded(.chinese, track: zh)
        }
      case .bilingual:
        if let zh = chineseSubtitleTrack, let en = englishSubtitleTrack, zh.id != en.id {
          if selectedSubtitleTrackId != zh.id || selectedSecondarySubtitleTrackId != en.id || !isSubtitleVisible || !bilingualSubtitlesEnabled {
            applySubtitleDisplayMode(.bilingual, userInitiated: false)
          }
        } else if let zh = chineseSubtitleTrack {
          applySingleIfNeeded(.chinese, track: zh)
        } else if let en = englishSubtitleTrack {
          applySingleIfNeeded(.english, track: en)
        }
      }
    } else if pendingLocalBilingualAutoSub, selectedSubtitleTrackId != nil, subtitleTracks.count >= 2 {
      pendingLocalBilingualAutoSub = false
      if bilingualSubtitlesEnabled,
         selectedSecondarySubtitleTrackId == nil,
         let secondary = pickComplementarySecondarySubtitleTrack(excluding: selectedSubtitleTrackId) {
        selectSecondarySubtitleTrack(secondary.id)
      }
    }
    syncMPVSubtitleVisibility()
    updateSleepAssertion()
    maybeFetchNowPlayingArtwork()
  }

  private func pickComplementarySecondarySubtitleTrack(excluding primaryId: Int?) -> TrackItem? {
    let others = subtitleTracks.filter { $0.id != primaryId }
    guard !others.isEmpty else { return nil }

    func isChinese(_ lang: String) -> Bool {
      lang == "zh" || lang == "zho" || lang == "chi" || lang == "chs" || lang == "cht" || lang.hasPrefix("zh-")
    }
    func isEnglish(_ lang: String) -> Bool {
      lang == "en" || lang == "eng" || lang.hasPrefix("en-")
    }

    let primaryLang = subtitleTracks.first(where: { $0.id == primaryId })?.lang?.lowercased() ?? ""
    if isChinese(primaryLang) {
      return others.first(where: { isEnglish($0.lang?.lowercased() ?? "") }) ?? others.first
    }
    if isEnglish(primaryLang) {
      let zhPrefs = ["zh-cn", "zh-hans", "zh", "zh-tw", "zh-hk", "zh-hant", "zho", "chi"]
      for pref in zhPrefs {
        if let match = others.first(where: {
          let lang = $0.lang?.lowercased() ?? ""
          return lang == pref || (pref == "zh" && lang.hasPrefix("zh-"))
        }) {
          return match
        }
      }
      return others.first(where: { isChinese($0.lang?.lowercased() ?? "") }) ?? others.first
    }
    return others.first(where: { isEnglish($0.lang?.lowercased() ?? "") })
      ?? others.first(where: { isChinese($0.lang?.lowercased() ?? "") })
      ?? others.first
  }

  func cycleAudioTrack() {
    guard hasMedia else { return }
    mpv.command(["cycle", "audio"])
    showControlsTemporarily()
  }

  func cycleSubtitleTrack() {
    guard hasMedia else { return }
    mpv.command(["cycle", "sub"])
    showControlsTemporarily()
  }

  func toggleSubtitleVisibility() {
    guard hasMedia else { return }
    userDidSelectSubtitleModeForCurrentFile = true
    isSubtitleVisible.toggle()
    syncMPVSubtitleVisibility()
    showControlsTemporarily()
  }

  func adjustSubDelay(by delta: Double) {
    guard hasMedia else { return }
    let next = ((subDelay + delta) * 10).rounded() / 10
    subDelay = next
    mpv.setDouble("sub-delay", next)
    showControlsTemporarily()
  }

  func resetSubDelay() {
    guard hasMedia else { return }
    subDelay = 0
    mpv.setDouble("sub-delay", 0)
    showControlsTemporarily()
  }

  func adjustAudioDelay(by delta: Double) {
    guard hasMedia else { return }
    let next = ((audioDelay + delta) * 10).rounded() / 10
    audioDelay = next
    mpv.setDouble("audio-delay", next)
    showControlsTemporarily()
  }

  func resetAudioDelay() {
    guard hasMedia else { return }
    audioDelay = 0
    mpv.setDouble("audio-delay", 0)
    showControlsTemporarily()
  }

  func loadExternalSubtitles(_ urls: [URL]) {
    guard hasMedia else { return }
    if isAudioOnlyMode, let transcriptURL = urls.first(where: { Self.isAudioTranscriptURL($0) }) {
      loadTranscriptFromLocalFile(transcriptURL)
    }
    let subPaths = urls
      .filter { DirectoryScanner.isSubtitleURL($0) }
      .map { $0.isFileURL ? $0.path : $0.absoluteString }
      .filter { !$0.isEmpty }
    for path in subPaths {
      mpv.command(["sub-add", path, "select"])
    }
    if !subPaths.isEmpty && !isSubtitleVisible {
      isSubtitleVisible = true
      syncMPVSubtitleVisibility()
    }
    showControlsTemporarily()
  }

  func presentOpenSubtitlePanel() {
    guard hasMedia else { return }
    let panel = NSOpenPanel()
    panel.allowsMultipleSelection = true
    panel.canChooseDirectories = false
    panel.canChooseFiles = true
    let subTypes = DirectoryScanner.subtitleExtensions.compactMap { UTType(filenameExtension: $0) }
    if !subTypes.isEmpty {
      panel.allowedContentTypes = subTypes
    }
    if panel.runModal() == .OK {
      loadExternalSubtitles(panel.urls)
    }
  }

  func updateSubtitleStyle(_ transform: (inout SubtitleStyle) -> Void) {
    transform(&subtitleStyle)
    subtitleStyle.save()
    mpv.applySubtitleStyle(subtitleStyle)
  }

  func resetSubtitleStyle() {
    subtitleStyle = SubtitleStyle()
    subtitleStyle.save()
    mpv.applySubtitleStyle(subtitleStyle)
  }
}
