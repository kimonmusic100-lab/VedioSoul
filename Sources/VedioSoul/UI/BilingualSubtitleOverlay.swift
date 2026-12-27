import SwiftUI

struct BilingualSubtitleOverlay: View {
  @Environment(PlayerModel.self) private var model

  var body: some View {
    let sourceTexts: (primary: String, secondary: String) = model.usesVideoLiveSubtitleOverlay
      ? model.liveVideoSubtitleTexts
      : (model.primarySubText, model.secondarySubText)
    let primary = formatSubtitleText(sourceTexts.primary, unfoldLatinLineBreaks: false)
    let secondary = formatSubtitleText(sourceTexts.secondary, unfoldLatinLineBreaks: true)

    if !primary.isEmpty || !secondary.isEmpty {
      GeometryReader { geo in
        let style = model.subtitleStyle
        let primarySize = max(14, min(geo.size.height * 0.040, 40)) * style.scale
        let secondarySize = primarySize * style.secondaryScale
        let baseBottomMargin = max(14, geo.size.height * 0.028)
        let extraLift = ((100.0 - style.position) / 100.0) * geo.size.height * 0.78
        let border = style.borderSize
        let color = style.swiftUIColor

        VStack(spacing: 0) {
          Spacer(minLength: 0)

          subtitleBlock(
            primary: primary,
            secondary: secondary,
            primarySize: primarySize,
            secondarySize: secondarySize,
            spacing: style.bilingualSpacing,
            color: color,
            border: border,
            hasBackgroundBox: style.hasBackgroundBox,
            maxWidth: geo.size.width * 0.86
          )
          .padding(.bottom, baseBottomMargin + extraLift)
        }
        .frame(width: geo.size.width, height: geo.size.height)
        .animation(.easeOut(duration: 0.12), value: primary + "\0" + secondary)
      }
      .allowsHitTesting(false)
    }
  }

  @ViewBuilder
  private func subtitleBlock(
    primary: String,
    secondary: String,
    primarySize: CGFloat,
    secondarySize: CGFloat,
    spacing: Double,
    color: Color,
    border: Double,
    hasBackgroundBox: Bool,
    maxWidth: CGFloat
  ) -> some View {
    let stack = VStack(spacing: spacing) {
      if !secondary.isEmpty {
        styledText(secondary, size: secondarySize, weight: .medium, color: color.opacity(0.90), border: border, maxWidth: maxWidth)
      }
      if !primary.isEmpty {
        styledText(primary, size: primarySize, weight: .semibold, color: color, border: border, maxWidth: maxWidth)
      }
    }

    if hasBackgroundBox {
      stack
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(
          RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(Color.black.opacity(0.62))
        )
    } else {
      stack
    }
  }

  @ViewBuilder
  private func styledText(
    _ text: String,
    size: CGFloat,
    weight: Font.Weight,
    color: Color,
    border: Double,
    maxWidth: CGFloat
  ) -> some View {
    let base = Text(text)
      .font(.system(size: size, weight: weight))
      .foregroundStyle(color)
      .multilineTextAlignment(.center)
      .lineSpacing(2)
      .frame(maxWidth: maxWidth)

    if border > 0 {
      base
        .shadow(color: .black.opacity(0.95), radius: max(1, border * 0.55), x: 0, y: 0)
        .shadow(color: .black.opacity(0.85), radius: max(1.5, border * 1.0), x: 0, y: 1.5)
    } else {
      base
    }
  }

  private func formatSubtitleText(_ raw: String, unfoldLatinLineBreaks: Bool) -> String {
    let cleaned = raw
      .replacingOccurrences(of: #"</?[ibcuIBCU][^>]*>"#, with: "", options: .regularExpression)
      .replacingOccurrences(of: #"\{\\[^}]+\}"#, with: "", options: .regularExpression)
    let lines = cleaned
      .replacingOccurrences(of: "\r\n", with: "\n")
      .components(separatedBy: "\n")
      .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
      .filter { !$0.isEmpty }
    guard !lines.isEmpty else { return "" }

    if unfoldLatinLineBreaks && lines.count > 1 {
      let joined = lines.joined(separator: " ")
      let hasDialogueOrMarker = lines.contains {
        $0.hasPrefix("-") || $0.hasPrefix("–") || $0.hasPrefix("—")
          || $0.hasPrefix("♪") || $0.hasPrefix("[") || $0.hasPrefix("(")
      }
      if !hasDialogueOrMarker && !containsCJK(joined) {
        return joined
      }
    }
    return lines.joined(separator: "\n")
  }

  private func containsCJK(_ string: String) -> Bool {
    string.unicodeScalars.contains { scalar in
      (0x4E00...0x9FFF).contains(scalar.value)
        || (0x3400...0x4DBF).contains(scalar.value)
        || (0x3040...0x30FF).contains(scalar.value)
        || (0xAC00...0xD7AF).contains(scalar.value)
    }
  }
}
