import AppKit
import ImageIO
import SwiftUI

@MainActor
final class PluginImageCache {
  static let shared = PluginImageCache()

  private let cache = NSCache<NSString, NSImage>()
  private var inFlightData: [URL: Task<Data?, Never>] = [:]
  private var inFlightDecoded: [String: Task<CGImage?, Never>] = [:]

  private init() {
    cache.countLimit = 180
  }

  private static func bucketedPixelSize(_ requested: Int) -> Int {
    if requested <= 96 { return 96 }
    if requested <= 180 { return 180 }
    if requested <= 440 { return 440 }
    if requested <= 520 { return 520 }
    return min(requested, 960)
  }

  private static func cacheKey(for url: URL, maxPixelSize: Int) -> String {
    "\(url.absoluteString)#\(bucketedPixelSize(maxPixelSize))"
  }

  func cachedImage(for url: URL, maxPixelSize: Int = 520) -> NSImage? {
    cache.object(forKey: Self.cacheKey(for: url, maxPixelSize: maxPixelSize) as NSString)
  }

  func cachedAmbientImage(for url: URL) -> NSImage? {
    cachedImage(for: url, maxPixelSize: 96)
  }

  func ambientImage(for url: URL) async -> NSImage? {
    await image(for: url, maxPixelSize: 96)
  }

  func image(for url: URL, maxPixelSize: Int = 520) async -> NSImage? {
    let bucket = Self.bucketedPixelSize(maxPixelSize)
    let key = Self.cacheKey(for: url, maxPixelSize: bucket)

    if let cached = cache.object(forKey: key as NSString) {
      return cached
    }

    if let existingDecoded = inFlightDecoded[key] {
      if let cgImage = await existingDecoded.value {
        return cache.object(forKey: key as NSString)
          ?? NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
      }
      return cache.object(forKey: key as NSString)
    }

    let dataTask: Task<Data?, Never>
    if let existingData = inFlightData[url] {
      dataTask = existingData
    } else {
      let created = Task.detached(priority: .userInitiated) { () -> Data? in
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.cachePolicy = .returnCacheDataElseLoad
        do {
          let (data, response) = try await URLSession.shared.data(for: request)
          if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            return nil
          }
          return data
        } catch {
          return nil
        }
      }
      inFlightData[url] = created
      dataTask = created
    }

    let decodeTask = Task.detached(priority: .userInitiated) { () -> CGImage? in
      guard let data = await dataTask.value else { return nil }
      return Self.decodeDownsampledCGImage(data: data, maxPixelSize: bucket)
    }

    inFlightDecoded[key] = decodeTask
    let cgImage = await decodeTask.value
    inFlightDecoded.removeValue(forKey: key)
    let fallbackData = (cgImage == nil) ? await dataTask.value : nil
    inFlightData.removeValue(forKey: url)

    let decoded: NSImage?
    if let cgImage {
      decoded = NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
    } else if let fallbackData {
      decoded = NSImage(data: fallbackData)
    } else {
      decoded = nil
    }
    if let decoded {
      cache.setObject(decoded, forKey: key as NSString)
    }
    return decoded
  }

  nonisolated private static func decodeDownsampledCGImage(data: Data, maxPixelSize: Int) -> CGImage? {
    let cfData = data as CFData
    let sourceOptions: [CFString: Any] = [kCGImageSourceShouldCache: false]
    guard let source = CGImageSourceCreateWithData(cfData, sourceOptions as CFDictionary) else {
      return nil
    }

    let thumbOptions: [CFString: Any] = [
      kCGImageSourceCreateThumbnailFromImageAlways: true,
      kCGImageSourceShouldCacheImmediately: true,
      kCGImageSourceCreateThumbnailWithTransform: true,
      kCGImageSourceThumbnailMaxPixelSize: max(32, maxPixelSize)
    ]

    return CGImageSourceCreateThumbnailAtIndex(source, 0, thumbOptions as CFDictionary)
  }
}

struct PluginImageView: View {
  let url: URL?
  var contentMode: ContentMode = .fill
  var maxPixelSize: Int = 520
  var fitWideLogo: Bool = false

  @State private var image: NSImage? = nil

  private var isWideLogo: Bool {
    guard fitWideLogo, let image, image.size.height > 0 else { return false }
    return (image.size.width / image.size.height) >= 1.8
  }

  var body: some View {
    (isWideLogo ? Color.white : Theme.surfaceHigh)
      .overlay {
        if let image {
          if isWideLogo {
            Image(nsImage: image)
              .resizable()
              .aspectRatio(contentMode: .fit)
              .padding(10)
              .transition(.opacity.animation(.easeOut(duration: 0.18)))
          } else {
            Image(nsImage: image)
              .resizable()
              .aspectRatio(contentMode: contentMode)
              .transition(.opacity.animation(.easeOut(duration: 0.18)))
          }
        }
      }
      .clipped()
      .task(id: "\(url?.absoluteString ?? "")#\(maxPixelSize)") {
        guard let url else {
          image = nil
          return
        }
        if let cached = PluginImageCache.shared.cachedImage(for: url, maxPixelSize: maxPixelSize) {
          image = cached
          return
        }
        image = nil
        let loaded = await PluginImageCache.shared.image(for: url, maxPixelSize: maxPixelSize)
        guard !Task.isCancelled else { return }
        image = loaded
      }
  }
}

struct PluginAmbientImageView: View {
  let url: URL?
  var blurRadius: CGFloat = 24
  var saturation: Double = 1.25

  @State private var image: NSImage? = nil

  var body: some View {
    GeometryReader { geo in
      Group {
        if let image {
          Image(nsImage: image)
            .resizable()
            .aspectRatio(contentMode: .fill)
            .frame(width: geo.size.width, height: geo.size.height)
            .scaleEffect(1.32)
            .saturation(saturation)
            .blur(radius: blurRadius)
            .clipped()
        } else {
          Color(hex: 0x161922)
        }
      }
      .frame(width: geo.size.width, height: geo.size.height)
      .clipped()
    }
    .allowsHitTesting(false)
    .task(id: url) {
      guard let url else {
        image = nil
        return
      }
      if let cached = PluginImageCache.shared.cachedAmbientImage(for: url) {
        image = cached
        return
      }
      let loaded = await PluginImageCache.shared.ambientImage(for: url)
      guard !Task.isCancelled else { return }
      image = loaded
    }
  }
}
