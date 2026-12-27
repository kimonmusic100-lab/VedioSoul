import AppKit
import SwiftUI

private enum PluginLogoCache {
  static let shared = NSCache<NSURL, NSImage>()

  static func image(at url: URL) -> NSImage? {
    let key = url as NSURL
    if let cached = shared.object(forKey: key) {
      return cached
    }
    guard let loaded = NSImage(contentsOf: url) else { return nil }
    shared.setObject(loaded, forKey: key)
    return loaded
  }
}

struct PluginLogoView: View {
  let plugin: InstalledPlugin
  let size: CGFloat

  var body: some View {
    if let url = plugin.logoURL, let image = PluginLogoCache.image(at: url) {
      Image(nsImage: image)
        .resizable()
        .interpolation(.high)
        .aspectRatio(contentMode: .fit)
        .frame(width: size, height: size)
    } else {
      let brand = plugin.manifest.effectiveBrand
      let brandColor = Color(hex: brand.primaryHex)
      let initial = String(brand.displayName.prefix(1))
      ZStack {
        RoundedRectangle(cornerRadius: max(6, size * 0.28), style: .continuous)
          .fill(brandColor.opacity(0.22))
        Text(initial)
          .font(.system(size: size * 0.48, weight: .bold, design: .rounded))
          .foregroundStyle(brandColor)
      }
      .frame(width: size, height: size)
    }
  }
}
