import Foundation

enum PluginCapability: String, Codable, Hashable, Sendable {
  case urlOpener
  case channel
}

struct PluginBrand: Equatable, Sendable {
  let displayName: String
  let wordmark: String
  let primaryHex: UInt32
  let secondaryHex: UInt32
}

extension PluginBrand: Codable {
  private enum CodingKeys: String, CodingKey {
    case displayName, wordmark, primaryHex, secondaryHex
  }

  init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    displayName = try container.decode(String.self, forKey: .displayName)
    wordmark = (try? container.decode(String.self, forKey: .wordmark)) ?? displayName
    primaryHex = Self.decodeHex(container: container, key: .primaryHex) ?? 0xD9D0C3
    secondaryHex = Self.decodeHex(container: container, key: .secondaryHex) ?? 0x1F363C
  }

  func encode(to encoder: Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    try container.encode(displayName, forKey: .displayName)
    try container.encode(wordmark, forKey: .wordmark)
    try container.encode(primaryHex, forKey: .primaryHex)
    try container.encode(secondaryHex, forKey: .secondaryHex)
  }

  private static func decodeHex(
    container: KeyedDecodingContainer<CodingKeys>,
    key: CodingKeys
  ) -> UInt32? {
    if let intVal = try? container.decode(UInt32.self, forKey: key) {
      return intVal
    }
    guard var raw = try? container.decode(String.self, forKey: key) else { return nil }
    raw = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    if raw.hasPrefix("#") { raw.removeFirst() }
    if raw.hasPrefix("0x") || raw.hasPrefix("0X") { raw = String(raw.dropFirst(2)) }
    return UInt32(raw, radix: 16)
  }
}

struct PluginFilter: Identifiable, Hashable, Codable, Sendable {
  let id: String
  let title: String
}

struct PluginManifest: Codable, Equatable, Sendable {
  let id: String
  let name: String
  let version: String
  let description: String?
  let capabilities: [PluginCapability]
  let executable: String
  let brand: PluginBrand?
  let filters: [PluginFilter]?
  let urlPlaceholder: String?

  var effectiveBrand: PluginBrand {
    brand ?? PluginBrand(
      displayName: name,
      wordmark: String(name.prefix(14)),
      primaryHex: 0xD9D0C3,
      secondaryHex: 0x1F363C
    )
  }

  var effectiveFilters: [PluginFilter] {
    if let filters, !filters.isEmpty { return filters }
    return [PluginFilter(id: "default", title: "全部")]
  }
}

struct InstalledPlugin: Identifiable, Equatable, Sendable {
  let manifest: PluginManifest
  let directoryURL: URL
  let executableURL: URL
  var isEnabled: Bool

  var id: String { manifest.id }
}

struct PluginVideoItem: Identifiable, Codable, Equatable, Sendable {
  let id: String
  let title: String
  let presenter: String?
  let duration: Double?
  let thumbnailURL: String?
  let heroImageURL: String?
  let canonicalURL: String
  let summary: String?
  let context: String?
  let topics: [String]?

  var parsedThumbnailURL: URL? { thumbnailURL.flatMap(URL.init(string:)) }
  var parsedHeroImageURL: URL? { heroImageURL.flatMap(URL.init(string:)) ?? parsedThumbnailURL }
  var resolvedPresenter: String {
    let trimmed = presenter?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    return trimmed.isEmpty ? "视频" : trimmed
  }
}

struct PluginFeedPage: Codable, Sendable {
  let videos: [PluginVideoItem]
  let nextCursor: String?
  let hasNextPage: Bool?
  let totalCount: Int?
  let error: String?
}

struct PluginResolvedPlayback: Codable, Sendable {
  let streamURL: String?
  let title: String?
  let referrer: String?
  let userAgent: String?
  let proxy: String?
  let error: String?
}

enum PluginError: LocalizedError {
  case invalidManifest
  case missingExecutable
  case invalidOutput
  case pluginMessage(String)

  var errorDescription: String? {
    switch self {
    case .invalidManifest:
      return "插件缺少有效的 manifest.json"
    case .missingExecutable:
      return "插件缺少可执行入口文件"
    case .invalidOutput:
      return "插件返回数据格式无效"
    case .pluginMessage(let message):
      return message
    }
  }
}
