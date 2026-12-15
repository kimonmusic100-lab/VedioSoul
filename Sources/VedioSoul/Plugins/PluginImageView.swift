import AppKit
import SwiftUI

@MainActor
final class PluginImageCache {
  static let shared = PluginImageCache()

  private let cache = NSCache<NSURL, NSImage>()
  private var inFlight: [URL: Task<Data?, Never>] = [:]

  private init() {
    cache.countLimit = 120
  }

  func cachedImage(for url: URL) -> NSImage? {
    cache.object(forKey: url as NSURL)
  }

  func image(for url: URL) async -> NSImage? {
    if let cached = cache.object(forKey: url as NSURL) {
      return cached
    }

    let task: Task<Data?, Never>
    if let existingTask = inFlight[url] {
      task = existingTask
    } else {
      let created = Task<Data?, Never> {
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
      inFlight[url] = created
      task = created
    }

    let data = await task.value
    inFlight.removeValue(forKey: url)

    if let cached = cache.object(forKey: url as NSURL) {
      return cached
    }
    guard let data, let loaded = NSImage(data: data) else {
      return nil
    }
    cache.setObject(loaded, forKey: url as NSURL)
    return loaded
  }
}

struct PluginImageView: View {
  let url: URL?
  var contentMode: ContentMode = .fill

  @State private var image: NSImage? = nil

  var body: some View {
    ZStack {
      Color.white.opacity(0.05)

      if let image {
        Image(nsImage: image)
          .resizable()
          .aspectRatio(contentMode: contentMode)
          .transition(.opacity.animation(.easeOut(duration: 0.2)))
      }
    }
    .task(id: url) {
      guard let url else {
        image = nil
        return
      }
      if let cached = PluginImageCache.shared.cachedImage(for: url) {
        image = cached
        return
      }
      image = nil
      let loaded = await PluginImageCache.shared.image(for: url)
      guard !Task.isCancelled else { return }
      image = loaded
    }
  }
}
