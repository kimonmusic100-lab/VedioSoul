import Foundation

extension AISubtitleService {
  // MARK: - Deepgram Acoustic Speaker Diarization (+ Hybrid Groq Whisper)

  private static func inferLanguageHint(from contextPrompt: String?) -> String? {
    guard let text = contextPrompt, !text.isEmpty else { return nil }
    var cjkCount = 0
    for scalar in text.unicodeScalars {
      if (0x4E00...0x9FFF).contains(scalar.value) || (0x3400...0x4DBF).contains(scalar.value) {
        cjkCount += 1
        if cjkCount >= 2 { return "zh" }
      }
    }
    return nil
  }

  static func generateDiarizedTranscript(
    mediaPath: String,
    cacheKey: String,
    apiKey: String,
    groqAPIKey: String? = nil,
    contextPrompt: String? = nil,
    forceRegenerate: Bool = false,
    onProgress: @MainActor @Sendable (String) -> Void
  ) async throws -> URL {
    let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmedKey.isEmpty else {
      throw AISubtitleError.apiError("请先填写 Deepgram API Key")
    }
    let trimmedGroqKey = groqAPIKey?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    let useHybrid = !trimmedGroqKey.isEmpty

    let isStream = mediaPath.contains("://")
    let localFileURL = isStream ? nil : URL(fileURLWithPath: mediaPath)
    let targetURL = diarizedTranscriptTargetURL(cacheKey: cacheKey, localFileURL: localFileURL)
    let fm = FileManager.default

    if !forceRegenerate,
       fm.fileExists(atPath: targetURL.path),
       let existing = try? Data(contentsOf: targetURL),
       !TranscriptParser.parse(data: existing, fileExtension: "vtt").isEmpty {
      return targetURL
    }

    try fm.createDirectory(at: targetURL.deletingLastPathComponent(), withIntermediateDirectories: true)

    let languageHint = inferLanguageHint(from: contextPrompt)
    await onProgress(useHybrid ? "识别语音与说话人…" : "云端识别说话人…")

    // Capture immutable values for concurrent tasks.
    let dgPath = mediaPath
    let dgKey = trimmedKey
    let gqKey = trimmedGroqKey
    let promptCopy = contextPrompt

    // Download remote audio once when hybrid mode runs so we don't fetch the full stream twice.
    var sharedDownloadedURL: URL? = nil
    defer {
      if let sharedDownloadedURL {
        try? fm.removeItem(at: sharedDownloadedURL)
      }
    }
    let resolvedMediaPath: String
    if useHybrid && isStream, let remoteURL = URL(string: dgPath) {
      await onProgress("下载音频中…")
      let downloaded = try await downloadMediaForAudioExtraction(from: remoteURL)
      sharedDownloadedURL = downloaded
      resolvedMediaPath = downloaded.path
    } else {
      resolvedMediaPath = dgPath
    }
    let effectiveIsStream = resolvedMediaPath.contains("://")

    async let deepgramResult: Result<Data, Error> = {
      do {
        let data = try await Self.fetchDeepgramData(
          mediaPath: resolvedMediaPath,
          isStream: effectiveIsStream,
          apiKey: dgKey,
          languageHint: languageHint,
          onProgress: onProgress
        )
        return .success(data)
      } catch {
        return .failure(error)
      }
    }()

    let finalCues: [TranscriptCue]
    if useHybrid {
      async let groqResult: Result<[AISubtitleCue], Error> = {
        do {
          let prepared = try await Self.prepareAudioForGroq(mediaPath: resolvedMediaPath)
          let cues = try await Self.transcribeWithGroq(
            audioData: prepared.data,
            filename: prepared.filename,
            mimeType: prepared.mimeType,
            prompt: promptCopy,
            apiKey: gqKey
          )
          return .success(cues)
        } catch {
          return .failure(error)
        }
      }()

      let (dgRes, gqRes) = await (deepgramResult, groqResult)

      switch (dgRes, gqRes) {
      case (.success(let dgData), .success(let gqCues)):
        let converted = gqCues.enumerated().map { idx, c in
          TranscriptCue(
            id: "hyb-\(idx)-\(Int((c.start * 1000).rounded()))",
            startSec: c.start,
            endSec: max(c.end, c.start),
            speakerId: nil,
            speakerName: nil,
            text: c.text
          )
        }
        let spans = TranscriptParser.extractDeepgramSpeakerSpans(data: dgData)
        if !converted.isEmpty && !spans.isEmpty {
          finalCues = TranscriptParser.assignSpeakers(to: converted, using: spans)
        } else if !converted.isEmpty {
          finalCues = converted
        } else {
          finalCues = TranscriptParser.parseDeepgramJSON(data: dgData)
        }

      case (.success(let dgData), .failure(let gqErr)):
        Log.warn("Hybrid Groq transcription failed, falling back to Deepgram text: \(gqErr.localizedDescription)")
        finalCues = TranscriptParser.parseDeepgramJSON(data: dgData)

      case (.failure(let dgErr), .success(let gqCues)):
        if forceRegenerate {
          throw dgErr
        }
        Log.warn("Hybrid Deepgram diarization failed, falling back to Groq text: \(dgErr.localizedDescription)")
        finalCues = gqCues.enumerated().map { idx, c in
          TranscriptCue(
            id: "gq-\(idx)-\(Int((c.start * 1000).rounded()))",
            startSec: c.start,
            endSec: max(c.end, c.start),
            speakerId: nil,
            speakerName: nil,
            text: c.text
          )
        }

      case (.failure(let dgErr), .failure):
        throw dgErr
      }
    } else {
      let dgData = try await deepgramResult.get()
      finalCues = TranscriptParser.parseDeepgramJSON(data: dgData)
    }

    guard !finalCues.isEmpty else {
      throw AISubtitleError.emptyTranscription
    }

    let vtt = TranscriptParser.formatWebVTT(finalCues)
    try vtt.write(to: targetURL, atomically: true, encoding: .utf8)
    return targetURL
  }

  private static func isPrivateOrLoopbackHost(_ host: String?) -> Bool {
    guard let h = host?.lowercased() else { return false }
    if h == "localhost" || h == "::1" || h == "[::1]" || h.hasSuffix(".local") {
      return true
    }
    let parts = h.split(separator: ".").compactMap { Int($0) }
    guard parts.count == 4 else { return false }
    if parts[0] == 127 || parts[0] == 10 || parts[0] == 0 { return true }
    if parts[0] == 192 && parts[1] == 168 { return true }
    if parts[0] == 169 && parts[1] == 254 { return true }
    if parts[0] == 172 && (16...31).contains(parts[1]) { return true }
    return false
  }

  private static func downloadAndTranscribeBinary(
    from remoteURL: URL,
    apiKey: String,
    languageHint: String?,
    onProgress: @MainActor @Sendable (String) -> Void
  ) async throws -> Data {
    let fm = FileManager.default
    await onProgress("下载音频上传识别…")
    let downloaded = try await downloadMediaForAudioExtraction(from: remoteURL)
    defer { try? fm.removeItem(at: downloaded) }
    let ext = downloaded.pathExtension.lowercased()
    let audioData = try Data(contentsOf: downloaded)
    return try await requestDeepgramBinary(
      audioData: audioData,
      mimeType: mimeType(forExtension: ext),
      apiKey: apiKey,
      languageHint: languageHint
    )
  }

  private static func fetchDeepgramData(
    mediaPath: String,
    isStream: Bool,
    apiKey: String,
    languageHint: String?,
    onProgress: @MainActor @Sendable (String) -> Void
  ) async throws -> Data {
    if isStream, let remoteURL = URL(string: mediaPath) {
      if Self.isPrivateOrLoopbackHost(remoteURL.host) {
        return try await downloadAndTranscribeBinary(
          from: remoteURL,
          apiKey: apiKey,
          languageHint: languageHint,
          onProgress: onProgress
        )
      }
      do {
        return try await requestDeepgramURL(
          remoteURL: remoteURL.absoluteString,
          apiKey: apiKey,
          languageHint: languageHint
        )
      } catch let err as AISubtitleError {
        if case .apiError(let msg) = err,
           msg.contains("Key") || msg.contains("余额") || msg.contains("频繁") {
          throw err
        }
        return try await downloadAndTranscribeBinary(
          from: remoteURL,
          apiKey: apiKey,
          languageHint: languageHint,
          onProgress: onProgress
        )
      }
    } else {
      let fileURL = URL(fileURLWithPath: mediaPath)
      let ext = fileURL.pathExtension.lowercased()
      let audioData = try Data(contentsOf: fileURL)
      return try await requestDeepgramBinary(
        audioData: audioData,
        mimeType: mimeType(forExtension: ext),
        apiKey: apiKey,
        languageHint: languageHint
      )
    }
  }

  private static func deepgramEndpoint(model: String, languageHint: String?) -> URL {
    var comps = URLComponents(string: "https://api.deepgram.com/v1/listen")!
    var items = [
      URLQueryItem(name: "model", value: model),
      URLQueryItem(name: "diarize", value: "true"),
      URLQueryItem(name: "utterances", value: "true"),
      URLQueryItem(name: "smart_format", value: "true")
    ]
    if let languageHint, !languageHint.isEmpty {
      items.append(URLQueryItem(name: "language", value: languageHint))
    } else {
      items.append(URLQueryItem(name: "detect_language", value: "true"))
    }
    comps.queryItems = items
    return comps.url!
  }

  private static func requestDeepgramURL(
    remoteURL: String,
    apiKey: String,
    languageHint: String?
  ) async throws -> Data {
    let body = try JSONSerialization.data(withJSONObject: ["url": remoteURL])
    return try await sendDeepgramWithModelFallback(
      body: body,
      contentType: "application/json",
      apiKey: apiKey,
      languageHint: languageHint
    )
  }

  private static func requestDeepgramBinary(
    audioData: Data,
    mimeType: String,
    apiKey: String,
    languageHint: String?
  ) async throws -> Data {
    return try await sendDeepgramWithModelFallback(
      body: audioData,
      contentType: mimeType,
      apiKey: apiKey,
      languageHint: languageHint
    )
  }

  private static func sendDeepgramWithModelFallback(
    body: Data,
    contentType: String,
    apiKey: String,
    languageHint: String?
  ) async throws -> Data {
    let models = ["nova-3", "nova-2"]
    var lastError: Error = AISubtitleError.apiError("Deepgram 请求失败")

    for (idx, model) in models.enumerated() {
      var req = URLRequest(url: deepgramEndpoint(model: model, languageHint: languageHint))
      req.httpMethod = "POST"
      req.timeoutInterval = 240
      req.setValue("Token \(apiKey)", forHTTPHeaderField: "Authorization")
      req.setValue(contentType, forHTTPHeaderField: "Content-Type")
      req.httpBody = body

      let (data, http) = try await sendSingleGroqRequest(req)
      if (200...299).contains(http.statusCode) {
        return data
      }
      if http.statusCode == 400 && idx == 0 {
        lastError = AISubtitleError.apiError(extractDeepgramErrorMessage(data) ?? "Deepgram 模型不支持")
        continue
      }
      if http.statusCode == 401 || http.statusCode == 403 {
        throw AISubtitleError.apiError("Deepgram API Key 无效或额度不足")
      }
      if http.statusCode == 402 {
        throw AISubtitleError.apiError("Deepgram 账户余额不足")
      }
      if http.statusCode == 429 {
        throw AISubtitleError.apiError("Deepgram 请求过于频繁，请稍后重试")
      }
      let msg = extractDeepgramErrorMessage(data) ?? "Deepgram 接口错误 (HTTP \(http.statusCode))"
      throw AISubtitleError.apiError(msg)
    }

    throw lastError
  }

  private static func extractDeepgramErrorMessage(_ data: Data) -> String? {
    guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
      return nil
    }
    if let errMsg = json["err_msg"] as? String, !errMsg.isEmpty {
      return errMsg
    }
    if let msg = json["message"] as? String, !msg.isEmpty {
      return msg
    }
    return nil
  }
}
