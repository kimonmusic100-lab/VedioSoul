import AppKit
import Foundation
import CMPV

extension PlayerModel {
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
        let clamped = max(0, pos)
        position = clamped
        syncActiveTranscriptCue(at: clamped)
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
        audioStageMetadata?.title = mediaTitle
        recordCurrentFileInHistory(forceSave: false)
        pushNowPlaying(force: true)
      }
    case ("eof-reached", .flag(let eof)):
      if eof && resumePlayback {
        mpv.deleteWatchLater()
        recordCurrentFileInHistory(forceSave: true)
      }
    case ("idle-active", .flag(let idle)):
      if idle && isLoadingMedia {
        return
      }
      let wasPlaying = hasMedia
      hasMedia = !idle
      if idle {
        isLoadingMedia = false
        primarySubText = ""
        secondarySubText = ""
        resetAudioStageState()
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
    case ("path", .string(let rawPath)):
      let path = LocalMediaProxyServer.shared.originalURL(for: rawPath) ?? rawPath
      let previousPath = currentFilePath
      currentFilePath = path
      if let previousPath, previousPath != path {
        isLoadingMedia = true
        if playbackOriginPluginID == nil {
          handlePlaylistAutoAdvanceToPath(path)
        }
      }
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
      let wasAudioOnly = isAudioOnlyMode
      hasLoadedTrackList = true
      hasVideoTrack = tracks.contains { $0.type == .video && !$0.isAlbumArt }
      audioTracks = tracks.filter { $0.type == .audio }
      subtitleTracks = tracks.filter { $0.type == .sub }
      selectedAudioTrackId = audioTracks.first(where: { $0.isSelected })?.id
      selectedSubtitleTrackId = subtitleTracks.first(where: { $0.isSelected && ($0.mainSelection ?? 0) == 0 })?.id
      selectedSecondarySubtitleTrackId = subtitleTracks.first(where: { $0.isSelected && $0.mainSelection == 1 })?.id
      handleTrackListUpdated()
      if !wasAudioOnly && isAudioOnlyMode && transcriptCues.isEmpty && activeTranscriptSession == nil {
        let localURL = currentFilePath.flatMap { $0.contains("://") ? nil : URL(fileURLWithPath: $0) }
        loadAudioStageAssetsIfNeeded(ticket: openTicket, localURL: localURL)
      }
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
    if isWaitingForInitialTranscript, let session = activeTranscriptSession, position > 3 {
      notifyTranscriptSessionFocus(session, currentSec: position, immediate: true)
    }
    recordCurrentFileInHistory(forceSave: true)
    guard let currentPath = currentFilePath else { return }

    let isStream = currentPath.contains("://")
    let localFileURL = isStream ? nil : URL(fileURLWithPath: currentPath)
    let expectedPath = isStream ? currentPath : URL(fileURLWithPath: currentPath).standardizedFileURL.path
    let cacheKey = currentSubtitleCacheKey

    DispatchQueue.global(qos: .userInitiated).async { [weak self] in
      let localMatches = localFileURL.map { DirectoryScanner.matchingExternalSubtitles(for: $0) } ?? []
      let aiCached = AISubtitleService.cachedSubtitleFiles(cacheKey: cacheKey, localFileURL: localFileURL)
      guard !localMatches.isEmpty || !aiCached.isEmpty else { return }

      DispatchQueue.main.async {
        guard let self, let latest = self.currentFilePath else { return }
        let latestExpected = latest.contains("://")
          ? latest
          : URL(fileURLWithPath: latest).standardizedFileURL.path
        guard latestExpected == expectedPath else { return }

        if !localMatches.isEmpty {
          self.mpv.addExternalSubtitlesIfMissing(localMatches, expectedCurrentPath: expectedPath)
        }
        for sub in aiCached {
          self.mpv.addExternalSubtitle(
            path: sub.path,
            title: sub.title,
            lang: sub.lang,
            expectedCurrentPath: expectedPath
          )
        }
      }
    }
  }

  func mpvDidEndFile(reason: mpv_end_file_reason) {
    isLoadingMedia = false
    if reason == MPV_END_FILE_REASON_ERROR {
      if handleWebHandoffLoadFailureIfNeeded() {
        return
      }
      Log.error("Playback ended with error")
      showOSD(icon: "exclamationmark.triangle", text: "无法加载媒体文件")
    }
  }

  func mpvDidShutdown() {
    hasMedia = false
  }
}
