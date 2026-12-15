import SwiftUI

struct OSDOverlay: View {
  let message: OSDMessage?

  var body: some View {
    Group {
      if let message {
        HStack(spacing: 8) {
          Image(systemName: message.icon)
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(Theme.accent)
          Text(message.text)
            .font(.callout.monospacedDigit().weight(.medium))
            .foregroundStyle(Theme.primaryText)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .peacockGlass(Capsule())
        .overlay(
          Capsule()
            .stroke(Theme.surfaceBorder, lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.40), radius: 10, y: 4)
        .transition(.opacity.combined(with: .scale(scale: 0.94)))
      }
    }
    .allowsHitTesting(false)
    .animation(.easeInOut(duration: 0.16), value: message)
  }
}
