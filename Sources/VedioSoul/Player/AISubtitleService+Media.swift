import AVFoundation
import Foundation

extension AISubtitleService {
  static func mimeType(forExtension ext: String) -> String {
    switch ext.lowercased() {
    case "mp3": return "audio/mpeg"
    case "m4a", "mp4": return "audio/mp4"
    case "aac": return "audio/aac"
    case "ogg": return "audio/ogg"
    case "wav": return "audio/wav"
    case "flac": return "audio/flac"
    case "webm": return "audio/webm"
    default: return "application/octet-stream"
    }
  }

  // MARK: - Media Download & Audio Extraction

  static func downloadMediaForAudioExtraction(from remoteURL: URL) async throws -> URL {
    let config = URLSessionConfiguration.default
    config.timeoutIntervalForRequest = 30
    config.timeoutIntervalForResource = 300
    let session = URLSession(configuration: config)
    defer { session.finishTasksAndInvalidate() }

    let (tempURL, response) = try await session.download(from: remoteURL)
    if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
      try? FileManager.default.removeItem(at: tempURL)
      throw AISubtitleError.apiError("下载音视频流失败 (HTTP \(http.statusCode))")
    }
    var ext = remoteURL.pathExtension.lowercased()
    if ext.isEmpty, let suggested = response.suggestedFilename {
      ext = URL(fileURLWithPath: suggested).pathExtension.lowercased()
    }
    if ext.isEmpty, let mime = response.mimeType?.lowercased() {
      if mime.contains("mpeg") || mime.contains("mp3") {
        ext = "mp3"
      } else if mime.contains("mp4") || mime.contains("m4a") {
        ext = "m4a"
      } else if mime.contains("aac") {
        ext = "aac"
      } else if mime.contains("ogg") {
        ext = "ogg"
      } else if mime.contains("wav") {
        ext = "wav"
      } else if mime.contains("flac") {
        ext = "flac"
      } else if mime.contains("webm") {
        ext = "webm"
      }
    }
    if ext.isEmpty {
      ext = "mp4"
    }
    let dest = FileManager.default.temporaryDirectory
      .appendingPathComponent("vs-ai-src-\(UUID().uuidString).\(ext)")
    try FileManager.default.moveItem(at: tempURL, to: dest)
    return dest
  }

  static func extractCompactM4A(from sourceURL: URL, to outputURL: URL, bitRate: Int = 48000) async throws {
    let asset = AVURLAsset(url: sourceURL)
    let audioTracks = try await asset.loadTracks(withMediaType: .audio)
    guard let audioTrack = audioTracks.first else {
      throw AISubtitleError.noAudioTrack
    }

    let reader = try AVAssetReader(asset: asset)
    let readerSettings: [String: Any] = [
      AVFormatIDKey: kAudioFormatLinearPCM,
      AVSampleRateKey: 16000,
      AVNumberOfChannelsKey: 1,
      AVLinearPCMBitDepthKey: 16,
      AVLinearPCMIsFloatKey: false,
      AVLinearPCMIsNonInterleaved: false,
    ]
    let readerOutput = AVAssetReaderTrackOutput(track: audioTrack, outputSettings: readerSettings)
    readerOutput.alwaysCopiesSampleData = false
    guard reader.canAdd(readerOutput) else {
      throw AISubtitleError.audioExportFailed("无法配置音频解码器")
    }
    reader.add(readerOutput)

    let writer = try AVAssetWriter(outputURL: outputURL, fileType: .m4a)
    let writerSettings: [String: Any] = [
      AVFormatIDKey: kAudioFormatMPEG4AAC,
      AVSampleRateKey: 16000,
      AVNumberOfChannelsKey: 1,
      AVEncoderBitRateKey: bitRate,
    ]
    let writerInput = AVAssetWriterInput(mediaType: .audio, outputSettings: writerSettings)
    writerInput.expectsMediaDataInRealTime = false
    guard writer.canAdd(writerInput) else {
      throw AISubtitleError.audioExportFailed("无法配置音频编码器")
    }
    writer.add(writerInput)

    guard reader.startReading(), writer.startWriting() else {
      let msg = reader.error?.localizedDescription ?? writer.error?.localizedDescription ?? "启动失败"
      throw AISubtitleError.audioExportFailed(msg)
    }
    writer.startSession(atSourceTime: .zero)

    nonisolated(unsafe) var cancelledByTask = false
    nonisolated(unsafe) let cancelReader = reader
    nonisolated(unsafe) let cancelWriter = writer

    try await withTaskCancellationHandler {
      try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
        let queue = DispatchQueue(label: "vediosoul.aisub.audioexport")
        nonisolated(unsafe) var completed = false
        nonisolated(unsafe) let boxReader = reader
        nonisolated(unsafe) let boxOutput = readerOutput
        nonisolated(unsafe) let boxWriter = writer
        nonisolated(unsafe) let boxInput = writerInput

        boxInput.requestMediaDataWhenReady(on: queue) {
          while boxInput.isReadyForMoreMediaData && !completed {
            if cancelledByTask {
              completed = true
              boxReader.cancelReading()
              boxWriter.cancelWriting()
              continuation.resume(throwing: CancellationError())
              return
            }
            if let sampleBuffer = boxOutput.copyNextSampleBuffer() {
              if !boxInput.append(sampleBuffer) {
                completed = true
                boxReader.cancelReading()
                boxWriter.cancelWriting()
                let msg = boxWriter.error?.localizedDescription ?? "写入样本失败"
                continuation.resume(throwing: AISubtitleError.audioExportFailed(msg))
                return
              }
            } else {
              completed = true
              boxInput.markAsFinished()
              if boxReader.status == .failed {
                let msg = boxReader.error?.localizedDescription ?? "读取样本失败"
                boxWriter.cancelWriting()
                continuation.resume(throwing: AISubtitleError.audioExportFailed(msg))
                return
              }
              boxWriter.finishWriting {
                if cancelledByTask {
                  continuation.resume(throwing: CancellationError())
                } else if boxWriter.status == .failed {
                  let msg = boxWriter.error?.localizedDescription ?? "保存音频失败"
                  continuation.resume(throwing: AISubtitleError.audioExportFailed(msg))
                } else {
                  continuation.resume(returning: ())
                }
              }
              return
            }
          }
        }
      }
    } onCancel: {
      cancelledByTask = true
      cancelReader.cancelReading()
      cancelWriter.cancelWriting()
    }
  }
}
