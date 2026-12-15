import Foundation

struct PlaylistItem: Identifiable, Equatable {
  let id: Int
  let index: Int
  let filename: String
  let title: String?
  let isCurrent: Bool
  let isPlaying: Bool

  var displayName: String {
    if let title, !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
      return title
    }
    if filename.contains("://"), let url = URL(string: filename), !url.isFileURL {
      let last = url.lastPathComponent
      return (last.isEmpty || last == "/") ? (url.host ?? filename) : last
    }
    return URL(fileURLWithPath: filename).lastPathComponent
  }
}

enum LoopMode: String {
  case none
  case playlist
  case file

  var next: LoopMode {
    switch self {
    case .none: return .playlist
    case .playlist: return .file
    case .file: return .none
    }
  }

  var symbolName: String {
    switch self {
    case .none: return "repeat"
    case .playlist: return "repeat"
    case .file: return "repeat.1"
    }
  }

  var label: String {
    switch self {
    case .none: return "不循环"
    case .playlist: return "列表循环"
    case .file: return "单曲循环"
    }
  }
}
