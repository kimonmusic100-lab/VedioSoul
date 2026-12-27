import Foundation

enum TrackType: String {
  case video
  case audio
  case sub
}

struct TrackItem: Identifiable, Equatable {
  let id: Int
  let type: TrackType
  let title: String?
  let lang: String?
  let codec: String?
  let isDefault: Bool
  let isSelected: Bool
  let isExternal: Bool
  let externalFilename: String?
  let channelCount: Int?
  let sampleRate: Int?
  let mainSelection: Int?
  let isAlbumArt: Bool

  var readableLanguage: String? {
    guard let lang, !lang.isEmpty, lang != "und" else { return nil }
    return Locale.current.localizedString(forIdentifier: lang) ?? lang
  }

  var displayTitle: String {
    let primaryName: String
    if let title, !title.isEmpty {
      primaryName = title
    } else if isExternal, let externalFilename, !externalFilename.isEmpty {
      primaryName = URL(fileURLWithPath: externalFilename).lastPathComponent
    } else {
      primaryName = "轨道 #\(id)"
    }

    var technicalTags: [String] = []
    if let codec, !codec.isEmpty {
      technicalTags.append(codec)
    }
    if type == .audio {
      if let channelCount, channelCount > 0 {
        technicalTags.append("\(channelCount)ch")
      }
      if let sampleRate, sampleRate > 0 {
        let khz = Double(sampleRate) / 1000.0
        let formattedRate = khz.truncatingRemainder(dividingBy: 1) == 0
          ? String(format: "%.0fkHz", khz)
          : String(format: "%.1fkHz", khz)
        technicalTags.append(formattedRate)
      }
    }
    if isDefault {
      technicalTags.append("默认")
    }

    var segments: [String] = []
    if let language = readableLanguage {
      segments.append("[\(language)]")
    }
    segments.append(primaryName)
    if !technicalTags.isEmpty {
      segments.append("(\(technicalTags.joined(separator: ", ")))")
    }
    return segments.joined(separator: " ")
  }

  init?(node: MPVNodeValue) {
    guard let fields = node.mapValue,
          let trackID = fields["id"]?.intValue,
          let rawType = fields["type"]?.stringValue,
          let parsedType = TrackType(rawValue: rawType) else {
      return nil
    }

    self.id = trackID
    self.type = parsedType

    let fallbackMetadataName = fields["metadata"]?.mapValue?["name"]?.stringValue
    self.title = [fields["title"]?.stringValue, fallbackMetadataName]
      .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
      .first { !$0.isEmpty }

    self.lang = fields["lang"]?.stringValue
    self.codec = fields["codec"]?.stringValue
    self.isDefault = fields["default"]?.boolValue ?? false
    self.isSelected = fields["selected"]?.boolValue ?? false
    self.isExternal = fields["external"]?.boolValue ?? false
    self.externalFilename = fields["external-filename"]?.stringValue
    self.channelCount = fields["demux-channel-count"]?.intValue
    self.sampleRate = fields["demux-samplerate"]?.intValue
    self.mainSelection = fields["main-selection"]?.intValue
    self.isAlbumArt = (fields["albumart"]?.boolValue ?? false) || (fields["image"]?.boolValue ?? false)
  }
}
