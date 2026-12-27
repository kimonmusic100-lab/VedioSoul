import Foundation

extension AISubtitleService {
  // MARK: - VTT / SRT Parsing & Formatting

  static func parseSubtitleCues(_ raw: String) -> [AISubtitleCue] {
    let normalized = raw
      .replacingOccurrences(of: "\u{FEFF}", with: "")
      .replacingOccurrences(of: "\r\n", with: "\n")
      .replacingOccurrences(of: "\r", with: "\n")
    let blocks = normalized.components(separatedBy: "\n\n")
    var cues: [AISubtitleCue] = []

    for block in blocks {
      let lines = block
        .components(separatedBy: "\n")
        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        .filter { !$0.isEmpty }
      guard let timingIndex = lines.firstIndex(where: { $0.contains("-->") }) else { continue }
      let timingLine = lines[timingIndex]
      let parts = timingLine.components(separatedBy: "-->")
      let endToken = parts.count >= 2
        ? (parts[1].trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: .whitespaces).first ?? "")
        : ""
      guard parts.count >= 2,
            let start = parseTimestamp(parts[0]),
            let end = parseTimestamp(endToken),
            end > start else {
        continue
      }
      let textLines = lines[(timingIndex + 1)...]
      let joined = textLines.joined(separator: "\n")
        .replacingOccurrences(of: #"<[^>]+>"#, with: "", options: .regularExpression)
        .trimmingCharacters(in: .whitespacesAndNewlines)
      guard !joined.isEmpty else { continue }
      cues.append(AISubtitleCue(start: start, end: end, text: joined))
    }

    return cues
  }

  private static func parseTimestamp(_ raw: String) -> Double? {
    let clean = raw
      .trimmingCharacters(in: .whitespacesAndNewlines)
      .replacingOccurrences(of: ",", with: ".")
    let comps = clean.components(separatedBy: ":")
    if comps.count == 3,
       let h = Double(comps[0]),
       let m = Double(comps[1]),
       let s = Double(comps[2]) {
      return h * 3600 + m * 60 + s
    }
    if comps.count == 2,
       let m = Double(comps[0]),
       let s = Double(comps[1]) {
      return m * 60 + s
    }
    return nil
  }

  static func formatWebVTT(_ cues: [AISubtitleCue]) -> String {
    var out = ["WEBVTT", ""]
    for cue in cues {
      out.append("\(TranscriptParser.formatVTTTimestamp(cue.start)) --> \(TranscriptParser.formatVTTTimestamp(cue.end))")
      out.append(cue.text)
      out.append("")
    }
    return out.joined(separator: "\n")
  }
}
