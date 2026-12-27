import SwiftUI

struct LeftRecentVisualCard: View {
  let video: PluginVideoItem
  let height: CGFloat
  let isResolving: Bool
  let onPlay: () -> Void

  @State private var isHovered = false

  private var metaText: String {
    [video.resolvedPresenter, video.resolvedPublishedAt]
      .compactMap { ($0?.isEmpty == false) ? $0 : nil }
      .joined(separator: " · ")
  }

  var body: some View {
    let cardShape = RoundedRectangle(cornerRadius: 14, style: .continuous)
    let thumbShape = RoundedRectangle(cornerRadius: 10, style: .continuous)

    Button(action: onPlay) {
      ZStack {
        PluginAmbientImageView(url: video.parsedThumbnailURL, blurRadius: 18, saturation: 1.2)
          .frame(height: height)

        LinearGradient(
          colors: [
            Color(hex: 0x0A0B0E).opacity(0.62),
            Color(hex: 0x0A0B0E).opacity(0.76)
          ],
          startPoint: .leading,
          endPoint: .trailing
        )

        HStack(spacing: 11) {
          PluginImageView(url: video.parsedThumbnailURL, maxPixelSize: 180)
            .frame(width: 62, height: 62)
            .clipShape(thumbShape)

          VStack(alignment: .leading, spacing: 5) {
            Text(video.title)
              .font(.system(size: 12.5, weight: .semibold))
              .foregroundStyle(Color.white)
              .lineLimit(2)
              .multilineTextAlignment(.leading)

            HStack(spacing: 6) {
              Text(metaText)
                .font(.system(size: 10.5))
                .foregroundStyle(Color.white.opacity(0.72))
                .lineLimit(1)
              Spacer(minLength: 2)
              Circle()
                .fill(Color.white.opacity(isHovered ? 0.96 : 0.24))
                .frame(width: 24, height: 24)
                .overlay {
                  if isResolving {
                    ProgressView().controlSize(.mini)
                  } else {
                    Image(systemName: "play.fill")
                      .font(.system(size: 9.5, weight: .semibold))
                      .foregroundStyle(isHovered ? Color(hex: 0x0D0E12) : Color.white)
                      .offset(x: 0.7)
                  }
                }
            }
          }
          .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 10)
      }
      .frame(height: height)
      .clipShape(cardShape)
      .overlay(
        cardShape.stroke(
          Color.white.opacity(isHovered ? 0.24 : 0.10),
          lineWidth: 1
        )
      )
      .contentShape(cardShape)
    }
    .buttonStyle(.plain)
    .pointerCursor()
    .onHover { isHovered = $0 }
  }
}

struct ContinueListeningRow: View {
  let item: PluginHistoryItem
  let onPlay: () -> Void

  @State private var isHovered = false

  private var subtitleText: String {
    if item.isFinished { return "已听完" }
    if item.duration > 0 {
      let remaining = max(0, item.duration - item.lastPosition)
      if remaining >= 60 {
        return "还剩 \(Int((remaining / 60.0).rounded())) 分钟"
      }
      return "\(TimeFormat.string(from: item.lastPosition)) / \(TimeFormat.string(from: item.duration))"
    }
    return "上次至 \(TimeFormat.string(from: item.lastPosition))"
  }

  var body: some View {
    let rowShape = RoundedRectangle(cornerRadius: 12, style: .continuous)
    let thumbShape = RoundedRectangle(cornerRadius: 9, style: .continuous)

    Button(action: onPlay) {
      HStack(spacing: 10) {
        ZStack(alignment: .bottom) {
          PluginImageView(url: item.parsedThumbnailURL, maxPixelSize: 180)
            .frame(width: 42, height: 42)

          if item.progress > 0.02 && !item.isFinished {
            GeometryReader { geo in
              ZStack(alignment: .leading) {
                Rectangle().fill(Color.black.opacity(0.5))
                Rectangle()
                  .fill(Theme.energyBeamGradient)
                  .frame(width: max(3, geo.size.width * min(max(item.progress, 0), 1)))
              }
            }
            .frame(height: 2.5)
          }
        }
        .frame(width: 42, height: 42)
        .clipShape(thumbShape)

        VStack(alignment: .leading, spacing: 3) {
          Text(item.title)
            .font(.system(size: 12.5, weight: .semibold))
            .foregroundStyle(isHovered ? Theme.brightText : Theme.primaryText)
            .lineLimit(1)
            .truncationMode(.tail)

          Text(subtitleText)
            .font(.system(size: 11).monospacedDigit())
            .foregroundStyle(Theme.secondaryText)
            .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)

        Circle()
          .fill(isHovered ? Theme.primaryActionFill : Theme.pillHoverBg)
          .frame(width: 26, height: 26)
          .overlay {
            Image(systemName: "play.fill")
              .font(.system(size: 9.5, weight: .semibold))
              .foregroundStyle(isHovered ? Theme.primaryActionInk : Theme.primaryText)
              .offset(x: 0.7)
          }
      }
      .padding(.horizontal, 8)
      .padding(.vertical, 7)
      .background(rowShape.fill(isHovered ? Theme.pillBg : Color.clear))
      .contentShape(rowShape)
    }
    .buttonStyle(.plain)
    .pointerCursor()
    .onHover { isHovered = $0 }
  }
}

struct BottomUpWipeModifier: ViewModifier, Animatable {
  var progress: CGFloat

  var animatableData: CGFloat {
    get { progress }
    set { progress = newValue }
  }

  func body(content: Content) -> some View {
    let clamped = min(max(progress, 0), 1)
    content
      .offset(y: (1 - clamped) * 18)
      .mask {
        GeometryReader { geo in
          let feather: CGFloat = clamped >= 0.995 ? 0 : 28
          let visibleHeight = geo.size.height * clamped + feather
          VStack(spacing: 0) {
            Spacer(minLength: 0)
            VStack(spacing: 0) {
              if feather > 0 {
                LinearGradient(
                  colors: [Color.clear, Color.black],
                  startPoint: .top,
                  endPoint: .bottom
                )
                .frame(height: feather)
              }
              Color.black
            }
            .frame(height: min(geo.size.height + feather, visibleHeight))
          }
          .frame(width: geo.size.width, height: geo.size.height, alignment: .bottom)
        }
      }
  }
}

struct CollapseAllCircleButton: View {
  let action: () -> Void
  @State private var isHovered = false

  var body: some View {
    Button(action: action) {
      Image(systemName: "chevron.down")
        .font(.system(size: 12, weight: .semibold))
        .foregroundStyle(isHovered ? Theme.brightText : Theme.secondaryText)
        .frame(width: 30, height: 30)
        .background(Circle().fill(isHovered ? Theme.pillHoverBg : Theme.pillBg))
        .overlay(Circle().stroke(Theme.surfaceBorder, lineWidth: 1))
        .contentShape(Circle())
    }
    .buttonStyle(SnappyButtonStyle())
    .pointerCursor()
    .help("收起")
    .onHover { isHovered = $0 }
  }
}
