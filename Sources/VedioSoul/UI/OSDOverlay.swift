import SwiftUI

struct OSDOverlay: View {
  let message: OSDMessage?

  var body: some View {
    Group {
      if let message {
        HStack(spacing: 8) {
          Image(systemName: message.icon)
            .font(.system(size: 13.5, weight: .semibold))
            .foregroundStyle(Theme.accent)
          Text(message.text)
            .font(.callout.monospacedDigit().weight(.medium))
            .foregroundStyle(Theme.primaryText)
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 8)
        .energySurface(Capsule(style: .continuous), style: .floating)
        .overlay(
          Capsule(style: .continuous)
            .stroke(Theme.surfaceBorderStrong, lineWidth: 0.75)
        )
        .shadow(color: Theme.shadowColor, radius: 8, y: 2)
        .transition(.opacity.combined(with: .scale(scale: 0.94)))
      }
    }
    .allowsHitTesting(false)
    .animation(.easeInOut(duration: 0.16), value: message)
  }
}
