import Foundation

public enum TranscriptParser {
  private struct JSONEnvelope: Decodable {
    let cues: [TranscriptCue]?
    let segments: [TranscriptCue]?
  }

  public static func parse(data: Data, fileExtension: String? = nil) -> [TranscriptCue] {
    let ext = fileExtension?.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
    if ext == "json" {
      let jsonCues = parseJSON(data: data)
      if !jsonCues.isEmpty { return jsonCues }
    }

    let text = String(data: data, encoding: .utf8)
      ?? String(data: data, encoding: .unicode)
      ?? String(decoding: data, as: UTF8.self)
    return parse(text: text, fileExtension: ext)
  }

  public static func parse(text: String, fileExtension: String? = nil) -> [TranscriptCue] {
    let cleaned = text.replacingOccurrences(of: "\u{FEFF}", with: "")
      .trimmingCharacters(in: .whitespacesAndNewlines)
    guard !cleaned.isEmpty else { return [] }

    let ext = fileExtension?.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
    if ext == "json" || cleaned.hasPrefix("[") || cleaned.hasPrefix("{") {
      if let data = cleaned.data(using: .utf8) {
        let jsonCues = parseJSON(data: data)
        if !jsonCues.isEmpty { return jsonCues }
      }
    }

    if ext == "vtt" || cleaned.uppercased().hasPrefix("WEBVTT") {
      let vttCues = parseTimedTextBlocks(cleaned, isVTT: true)
      if !vttCues.isEmpty { return vttCues }
    }

    if ext == "lrc" {
      let lrcCues = parseLRC(cleaned)
      if !lrcCues.isEmpty { return lrcCues }
    }

    if ext == "srt" {
      let srtCues = parseTimedTextBlocks(cleaned, isVTT: false)
      if !srtCues.isEmpty { return srtCues }
    }

    // Format auto-detection fallback
    if cleaned.contains("-->") {
      if cleaned.uppercased().hasPrefix("WEBVTT") || cleaned.contains("<v ") {
        let vtt = parseTimedTextBlocks(cleaned, isVTT: true)
        if !vtt.isEmpty { return vtt }
      }
      let srt = parseTimedTextBlocks(cleaned, isVTT: false)
      if !srt.isEmpty { return srt }
      return parseTimedTextBlocks(cleaned, isVTT: true)
    }

    return parseLRC(cleaned)
  }

  // MARK: - Structured JSON

  private static func parseJSON(data: Data) -> [TranscriptCue] {
    let decoder = JSONDecoder()
    let rawCues: [TranscriptCue]
    if let direct = try? decoder.decode([TranscriptCue].self, from: data) {
      rawCues = direct
    } else if let envelope = try? decoder.decode(JSONEnvelope.self, from: data) {
      rawCues = envelope.cues ?? envelope.segments ?? []
    } else {
      return []
    }

    return rawCues.enumerated().compactMap { idx, cue in
      let text = cue.text.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !text.isEmpty, cue.startSec.isFinite, cue.startSec >= 0 else { return nil }
      let normalizedEnd = (cue.endSec.isFinite && cue.endSec > cue.startSec) ? cue.endSec : cue.startSec + 2.0
      let speakerName = normalizedNonEmpty(cue.speakerName)
      let speakerId = normalizedNonEmpty(cue.speakerId) ?? speakerName?.lowercased()
      let cueID = cue.id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        ? "json-\(idx)"
        : cue.id
      return TranscriptCue(
        id: cueID,
        startSec: cue.startSec,
        endSec: normalizedEnd,
        speakerId: speakerId,
        speakerName: speakerName,
        text: text
      )
    }
    .sorted { $0.startSec < $1.startSec }
  }

  // MARK: - WebVTT & SRT

  private static func parseTimedTextBlocks(_ text: String, isVTT: Bool) -> [TranscriptCue] {
    let blocks = splitBlocks(text)
    var cues: [TranscriptCue] = []
    let prefix = isVTT ? "vtt" : "srt"

    for block in blocks {
      let lines = block
        .components(separatedBy: .newlines)
        .map { $0.trimmingCharacters(in: .whitespaces) }
      if isVTT {
        guard let firstLine = lines.first else { continue }
        let upperFirst = firstLine.uppercased()
        if upperFirst.hasPrefix("WEBVTT") || upperFirst.hasPrefix("NOTE") || upperFirst.hasPrefix("STYLE") || upperFirst.hasPrefix("REGION") {
          continue
        }
      }

      guard let timingLineIndex = lines.firstIndex(where: { $0.contains("-->") }),
            let (startSec, endSec) = parseTimestampRange(lines[timingLineIndex]) else {
        continue
      }

      let bodyLines = lines.dropFirst(timingLineIndex + 1).filter { !$0.isEmpty }
      guard !bodyLines.isEmpty else { continue }

      let rawBody = bodyLines.joined(separator: " ")
      let (speakerName, cleanedText) = isVTT ? extractVTTVoiceAndClean(rawBody) : (nil, stripInlineMarkup(rawBody))
      guard !cleanedText.isEmpty else { continue }

      cues.append(
        TranscriptCue(
          id: "\(prefix)-\(cues.count)-\(Int((startSec * 1000).rounded()))",
          startSec: startSec,
          endSec: max(endSec, startSec),
          speakerId: speakerName?.lowercased(),
          speakerName: speakerName,
          text: cleanedText
        )
      )
    }

    return cues.sorted { $0.startSec < $1.startSec }
  }

  private static func extractVTTVoiceAndClean(_ raw: String) -> (speakerName: String?, text: String) {
    var speakerName: String? = nil

    if let regex = try? Regex(#"<v(?:\.[^>\s]+)?\s+([^>]+)>"#),
       let match = raw.firstMatch(of: regex),
       match.output.count >= 2,
       let rawSpeaker = match.output[1].substring {
      let trimmedSpeaker = decodeHTMLEntities(String(rawSpeaker)).trimmingCharacters(in: .whitespacesAndNewlines)
      if !trimmedSpeaker.isEmpty {
        speakerName = trimmedSpeaker
      }
    }

    return (speakerName, stripInlineMarkup(raw))
  }

  // MARK: - LRC

  private static func parseLRC(_ text: String) -> [TranscriptCue] {
    let lines = text.components(separatedBy: .newlines)
    var entries: [(startSec: Double, text: String)] = []

    let tagRegex = try? Regex(#"\[(\d{1,3}):(\d{1,2})(?:[.:](\d{1,3}))?\]"#)
    guard let tagRegex else { return [] }

    for rawLine in lines {
      let line = rawLine.trimmingCharacters(in: .whitespaces)
      guard !line.isEmpty else { continue }

      let matches = line.matches(of: tagRegex)
      guard !matches.isEmpty else { continue }

      var body = line
      for match in matches.reversed() {
        body.removeSubrange(match.range)
      }
      let cleanedBody = stripInlineMarkup(body)
      guard !cleanedBody.isEmpty else { continue }

      for match in matches {
        guard match.output.count >= 3,
              let minSub = match.output[1].substring,
              let secSub = match.output[2].substring,
              let minutes = Double(minSub),
              let seconds = Double(secSub) else {
          continue
        }
        var fraction = 0.0
        if match.output.count >= 4, let fracSub = match.output[3].substring {
          let fracStr = String(fracSub)
          let divisor = pow(10.0, Double(fracStr.count))
          fraction = (Double(fracStr) ?? 0) / divisor
        }
        let startSec = minutes * 60.0 + seconds + fraction
        entries.append((startSec: startSec, text: cleanedBody))
      }
    }

    entries.sort { $0.startSec < $1.startSec }
    guard !entries.isEmpty else { return [] }

    var cues: [TranscriptCue] = []
    cues.reserveCapacity(entries.count)
    for idx in entries.indices {
      let start = entries[idx].startSec
      let nextStart = (idx + 1 < entries.count) ? entries[idx + 1].startSec : (start + 4.0)
      let end = max(start + 0.5, nextStart)
      cues.append(
        TranscriptCue(
          id: "lrc-\(idx)-\(Int((start * 1000).rounded()))",
          startSec: start,
          endSec: end,
          speakerId: nil,
          speakerName: nil,
          text: entries[idx].text
        )
      )
    }
    return cues
  }

  // MARK: - Helpers

  private static func splitBlocks(_ text: String) -> [String] {
    let normalized = text.replacingOccurrences(of: "\r\n", with: "\n")
      .replacingOccurrences(of: "\r", with: "\n")
    return normalized.components(separatedBy: "\n\n")
      .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
      .filter { !$0.isEmpty }
  }

  private static func parseTimestampRange(_ line: String) -> (Double, Double)? {
    let parts = line.components(separatedBy: "-->")
    guard parts.count >= 2 else { return nil }
    let startToken = parts[0].trimmingCharacters(in: .whitespacesAndNewlines)
    let endToken = parts[1]
      .trimmingCharacters(in: .whitespacesAndNewlines)
      .split(whereSeparator: { $0.isWhitespace })
      .first
      .map(String.init) ?? ""

    guard let startSec = parseTimestamp(startToken),
          let endSec = parseTimestamp(endToken) else {
      return nil
    }
    return (startSec, endSec)
  }

  public static func parseTimestamp(_ raw: String) -> Double? {
    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
      .replacingOccurrences(of: ",", with: ".")
    guard !trimmed.isEmpty else { return nil }

    let segments = trimmed.split(separator: ":", omittingEmptySubsequences: false)
    guard segments.count == 2 || segments.count == 3 else { return nil }

    let nums = segments.compactMap { Double($0) }
    guard nums.count == segments.count, nums.allSatisfy({ $0.isFinite && $0 >= 0 }) else {
      return nil
    }

    if nums.count == 2 {
      return nums[0] * 60.0 + nums[1]
    }
    return nums[0] * 3600.0 + nums[1] * 60.0 + nums[2]
  }

  private static func stripInlineMarkup(_ raw: String) -> String {
    var text = raw
    text = text.replacingOccurrences(of: #"\{\\[^}]*\}"#, with: "", options: .regularExpression)
    text = text.replacingOccurrences(of: #"<[^>]+>"#, with: "", options: .regularExpression)
    text = decodeHTMLEntities(text)
    text = text.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
    return text.trimmingCharacters(in: .whitespacesAndNewlines)
  }

  private static func decodeHTMLEntities(_ text: String) -> String {
    text
      .replacingOccurrences(of: "&amp;", with: "&")
      .replacingOccurrences(of: "&lt;", with: "<")
      .replacingOccurrences(of: "&gt;", with: ">")
      .replacingOccurrences(of: "&quot;", with: "\"")
      .replacingOccurrences(of: "&#39;", with: "'")
      .replacingOccurrences(of: "&apos;", with: "'")
      .replacingOccurrences(of: "&nbsp;", with: " ")
  }

  private static func normalizedNonEmpty(_ raw: String?) -> String? {
    guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
          !trimmed.isEmpty else {
      return nil
    }
    return trimmed
  }

  // MARK: - Deepgram Diarized JSON & WebVTT Formatting

  public struct SpeakerTimeSpan: Equatable, Sendable {
    public let startSec: Double
    public let endSec: Double
    public let speakerIndex: Int

    public init(startSec: Double, endSec: Double, speakerIndex: Int) {
      self.startSec = startSec
      self.endSec = endSec
      self.speakerIndex = speakerIndex
    }
  }

  /// Extract contiguous acoustic speaker time spans from Deepgram `/v1/listen` JSON.
  public static func extractDeepgramSpeakerSpans(data: Data) -> [SpeakerTimeSpan] {
    guard let doc = try? JSONDecoder().decode(DeepgramResponse.self, from: data),
          let results = doc.results else {
      return []
    }

    var spans: [SpeakerTimeSpan] = []

    if let words = results.channels?.first?.alternatives?.first?.words,
       words.contains(where: { $0.speaker != nil }) {
      for word in words {
        guard let speaker = word.speaker,
              let start = word.start, start.isFinite else {
          continue
        }
        let end = max(start, word.end ?? start)
        if let last = spans.last, last.speakerIndex == speaker, start - last.endSec <= 1.2 {
          spans[spans.count - 1] = SpeakerTimeSpan(
            startSec: last.startSec,
            endSec: max(last.endSec, end),
            speakerIndex: speaker
          )
        } else {
          spans.append(SpeakerTimeSpan(startSec: start, endSec: end, speakerIndex: speaker))
        }
      }
      return spans.sorted { $0.startSec < $1.startSec }
    }

    if let utterances = results.utterances {
      for utt in utterances {
        guard let speaker = utt.speaker,
              let start = utt.start, start.isFinite else {
          continue
        }
        let end = max(start, utt.end ?? start)
        spans.append(SpeakerTimeSpan(startSec: start, endSec: end, speakerIndex: speaker))
      }
    }

    return spans.sorted { $0.startSec < $1.startSec }
  }

  /// Assign Deepgram acoustic speaker labels onto high-accuracy transcript cues by maximum temporal overlap,
  /// remapping speakers by first appearance order (`说话人 1`, `说话人 2`, ...).
  public static func assignSpeakers(to cues: [TranscriptCue], using spans: [SpeakerTimeSpan]) -> [TranscriptCue] {
    guard !cues.isEmpty, !spans.isEmpty else { return cues }

    let sortedCues = cues.sorted { $0.startSec < $1.startSec }
    var rawAssigned: [Int?] = Array(repeating: nil, count: sortedCues.count)

    for (idx, cue) in sortedCues.enumerated() {
      let cStart = cue.startSec
      let cEnd = max(cue.endSec, cStart + 0.1)
      var overlapBySpeaker: [Int: Double] = [:]

      for span in spans {
        if span.endSec <= cStart { continue }
        if span.startSec >= cEnd { break }
        let overlap = min(cEnd, span.endSec) - max(cStart, span.startSec)
        if overlap > 0 {
          overlapBySpeaker[span.speakerIndex, default: 0] += overlap
        }
      }

      if let best = overlapBySpeaker.max(by: { $0.value < $1.value }) {
        rawAssigned[idx] = best.key
        continue
      }

      // Fallback: nearest span within 1.5s
      var nearestSpeaker: Int? = nil
      var bestDistance = 1.5
      let mid = (cStart + cEnd) * 0.5
      for span in spans {
        let dist: Double
        if mid < span.startSec {
          dist = span.startSec - mid
        } else if mid > span.endSec {
          dist = mid - span.endSec
        } else {
          dist = 0
        }
        if dist < bestDistance {
          bestDistance = dist
          nearestSpeaker = span.speakerIndex
        }
      }
      if let nearestSpeaker {
        rawAssigned[idx] = nearestSpeaker
      } else if idx > 0 {
        rawAssigned[idx] = rawAssigned[idx - 1]
      }
    }

    return renumberSpeakers(in: sortedCues) { idx, _ in rawAssigned[idx] }
  }

  private static func renumberSpeakers<Key: Hashable>(
    in cues: [TranscriptCue],
    keyFor: (Int, TranscriptCue) -> Key?
  ) -> [TranscriptCue] {
    var remap: [Key: Int] = [:]
    var nextNumber = 0
    return cues.enumerated().map { idx, cue in
      guard let raw = keyFor(idx, cue) else { return cue }
      let mapped: Int
      if let existing = remap[raw] {
        mapped = existing
      } else {
        mapped = nextNumber
        remap[raw] = mapped
        nextNumber += 1
      }
      return TranscriptCue(
        id: cue.id,
        startSec: cue.startSec,
        endSec: cue.endSec,
        speakerId: "speaker_\(mapped)",
        speakerName: "说话人 \(mapped + 1)",
        text: cue.text
      )
    }
  }

  private struct DeepgramResponse: Decodable {
    let results: DeepgramResults?
  }

  private struct DeepgramResults: Decodable {
    let utterances: [DeepgramUtterance]?
    let channels: [DeepgramChannel]?
  }

  private struct DeepgramChannel: Decodable {
    let alternatives: [DeepgramAlternative]?
  }

  private struct DeepgramAlternative: Decodable {
    let words: [DeepgramWord]?
  }

  private struct DeepgramUtterance: Decodable {
    let start: Double?
    let end: Double?
    let speaker: Int?
    let transcript: String?
    let words: [DeepgramWord]?
  }

  private struct DeepgramWord: Decodable {
    let word: String?
    let punctuated_word: String?
    let start: Double?
    let end: Double?
    let speaker: Int?
  }

  /// Parse Deepgram `/v1/listen` JSON response into lyric-sized multi-speaker `TranscriptCue` items.
  public static func parseDeepgramJSON(data: Data) -> [TranscriptCue] {
    guard let doc = try? JSONDecoder().decode(DeepgramResponse.self, from: data),
          let results = doc.results else {
      return []
    }

    var cues: [TranscriptCue] = []

    if let utterances = results.utterances, !utterances.isEmpty {
      for utt in utterances {
        let speakerIndex = utt.speaker
        let speakerId = speakerIndex.map { "speaker_\($0)" }
        let speakerName = speakerIndex.map { "说话人 \($0 + 1)" }
        let transcriptText = (utt.transcript ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let words = (utt.words ?? []).filter { tokenText(for: $0) != nil }

        let shouldSplit = !words.isEmpty && (
          ((utt.end ?? 0) - (utt.start ?? 0)) > 8.0
            || cjkCount(in: transcriptText) > 34
            || transcriptText.count > 65
        )

        if shouldSplit {
          let split = splitDeepgramWords(
            words,
            speakerIndex: speakerIndex,
            idPrefix: "dg-u-\(cues.count)"
          )
          if !split.isEmpty {
            cues.append(contentsOf: split)
            continue
          }
        }

        guard !transcriptText.isEmpty, let start = utt.start, start.isFinite else { continue }
        let end = max(start + 0.5, utt.end ?? (start + 2.0))
        cues.append(
          TranscriptCue(
            id: "dg-\(cues.count)-\(Int((start * 1000).rounded()))",
            startSec: start,
            endSec: end,
            speakerId: speakerId,
            speakerName: speakerName,
            text: transcriptText
          )
        )
      }
    } else if let words = results.channels?.first?.alternatives?.first?.words, !words.isEmpty {
      var bucket: [DeepgramWord] = []
      var currentSpeaker: Int? = words.first?.speaker

      func flushBucket() {
        guard !bucket.isEmpty else { return }
        cues.append(
          contentsOf: splitDeepgramWords(
            bucket,
            speakerIndex: currentSpeaker,
            idPrefix: "dg-w-\(cues.count)"
          )
        )
        bucket.removeAll(keepingCapacity: true)
      }

      for word in words where tokenText(for: word) != nil {
        if word.speaker != currentSpeaker && !bucket.isEmpty {
          flushBucket()
          currentSpeaker = word.speaker
        } else if bucket.isEmpty {
          currentSpeaker = word.speaker
        }
        bucket.append(word)
      }
      flushBucket()
    }

    let sorted = cues.sorted { $0.startSec < $1.startSec }
    return renumberSpeakers(in: sorted) { _, cue in cue.speakerId }
  }

  /// Format cues as WebVTT, emitting `<v SpeakerName>` tags when speaker labels exist.
  public static func formatWebVTT(_ cues: [TranscriptCue]) -> String {
    var lines: [String] = ["WEBVTT", ""]
    for cue in cues {
      let text = cue.text.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !text.isEmpty else { continue }
      lines.append("\(formatVTTTimestamp(cue.startSec)) --> \(formatVTTTimestamp(max(cue.endSec, cue.startSec)))")
      if let speakerName = normalizedNonEmpty(cue.speakerName) {
        lines.append("<v \(speakerName)>\(text)</v>")
      } else {
        lines.append(text)
      }
      lines.append("")
    }
    return lines.joined(separator: "\n")
  }

  public static func formatVTTTimestamp(_ seconds: Double) -> String {
    let totalMs = max(0, Int((seconds * 1000.0).rounded()))
    let h = totalMs / 3_600_000
    let m = (totalMs % 3_600_000) / 60_000
    let s = (totalMs % 60_000) / 1000
    let ms = totalMs % 1000
    return String(format: "%02d:%02d:%02d.%03d", h, m, s, ms)
  }

  private static func tokenText(for word: DeepgramWord) -> String? {
    let raw = (word.punctuated_word ?? word.word ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    return raw.isEmpty ? nil : raw
  }

  private static func splitDeepgramWords(
    _ words: [DeepgramWord],
    speakerIndex: Int?,
    idPrefix: String
  ) -> [TranscriptCue] {
    var result: [TranscriptCue] = []
    var currentTokens: [String] = []
    var chunkStart: Double = 0
    var chunkEnd: Double = 0

    let speakerId = speakerIndex.map { "speaker_\($0)" }
    let speakerName = speakerIndex.map { "说话人 \($0 + 1)" }

    func flush() {
      guard !currentTokens.isEmpty else { return }
      let text = joinTokens(currentTokens)
      if !text.isEmpty {
        result.append(
          TranscriptCue(
            id: "\(idPrefix)-\(result.count)-\(Int((chunkStart * 1000).rounded()))",
            startSec: chunkStart,
            endSec: max(chunkEnd, chunkStart + 0.4),
            speakerId: speakerId,
            speakerName: speakerName,
            text: text
          )
        )
      }
      currentTokens.removeAll(keepingCapacity: true)
    }

    for word in words {
      guard let tok = tokenText(for: word) else { continue }
      let wStart = word.start ?? chunkEnd
      let wEnd = word.end ?? (wStart + 0.3)

      if currentTokens.isEmpty {
        chunkStart = wStart
      }
      chunkEnd = max(chunkEnd, wEnd)
      currentTokens.append(tok)

      let joinedSoFar = joinTokens(currentTokens)
      let cjk = cjkCount(in: joinedSoFar)
      let dur = chunkEnd - chunkStart
      let hasStrongEnd = tok.last.map { "。！？.!?".contains($0) } ?? false
      let hasSoftEnd = tok.last.map { "；;，,".contains($0) } ?? false

      if hasStrongEnd && (joinedSoFar.count >= 8 || currentTokens.count >= 2) {
        flush()
      } else if hasSoftEnd && (dur >= 5.0 || cjk >= 18 || currentTokens.count >= 9) {
        flush()
      } else if dur >= 8.5 || cjk >= 32 || (cjk == 0 && currentTokens.count >= 14) {
        flush()
      }
    }

    flush()
    return result
  }

  private static func joinTokens(_ tokens: [String]) -> String {
    var out = ""
    for tok in tokens {
      if out.isEmpty {
        out = tok
        continue
      }
      if let prevScalar = out.unicodeScalars.last,
         let nextScalar = tok.unicodeScalars.first {
        let leadingPunct = ".,!?;:)]}%。，！？；：、）】》”’".unicodeScalars.contains(nextScalar)
        let openingPunct = "([{（【《“‘".unicodeScalars.contains(prevScalar)
        let prevCJK = isCJKScalar(prevScalar)
        let nextCJK = isCJKScalar(nextScalar)
        let prevDigit = isASCIIDigit(prevScalar)
        let nextDigit = isASCIIDigit(nextScalar)
        let suppressSpace = leadingPunct
          || openingPunct
          || (prevCJK && nextCJK)
          || (prevDigit && nextDigit)
          || (prevCJK && nextDigit)
          || (prevDigit && nextCJK)
        if suppressSpace {
          out.append(tok)
        } else {
          out.append(" ")
          out.append(tok)
        }
      } else {
        out.append(" ")
        out.append(tok)
      }
    }
    return out.trimmingCharacters(in: .whitespacesAndNewlines)
  }

  private static func isASCIIDigit(_ scalar: Unicode.Scalar) -> Bool {
    (0x30...0x39).contains(scalar.value)
  }

  private static func isCJKScalar(_ scalar: Unicode.Scalar) -> Bool {
    let v = scalar.value
    return (0x4E00...0x9FFF).contains(v)
      || (0x3400...0x4DBF).contains(v)
      || (0x3000...0x303F).contains(v)
      || (0xFF00...0xFFEF).contains(v)
  }

  private static func cjkCount(in text: String) -> Int {
    var count = 0
    for scalar in text.unicodeScalars where isCJKScalar(scalar) {
      count += 1
    }
    return count
  }
}
