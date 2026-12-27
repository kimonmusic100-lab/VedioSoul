import Foundation

enum PluginCapability: String, Codable, Hashable, Sendable {
  case urlOpener
  case channel
}

enum PluginFeedLayout: String, Codable, Equatable, Sendable {
  case grid
  case list
  case groupedList
  case editorial
}

enum PluginHomePreviewStyle: String, Codable, Equatable, Sendable {
  case backdrop
  case coverFlow
}

struct PluginBrand: Equatable, Sendable {
  let displayName: String
  let wordmark: String
  let primaryHex: UInt32
  let secondaryHex: UInt32
  let logoFile: String?

  init(
    displayName: String,
    wordmark: String,
    primaryHex: UInt32,
    secondaryHex: UInt32,
    logoFile: String? = nil
  ) {
    self.displayName = displayName
    self.wordmark = wordmark
    self.primaryHex = primaryHex
    self.secondaryHex = secondaryHex
    self.logoFile = logoFile
  }
}

extension PluginBrand: Codable {
  private enum CodingKeys: String, CodingKey {
    case displayName, wordmark, primaryHex, secondaryHex, logoFile
  }

  init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    displayName = try container.decode(String.self, forKey: .displayName)
    wordmark = (try? container.decode(String.self, forKey: .wordmark)) ?? displayName
    primaryHex = Self.decodeHex(container: container, key: .primaryHex) ?? 0xD9D0C3
    secondaryHex = Self.decodeHex(container: container, key: .secondaryHex) ?? 0x1F363C
    logoFile = try? container.decode(String.self, forKey: .logoFile)
  }

  func encode(to encoder: Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    try container.encode(displayName, forKey: .displayName)
    try container.encode(wordmark, forKey: .wordmark)
    try container.encode(primaryHex, forKey: .primaryHex)
    try container.encode(secondaryHex, forKey: .secondaryHex)
    try container.encodeIfPresent(logoFile, forKey: .logoFile)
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
  let mode: String?
  let parent: String?
  let icon: String?
  let iconOnly: Bool?

  init(
    id: String,
    title: String,
    mode: String? = nil,
    parent: String? = nil,
    icon: String? = nil,
    iconOnly: Bool? = nil
  ) {
    self.id = id
    self.title = title
    self.mode = mode
    self.parent = parent
    self.icon = icon
    self.iconOnly = iconOnly
  }
}

struct PluginActionConfirmation: Hashable, Codable, Sendable {
  let title: String
  let message: String?
  let confirmTitle: String?
  let checkboxTitle: String?
  let checkboxDefault: Bool?
  let checkboxDisabled: Bool?
  let checkboxParamKey: String?
}

struct PluginActionInputPrompt: Hashable, Codable, Sendable {
  let title: String
  let placeholder: String?
  let confirmTitle: String?
  let inputParamKey: String?
  let auxiliaryActionID: String?
  let auxiliaryIcon: String?
  let auxiliaryTooltip: String?
}

struct PluginActionFilePicker: Hashable, Codable, Sendable {
  let title: String?
  let prompt: String?
  let allowedExtensions: [String]?
  let allowMultiple: Bool?
  let canChooseDirectories: Bool?
  let paramKey: String?
}

struct PluginAction: Identifiable, Hashable, Codable, Sendable {
  let id: String
  let title: String
  let icon: String?
  let iconOnly: Bool?
  let destructive: Bool?
  let confirmation: PluginActionConfirmation?
  let inputPrompt: PluginActionInputPrompt?
  let filePicker: PluginActionFilePicker?

  init(
    id: String,
    title: String,
    icon: String? = nil,
    destructive: Bool? = nil,
    confirmation: PluginActionConfirmation? = nil,
    inputPrompt: PluginActionInputPrompt? = nil,
    filePicker: PluginActionFilePicker? = nil,
    iconOnly: Bool? = nil
  ) {
    self.id = id
    self.title = title
    self.icon = icon
    self.iconOnly = iconOnly
    self.destructive = destructive
    self.confirmation = confirmation
    self.inputPrompt = inputPrompt
    self.filePicker = filePicker
  }
}

struct PluginSettingOption: Identifiable, Hashable, Codable, Sendable {
  let id: String
  let title: String
  let subtitle: String?
  let badge: String?
  let usesCloudAPI: Bool?
}

struct PluginInstallSetup: Hashable, Codable, Sendable {
  let title: String
  let actionID: String
  let paramKey: String?
  let defaultValue: String?
  let confirmTitle: String?
  let options: [PluginSettingOption]
}

struct PluginSettingField: Identifiable, Hashable, Codable, Sendable {
  let id: String
  let title: String
  let kind: String
  let boolValue: Bool?
  let stringValue: String?
  let actionID: String?
  let secondaryActionID: String?
  let buttonTitle: String?
  let secondaryButtonTitle: String?
  let options: [PluginSettingOption]?
  let revealsAPIKeysForValue: String?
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
  let channelActions: [PluginAction]?
  let statusAction: PluginAction?
  let itemActions: [PluginAction]?
  let folderAction: PluginAction?
  let refreshAction: PluginAction?
  let clearAction: PluginAction?
  let embeddedPlayer: Bool?
  let layout: PluginFeedLayout?
  let listSectionTitle: String?
  let homePreviewStyle: PluginHomePreviewStyle?
  let homePreviewFilterID: String?
  let defaultFilterID: String?
  let compactBackButton: Bool?
  let inlineFiltersInTopBar: Bool?
  let hideHistoryToolbarButton: Bool?
  let hideSectionToolbar: Bool?
  let webAllowedHosts: [String]?
  let webSubscribeActionID: String?
  let webFavoriteActionID: String?
  let webTranscribeActionID: String?
  let installSetup: PluginInstallSetup?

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

  var primaryFilters: [PluginFilter] {
    effectiveFilters.filter { $0.parent == nil }
  }

  var hasHierarchicalFilters: Bool {
    effectiveFilters.contains { $0.parent != nil }
  }

  func childFilters(for parentID: String) -> [PluginFilter] {
    effectiveFilters.filter { $0.parent == parentID }
  }

  func activePrimaryFilter(for filterID: String) -> PluginFilter? {
    primaryFilters.first { primary in
      primary.id == filterID || childFilters(for: primary.id).contains { $0.id == filterID }
    }
  }

  var usesEmbeddedPlayer: Bool {
    embeddedPlayer == true
  }

  var effectiveLayout: PluginFeedLayout {
    layout ?? .grid
  }

  var effectiveHomePreviewStyle: PluginHomePreviewStyle {
    homePreviewStyle ?? .backdrop
  }

  var effectiveListSectionTitle: String {
    let trimmed = listSectionTitle?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    return trimmed.isEmpty ? "更多视频" : trimmed
  }
}

struct InstalledPlugin: Identifiable, Equatable, Sendable {
  let manifest: PluginManifest
  let directoryURL: URL
  let executableURL: URL
  var isEnabled: Bool

  var id: String { manifest.id }

  var logoURL: URL? {
    let raw = manifest.brand?.logoFile?.trimmingCharacters(in: .whitespacesAndNewlines)
    let fileName = (raw?.isEmpty == false ? raw! : "logo.png")
    let resolvedRoot = directoryURL.resolvingSymlinksInPath().standardizedFileURL.path + "/"
    let candidate = directoryURL.appendingPathComponent(fileName).resolvingSymlinksInPath().standardizedFileURL
    guard candidate.path.hasPrefix(resolvedRoot),
          FileManager.default.fileExists(atPath: candidate.path) else {
      return nil
    }
    return candidate
  }
}

struct PluginVideoItem: Identifiable, Codable, Equatable, Sendable {
  let id: String
  let title: String
  let presenter: String?
  let duration: Double?
  let thumbnailURL: String?
  let heroImageURL: String?
  let canonicalURL: String
  let publishedAt: String?
  let summary: String?
  let context: String?
  let topics: [String]?
  let badge: String?
  let itemActions: [PluginAction]?
  let openActionID: String?
  let groupID: String?
  let groupTitle: String?
  let groupArtworkURL: String?

  init(
    id: String,
    title: String,
    presenter: String? = nil,
    duration: Double? = nil,
    thumbnailURL: String? = nil,
    heroImageURL: String? = nil,
    canonicalURL: String,
    publishedAt: String? = nil,
    summary: String? = nil,
    context: String? = nil,
    topics: [String]? = nil,
    badge: String? = nil,
    itemActions: [PluginAction]? = nil,
    openActionID: String? = nil,
    groupID: String? = nil,
    groupTitle: String? = nil,
    groupArtworkURL: String? = nil
  ) {
    self.id = id
    self.title = title
    self.presenter = presenter
    self.duration = duration
    self.thumbnailURL = thumbnailURL
    self.heroImageURL = heroImageURL
    self.canonicalURL = canonicalURL
    self.publishedAt = publishedAt
    self.summary = summary
    self.context = context
    self.topics = topics
    self.badge = badge
    self.itemActions = itemActions
    self.openActionID = openActionID
    self.groupID = groupID
    self.groupTitle = groupTitle
    self.groupArtworkURL = groupArtworkURL
  }

  var parsedThumbnailURL: URL? { thumbnailURL.flatMap(URL.init(string:)) }
  var parsedHeroImageURL: URL? { heroImageURL.flatMap(URL.init(string:)) ?? parsedThumbnailURL }
  var parsedGroupArtworkURL: URL? { groupArtworkURL.flatMap(URL.init(string:)) }
  var resolvedPresenter: String {
    let trimmed = presenter?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    return trimmed.isEmpty ? "视频" : trimmed
  }
  var resolvedPublishedAt: String? {
    let trimmed = publishedAt?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    return trimmed.isEmpty ? nil : trimmed
  }

  func replacingItemActions(_ actions: [PluginAction]) -> PluginVideoItem {
    PluginVideoItem(
      id: id,
      title: title,
      presenter: presenter,
      duration: duration,
      thumbnailURL: thumbnailURL,
      heroImageURL: heroImageURL,
      canonicalURL: canonicalURL,
      publishedAt: publishedAt,
      summary: summary,
      context: context,
      topics: topics,
      badge: badge,
      itemActions: actions,
      openActionID: openActionID,
      groupID: groupID,
      groupTitle: groupTitle,
      groupArtworkURL: groupArtworkURL
    )
  }
}

extension PluginAction {
  func replacing(title: String, icon: String) -> PluginAction {
    PluginAction(
      id: id,
      title: title,
      icon: icon,
      destructive: destructive,
      confirmation: confirmation,
      inputPrompt: inputPrompt,
      filePicker: filePicker,
      iconOnly: iconOnly
    )
  }
}

struct PluginFeedHeader: Codable, Equatable, Sendable {
  let title: String
  let subtitle: String?
  let artworkURL: String?
  let backAction: PluginAction?
  let primaryAction: PluginAction?
  let primaryActionProminent: Bool?

  var parsedArtworkURL: URL? { artworkURL.flatMap(URL.init(string:)) }
}

struct PluginFeedPage: Codable, Sendable {
  let videos: [PluginVideoItem]
  let nextCursor: String?
  let hasNextPage: Bool?
  let totalCount: Int?
  let statusText: String?
  let statusActive: Bool?
  let statusAction: PluginAction?
  let channelActions: [PluginAction]?
  let folderAction: PluginAction?
  let refreshAction: PluginAction?
  let clearAction: PluginAction?
  let settings: [PluginSettingField]?
  let settingsActions: [PluginAction]?
  let pollInterval: Double?
  let header: PluginFeedHeader?
  let hideHero: Bool?
  let layout: PluginFeedLayout?
  let error: String?
}

struct PluginHistoryItem: Identifiable, Codable, Equatable, Sendable {
  let videoID: String
  let canonicalURL: String
  var title: String
  var presenter: String?
  var thumbnailURL: String?
  var lastPosition: Double
  var duration: Double
  var lastPlayedAt: Date

  var id: String { videoID }

  var progress: Double {
    guard duration > 0 else { return 0 }
    return min(max(lastPosition / duration, 0), 1)
  }

  var isFinished: Bool {
    duration > 15 && (lastPosition >= duration - 5 || progress >= 0.96)
  }

  var parsedThumbnailURL: URL? {
    thumbnailURL.flatMap(URL.init(string:))
  }
}

struct PluginTranscriptSession: Codable, Equatable, Sendable {
  let eventsURL: String
  let focusURL: String
  let cancelURL: String
  let mediaId: String
  let sourcePlugin: String?
  let audioPathOrUrl: String?
  let mode: String?
  let modelProfile: String?
  let transcriptURL: String?
  let authToken: String?
}

struct PluginResolvedPlayback: Codable, Sendable {
  let streamURL: String?
  let localPath: String?
  let title: String?
  let referrer: String?
  let userAgent: String?
  let proxy: String?
  let error: String?
  let mediaType: String?
  let artworkURL: String?
  let showNotes: String?
  let transcriptURL: String?
  let transcriptMode: String?
  let transcriptSession: PluginTranscriptSession?
  let webURL: String?
  let webAllowedHosts: [String]?
}

struct PluginActionResult: Codable, Sendable {
  let ok: Bool?
  let message: String?
  let refreshFeed: Bool?
  let revealPath: String?
  let playVideo: PluginVideoItem?
  let webURL: String?
  let webTitle: String?
  let webAllowedHosts: [String]?
  let transcriptSession: PluginTranscriptSession?
  let isSubscribed: Bool?
  let isFavorited: Bool?
  let clearLocalHistory: Bool?
  let error: String?
}

enum PluginError: LocalizedError {
  case invalidManifest
  case missingExecutable
  case invalidArchive
  case invalidOutput
  case pluginMessage(String)

  var errorDescription: String? {
    switch self {
    case .invalidManifest:
      return "插件缺少有效的 manifest.json"
    case .missingExecutable:
      return "插件缺少可执行入口文件"
    case .invalidArchive:
      return "无法解压该插件压缩包"
    case .invalidOutput:
      return "插件返回数据格式无效"
    case .pluginMessage(let message):
      return message
    }
  }
}
