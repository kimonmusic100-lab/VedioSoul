import AppKit
import SwiftUI

extension AppAppearanceMode {
  var preferredColorScheme: ColorScheme {
    switch self {
    case .dark: .dark
    case .light: .light
    }
  }
}

private extension NSColor {
  convenience init(hex: UInt32, alpha: Double = 1.0) {
    let r = Double((hex >> 16) & 0xFF) / 255.0
    let g = Double((hex >> 8) & 0xFF) / 255.0
    let b = Double(hex & 0xFF) / 255.0
    self.init(srgbRed: r, green: g, blue: b, alpha: alpha)
  }
}

extension Color {
  init(hex: UInt32, alpha: Double = 1.0) {
    let r = Double((hex >> 16) & 0xFF) / 255.0
    let g = Double((hex >> 8) & 0xFF) / 255.0
    let b = Double(hex & 0xFF) / 255.0
    self.init(red: r, green: g, blue: b, opacity: alpha)
  }

  static func dynamic(dark: NSColor, light: NSColor) -> Color {
    Color(nsColor: NSColor(name: nil) { appearance in
      let match = appearance.bestMatch(from: [.darkAqua, .aqua])
      return match == .aqua ? light : dark
    })
  }

  static func dynamicHex(
    dark: UInt32, darkAlpha: Double = 1.0,
    light: UInt32, lightAlpha: Double = 1.0
  ) -> Color {
    dynamic(
      dark: NSColor(hex: dark, alpha: darkAlpha),
      light: NSColor(hex: light, alpha: lightAlpha)
    )
  }
}

enum Theme {
  // MARK: - Neutral Surface Ladder (Dark Obsidian / Daylight Porcelain)
  static let canvas = Color.dynamicHex(dark: 0x0D0E12, light: 0xF6F8FC)
  static let surfaceLow = Color.dynamicHex(dark: 0x14161B, light: 0xEFF3F9)
  static let surface = Color.dynamicHex(dark: 0xFFFFFF, darkAlpha: 0.065, light: 0xFFFFFF, lightAlpha: 0.46)
  static let surfaceHigh = Color.dynamicHex(dark: 0xFFFFFF, darkAlpha: 0.105, light: 0x0F172A, lightAlpha: 0.065)
  static let surfaceHover = Color.dynamicHex(dark: 0xFFFFFF, darkAlpha: 0.165, light: 0x0F172A, lightAlpha: 0.115)

  // MARK: - Ink Hierarchy
  static let brightText = Color.dynamicHex(dark: 0xFFFFFF, light: 0x111318)
  static let primaryText = Color.dynamicHex(dark: 0xF1F3F4, darkAlpha: 0.96, light: 0x1F2229, lightAlpha: 0.96)
  static let secondaryText = Color.dynamicHex(dark: 0x9AA0A6, light: 0x5F6368)
  static let mutedIcon = Color.dynamicHex(dark: 0x71767F, light: 0x80868B)
  static let primaryActionFill = Color.dynamicHex(dark: 0xF1F3F4, light: 0x1A1D24)
  static let primaryActionInk = Color.dynamicHex(dark: 0x0D0E12, light: 0xFFFFFF)

  // MARK: - Always-On-Media Tokens (for text/scrims over video frames or cover art)
  static let mediaScrim = Color(hex: 0x0A0B0E)
  static let onMediaText = Color(hex: 0xFFFFFF)
  static let onMediaSecondary = Color(hex: 0xE8EAED).opacity(0.86)

  // MARK: - Hand-Calibrated Hue-Shifting Energy Palette
  static let energyBlue = Color.dynamicHex(dark: 0x4C8DF6, light: 0x1A73E8)
  static let energySky = Color.dynamicHex(dark: 0x7CACF8, light: 0x3B82F6)
  static let energyCyan = Color.dynamicHex(dark: 0x5CE1E6, light: 0x06B6D4)
  static let energyIris = Color.dynamicHex(dark: 0xA78BFA, light: 0x8B5CF6)
  static let energyCoral = Color.dynamicHex(dark: 0xFF7B89, light: 0xEA4335)
  static let energyAmber = Color.dynamicHex(dark: 0xFFD966, light: 0xF59E0B)
  static let energyMint = Color.dynamicHex(dark: 0x4ADE80, light: 0x10B981)
  static let statusInactive = Color.dynamicHex(dark: 0xF87171, light: 0xEF4444)
  static let accent = Color.dynamicHex(dark: 0xA8C7FA, light: 0x1A73E8)

  static let energyContainer = Color.dynamicHex(dark: 0x3B82F6, darkAlpha: 0.28, light: 0x1A73E8, lightAlpha: 0.16)
  static let energyContainerHover = Color.dynamicHex(dark: 0x3B82F6, darkAlpha: 0.36, light: 0x1A73E8, lightAlpha: 0.22)
  static let energyContainerBorder = Color.dynamicHex(dark: 0x7CACF8, darkAlpha: 0.38, light: 0x1A73E8, lightAlpha: 0.28)

  static var energyBeamGradient: LinearGradient {
    LinearGradient(
      colors: [energyBlue, energySky, energyCyan],
      startPoint: .leading,
      endPoint: .trailing
    )
  }

  static var energySpectrumGradient: LinearGradient {
    LinearGradient(
      colors: [energyBlue, energyIris, energyCoral, energyAmber, energyCyan],
      startPoint: .topLeading,
      endPoint: .bottomTrailing
    )
  }

  // MARK: - Hairlines, Pills & Shadows
  static let pillBg = Color.dynamicHex(dark: 0xFFFFFF, darkAlpha: 0.065, light: 0x0F172A, lightAlpha: 0.055)
  static let pillHoverBg = Color.dynamicHex(dark: 0xFFFFFF, darkAlpha: 0.12, light: 0x0F172A, lightAlpha: 0.10)
  static let currentRowBg = Color.dynamicHex(dark: 0x3B82F6, darkAlpha: 0.22, light: 0x1A73E8, lightAlpha: 0.14)
  static let currentRowBorder = Color.dynamicHex(dark: 0x7CACF8, darkAlpha: 0.36, light: 0x1A73E8, lightAlpha: 0.30)
  static let sliderFill = Color.dynamicHex(dark: 0xE8EAED, light: 0x1F2229)
  static let sliderTrack = Color.dynamicHex(dark: 0xFFFFFF, darkAlpha: 0.16, light: 0x0F172A, lightAlpha: 0.13)
  static let surfaceBorder = Color.dynamicHex(dark: 0xFFFFFF, darkAlpha: 0.12, light: 0x0F172A, lightAlpha: 0.10)
  static let surfaceBorderStrong = Color.dynamicHex(dark: 0xFFFFFF, darkAlpha: 0.22, light: 0x0F172A, lightAlpha: 0.18)
  static let destructiveTint = Color.dynamicHex(dark: 0xFF8A95, light: 0xD93025)
  static let shadowColor = Color.dynamicHex(dark: 0x0A0B0E, darkAlpha: 0.50, light: 0x0F172A, lightAlpha: 0.15)
  static let modalScrim = Color.dynamicHex(dark: 0x0A0B0E, darkAlpha: 0.64, light: 0x0F172A, lightAlpha: 0.30)
}

enum EnergySurfaceStyle {
  case floating
  case panel
  case dock
  case bar

  fileprivate func materialOpacity(for scheme: ColorScheme) -> Double {
    switch (scheme, self) {
    case (.dark, .dock), (.light, .dock): return 0.84
    case (.dark, .floating), (.light, .floating): return 0.86
    case (.dark, .panel), (.light, .panel): return 0.88
    case (.dark, .bar), (.light, .bar): return 0.88
    @unknown default: return 0.86
    }
  }

  fileprivate func tintFill(for scheme: ColorScheme) -> Color {
    switch (scheme, self) {
    case (.dark, .dock): return Color(hex: 0x0E1016).opacity(0.16)
    case (.dark, .floating): return Color(hex: 0x0E1016).opacity(0.22)
    case (.dark, .panel): return Color(hex: 0x0D0F15).opacity(0.24)
    case (.dark, .bar): return Color(hex: 0x0D0F15).opacity(0.22)
    case (.light, .dock): return Color(hex: 0xFFFFFF).opacity(0.20)
    case (.light, .floating): return Color(hex: 0xFFFFFF).opacity(0.24)
    case (.light, .panel): return Color(hex: 0xF8FAFF).opacity(0.26)
    case (.light, .bar): return Color(hex: 0xF8FAFF).opacity(0.24)
    @unknown default: return Color(hex: 0x0E1016).opacity(0.22)
    }
  }
}

private struct EnergySurfaceModifier<S: InsettableShape>: ViewModifier {
  @Environment(\.colorScheme) private var colorScheme
  let shape: S
  let style: EnergySurfaceStyle

  func body(content: Content) -> some View {
    let isLight = colorScheme == .light
    let sheenGradient = LinearGradient(
      colors: isLight
        ? [Color.white.opacity(0.32), Color.white.opacity(0.06), Color.clear]
        : [Color.white.opacity(0.08), Color.clear, Color.white.opacity(0.02)],
      startPoint: .top,
      endPoint: .bottom
    )
    let rimGradient = LinearGradient(
      colors: isLight
        ? [Color.white.opacity(0.72), Color.white.opacity(0.22)]
        : [Color.white.opacity(0.22), Color.white.opacity(0.06)],
      startPoint: .top,
      endPoint: .bottom
    )

    content.background(
      ZStack {
        if style == .panel {
          shape.fill(.regularMaterial)
            .opacity(style.materialOpacity(for: colorScheme))
        } else {
          shape.fill(.thinMaterial)
            .opacity(style.materialOpacity(for: colorScheme))
        }
        shape.fill(style.tintFill(for: colorScheme))
        shape.fill(sheenGradient)
        shape.strokeBorder(rimGradient, lineWidth: 0.75)
      }
    )
  }
}

extension View {
  func energySurface<S: InsettableShape>(_ shape: S, style: EnergySurfaceStyle = .floating) -> some View {
    modifier(EnergySurfaceModifier(shape: shape, style: style))
  }

  func pointerCursor(_ enabled: Bool = true) -> some View {
    modifier(PointerCursorModifier(enabled: enabled))
  }
}

@MainActor
private enum PointerCursorRegistry {
  private static var hoverCount: Int = 0

  static func push() {
    hoverCount += 1
    if hoverCount == 1 {
      NSCursor.pointingHand.set()
    }
  }

  static func pop() {
    guard hoverCount > 0 else { return }
    hoverCount -= 1
    if hoverCount == 0 {
      NSCursor.arrow.set()
    }
  }
}

private struct PointerCursorModifier: ViewModifier {
  let enabled: Bool
  @State private var isHovering = false
  @State private var isPushed = false

  func body(content: Content) -> some View {
    if #available(macOS 15.0, *) {
      content.pointerStyle(enabled ? .link : .default)
    } else {
      content
        .onHover { hovering in
          isHovering = hovering
          syncCursor()
        }
        .onChange(of: enabled) { _, _ in
          syncCursor()
        }
        .onDisappear {
          isHovering = false
          syncCursor()
        }
    }
  }

  private func syncCursor() {
    let shouldPush = enabled && isHovering
    if shouldPush && !isPushed {
      isPushed = true
      PointerCursorRegistry.push()
    } else if !shouldPush && isPushed {
      isPushed = false
      PointerCursorRegistry.pop()
    }
  }
}

struct SnappyButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .scaleEffect(configuration.isPressed ? 0.94 : 1.0)
      .animation(.easeOut(duration: 0.08), value: configuration.isPressed)
  }
}

// MARK: - Energy Visual Components & Backdrops

struct EnergySparkMark: View {
  var size: CGFloat = 16

  var body: some View {
    Path { path in
      let mid = size / 2
      let inner = size * 0.17
      path.move(to: CGPoint(x: mid, y: 0))
      path.addQuadCurve(
        to: CGPoint(x: size, y: mid),
        control: CGPoint(x: mid + inner, y: mid - inner)
      )
      path.addQuadCurve(
        to: CGPoint(x: mid, y: size),
        control: CGPoint(x: mid + inner, y: mid + inner)
      )
      path.addQuadCurve(
        to: CGPoint(x: 0, y: mid),
        control: CGPoint(x: mid - inner, y: mid + inner)
      )
      path.addQuadCurve(
        to: CGPoint(x: mid, y: 0),
        control: CGPoint(x: mid - inner, y: mid - inner)
      )
      path.closeSubpath()
    }
    .fill(Theme.energySpectrumGradient)
    .frame(width: size, height: size)
    .shadow(color: Theme.energyBlue.opacity(0.40), radius: size * 0.35)
  }
}

struct EnergyFieldBackdrop: View {
  @Environment(\.colorScheme) private var colorScheme
  var isEnergized: Bool = false

  var body: some View {
    let isLight = colorScheme == .light
    let energyBoost: Double = isEnergized ? 1.48 : 1.0

    let baseColor = isLight ? Color(hex: 0xF6F8FC) : Color(hex: 0x0D0E12)
    let coolPrimary = isLight ? Color(hex: 0x60A5FA) : Color(hex: 0x4C8DF6)
    let coolSecondary = isLight ? Color(hex: 0x22D3EE) : Color(hex: 0x5CE1E6)
    let warmPrimary = isLight ? Color(hex: 0xFB7185) : Color(hex: 0xFF7B89)
    let warmSecondary = isLight ? Color(hex: 0xFCD34D) : Color(hex: 0xFFD966)
    let irisColor = Color(hex: 0xA78BFA)

    let filamentBlue = isLight ? Color(hex: 0x2563EB) : Color(hex: 0x4C8DF6)
    let filamentCyan = isLight ? Color(hex: 0x06B6D4) : Color(hex: 0x5CE1E6)
    let filamentIris = isLight ? Color(hex: 0x8B5CF6) : Color(hex: 0xA78BFA)

    TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
      let t = timeline.date.timeIntervalSinceReferenceDate
      let waveA = sin(t * 0.24)
      let waveB = cos(t * 0.18 + 1.2)
      let waveC = sin(t * 0.13 + 2.5)

      GeometryReader { geo in
        let w = geo.size.width
        let h = geo.size.height

        ZStack {
          baseColor

          // Cool periwinkle-to-cyan energy plane
          RadialGradient(
            colors: [
              coolPrimary.opacity(min((isLight ? 0.24 : 0.22) * energyBoost, 0.42) + 0.04 * waveA),
              coolSecondary.opacity(min((isLight ? 0.13 : 0.11) * energyBoost, 0.26) + 0.03 * waveB),
              Color.clear
            ],
            center: UnitPoint(x: 0.28 + 0.09 * waveB, y: 0.24 + 0.07 * waveA),
            startRadius: 20,
            endRadius: max(w, h) * 0.68
          )

          // Warm coral-amber counter-plane
          RadialGradient(
            colors: [
              warmPrimary.opacity(min((isLight ? 0.16 : 0.14) * energyBoost, 0.32) + 0.03 * waveC),
              warmSecondary.opacity(min((isLight ? 0.12 : 0.08) * energyBoost, 0.22) + 0.02 * waveB),
              Color.clear
            ],
            center: UnitPoint(x: 0.78 - 0.08 * waveA, y: 0.74 - 0.07 * waveC),
            startRadius: 20,
            endRadius: max(w, h) * 0.65
          )

          // Third-color intersection bloom (Iris)
          RadialGradient(
            colors: [
              irisColor.opacity(min((isLight ? 0.18 : 0.16) * energyBoost, 0.34) + 0.04 * waveB),
              Color.clear
            ],
            center: UnitPoint(x: 0.52 + 0.06 * waveC, y: 0.48 + 0.05 * waveA),
            startRadius: 12,
            endRadius: max(w, h) * 0.48
          )

          // 5 luminous energy horizon filaments
          Canvas { context, size in
            let filamentCount = 5
            for i in 0..<filamentCount {
              let frac = Double(i) / Double(filamentCount - 1)
              let phase = t * 0.36 + frac * 1.45
              let lift = sin(phase) * size.height * 0.036
              let yBase = size.height * (0.42 + (frac - 0.5) * 0.14) + lift

              var path = Path()
              path.move(to: CGPoint(x: -size.width * 0.06, y: yBase + cos(phase * 0.8) * 18))
              path.addCurve(
                to: CGPoint(x: size.width * 1.06, y: yBase - sin(phase * 0.75) * 20),
                control1: CGPoint(
                  x: size.width * 0.34,
                  y: yBase - size.height * 0.10 + sin(phase * 1.1) * 24
                ),
                control2: CGPoint(
                  x: size.width * 0.68,
                  y: yBase + size.height * 0.10 + cos(phase * 0.95) * 24
                )
              )

              let baseAlpha = isLight ? 0.19 : 0.14
              let breath = isLight ? 0.07 : 0.08
              let alpha = (baseAlpha + breath * sin(t * 0.45 + frac * 2.1)) * (isEnergized ? 1.55 : 1.0)
              let gradient = Gradient(colors: [
                Color.clear,
                filamentBlue.opacity(alpha),
                filamentCyan.opacity(alpha * 1.15),
                filamentIris.opacity(alpha * 0.9),
                Color.clear
              ])
              context.stroke(
                path,
                with: .linearGradient(
                  gradient,
                  startPoint: CGPoint(x: 0, y: yBase),
                  endPoint: CGPoint(x: size.width, y: yBase)
                ),
                lineWidth: 1.0 + 0.45 * sin(frac * .pi)
              )
            }
          }
          .allowsHitTesting(false)
        }
        .frame(width: w, height: h)
      }
    }
    .animation(.easeInOut(duration: 0.35), value: isEnergized)
    .ignoresSafeArea()
    .allowsHitTesting(false)
  }
}

struct EnergyChannelBackdrop: View {
  @Environment(\.colorScheme) private var colorScheme

  var body: some View {
    let isLight = colorScheme == .light
    let baseColor = isLight ? Color(hex: 0xF6F8FC) : Color(hex: 0x0D0E12)
    let coolMist = isLight ? Color(hex: 0x60A5FA).opacity(0.12) : Color(hex: 0x4C8DF6).opacity(0.10)
    let cyanMist = isLight ? Color(hex: 0x22D3EE).opacity(0.06) : Color(hex: 0x5CE1E6).opacity(0.05)

    GeometryReader { geo in
      let w = geo.size.width
      let h = geo.size.height

      ZStack {
        baseColor

        RadialGradient(
          colors: [coolMist, cyanMist, Color.clear],
          center: UnitPoint(x: 0.5, y: 0.04),
          startRadius: 10,
          endRadius: max(w, h) * 0.65
        )
      }
      .frame(width: w, height: h)
    }
    .ignoresSafeArea()
    .allowsHitTesting(false)
  }
}

struct EnergyShimmerLine: View {
  var height: CGFloat = 2.5

  @State private var phase: CGFloat = -0.6

  var body: some View {
    GeometryReader { geo in
      let width = max(geo.size.width, 1)
      ZStack(alignment: .leading) {
        Rectangle()
          .fill(Theme.surfaceBorder)

        LinearGradient(
          colors: [
            Color.clear,
            Theme.energyBlue,
            Theme.energyCyan,
            Theme.energyIris,
            Color.clear
          ],
          startPoint: .leading,
          endPoint: .trailing
        )
        .frame(width: width * 0.55)
        .offset(x: phase * width)
      }
    }
    .frame(height: height)
    .clipped()
    .onAppear {
      withAnimation(.easeInOut(duration: 1.25).repeatForever(autoreverses: false)) {
        phase = 1.15
      }
    }
  }
}

// MARK: - Capsule Components

struct EnergySegmentPill: View {
  let title: String
  let active: Bool
  let action: () -> Void

  @State private var isHovered = false

  var body: some View {
    let shape = Capsule(style: .continuous)
    Button(action: action) {
      Text(title)
        .font(.caption.weight(active ? .semibold : .medium))
        .foregroundStyle(active ? Theme.accent : (isHovered ? Theme.primaryText : Theme.secondaryText))
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .background(
          shape
            .fill(active ? Theme.energyContainer : (isHovered ? Theme.pillHoverBg : Color.clear))
            .overlay(
              shape.stroke(active ? Theme.energyContainerBorder : Color.clear, lineWidth: 1)
            )
        )
        .contentShape(shape)
        .animation(.easeOut(duration: 0.14), value: active)
        .animation(.easeOut(duration: 0.12), value: isHovered)
    }
    .buttonStyle(SnappyButtonStyle())
    .onHover { isHovered = $0 }
    .pointerCursor()
  }
}

struct EnergyChoicePill: View {
  let title: String
  let selected: Bool
  let action: () -> Void

  @State private var isHovered = false

  var body: some View {
    let shape = Capsule(style: .continuous)
    Button(action: action) {
      Text(title)
        .font(.caption2.weight(selected ? .semibold : .medium))
        .foregroundStyle(selected ? Theme.accent : (isHovered ? Theme.primaryText : Theme.secondaryText))
        .padding(.horizontal, 10)
        .padding(.vertical, 4.5)
        .background(
          shape
            .fill(selected ? Theme.energyContainer : (isHovered ? Theme.pillHoverBg : Theme.pillBg))
            .overlay(
              shape.stroke(selected ? Theme.energyContainerBorder : Theme.surfaceBorder, lineWidth: 1)
            )
        )
        .contentShape(shape)
        .animation(.easeOut(duration: 0.12), value: isHovered)
        .animation(.easeOut(duration: 0.12), value: selected)
    }
    .buttonStyle(SnappyButtonStyle())
    .onHover { isHovered = $0 }
    .pointerCursor()
  }
}

struct EnergyActionButton: View {
  let title: String
  var icon: String? = nil
  let action: () -> Void

  @State private var isHovered = false

  var body: some View {
    let shape = Capsule(style: .continuous)
    Button(action: action) {
      HStack(spacing: 5) {
        if let icon, !icon.isEmpty {
          Image(systemName: icon)
            .font(.system(size: 11, weight: .medium))
        }
        Text(title)
          .font(.caption.weight(.medium))
      }
      .foregroundStyle(isHovered ? Theme.brightText : Theme.primaryText)
      .padding(.horizontal, 11)
      .padding(.vertical, 5.5)
      .background(
        shape
          .fill(isHovered ? Theme.surfaceHover : Theme.surfaceHigh)
          .overlay(
            shape.stroke(isHovered ? Theme.surfaceBorderStrong : Theme.surfaceBorder, lineWidth: 1)
          )
      )
      .contentShape(shape)
      .animation(.easeOut(duration: 0.12), value: isHovered)
    }
    .buttonStyle(SnappyButtonStyle())
    .onHover { isHovered = $0 }
    .pointerCursor()
  }
}

struct EnergyPrimaryButton: View {
  @Environment(\.colorScheme) private var colorScheme
  let title: String
  var icon: String? = nil
  var isLoading: Bool = false
  var disabled: Bool = false
  let action: () -> Void

  @State private var isHovered = false

  var body: some View {
    let shape = Capsule(style: .continuous)
    let isInteractive = !disabled && !isLoading
    Button(action: action) {
      HStack(spacing: 6) {
        if isLoading {
          ProgressView()
            .controlSize(.small)
            .colorScheme(colorScheme == .dark ? .light : .dark)
        } else if let icon, !icon.isEmpty {
          Image(systemName: icon)
            .font(.system(size: 11.5, weight: .semibold))
        }
        Text(title)
          .font(.caption.weight(.semibold))
      }
      .foregroundStyle(Theme.primaryActionInk)
      .padding(.horizontal, 16)
      .padding(.vertical, 7)
      .background(
        shape.fill(Theme.primaryActionFill.opacity(isLoading ? 0.80 : 1.0))
      )
      .shadow(
        color: isHovered && isInteractive ? Theme.energySky.opacity(0.32) : Color.clear,
        radius: 10,
        y: 2
      )
      .scaleEffect(isHovered && isInteractive ? 1.02 : 1.0)
      .contentShape(shape)
      .animation(.spring(response: 0.22, dampingFraction: 0.82), value: isHovered)
    }
    .buttonStyle(SnappyButtonStyle())
    .disabled(!isInteractive)
    .opacity(disabled && !isLoading ? 0.42 : 1.0)
    .onHover { isHovered = $0 }
    .pointerCursor(isInteractive)
  }
}
