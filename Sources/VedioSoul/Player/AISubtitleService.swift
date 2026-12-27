import CryptoKit
import Foundation

struct AISubtitleCue: Sendable {
  let start: Double
  let end: Double
  var text: String
}

enum AISubtitleError: LocalizedError {
  case missingAPIKey
  case invalidMediaURL
  case noAudioTrack
  case audioExportFailed(String)
  case audioTooLarge(Int)
  case emptyTranscription
  case apiError(String)

  var errorDescription: String? {
    switch self {
    case .missingAPIKey:
      return "请先填写 Groq API Key"
    case .invalidMediaURL:
      return "当前媒体地址无法读取音频"
    case .noAudioTrack:
      return "当前视频不包含音轨"
    case .audioExportFailed(let reason):
      return "提取音频失败：\(reason)"
    case .audioTooLarge(let mb):
      return "提取的音频约 \(mb) MB，超出免费接口 25 MB 限制"
    case .emptyTranscription:
      return "未能识别到有效语音内容"
    case .apiError(let message):
      return message
    }
  }
}

enum AISubtitleService {
  static let groqBaseURL = URL(string: "https://api.groq.com/openai/v1")!
  static let maxUploadBytes = 24 * 1024 * 1024
  static var aiSubtitlesDirectory: URL {
    let dir = HistoryStore.appSupportDir.appendingPathComponent("AISubtitles", isDirectory: true)
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return dir
  }

  static func cacheFolder(for cacheKey: String) -> URL {
    let digest = SHA256.hash(data: Data(cacheKey.utf8))
    let hex = digest.map { String(format: "%02x", $0) }.joined()
    return aiSubtitlesDirectory.appendingPathComponent(String(hex.prefix(24)), isDirectory: true)
  }

  static func targetPaths(
    cacheKey: String,
    localFileURL: URL?
  ) -> (englishURL: URL, chineseURL: URL) {
    if let localFileURL, localFileURL.isFileURL {
      let subsDir = localFileURL.deletingLastPathComponent().appendingPathComponent("subs", isDirectory: true)
      let stem = localFileURL.deletingPathExtension().lastPathComponent
      return (
        subsDir.appendingPathComponent("\(stem).en.vtt"),
        subsDir.appendingPathComponent("\(stem).zh-cn.vtt")
      )
    }
    let dir = cacheFolder(for: cacheKey)
    return (
      dir.appendingPathComponent("en.vtt"),
      dir.appendingPathComponent("zh-cn.vtt")
    )
  }

  static func cachedSubtitleFiles(
    cacheKey: String,
    localFileURL: URL?
  ) -> [(path: String, title: String, lang: String)] {
    let targets = targetPaths(cacheKey: cacheKey, localFileURL: localFileURL)
    let fm = FileManager.default
    var result: [(path: String, title: String, lang: String)] = []
    if fm.fileExists(atPath: targets.chineseURL.path) {
      result.append((targets.chineseURL.path, "中文 (AI)", "zh-cn"))
    }
    if fm.fileExists(atPath: targets.englishURL.path) {
      result.append((targets.englishURL.path, "English (AI)", "en"))
    }
    return result
  }

  static func diarizedTranscriptTargetURL(
    cacheKey: String,
    localFileURL: URL?
  ) -> URL {
    if let localFileURL, localFileURL.isFileURL {
      let subsDir = localFileURL.deletingLastPathComponent().appendingPathComponent("subs", isDirectory: true)
      let stem = localFileURL.deletingPathExtension().lastPathComponent
      return subsDir.appendingPathComponent("\(stem).diarized.vtt")
    }
    return cacheFolder(for: cacheKey).appendingPathComponent("diarized.vtt")
  }

  static func transcriptTargetURL(
    cacheKey: String,
    localFileURL: URL?
  ) -> URL {
    if let localFileURL, localFileURL.isFileURL {
      let subsDir = localFileURL.deletingLastPathComponent().appendingPathComponent("subs", isDirectory: true)
      let stem = localFileURL.deletingPathExtension().lastPathComponent
      return subsDir.appendingPathComponent("\(stem).transcript.vtt")
    }
    return cacheFolder(for: cacheKey).appendingPathComponent("transcript.vtt")
  }

  static func cachedTranscriptURL(
    cacheKey: String,
    localFileURL: URL?
  ) -> URL? {
    let fm = FileManager.default
    let targets = targetPaths(cacheKey: cacheKey, localFileURL: localFileURL)
    let candidates = [
      diarizedTranscriptTargetURL(cacheKey: cacheKey, localFileURL: localFileURL),
      transcriptTargetURL(cacheKey: cacheKey, localFileURL: localFileURL),
      targets.chineseURL,
      targets.englishURL
    ]
    for url in candidates where fm.fileExists(atPath: url.path) {
      if let data = try? Data(contentsOf: url), !data.isEmpty {
        return url
      }
    }
    return nil
  }
}
