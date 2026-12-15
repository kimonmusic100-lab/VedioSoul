import Foundation

struct HistoryItem: Identifiable, Codable, Equatable {
  let path: String
  var title: String
  var lastPosition: Double
  var duration: Double
  var lastPlayedAt: Date

  var id: String { path }

  var progress: Double {
    guard duration > 0 else { return 0 }
    return min(max(lastPosition / duration, 0), 1)
  }

  var isFinished: Bool {
    duration > 15 && (lastPosition >= duration - 5 || progress >= 0.96)
  }

  var isStreamPath: Bool {
    path.contains("://")
  }

  var fileExists: Bool {
    isStreamPath || FileManager.default.fileExists(atPath: path)
  }

  var displayName: String {
    let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
    if !trimmed.isEmpty { return trimmed }
    if isStreamPath, let url = URL(string: path) {
      let last = url.lastPathComponent
      return (last.isEmpty || last == "/") ? (url.host ?? path) : last
    }
    return URL(fileURLWithPath: path).lastPathComponent
  }
}

enum HistoryStore {
  static let maxItems = 200

  static var appSupportDir: URL {
    let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
      ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
    let dir = base.appendingPathComponent("VedioSoul", isDirectory: true)
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return dir
  }

  static var watchLaterDir: URL {
    let dir = appSupportDir.appendingPathComponent("watch_later", isDirectory: true)
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return dir
  }

  static var historyFileURL: URL {
    appSupportDir.appendingPathComponent("history.json")
  }

  static func load() -> [HistoryItem] {
    guard let data = try? Data(contentsOf: historyFileURL) else { return [] }
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    let items = (try? decoder.decode([HistoryItem].self, from: data)) ?? []
    return items.sorted { $0.lastPlayedAt > $1.lastPlayedAt }
  }

  static func save(_ items: [HistoryItem]) {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    encoder.dateEncodingStrategy = .iso8601
    guard let data = try? encoder.encode(items) else { return }
    try? data.write(to: historyFileURL, options: .atomic)
  }

  static func clearWatchLaterDirectory() {
    let fm = FileManager.default
    let dir = watchLaterDir
    guard let entries = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else { return }
    for entry in entries {
      try? fm.removeItem(at: entry)
    }
  }
}
