import SwiftUI

struct SubtitleStyle: Codable, Equatable {
  struct ColorPreset: Identifiable {
    let hex: String
    let name: String
    let color: Color
    var id: String { hex }
  }

  var scale: Double = 1.0
  var position: Double = 100.0
  var secondaryPosition: Double = 84.0
  var bilingualSpacing: Double = 4.0
  var secondaryScale: Double = 0.82
  var borderSize: Double = 3.0
  var colorHex: String = "#FFFFFFFF"
  var hasBackgroundBox: Bool = false
  var overrideASS: Bool = false

  enum CodingKeys: String, CodingKey {
    case scale
    case position
    case secondaryPosition
    case bilingualSpacing
    case secondaryScale
    case borderSize
    case colorHex
    case hasBackgroundBox
    case overrideASS
  }

  init(
    scale: Double = 1.0,
    position: Double = 100.0,
    secondaryPosition: Double = 84.0,
    bilingualSpacing: Double = 4.0,
    secondaryScale: Double = 0.82,
    borderSize: Double = 3.0,
    colorHex: String = "#FFFFFFFF",
    hasBackgroundBox: Bool = false,
    overrideASS: Bool = false
  ) {
    self.scale = scale
    self.position = position
    self.secondaryPosition = secondaryPosition
    self.bilingualSpacing = bilingualSpacing
    self.secondaryScale = secondaryScale
    self.borderSize = borderSize
    self.colorHex = colorHex
    self.hasBackgroundBox = hasBackgroundBox
    self.overrideASS = overrideASS
  }

  init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    self.scale = try container.decodeIfPresent(Double.self, forKey: .scale) ?? 1.0
    self.position = try container.decodeIfPresent(Double.self, forKey: .position) ?? 100.0
    self.secondaryPosition = try container.decodeIfPresent(Double.self, forKey: .secondaryPosition) ?? 84.0
    self.bilingualSpacing = try container.decodeIfPresent(Double.self, forKey: .bilingualSpacing) ?? 4.0
    self.secondaryScale = try container.decodeIfPresent(Double.self, forKey: .secondaryScale) ?? 0.82
    self.borderSize = try container.decodeIfPresent(Double.self, forKey: .borderSize) ?? 3.0
    self.colorHex = try container.decodeIfPresent(String.self, forKey: .colorHex) ?? "#FFFFFFFF"
    self.hasBackgroundBox = try container.decodeIfPresent(Bool.self, forKey: .hasBackgroundBox) ?? false
    self.overrideASS = try container.decodeIfPresent(Bool.self, forKey: .overrideASS) ?? false
  }

  var swiftUIColor: Color {
    if let preset = Self.colorPresets.first(where: { $0.hex.caseInsensitiveCompare(colorHex) == .orderedSame }) {
      return preset.color
    }
    let hex = colorHex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
    guard hex.count == 8, let value = UInt64(hex, radix: 16) else {
      return .white
    }
    let a = Double((value >> 24) & 0xFF) / 255.0
    let r = Double((value >> 16) & 0xFF) / 255.0
    let g = Double((value >> 8) & 0xFF) / 255.0
    let b = Double(value & 0xFF) / 255.0
    return Color(.sRGB, red: r, green: g, blue: b, opacity: a)
  }

  static let colorPresets: [ColorPreset] = [
    ColorPreset(hex: "#FFFFFFFF", name: "纯白", color: Color.white),
    ColorPreset(hex: "#FFFFE066", name: "暖黄", color: Color(red: 1.0, green: 0.88, blue: 0.40)),
    ColorPreset(hex: "#FFD8D8D8", name: "柔灰", color: Color(red: 0.85, green: 0.85, blue: 0.85)),
    ColorPreset(hex: "#FFB8F2C6", name: "浅绿", color: Color(red: 0.72, green: 0.95, blue: 0.78))
  ]

  private static let defaultsKey = "subtitleStyle"

  static func load() -> SubtitleStyle {
    guard let data = UserDefaults.standard.data(forKey: defaultsKey),
          let decoded = try? JSONDecoder().decode(SubtitleStyle.self, from: data) else {
      return SubtitleStyle()
    }
    return decoded
  }

  func save() {
    if let data = try? JSONEncoder().encode(self) {
      UserDefaults.standard.set(data, forKey: Self.defaultsKey)
    }
  }
}
