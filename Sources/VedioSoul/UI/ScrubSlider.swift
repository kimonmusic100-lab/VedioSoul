import SwiftUI

struct ScrubSlider: View {
  let value: Double
  let range: ClosedRange<Double>
  var disabled: Bool = false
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
      let trackHeight: CGFloat = isActive ? 5 : 4
      let knobSize: CGFloat = isActive ? 13 : 11
      let fillWidth = max(0, min(width, width * fraction))
      let knobOffset = fraction * max(width - knobSize, 0)

      ZStack(alignment: .leading) {
        Capsule()
          .fill(Theme.sliderTrack)
          .frame(height: trackHeight)

        Capsule()
          .fill(Theme.sliderFill)
          .frame(width: fillWidth, height: trackHeight)

        ForEach(Array(markers.enumerated()), id: \.offset) { _, marker in
          if marker > 0.005 && marker < 0.995 {
            Rectangle()
              .fill(marker <= fraction ? Theme.peacockDeep.opacity(0.75) : Theme.silk.opacity(0.55))
              .frame(width: 1.5, height: trackHeight + 3)
              .offset(x: max(0, min(width - 1.5, width * marker)))
          }
        }

        Circle()
          .fill(Theme.accent)
          .shadow(color: Color.black.opacity(0.45), radius: 2, y: 1)
          .frame(width: knobSize, height: knobSize)
          .offset(x: knobOffset)
      }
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
