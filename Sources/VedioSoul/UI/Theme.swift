import AppKit
import SwiftUI

enum Theme {
  // 孔雀墨青 (#2F4F56) × 旧绢米 (#D9D0C3)
  static let peacockDeep = Color(hex: 0x16292D)
  static let peacockSurface = Color(hex: 0x1F363C)
  static let silk = Color(hex: 0xD9D0C3)
  static let silkBright = Color(hex: 0xF2ECE2)
  static let silkWarm = Color(hex: 0xC6B8A3)
  static let inkOnSilk = Color(hex: 0x16292D)

  static let dockGlassMaterialOpacity: Double = 0.56
  static let dockGlassFill = Color(hex: 0x243F46).opacity(0.20)
  static let glassMaterialOpacity: Double = 0.66
  static let glassFill = Color(hex: 0x243F46).opacity(0.32)
  static let pillBg = Color(hex: 0xD9D0C3).opacity(0.11)
  static let pillHoverBg = Color(hex: 0xD9D0C3).opacity(0.20)

  static let accent = Color(hex: 0xF2ECE2)
  static let primaryText = Color(hex: 0xF3EDE4).opacity(0.95)
  static let secondaryText = Color(hex: 0xD9D0C3).opacity(0.78)
  static let mutedIcon = Color(hex: 0xD9D0C3).opacity(0.56)
  static let activeBadgeBg = Color(hex: 0xD9D0C3).opacity(0.22)
  static let currentRowBg = Color(hex: 0xD9D0C3).opacity(0.16)
  static let currentRowBorder = Color(hex: 0xD9D0C3).opacity(0.42)
  static let sliderFill = Color(hex: 0xD9D0C3)
  static let sliderTrack = Color(hex: 0xD9D0C3).opacity(0.24)
  static let surfaceBorder = Color(hex: 0xD9D0C3).opacity(0.24)
}

extension Color {
  init(hex: UInt32, alpha: Double = 1.0) {
    let r = Double((hex >> 16) & 0xFF) / 255.0
    let g = Double((hex >> 8) & 0xFF) / 255.0
    let b = Double(hex & 0xFF) / 255.0
    self.init(red: r, green: g, blue: b, opacity: alpha)
  }
}

struct PeacockSilkBackdrop: View {
  var body: some View {
    TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
      let t = timeline.date.timeIntervalSinceReferenceDate
      let waveA = sin(t * 0.22)
      let waveB = cos(t * 0.16 + 1.1)
      let waveC = sin(t * 0.11 + 2.4)

      GeometryReader { geo in
        let w = geo.size.width
        let h = geo.size.height

        ZStack {
          LinearGradient(
            colors: [
              Color(hex: 0x162A2F),
              Color(
                red: (44.0 + 7.0 * waveA) / 255.0,
                green: (76.0 + 9.0 * waveB) / 255.0,
                blue: (83.0 + 8.0 * waveA) / 255.0
              ),
              Color(hex: 0x1E353B)
            ],
            startPoint: UnitPoint(x: 0.05 + 0.08 * waveB, y: 0.0),
            endPoint: UnitPoint(x: 0.95 - 0.08 * waveA, y: 1.0)
          )

          RadialGradient(
            colors: [
              Color(hex: 0x4E7D86).opacity(0.32 + 0.08 * waveA),
              Color.clear
            ],
            center: UnitPoint(x: 0.76 + 0.08 * waveB, y: 0.16 + 0.06 * waveC),
            startRadius: 20,
            endRadius: max(w, h) * 0.65
          )

          RadialGradient(
            colors: [
              Theme.silk.opacity(0.28 + 0.07 * waveB),
              Theme.silkWarm.opacity(0.14 + 0.05 * waveC),
              Color.clear
            ],
            center: UnitPoint(x: 0.84 - 0.07 * waveA, y: 0.86 - 0.05 * waveB),
            startRadius: 20,
            endRadius: max(w, h) * 0.70
          )

          RadialGradient(
            colors: [
              Color(hex: 0x3D6870).opacity(0.18 + 0.06 * waveC),
              Color.clear
            ],
            center: UnitPoint(x: 0.18 + 0.06 * waveA, y: 0.78 - 0.06 * waveC),
            startRadius: 20,
            endRadius: max(w, h) * 0.56
          )

          Canvas { context, size in
            let ribbonCount = 30
            for i in 0..<ribbonCount {
              let frac = Double(i) / Double(max(ribbonCount - 1, 1))
              let phase = t * 0.42 + frac * 3.8
              let drift = sin(phase) * size.height * 0.048
              let sway = cos(phase * 0.78 + 0.9) * size.width * 0.045
              let yOffset = (frac - 0.5) * size.height * 0.44 + drift
              let xShift = frac * size.width * 0.16 + sway

              var path = Path()
              path.move(to: CGPoint(x: -size.width * 0.08 + xShift, y: size.height * 0.18 + yOffset))
              path.addCurve(
                to: CGPoint(x: size.width * 1.08, y: size.height * 0.62 - yOffset * 0.62),
                control1: CGPoint(
                  x: size.width * 0.28 + xShift,
                  y: size.height * 0.80 + yOffset * 0.55 + sin(phase * 0.9) * size.height * 0.05
                ),
                control2: CGPoint(
                  x: size.width * 0.68 - xShift * 0.4,
                  y: size.height * 0.10 - yOffset * 0.42 + cos(phase * 0.85) * size.height * 0.05
                )
              )

              let breath = 0.82 + 0.18 * sin(t * 0.32 + frac * 4.2)
              let color = i < 15
                ? Color(hex: 0x62949E).opacity((0.16 - frac * 0.05) * breath)
                : Theme.silk.opacity((0.06 + (frac - 0.5) * 0.15) * breath)
              let strokeWidth = 0.8 + 0.35 * sin(frac * .pi)
              context.stroke(path, with: .color(color), lineWidth: strokeWidth)
            }
          }
          .allowsHitTesting(false)
        }
        .frame(width: w, height: h)
      }
    }
    .ignoresSafeArea()
    .allowsHitTesting(false)
  }
}

struct ChannelAmbientBackdrop: View {
  var body: some View {
    GeometryReader { geo in
      let w = geo.size.width
      let h = geo.size.height

      ZStack {
        LinearGradient(
          colors: [
            Color(hex: 0x172B30),
            Color(hex: 0x243F46),
            Color(hex: 0x1A3035)
          ],
          startPoint: .topLeading,
          endPoint: .bottomTrailing
        )

        RadialGradient(
          colors: [
            Color(hex: 0x456D76).opacity(0.24),
            Color.clear
          ],
          center: UnitPoint(x: 0.22, y: 0.10),
          startRadius: 20,
          endRadius: max(w, h) * 0.55
        )

        RadialGradient(
          colors: [
            Theme.silk.opacity(0.15),
            Color.clear
          ],
          center: UnitPoint(x: 0.88, y: 0.86),
          startRadius: 20,
          endRadius: max(w, h) * 0.60
        )
      }
      .frame(width: w, height: h)
    }
    .ignoresSafeArea()
    .allowsHitTesting(false)
  }
}

extension View {
  func peacockGlass<S: Shape>(_ shape: S, isDock: Bool = false) -> some View {
    background(
      ZStack {
        shape.fill(.ultraThinMaterial)
          .opacity(isDock ? Theme.dockGlassMaterialOpacity : Theme.glassMaterialOpacity)
        shape.fill(isDock ? Theme.dockGlassFill : Theme.glassFill)
      }
    )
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
      .scaleEffect(configuration.isPressed ? 0.93 : 1.0)
      .animation(.easeOut(duration: 0.08), value: configuration.isPressed)
  }
}

struct MonochromeTabPill: View {
  let title: String
  let active: Bool
  let action: () -> Void

  @State private var isHovered = false

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
    Button(action: action) {
      Text(title)
        .font(.caption.weight(active ? .semibold : .regular))
        .foregroundStyle(active ? Theme.accent : (isHovered ? Theme.primaryText : Theme.secondaryText))
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .background(
          shape
            .fill(active ? Theme.activeBadgeBg : (isHovered ? Theme.pillHoverBg : Theme.pillBg))
            .overlay(
              shape
                .stroke(active ? Theme.currentRowBorder : Color.clear, lineWidth: 1)
            )
        )
        .contentShape(shape)
        .brightness(active && isHovered ? 0.05 : 0)
        .animation(.easeOut(duration: 0.12), value: isHovered)
    }
    .buttonStyle(SnappyButtonStyle())
    .onHover { isHovered = $0 }
    .pointerCursor()
  }
}

struct MonochromeChoicePill: View {
  let title: String
  let selected: Bool
  let action: () -> Void

  @State private var isHovered = false

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: 5, style: .continuous)
    Button(action: action) {
      Text(title)
        .font(.caption2.weight(selected ? .semibold : .regular))
        .foregroundStyle(selected ? Theme.accent : (isHovered ? Theme.primaryText : Theme.secondaryText))
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(
          shape
            .fill(selected ? Theme.activeBadgeBg : (isHovered ? Theme.pillHoverBg : Theme.pillBg))
            .overlay(
              shape
                .stroke(selected ? Theme.currentRowBorder : Color.clear, lineWidth: 1)
            )
        )
        .contentShape(shape)
        .brightness(selected && isHovered ? 0.05 : 0)
        .animation(.easeOut(duration: 0.12), value: isHovered)
    }
    .buttonStyle(SnappyButtonStyle())
    .onHover { isHovered = $0 }
    .pointerCursor()
  }
}

struct MonochromeActionButton: View {
  let title: String
  let action: () -> Void

  @State private var isHovered = false

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
    Button(action: action) {
      Text(title)
        .font(.caption)
        .foregroundStyle(isHovered ? Theme.accent : Theme.primaryText)
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(
          shape
            .fill(isHovered ? Theme.pillHoverBg : Theme.pillBg)
            .overlay(
              shape
                .stroke(isHovered ? Theme.currentRowBorder : Theme.surfaceBorder.opacity(0.6), lineWidth: 1)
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
