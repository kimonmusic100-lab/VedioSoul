import Cocoa
import os
import CThumb

final class ThumbnailService {
  private struct RequestState {
    var latestToken: UInt64 = 0
    var cachePath: String = ""
    var cache: [Int: CGImage] = [:]
    var cacheOrder: [Int] = []
  }

  private let queue = DispatchQueue(label: "vediosoul.thumb", qos: .userInitiated)
  private let state = OSAllocatedUnfairLock(initialState: RequestState())
  private let maxWidth: Int32 = 240
  private let maxCacheEntries = 120

  // Accessed only on `queue`
  private var openPath: String?
  private var extractor: OpaquePointer?

  deinit {
    let ext = extractor
    extractor = nil
    if let ext {
      thumb_extractor_close(ext)
    }
  }

  func bucketStep(for duration: Double) -> Double {
    guard duration > 0 else { return 1.0 }
    return max(1.0, min(5.0, (duration / 160.0).rounded()))
  }

  func reset() {
    state.withLock { s in
      s.latestToken &+= 1
      s.cachePath = ""
      s.cache.removeAll()
      s.cacheOrder.removeAll()
    }
    queue.async { [weak self] in
      self?.closeExtractor()
    }
  }

  func shutdown() {
    state.withLock { s in
      s.latestToken &+= 1
    }
    queue.sync {
      self.closeExtractor()
    }
  }

  func requestThumbnail(
    for path: String,
    at seconds: Double,
    duration: Double,
    completion: @escaping (Double, NSImage?) -> Void
  ) {
    guard !path.isEmpty, !path.contains("://"), duration > 0 else {
      completion(seconds, nil)
      return
    }

    let step = bucketStep(for: duration)
    let clamped = min(max(seconds, 0), max(duration - 0.5, 0))
    let bucket = Int((clamped / step).rounded())
    let targetTime = min(Double(bucket) * step, max(duration - 0.5, 0))

    let cachedOrToken: (CGImage?, UInt64) = state.withLock { s in
      if s.cachePath != path {
        s.cachePath = path
        s.cache.removeAll()
        s.cacheOrder.removeAll()
      }
      if let hit = s.cache[bucket] {
        return (hit, s.latestToken)
      }
      s.latestToken &+= 1
      return (nil, s.latestToken)
    }

    if let hit = cachedOrToken.0 {
      let nsImage = NSImage(cgImage: hit, size: NSSize(width: hit.width, height: hit.height))
      completion(targetTime, nsImage)
      return
    }

    let token = cachedOrToken.1
    queue.async { [weak self] in
      guard let self else { return }
      let stillLatest = self.state.withLock { $0.latestToken == token }
      guard stillLatest else { return }

      if self.openPath != path {
        self.closeExtractor()
        self.openPath = path
        self.extractor = path.withCString { cPath in
          thumb_extractor_open(cPath, self.maxWidth)
        }
      }

      guard let ext = self.extractor else {
        DispatchQueue.main.async {
          completion(targetTime, nil)
        }
        return
      }

      var rgbaPtr: UnsafePointer<UInt8>?
      var w: Int32 = 0
      var h: Int32 = 0
      var stride: Int32 = 0
      let res = thumb_extractor_frame_at(ext, targetTime, &rgbaPtr, &w, &h, &stride)

      guard res == 0, let rgbaPtr, w > 0, h > 0, stride > 0 else {
        DispatchQueue.main.async {
          completion(targetTime, nil)
        }
        return
      }

      let byteCount = Int(stride) * Int(h)
      let data = Data(bytes: rgbaPtr, count: byteCount)
      let cgImage = Self.makeCGImage(from: data, width: Int(w), height: Int(h), bytesPerRow: Int(stride))

      if let cgImage {
        self.state.withLock { s in
          guard s.cachePath == path else { return }
          if s.cache[bucket] == nil {
            s.cacheOrder.append(bucket)
          }
          s.cache[bucket] = cgImage
          while s.cacheOrder.count > self.maxCacheEntries {
            let oldest = s.cacheOrder.removeFirst()
            s.cache.removeValue(forKey: oldest)
          }
        }
      }

      DispatchQueue.main.async {
        let isStillValid = self.state.withLock { $0.latestToken == token }
        guard isStillValid else { return }
        let nsImage = cgImage.map { NSImage(cgImage: $0, size: NSSize(width: $0.width, height: $0.height)) }
        completion(targetTime, nsImage)
      }
    }
  }

  private func closeExtractor() {
    if let ext = extractor {
      thumb_extractor_close(ext)
      extractor = nil
    }
    openPath = nil
  }

  private static func makeCGImage(from data: Data, width: Int, height: Int, bytesPerRow: Int) -> CGImage? {
    guard let provider = CGDataProvider(data: data as CFData) else { return nil }
    let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
    let bitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue)
    return CGImage(
      width: width,
      height: height,
      bitsPerComponent: 8,
      bitsPerPixel: 32,
      bytesPerRow: bytesPerRow,
      space: colorSpace,
      bitmapInfo: bitmapInfo,
      provider: provider,
      decode: nil,
      shouldInterpolate: true,
      intent: .defaultIntent
    )
  }
}
