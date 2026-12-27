import SwiftUI

private func episodeMetaLine(for video: PluginVideoItem) -> String {
  var parts: [String] = []
  if let published = video.resolvedPublishedAt { parts.append(published) }
  if let dur = video.duration, dur > 0 { parts.append(TimeFormat.string(from: dur)) }
  return parts.joined(separator: " · ")
}

struct SpatialHeroCard: View {
  let video: PluginVideoItem
  let height: CGFloat
  let canGoPrev: Bool
  let canGoNext: Bool
  let slideDirection: CGFloat
  @Binding var isHovered: Bool
  let historyItem: PluginHistoryItem?
  let isResolving: Bool
  let itemActions: [PluginAction]
  let runningActionKey: String?
  let pluginID: String
  let onPlay: () -> Void
  let onAction: (PluginAction) -> Void
  let onPrev: () -> Void
  let onNext: () -> Void

  @State private var isCoverHovered = false
  @State private var isLeftNavHovered = false
  @State private var isRightNavHovered = false

  private let starGold = Color(hex: 0xF5B82E)

  private var starAction: PluginAction? {
    itemActions.first { $0.icon == "star" || $0.icon == "star.fill" }
  }

  private var isResuming: Bool {
    guard let historyItem else { return false }
    return historyItem.lastPosition > 5 && !historyItem.isFinished && (historyItem.duration <= 0 || historyItem.progress < 0.95)
  }

  private var metaLine: String { episodeMetaLine(for: video) }

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: 26, style: .continuous)
    let coverShape = RoundedRectangle(cornerRadius: 20, style: .continuous)

    let showLeft = canGoPrev && isHovered
    let showRight = canGoNext && isHovered
    let slideTransition: AnyTransition = slideDirection >= 0
      ? .asymmetric(insertion: .move(edge: .trailing), removal: .move(edge: .leading))
      : .asymmetric(insertion: .move(edge: .leading), removal: .move(edge: .trailing))

    ZStack(alignment: .center) {
      ZStack {
        Color(hex: 0x0A0B0E)

        ZStack {
          PluginAmbientImageView(url: video.parsedHeroImageURL, blurRadius: 26, saturation: 1.32)

          LinearGradient(
            colors: [
              Color(hex: 0x0A0B0E).opacity(0.86),
              Color(hex: 0x0A0B0E).opacity(0.60),
              Color(hex: 0x0A0B0E).opacity(0.32)
            ],
            startPoint: .leading,
            endPoint: .trailing
          )

          LinearGradient(
            colors: [
              Color(hex: 0x0A0B0E).opacity(0.54),
              Color.clear
            ],
            startPoint: .bottom,
            endPoint: .center
          )

          HStack(alignment: .center, spacing: 28) {
          VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 8) {
              HStack(spacing: 5) {
                Circle()
                  .fill(Theme.energySky)
                  .frame(width: 6, height: 6)
                Text(isResuming ? "继续收听" : "最新一期")
                  .font(.system(size: 11.5, weight: .semibold))
                  .foregroundStyle(Color.white)
              }
              .padding(.horizontal, 10)
              .padding(.vertical, 4)
              .background(Color.white.opacity(0.14), in: Capsule(style: .continuous))

              Text(video.resolvedPresenter)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.86))
                .lineLimit(1)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Color.white.opacity(0.10), in: Capsule(style: .continuous))
            }

            Text(video.title)
              .font(.system(size: 26, weight: .bold))
              .tracking(-0.3)
              .lineSpacing(3)
              .foregroundStyle(Color.white)
              .lineLimit(2)
              .fixedSize(horizontal: false, vertical: true)

            if let summary = video.summary?.trimmingCharacters(in: .whitespacesAndNewlines),
               !summary.isEmpty {
              Text(summary)
                .font(.system(size: 13))
                .lineSpacing(3)
                .foregroundStyle(Color.white.opacity(0.78))
                .lineLimit(2)
                .frame(maxWidth: 460, alignment: .leading)
            }

            if !metaLine.isEmpty {
              Text(metaLine)
                .font(.system(size: 12).monospacedDigit())
                .foregroundStyle(Color.white.opacity(0.66))
            }

            HStack(spacing: 10) {
              Button(action: onPlay) {
                HStack(spacing: 7) {
                  if isResolving {
                    ProgressView().controlSize(.mini).colorScheme(.light)
                  } else {
                    Image(systemName: "play.fill")
                      .font(.system(size: 11.5, weight: .semibold))
                  }
                  Text(isResuming ? "继续播放" : "播放")
                    .font(.system(size: 13.5, weight: .semibold))
                }
                .foregroundStyle(Color(hex: 0x0D0E12))
                .padding(.horizontal, 22)
                .padding(.vertical, 9.5)
                .background(Color.white, in: Capsule(style: .continuous))
                .contentShape(Capsule(style: .continuous))
              }
              .buttonStyle(SnappyButtonStyle())
              .pointerCursor()

              if let star = starAction {
                let isFav = star.icon == "star.fill"
                let actionKey = "\(pluginID)::\(video.id)::\(star.id)"
                let isRunning = runningActionKey == actionKey
                let isDisabled = runningActionKey != nil && !isRunning
                Button {
                  onAction(star)
                } label: {
                  HStack(spacing: 6) {
                    if isRunning {
                      ProgressView().controlSize(.mini).colorScheme(.dark)
                    } else {
                      Image(systemName: isFav ? "star.fill" : "star")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(isFav ? starGold : Color.white)
                    }
                    Text(isFav ? "已收藏" : "收藏")
                      .font(.system(size: 13.5, weight: .medium))
                      .foregroundStyle(Color.white)
                  }
                  .padding(.horizontal, 18)
                  .padding(.vertical, 9.5)
                  .background(
                    Color.white.opacity(isFav ? 0.20 : 0.12),
                    in: Capsule(style: .continuous)
                  )
                  .overlay(
                    Capsule(style: .continuous)
                      .stroke(
                        isFav ? starGold.opacity(0.48) : Color.white.opacity(0.24),
                        lineWidth: 1
                      )
                  )
                  .contentShape(Capsule(style: .continuous))
                }
                .buttonStyle(SnappyButtonStyle())
                .disabled(isDisabled || isRunning)
                .pointerCursor(!isDisabled && !isRunning)
              }
            }
            .padding(.top, 4)
          }
          .frame(maxWidth: .infinity, alignment: .leading)

          Button(action: onPlay) {
            PluginImageView(url: video.parsedHeroImageURL, maxPixelSize: 520)
              .frame(width: 216, height: 216)
              .clipShape(coverShape)
              .shadow(color: Color.black.opacity(0.36), radius: 18, x: 0, y: 10)
              .scaleEffect(isCoverHovered ? 1.02 : 1.0)
              .animation(.spring(response: 0.28, dampingFraction: 0.80), value: isCoverHovered)
          }
          .buttonStyle(.plain)
          .pointerCursor()
          .onHover { isCoverHovered = $0 }
        }
        .padding(.horizontal, 38)
        .padding(.vertical, 26)
        }
        .frame(maxWidth: .infinity, minHeight: height, maxHeight: height)
        .clipped()
        .id(video.id)
        .transition(slideTransition)
      }
      .frame(height: height)
      .clipShape(shape)
      .overlay(shape.stroke(Color.white.opacity(0.14), lineWidth: 1))

      if canGoPrev || canGoNext {
        HStack {
          HeroEdgeNavButton(
            symbol: "chevron.left",
            helpText: "上一期",
            visible: showLeft,
            hiddenOffsetX: -14,
            isHovered: $isLeftNavHovered,
            action: onPrev
          )

          Spacer(minLength: 0)

          HeroEdgeNavButton(
            symbol: "chevron.right",
            helpText: "下一期",
            visible: showRight,
            hiddenOffsetX: 14,
            isHovered: $isRightNavHovered,
            action: onNext
          )
        }
        .padding(.horizontal, 12)
      }
    }
    .frame(height: height)
    .contentShape(shape)
    .onHover { isHovered = $0 }
    .onDisappear {
      isHovered = false
      isLeftNavHovered = false
      isRightNavHovered = false
    }
  }
}

private struct HeroEdgeNavButton: View {
  let symbol: String
  let helpText: String
  let visible: Bool
  let hiddenOffsetX: CGFloat
  @Binding var isHovered: Bool
  let action: () -> Void

  var body: some View {
    let shape = Circle()
    Button(action: action) {
      Image(systemName: symbol)
        .font(.system(size: 16, weight: .semibold))
        .foregroundStyle(Color.white.opacity(isHovered ? 0.98 : 0.86))
        .frame(width: 40, height: 40)
        .background(
          ZStack {
            shape
              .fill(.ultraThinMaterial)
              .opacity(0.60)
              .environment(\.colorScheme, .dark)
            shape
              .fill(Theme.mediaScrim.opacity(isHovered ? 0.42 : 0.28))
            shape
              .strokeBorder(Color.white.opacity(isHovered ? 0.34 : 0.20), lineWidth: 0.75)
          }
        )
        .shadow(color: Color.black.opacity(0.20), radius: 10, y: 2)
        .contentShape(shape)
    }
    .buttonStyle(SnappyButtonStyle())
    .pointerCursor(visible)
    .help(helpText)
    .offset(x: visible ? 0 : hiddenOffsetX)
    .scaleEffect(isHovered ? 1.05 : 1.0)
    .opacity(visible ? 1 : 0)
    .allowsHitTesting(visible)
    .animation(.spring(response: 0.26, dampingFraction: 0.84), value: visible)
    .animation(.easeOut(duration: 0.14), value: isHovered)
    .onHover { isHovered = $0 }
    .onChange(of: visible) { _, isVisible in
      if !isVisible && isHovered {
        isHovered = false
      }
    }
  }
}

struct SpatialEpisodeCard: View {
  let video: PluginVideoItem
  let isResolving: Bool
  let historyItem: PluginHistoryItem?
  let itemActions: [PluginAction]
  let runningActionKey: String?
  let pluginID: String
  let onPlay: () -> Void
  let onAction: (PluginAction) -> Void

  @State private var isHovered = false
  @State private var isStarHovered = false

  private let starGold = Color(hex: 0xF5B82E)

  private var starAction: PluginAction? {
    itemActions.first { $0.icon == "star" || $0.icon == "star.fill" }
  }

  private var metaLine: String { episodeMetaLine(for: video) }

  var body: some View {
    let cardShape = RoundedRectangle(cornerRadius: 20, style: .continuous)

    ZStack {
      PluginAmbientImageView(url: video.parsedThumbnailURL, blurRadius: 18, saturation: 1.25)

      VStack(spacing: 0) {
        Color.clear
          .aspectRatio(1, contentMode: .fit)
          .overlay {
            PluginImageView(url: video.parsedThumbnailURL, maxPixelSize: 440)
          }
          .clipped()
        Spacer(minLength: 0)
      }

      LinearGradient(
        stops: [
          .init(color: Color.clear, location: 0.0),
          .init(color: Color.clear, location: 0.42),
          .init(color: Color(hex: 0x0A0B0E).opacity(0.84), location: 0.68),
          .init(color: Color(hex: 0x0A0B0E).opacity(0.96), location: 1.0)
        ],
        startPoint: .top,
        endPoint: .bottom
      )

      VStack(spacing: 0) {
        HStack(alignment: .top) {
          Text(video.resolvedPresenter)
            .font(.system(size: 10.5, weight: .medium))
            .foregroundStyle(Color.white)
            .lineLimit(1)
            .padding(.horizontal, 8)
            .padding(.vertical, 3.5)
            .background(Color(hex: 0x0A0B0E).opacity(0.56), in: Capsule(style: .continuous))
            .overlay(Capsule(style: .continuous).stroke(Color.white.opacity(0.16), lineWidth: 0.75))

          Spacer(minLength: 6)

          if let star = starAction {
            let isFav = star.icon == "star.fill"
            let actionKey = "\(pluginID)::\(video.id)::\(star.id)"
            let isRunning = runningActionKey == actionKey
            let isDisabled = runningActionKey != nil && !isRunning
            let showStar = isFav || isHovered || isRunning

            Button {
              onAction(star)
            } label: {
              Group {
                if isRunning {
                  ProgressView().controlSize(.mini).colorScheme(.dark)
                } else {
                  Image(systemName: isFav ? "star.fill" : "star")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(isFav ? starGold : Color.white)
                }
              }
              .frame(width: 28, height: 28)
              .background(
                Color(hex: 0x0A0B0E).opacity(isStarHovered ? 0.72 : 0.48),
                in: Circle()
              )
              .overlay(Circle().stroke(Color.white.opacity(0.18), lineWidth: 0.75))
              .contentShape(Circle())
            }
            .buttonStyle(SnappyButtonStyle())
            .disabled(isDisabled || isRunning)
            .opacity(showStar ? 1.0 : 0.0)
            .animation(.easeOut(duration: 0.14), value: showStar)
            .pointerCursor(!isDisabled && !isRunning)
            .help(isFav ? "取消收藏" : "收藏")
            .onHover { isStarHovered = $0 }
          }
        }
        .padding(11)

        Spacer(minLength: 0)

        HStack(alignment: .bottom, spacing: 10) {
          VStack(alignment: .leading, spacing: 4) {
            Text(video.title)
              .font(.system(size: 13.5, weight: .bold))
              .lineSpacing(1.5)
              .foregroundStyle(Color.white)
              .lineLimit(2)
              .multilineTextAlignment(.leading)

            if !metaLine.isEmpty {
              Text(metaLine)
                .font(.system(size: 11).monospacedDigit())
                .foregroundStyle(Color.white.opacity(0.72))
                .lineLimit(1)
            }
          }
          .frame(maxWidth: .infinity, alignment: .leading)

          Circle()
            .fill(Color.white)
            .frame(width: 34, height: 34)
            .overlay {
              if isResolving {
                ProgressView().controlSize(.mini).colorScheme(.light)
              } else {
                Image(systemName: "play.fill")
                  .font(.system(size: 12, weight: .semibold))
                  .foregroundStyle(Color(hex: 0x0D0E12))
                  .offset(x: 1)
              }
            }
            .shadow(color: Color.black.opacity(0.28), radius: 6, x: 0, y: 2)
        }
        .padding(13)
      }
      .overlay(alignment: .bottom) {
        if let progress = historyItem?.progress, progress > 0.02 && historyItem?.isFinished != true {
          GeometryReader { geo in
            ZStack(alignment: .leading) {
              Rectangle().fill(Color.white.opacity(0.18))
              Rectangle()
                .fill(Theme.energyBeamGradient)
                .frame(width: geo.size.width * min(max(progress, 0), 1))
            }
          }
          .frame(height: 2.5)
        }
      }
    }
    .aspectRatio(0.84, contentMode: .fit)
    .clipShape(cardShape)
    .overlay(
      cardShape.stroke(Color.white.opacity(isHovered ? 0.24 : 0.12), lineWidth: 1)
    )
    .contentShape(cardShape)
    .onTapGesture(perform: onPlay)
    .pointerCursor()
    .onHover { isHovered = $0 }
    .pluginVideoContextMenu(itemActions: itemActions, onPlay: onPlay, onAction: onAction)
  }
}
