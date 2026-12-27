import Foundation
import os

extension AISubtitleService {
  static func prepareAudioForGroq(
    mediaPath: String
  ) async throws -> (data: Data, filename: String, mimeType: String) {
    let fm = FileManager.default
    let isStream = mediaPath.contains("://")
    var tempMediaURL: URL? = nil
    defer {
      if let tempMediaURL {
        try? fm.removeItem(at: tempMediaURL)
      }
    }

    let sourceAssetURL: URL
    if isStream {
      guard let remoteURL = URL(string: mediaPath) else {
        throw AISubtitleError.invalidMediaURL
      }
      let downloaded = try await downloadMediaForAudioExtraction(from: remoteURL)
      tempMediaURL = downloaded
      sourceAssetURL = downloaded
    } else {
      sourceAssetURL = URL(fileURLWithPath: mediaPath)
    }

    let supportedDirectExts: Set<String> = ["mp3", "m4a", "wav", "ogg", "flac", "mp4", "webm"]
    let sourceExt = sourceAssetURL.pathExtension.lowercased()
    let sourceSize = (try? fm.attributesOfItem(atPath: sourceAssetURL.path)[.size] as? Int) ?? Int.max

    if supportedDirectExts.contains(sourceExt) && sourceSize > 0 && sourceSize <= maxUploadBytes {
      let data = try Data(contentsOf: sourceAssetURL)
      return (data, "audio.\(sourceExt)", mimeType(forExtension: sourceExt))
    }

    let tempM4A = fm.temporaryDirectory.appendingPathComponent("vs-ai-transcript-\(UUID().uuidString).m4a")
    defer { try? fm.removeItem(at: tempM4A) }
    try await extractCompactM4A(from: sourceAssetURL, to: tempM4A, bitRate: 32000)
    let compactData = try Data(contentsOf: tempM4A)
    if compactData.count > maxUploadBytes {
      let mb = Int((Double(compactData.count) / (1024 * 1024)).rounded(.up))
      throw AISubtitleError.audioTooLarge(mb)
    }
    return (compactData, "audio.m4a", "audio/mp4")
  }

  static func generateAudioTranscript(
    mediaPath: String,
    cacheKey: String,
    apiKey: String,
    contextPrompt: String? = nil,
    onProgress: @MainActor @Sendable (String) -> Void
  ) async throws -> URL {
    let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmedKey.isEmpty else {
      throw AISubtitleError.missingAPIKey
    }

    let isStream = mediaPath.contains("://")
    let localFileURL = isStream ? nil : URL(fileURLWithPath: mediaPath)
    if let existing = cachedTranscriptURL(cacheKey: cacheKey, localFileURL: localFileURL),
       let existingText = try? String(contentsOf: existing, encoding: .utf8),
       !parseSubtitleCues(existingText).isEmpty {
      return existing
    }

    let targetURL = transcriptTargetURL(cacheKey: cacheKey, localFileURL: localFileURL)
    let fm = FileManager.default
    try fm.createDirectory(at: targetURL.deletingLastPathComponent(), withIntermediateDirectories: true)

    await onProgress("准备音频…")
    let prepared = try await prepareAudioForGroq(mediaPath: mediaPath)

    await onProgress("识别语音…")
    let cues = try await transcribeWithGroq(
      audioData: prepared.data,
      filename: prepared.filename,
      mimeType: prepared.mimeType,
      prompt: contextPrompt,
      apiKey: trimmedKey
    )
    guard !cues.isEmpty else {
      throw AISubtitleError.emptyTranscription
    }

    let vtt = formatWebVTT(cues)
    try vtt.write(to: targetURL, atomically: true, encoding: .utf8)
    return targetURL
  }

  // MARK: - Groq Whisper Transcription

  static func transcribeWithGroq(
    audioData: Data,
    filename: String,
    mimeType: String = "audio/mp4",
    prompt: String? = nil,
    apiKey: String
  ) async throws -> [AISubtitleCue] {
    let models = ["whisper-large-v3", "whisper-large-v3-turbo"]
    let trimmedPrompt = prompt?.trimmingCharacters(in: .whitespacesAndNewlines).prefix(200).description ?? ""
    var lastError: Error = AISubtitleError.apiError("语音识别失败")

    for (idx, model) in models.enumerated() {
      let boundary = "Boundary-\(UUID().uuidString)"
      var body = Data()

      func appendField(_ name: String, _ value: String) {
        body.append(Data("--\(boundary)\r\n".utf8))
        body.append(Data("Content-Disposition: form-data; name=\"\(name)\"\r\n\r\n".utf8))
        body.append(Data("\(value)\r\n".utf8))
      }

      appendField("model", model)
      appendField("response_format", "verbose_json")
      appendField("timestamp_granularities[]", "segment")
      appendField("temperature", "0")
      if !trimmedPrompt.isEmpty {
        appendField("prompt", trimmedPrompt)
      }

      body.append(Data("--\(boundary)\r\n".utf8))
      body.append(Data("Content-Disposition: form-data; name=\"file\"; filename=\"\(filename)\"\r\n".utf8))
      body.append(Data("Content-Type: \(mimeType)\r\n\r\n".utf8))
      body.append(audioData)
      body.append(Data("\r\n--\(boundary)--\r\n".utf8))

      var req = URLRequest(url: groqBaseURL.appendingPathComponent("audio/transcriptions"))
      req.httpMethod = "POST"
      req.timeoutInterval = 180
      req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
      req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
      req.httpBody = body

      let data: Data
      do {
        (data, _) = try await performGroqRequest(req)
      } catch is CancellationError {
        throw CancellationError()
      } catch {
        lastError = error
        if let subErr = error as? AISubtitleError,
           case .apiError(let msg) = subErr,
           msg.contains("Key") || msg.contains("401") || msg.contains("403") {
          throw error
        }
        if idx == 0 {
          continue
        }
        throw error
      }

      guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
        throw AISubtitleError.apiError("语音识别返回数据格式无效")
      }

      if let segments = json["segments"] as? [[String: Any]], !segments.isEmpty {
        return segments.compactMap { seg in
          let start = (seg["start"] as? Double) ?? Double(seg["start"] as? Int ?? 0)
          let end = (seg["end"] as? Double) ?? Double(seg["end"] as? Int ?? 0)
          let text = (seg["text"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
          guard !text.isEmpty, end > start else { return nil }
          return AISubtitleCue(start: start, end: end, text: text)
        }
      }

      if let fullText = (json["text"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
         !fullText.isEmpty {
        return [AISubtitleCue(start: 0, end: 10, text: fullText)]
      }
      return []
    }

    throw lastError
  }

  private static func parseRetryDelay(from http: HTTPURLResponse) -> Double {
    for headerName in ["retry-after", "x-ratelimit-reset-tokens"] {
      if let raw = http.value(forHTTPHeaderField: headerName) {
        if let parsed = parseDurationString(raw), parsed > 0 {
          return parsed
        }
      }
    }
    return 6.0
  }

  private static func parseDurationString(_ raw: String) -> Double? {
    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    if let plain = Double(trimmed) {
      return plain
    }
    if trimmed.hasSuffix("ms"), let ms = Double(trimmed.dropLast(2)) {
      return ms / 1000.0
    }
    var total = 0.0
    var current = ""
    var matched = false
    for ch in trimmed {
      if ch.isNumber || ch == "." {
        current.append(ch)
      } else if ch == "h", let val = Double(current) {
        total += val * 3600
        current = ""
        matched = true
      } else if ch == "m", let val = Double(current) {
        total += val * 60
        current = ""
        matched = true
      } else if ch == "s", let val = Double(current) {
        total += val
        current = ""
        matched = true
      }
    }
    return matched ? total : nil
  }

  static func sendSingleGroqRequest(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
    let config = URLSessionConfiguration.default
    config.timeoutIntervalForRequest = request.timeoutInterval
    let session = URLSession(configuration: config)
    defer { session.finishTasksAndInvalidate() }

    let (data, response) = try await session.data(for: request)
    guard let http = response as? HTTPURLResponse else {
      throw AISubtitleError.apiError("网络响应无效")
    }
    return (data, http)
  }

  private static func performGroqRequest(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
    for attempt in 0..<2 {
      let (data, http) = try await sendSingleGroqRequest(request)
      if (200...299).contains(http.statusCode) {
        return (data, http)
      }
      if http.statusCode == 429 && attempt == 0 {
        let wait = min(max(parseRetryDelay(from: http), 2.0), 15.0)
        try await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
        continue
      }
      if http.statusCode == 401 {
        throw AISubtitleError.apiError("Groq API Key 无效或已过期")
      }
      let msg = extractGroqErrorMessage(data) ?? "Groq 接口错误 (HTTP \(http.statusCode))"
      throw AISubtitleError.apiError(msg)
    }
    throw AISubtitleError.apiError("请求被限流，请稍后再试")
  }

  private static func extractGroqErrorMessage(_ data: Data) -> String? {
    guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let err = json["error"] as? [String: Any],
          let msg = err["message"] as? String,
          !msg.isEmpty else {
      return nil
    }
    return msg
  }

  // MARK: - Live Subtitle Translation Fallback

  private static let groqChatModels = [
    "qwen/qwen3.8-27b",
    "openai/gpt-oss-20b",
    "llama-3.3-70b-versatile"
  ]
  private static let unavailableGroqModels = OSAllocatedUnfairLock<Set<String>>(initialState: [])

  static func translateSubtitleCues(
    _ items: [(cueID: String, text: String)],
    sourceLang: String,
    targetLang: String,
    groqAPIKey: String
  ) async -> [String: String] {
    let validItems = items
      .map { (cueID: $0.cueID, text: $0.text.replacingOccurrences(of: "\r\n", with: " ").replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)) }
      .filter { !$0.cueID.isEmpty && !$0.text.isEmpty }
    guard !validItems.isEmpty else { return [:] }

    var resolved: [String: String] = [:]
    let trimmedKey = groqAPIKey.trimmingCharacters(in: .whitespacesAndNewlines)

    // Tier 1: Groq chat completions (fast, high quality when API key is configured).
    if !trimmedKey.isEmpty {
      for chunkStart in stride(from: 0, to: validItems.count, by: 20) {
        let chunkEnd = min(chunkStart + 20, validItems.count)
        let chunk = Array(validItems[chunkStart..<chunkEnd])
        let groqResults = await translateBatchWithGroq(
          chunk,
          sourceLang: sourceLang,
          targetLang: targetLang,
          apiKey: trimmedKey
        )
        for (k, v) in groqResults {
          resolved[k] = v
        }
      }
    }

    // Tier 2: Unauthenticated HTTPS translate endpoint for any remaining cues.
    let remaining = validItems.filter { resolved[$0.cueID] == nil }
    if !remaining.isEmpty {
      if !trimmedKey.isEmpty {
        Log.info("Subtitle translation falling back to web endpoint for \(remaining.count) cue(s)")
      }
      for chunkStart in stride(from: 0, to: remaining.count, by: 10) {
        let chunkEnd = min(chunkStart + 10, remaining.count)
        let chunk = Array(remaining[chunkStart..<chunkEnd])
        let webResults = await translateBatchWithGoogleGTX(
          chunk,
          sourceLang: sourceLang,
          targetLang: targetLang
        )
        for (k, v) in webResults {
          resolved[k] = v
        }
      }
    }

    let unresolvedCount = validItems.count - resolved.count
    if unresolvedCount > 0 {
      Log.warn("Subtitle translation left \(unresolvedCount)/\(validItems.count) cue(s) unresolved (\(sourceLang)->\(targetLang))")
    }
    return resolved
  }

  private static func translateBatchWithGroq(
    _ items: [(cueID: String, text: String)],
    sourceLang: String,
    targetLang: String,
    apiKey: String
  ) async -> [String: String] {
    guard !items.isEmpty else { return [:] }
    let targetLabel = targetLang == "zh-Hans" ? "Simplified Chinese (简体中文)" : "natural English"
    let sourceLabel = sourceLang == "zh-Hans" ? "Chinese" : "English"
    let numberedLines = items.enumerated().map { "[\($0.offset)] \($0.element.text)" }.joined(separator: "\n")

    let systemPrompt = "You are a concise subtitle translator. Translate each numbered \(sourceLabel) line into \(targetLabel). Output strictly one line per input using the exact same [index] prefix, preserving meaning naturally without extra commentary or markdown."

    let skipped = unavailableGroqModels.withLock { $0 }
    let candidates = groqChatModels.filter { !skipped.contains($0) }
    guard !candidates.isEmpty else { return [:] }

    var content: String? = nil
    for model in candidates {
      let payload: [String: Any] = [
        "model": model,
        "temperature": 0,
        "messages": [
          ["role": "system", "content": systemPrompt],
          ["role": "user", "content": numberedLines]
        ]
      ]
      guard let body = try? JSONSerialization.data(withJSONObject: payload) else { return [:] }

      var req = URLRequest(url: groqBaseURL.appendingPathComponent("chat/completions"))
      req.httpMethod = "POST"
      req.timeoutInterval = 15
      req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
      req.setValue("application/json", forHTTPHeaderField: "Content-Type")
      req.setValue("VedioSoul/1.0", forHTTPHeaderField: "User-Agent")
      req.httpBody = body

      guard let (data, http) = try? await sendSingleGroqRequest(req) else {
        Log.warn("Groq subtitle translation request failed for model \(model)")
        continue
      }

      if (200...299).contains(http.statusCode) {
        if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let choices = json["choices"] as? [[String: Any]],
           let message = choices.first?["message"] as? [String: Any],
           let rawContent = message["content"] as? String {
          content = rawContent
          break
        }
        Log.warn("Groq subtitle translation returned invalid JSON for model \(model)")
        continue
      }

      if http.statusCode == 404 {
        unavailableGroqModels.withLock { _ = $0.insert(model) }
        Log.warn("Groq model unavailable (404), skipping for session: \(model)")
        continue
      }
      if http.statusCode == 401 || http.statusCode == 403 {
        Log.warn("Groq subtitle translation unauthorized (HTTP \(http.statusCode)); falling back")
        return [:]
      }
      let msg = extractGroqErrorMessage(data) ?? "HTTP \(http.statusCode)"
      Log.warn("Groq subtitle translation failed (\(model)): \(msg)")
    }

    guard let rawContent = content else { return [:] }
    let stripped = rawContent.replacingOccurrences(
      of: #"<think>[\s\S]*?</think>"#,
      with: "",
      options: [.regularExpression, .caseInsensitive]
    )

    var results: [String: String] = [:]
    let regex = try? NSRegularExpression(pattern: #"^\s*\[(\d+)\]\s*(.+?)\s*$"#)
    for rawLine in stripped.components(separatedBy: .newlines) {
      let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !line.isEmpty, line != "```" else { continue }
      let range = NSRange(line.startIndex..<line.endIndex, in: line)
      guard let match = regex?.firstMatch(in: line, range: range),
            let idxRange = Range(match.range(at: 1), in: line),
            let textRange = Range(match.range(at: 2), in: line),
            let idx = Int(line[idxRange]),
            idx >= 0, idx < items.count else {
        continue
      }
      let translated = String(line[textRange]).trimmingCharacters(in: .whitespacesAndNewlines)
      if !translated.isEmpty {
        results[items[idx].cueID] = translated
      }
    }
    return results
  }

  private static func translateBatchWithGoogleGTX(
    _ items: [(cueID: String, text: String)],
    sourceLang: String,
    targetLang: String
  ) async -> [String: String] {
    guard !items.isEmpty else { return [:] }
    let sl = sourceLang == "zh-Hans" ? "zh-CN" : sourceLang
    let tl = targetLang == "zh-Hans" ? "zh-CN" : targetLang

    if items.count > 1 {
      let combined = items.map(\.text).joined(separator: "\n")
      if let translatedCombined = await googleGTXSingle(combined, sl: sl, tl: tl) {
        let lines = translatedCombined
          .components(separatedBy: "\n")
          .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
          .filter { !$0.isEmpty }
        if lines.count == items.count {
          var results: [String: String] = [:]
          for (idx, item) in items.enumerated() {
            results[item.cueID] = lines[idx]
          }
          return results
        }
      }
    }

    var results: [String: String] = [:]
    for item in items {
      if let translated = await googleGTXSingle(item.text, sl: sl, tl: tl) {
        results[item.cueID] = translated
      }
    }
    return results
  }

  private static func googleGTXSingle(_ text: String, sl: String, tl: String) async -> String? {
    var comps = URLComponents(string: "https://translate.googleapis.com/translate_a/single")
    comps?.queryItems = [
      URLQueryItem(name: "client", value: "gtx"),
      URLQueryItem(name: "sl", value: sl),
      URLQueryItem(name: "tl", value: tl),
      URLQueryItem(name: "dt", value: "t"),
      URLQueryItem(name: "q", value: text)
    ]
    guard let url = comps?.url else { return nil }

    var req = URLRequest(url: url)
    req.httpMethod = "GET"
    req.timeoutInterval = 6
    req.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")

    let config = URLSessionConfiguration.default
    config.timeoutIntervalForRequest = 6
    let session = URLSession(configuration: config)
    defer { session.finishTasksAndInvalidate() }

    guard let (data, response) = try? await session.data(for: req),
          let http = response as? HTTPURLResponse,
          (200...299).contains(http.statusCode),
          let json = try? JSONSerialization.jsonObject(with: data) as? [Any],
          let segments = json.first as? [Any] else {
      return nil
    }

    var combined = ""
    for seg in segments {
      if let pair = seg as? [Any], let piece = pair.first as? String {
        combined.append(piece)
      }
    }
    let trimmed = combined.trimmingCharacters(in: .whitespacesAndNewlines)
    return trimmed.isEmpty ? nil : trimmed
  }
}
