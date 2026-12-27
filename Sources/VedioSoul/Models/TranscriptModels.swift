import Foundation

public struct TranscriptCue: Identifiable, Equatable, Codable, Sendable {
  public let id: String
  public let startSec: Double
  public let endSec: Double
  public let speakerId: String?
  public let speakerName: String?
  public let text: String
  public let phase: String?
  public let revision: Int?

  public init(
    id: String,
    startSec: Double,
    endSec: Double,
    speakerId: String? = nil,
    speakerName: String? = nil,
    text: String,
    phase: String? = nil,
    revision: Int? = nil
  ) {
    self.id = id
    self.startSec = startSec
    self.endSec = endSec
    self.speakerId = speakerId
    self.speakerName = speakerName
    self.text = text
    self.phase = phase
    self.revision = revision
  }

  /// Merge incremental `transcript.patch` updates by `id`, honoring higher-or-equal `revision`.
  public static func applyingPatch(
    existing: [TranscriptCue],
    upserts: [TranscriptCue],
    deletedIds: [String] = []
  ) -> [TranscriptCue] {
    var byId: [String: TranscriptCue] = Dictionary(
      existing.map { ($0.id, $0) },
      uniquingKeysWith: { _, latest in latest }
    )
    for id in deletedIds {
      byId.removeValue(forKey: id)
    }
    for incoming in upserts {
      if let prev = byId[incoming.id] {
        let prevRev = prev.revision ?? 0
        let nextRev = incoming.revision ?? 0
        if nextRev >= prevRev {
          byId[incoming.id] = incoming
        }
      } else {
        byId[incoming.id] = incoming
      }
    }
    return byId.values.sorted { $0.startSec < $1.startSec }
  }

  /// Binary-search the active cue at `time`. Returns `nil` before the first cue.
  public static func activeCueID(in cues: [TranscriptCue], at time: Double) -> String? {
    guard !cues.isEmpty, time.isFinite else { return nil }
    if time < cues[0].startSec { return nil }

    var low = 0
    var high = cues.count - 1
    var candidateIndex = 0

    while low <= high {
      let mid = (low + high) / 2
      if cues[mid].startSec <= time {
        candidateIndex = mid
        low = mid + 1
      } else {
        high = mid - 1
      }
    }

    return cues[candidateIndex].id
  }

  /// Annotate consecutive cues from the same non-nil `speakerId` for visual merging.
  public static func grouped(_ cues: [TranscriptCue]) -> [TranscriptCueGroupItem] {
    var result: [TranscriptCueGroupItem] = []
    result.reserveCapacity(cues.count)

    var prevSpeakerID: String? = nil
    for cue in cues {
      let currentSpeaker = cue.speakerId?.trimmingCharacters(in: .whitespacesAndNewlines)
      let normalizedSpeaker = (currentSpeaker?.isEmpty == false) ? currentSpeaker : nil
      let isContinuation = (normalizedSpeaker != nil && normalizedSpeaker == prevSpeakerID)
      result.append(TranscriptCueGroupItem(cue: cue, isContinuation: isContinuation))
      prevSpeakerID = normalizedSpeaker
    }
    return result
  }
}

public struct TranscriptCueGroupItem: Identifiable, Equatable, Sendable {
  public let cue: TranscriptCue
  public let isContinuation: Bool

  public var id: String { cue.id }

  public init(cue: TranscriptCue, isContinuation: Bool) {
    self.cue = cue
    self.isContinuation = isContinuation
  }
}

public struct AudioStageMetadata: Equatable, Sendable {
  public var artworkURL: URL?
  public var title: String
  public var presenter: String?
  public var publishedDate: String?
  public var showNotes: String?
  public var transcriptURL: URL?

  public init(
    artworkURL: URL? = nil,
    title: String,
    presenter: String? = nil,
    publishedDate: String? = nil,
    showNotes: String? = nil,
    transcriptURL: URL? = nil
  ) {
    self.artworkURL = artworkURL
    self.title = title
    self.presenter = presenter
    self.publishedDate = publishedDate
    self.showNotes = showNotes
    self.transcriptURL = transcriptURL
  }
}

public struct SpeakerPalette: Sendable {
  public enum SpeakerSlot: Int, CaseIterable, Sendable {
    case sky = 0       // Speaker 1 · top-left
    case amber = 1     // Speaker 2 · bottom-right
    case rose = 2      // Speaker 3 · top-right
    case mint = 3      // Speaker 4 · bottom-left
    case violet = 4    // Speaker 5 · top-center
    case cyan = 5      // Speaker 6 · bottom-center
    case tangerine = 6 // Speaker 7 · left-center
    case orchid = 7    // Speaker 8 · right-center

    public var darkHex: UInt32 {
      switch self {
      case .sky: 0x60B2FF
      case .amber: 0xF7BF5E
      case .rose: 0xFF8396
      case .mint: 0x5CE0A8
      case .violet: 0xB894FF
      case .cyan: 0x5ADBE6
      case .tangerine: 0xFF9F6E
      case .orchid: 0xF08CE2
      }
    }

    public var lightHex: UInt32 {
      switch self {
      case .sky: 0x1A6ED8
      case .amber: 0xB86B0A
      case .rose: 0xC83E56
      case .mint: 0x168058
      case .violet: 0x6D42C7
      case .cyan: 0x0B7E8C
      case .tangerine: 0xC9521B
      case .orchid: 0xA8329B
      }
    }
  }

  /// Build a deterministic speaker-ID-to-slot map ordered by first appearance in `cues`.
  public static func slotMap(for cues: [TranscriptCue]) -> [String: Int] {
    var map: [String: Int] = [:]
    var nextSlot = 0
    for cue in cues {
      guard let raw = cue.speakerId?.trimmingCharacters(in: .whitespacesAndNewlines),
            !raw.isEmpty,
            map[raw] == nil else {
        continue
      }
      map[raw] = nextSlot % SpeakerSlot.allCases.count
      nextSlot += 1
    }
    return map
  }

  /// Resolve a stable slot index for `speakerId`, falling back to FNV-1a hash if unseen.
  public static func slotIndex(for speakerId: String, in map: [String: Int]) -> Int {
    let trimmed = speakerId.trimmingCharacters(in: .whitespacesAndNewlines)
    if let mapped = map[trimmed] {
      return mapped
    }
    var hash: UInt64 = 14695981039346656037
    for byte in trimmed.utf8 {
      hash ^= UInt64(byte)
      hash &*= 1099511628211
    }
    return Int(hash % UInt64(SpeakerSlot.allCases.count))
  }

  public static func slot(for speakerId: String?, in map: [String: Int]) -> SpeakerSlot {
    guard let speakerId, !speakerId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
      return .sky
    }
    let idx = slotIndex(for: speakerId, in: map)
    return SpeakerSlot(rawValue: idx) ?? .sky
  }
}
