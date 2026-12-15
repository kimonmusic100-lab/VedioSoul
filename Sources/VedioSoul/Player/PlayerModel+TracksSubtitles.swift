import AppKit
import Foundation
import UniformTypeIdentifiers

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
    showControlsTemporarily()
  }

  func selectSecondarySubtitleTrack(_ id: Int?) {
    guard id == nil || id != selectedSubtitleTrackId else { return }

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

  func handleTrackListUpdated() {
    if pendingLocalBilingualAutoSub, selectedSubtitleTrackId != nil, subtitleTracks.count >= 2 {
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
