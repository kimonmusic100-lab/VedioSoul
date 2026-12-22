import SwiftUI

struct ScrubSlider: View {
  @Environment(\.colorScheme) private var colorScheme
  let value: Double
  let range: ClosedRange<Double>
  var disabled: Bool = false
  var isEnergy: Bool = false
  var markers: [Double] = []
  let onChanged: (Double) -> Void
  var onEditingChanged: ((Bool) -> Void)? = nil
  var onHoverChanged: ((Double?, CGFloat) -> Void)? = nil

  @State private var isHovering = false
  @State private var isDragging = false

  private var fraction: Double {
    let span = range.upperBound - range.lowerBound
    guard span > 0.0001 else { return 0 }
    return min(max((value - range.lowerBound) / span, 0), 1)
  }

  var body: some View {
    GeometryReader { geo in
      let width = max(geo.size.width, 1)
      let isActive = (isHovering || isDragging) && !disabled
      let trackHeight: CGFloat = isActive ? 6 : 4
      let knobSize: CGFloat = isActive ? 14 : 11
      let fillWidth = max(0, min(width, width * fraction))
      let knobOffset = fraction * max(width - knobSize, 0)

      ZStack(alignment: .leading) {
        Capsule()
          .fill(Theme.sliderTrack)
          .frame(height: trackHeight)

        if isEnergy {
          Capsule()
            .fill(Theme.energyBeamGradient)
            .frame(width: fillWidth, height: trackHeight)
            .shadow(color: Theme.energyBlue.opacity(isActive ? 0.55 : 0.30), radius: isActive ? 6 : 3)
        } else {
          Capsule()
            .fill(Theme.sliderFill)
            .frame(width: fillWidth, height: trackHeight)
        }

        ForEach(Array(markers.enumerated()), id: \.offset) { _, marker in
          if marker > 0.005 && marker < 0.995 {
            RoundedRectangle(cornerRadius: 1, style: .continuous)
              .fill(
                marker <= fraction
                  ? (isEnergy ? Color.white.opacity(0.78) : Theme.canvas.opacity(0.75))
                  : Theme.secondaryText.opacity(0.50)
              )
              .frame(width: 2, height: trackHeight + 3)
              .offset(x: max(0, min(width - 2, width * marker)))
          }
        }

        ZStack {
          if isEnergy && isActive {
            Circle()
              .fill(Theme.energySky.opacity(0.32))
              .frame(width: knobSize + 8, height: knobSize + 8)
          }
          Circle()
            .fill(Color.white)
            .overlay(
              Circle()
                .stroke(Theme.surfaceBorderStrong, lineWidth: colorScheme == .light ? 0.75 : 0)
            )
            .shadow(color: Color.black.opacity(colorScheme == .light ? 0.28 : 0.45), radius: 2.5, y: 1)
            .frame(width: knobSize, height: knobSize)
        }
        .frame(width: knobSize, height: knobSize)
        .offset(x: knobOffset)
      }
      .animation(.easeOut(duration: 0.14), value: isActive)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .contentShape(Rectangle())
      .onContinuousHover { phase in
        guard !disabled else { return }
        switch phase {
        case .active(let location):
          let frac = min(max(location.x / width, 0), 1)
          onHoverChanged?(clampedValue(forX: location.x, width: width), frac)
        case .ended:
          if !isDragging {
            onHoverChanged?(nil, 0)
          }
        }
      }
      .gesture(
        DragGesture(minimumDistance: 0)
          .onChanged { gesture in
            guard !disabled else { return }
            if !isDragging {
              isDragging = true
              onEditingChanged?(true)
            }
            let val = clampedValue(forX: gesture.location.x, width: width)
            let frac = min(max(gesture.location.x / width, 0), 1)
            onHoverChanged?(val, frac)
            onChanged(val)
          }
          .onEnded { gesture in
            guard !disabled else { return }
            onChanged(clampedValue(forX: gesture.location.x, width: width))
            isDragging = false
            onEditingChanged?(false)
            if !isHovering {
              onHoverChanged?(nil, 0)
            }
          }
      )
    }
    .frame(height: 24)
    .onHover { hovering in
      isHovering = hovering
    }
    .pointerCursor(!disabled)
    .opacity(disabled ? 0.35 : 1)
  }

  private func clampedValue(forX x: CGFloat, width: CGFloat) -> Double {
    let pct = min(max(Double(x / max(width, 1)), 0), 1)
    return range.lowerBound + pct * (range.upperBound - range.lowerBound)
  }
}
