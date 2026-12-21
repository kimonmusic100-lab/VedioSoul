import Foundation

enum InputAction: Codable, Equatable, Hashable {
  case togglePause
  case seekBackward(Double)
  case seekForward(Double)
  case volumeUp(Double)
  case volumeDown(Double)
  case toggleMute
  case toggleFullscreen
  case toggleSubtitleVisibility
  case subDelayBackward
  case subDelayForward
  case previousPlaylistItem
  case nextPlaylistItem
  case previousChapter
  case nextChapter
  case speedDown
  case speedUp
  case speedReset
  case cycleAudioTrack
  case cycleSubtitleTrack
  case togglePlaylist
  case toggleTracks
  case toggleHistory
  case rotateVideoClockwise
  case rawMPV(String)

  var displayName: String {
    switch self {
    case .togglePause: return "播放 / 暂停"
    case .seekBackward(let s): return "快退 \(Self.formatNum(s)) 秒"
    case .seekForward(let s): return "快进 \(Self.formatNum(s)) 秒"
    case .volumeUp(let v): return "音量 +\(Self.formatNum(v))"
    case .volumeDown(let v): return "音量 -\(Self.formatNum(v))"
    case .toggleMute: return "静音 / 取消静音"
    case .toggleFullscreen: return "切换全屏"
    case .toggleSubtitleVisibility: return "显示 / 隐藏字幕"
    case .subDelayBackward: return "字幕延迟 -0.1s"
    case .subDelayForward: return "字幕延迟 +0.1s"
    case .previousPlaylistItem: return "上一个视频"
    case .nextPlaylistItem: return "下一个视频"
    case .previousChapter: return "上一章"
    case .nextChapter: return "下一章"
    case .speedDown: return "减速 -0.25x"
    case .speedUp: return "加速 +0.25x"
    case .speedReset: return "恢复 1.0x 倍速"
    case .cycleAudioTrack: return "切换音轨"
    case .cycleSubtitleTrack: return "切换字幕轨"
    case .togglePlaylist: return "播放列表面板"
    case .toggleTracks: return "轨道与字幕面板"
    case .toggleHistory: return "播放历史面板"
    case .rotateVideoClockwise: return "顺时针旋转 90°"
    case .rawMPV(let cmd): return "mpv: \(cmd)"
    }
  }

  var mpvCommandLine: String {
    switch self {
    case .togglePause: return "cycle pause"
    case .seekBackward(let s): return "seek -\(Self.formatNum(s))"
    case .seekForward(let s): return "seek \(Self.formatNum(s))"
    case .volumeUp(let v): return "add volume \(Self.formatNum(v))"
    case .volumeDown(let v): return "add volume -\(Self.formatNum(v))"
    case .toggleMute: return "cycle mute"
    case .toggleFullscreen: return "cycle fullscreen"
    case .toggleSubtitleVisibility: return "cycle sub-visibility"
    case .subDelayBackward: return "add sub-delay -0.1"
    case .subDelayForward: return "add sub-delay 0.1"
    case .previousPlaylistItem: return "playlist-prev"
    case .nextPlaylistItem: return "playlist-next"
    case .previousChapter: return "add chapter -1"
    case .nextChapter: return "add chapter 1"
    case .speedDown: return "add speed -0.25"
    case .speedUp: return "add speed 0.25"
    case .speedReset: return "set speed 1.0"
    case .cycleAudioTrack: return "cycle audio"
    case .cycleSubtitleTrack: return "cycle sub"
    case .togglePlaylist: return "script-message toggle-playlist"
    case .toggleTracks: return "script-message toggle-tracks"
    case .toggleHistory: return "script-message toggle-history"
    case .rotateVideoClockwise: return "script-message rotate-cw"
    case .rawMPV(let cmd): return cmd
    }
  }

  static var presetActions: [InputAction] {
    [
      .togglePause,
      .seekBackward(5),
      .seekForward(5),
      .seekBackward(30),
      .seekForward(30),
      .volumeUp(5),
      .volumeDown(5),
      .toggleMute,
      .toggleFullscreen,
      .toggleSubtitleVisibility,
      .subDelayBackward,
      .subDelayForward,
      .speedDown,
      .speedUp,
      .speedReset,
      .previousPlaylistItem,
      .nextPlaylistItem,
      .previousChapter,
      .nextChapter,
      .cycleAudioTrack,
      .cycleSubtitleTrack,
      .togglePlaylist,
      .toggleTracks,
      .toggleHistory,
      .rotateVideoClockwise
    ]
  }

  static func fromMPVCommandLine(_ line: String) -> InputAction? {
    let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return nil }
    let tokens = trimmed.split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
    guard let cmd = tokens.first else { return nil }

    switch (cmd, tokens.dropFirst().first, tokens.dropFirst(2).first) {
    case ("cycle", "pause", _): return .togglePause
    case ("cycle", "mute", _): return .toggleMute
    case ("cycle", "fullscreen", _): return .toggleFullscreen
    case ("cycle", "sub-visibility", _): return .toggleSubtitleVisibility
    case ("cycle", "audio", _): return .cycleAudioTrack
    case ("cycle", "sub", _): return .cycleSubtitleTrack
    case ("playlist-prev", _, _): return .previousPlaylistItem
    case ("playlist-next", _, _): return .nextPlaylistItem
    case ("seek", let valStr?, _):
      if let val = Double(valStr) {
        return val < 0 ? .seekBackward(abs(val)) : .seekForward(val)
      }
      return .rawMPV(trimmed)
    case ("add", "volume", let valStr?):
      if let val = Double(valStr) {
        return val < 0 ? .volumeDown(abs(val)) : .volumeUp(val)
      }
      return .rawMPV(trimmed)
    case ("add", "sub-delay", let valStr?):
      if let val = Double(valStr) {
        return val < 0 ? .subDelayBackward : .subDelayForward
      }
      return .rawMPV(trimmed)
    case ("add", "speed", let valStr?):
      if let val = Double(valStr) {
        return val < 0 ? .speedDown : .speedUp
      }
      return .rawMPV(trimmed)
    case ("add", "chapter", let valStr?):
      if let val = Int(valStr) {
        return val < 0 ? .previousChapter : .nextChapter
      }
      return .rawMPV(trimmed)
    case ("set", "speed", "1"), ("set", "speed", "1.0"):
      return .speedReset
    case ("script-message", "toggle-playlist", _): return .togglePlaylist
    case ("script-message", "toggle-tracks", _): return .toggleTracks
    case ("script-message", "toggle-history", _): return .toggleHistory
    case ("script-message", "rotate-cw", _): return .rotateVideoClockwise
    default:
      return .rawMPV(trimmed)
    }
  }

  private static func formatNum(_ v: Double) -> String {
    v.truncatingRemainder(dividingBy: 1) == 0 ? String(format: "%.0f", v) : String(format: "%.2g", v)
  }
}

struct KeyBinding: Identifiable, Codable, Equatable {
  var id: UUID = UUID()
  var key: String
  var action: InputAction
}

enum ScrollGestureAction: String, Codable, Equatable, CaseIterable {
  case seek
  case volume
  case none

  var label: String {
    switch self {
    case .seek: return "快进/快退"
    case .volume: return "调节音量"
    case .none: return "关闭"
    }
  }
}

enum PinchGestureAction: String, Codable, Equatable, CaseIterable {
  case toggleFullscreen
  case none

  var label: String {
    switch self {
    case .toggleFullscreen: return "切换全屏"
    case .none: return "关闭"
    }
  }
}

enum ClickGestureAction: String, Codable, Equatable, CaseIterable {
  case hideUI
  case togglePause
  case none

  var label: String {
    switch self {
    case .hideUI: return "隐藏界面"
    case .togglePause: return "播放/暂停"
    case .none: return "无操作"
    }
  }
}

enum DoubleClickGestureAction: String, Codable, Equatable, CaseIterable {
  case toggleFullscreen
  case togglePause
  case none

  var label: String {
    switch self {
    case .toggleFullscreen: return "切换全屏"
    case .togglePause: return "播放/暂停"
    case .none: return "无操作"
    }
  }
}

struct GestureConfig: Codable, Equatable {
  var horizontalScroll: ScrollGestureAction = .seek
  var verticalScroll: ScrollGestureAction = .volume
  var pinch: PinchGestureAction = .toggleFullscreen
  var singleClick: ClickGestureAction = .hideUI
  var doubleClick: DoubleClickGestureAction = .toggleFullscreen
  var scrollSensitivity: Double = 1.0
  var invertScrollDirection: Bool = false
}

struct InputConfig: Codable, Equatable {
  var keyBindings: [KeyBinding]
  var gestures: GestureConfig
  var enableThumbnailPreview: Bool

  static let defaultKeyBindings: [KeyBinding] = [
    KeyBinding(key: "SPACE", action: .togglePause),
    KeyBinding(key: "LEFT", action: .seekBackward(5)),
    KeyBinding(key: "RIGHT", action: .seekForward(5)),
    KeyBinding(key: "UP", action: .volumeUp(5)),
    KeyBinding(key: "DOWN", action: .volumeDown(5)),
    KeyBinding(key: "m", action: .toggleMute),
    KeyBinding(key: "f", action: .toggleFullscreen),
    KeyBinding(key: "v", action: .toggleSubtitleVisibility),
    KeyBinding(key: "z", action: .subDelayBackward),
    KeyBinding(key: "x", action: .subDelayForward),
    KeyBinding(key: "[", action: .speedDown),
    KeyBinding(key: "]", action: .speedUp),
    KeyBinding(key: "BS", action: .speedReset)
  ]

  static var `default`: InputConfig {
    InputConfig(
      keyBindings: defaultKeyBindings,
      gestures: GestureConfig(),
      enableThumbnailPreview: true
    )
  }

  private static var configFileURL: URL {
    HistoryStore.appSupportDir.appendingPathComponent("input_config.json")
  }

  static func load() -> InputConfig {
    guard let data = try? Data(contentsOf: configFileURL),
          let decoded = try? JSONDecoder().decode(InputConfig.self, from: data) else {
      return .default
    }
    return decoded
  }

  func save() {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    guard let data = try? encoder.encode(self) else { return }
    try? data.write(to: Self.configFileURL, options: .atomic)
  }

  func exportInputConf() -> String {
    let header = "# VedioSoul input.conf\n"
    let lines = keyBindings.map { "\($0.key) \($0.action.mpvCommandLine)" }
    return header + lines.joined(separator: "\n") + "\n"
  }

  static func importInputConf(_ text: String) -> [KeyBinding] {
    var result: [KeyBinding] = []
    for rawLine in text.components(separatedBy: .newlines) {
      let stripped = rawLine.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? ""
      let trimmed = stripped.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !trimmed.isEmpty else { continue }
      let parts = trimmed.split(maxSplits: 1, whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
      guard parts.count == 2 else { continue }
      let key = parts[0].trimmingCharacters(in: .whitespacesAndNewlines)
      let cmd = parts[1].trimmingCharacters(in: .whitespacesAndNewlines)
      guard !key.isEmpty, let action = InputAction.fromMPVCommandLine(cmd) else { continue }
      result.append(KeyBinding(key: key, action: action))
    }
    return result
  }
}
