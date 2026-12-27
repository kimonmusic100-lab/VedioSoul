import AppKit
import SwiftUI

extension SpeakerPalette.SpeakerSlot {
  var color: Color {
    Color.dynamicHex(dark: darkHex, light: lightHex)
  }
}

struct DynamicArtworkBackdrop: View {
  @Environment(\.colorScheme) private var colorScheme
  let artwork: NSImage?

  var body: some View {
    let isLight = colorScheme == .light

    TimelineView(.animation(minimumInterval: 1.0 / 20.0)) { timeline in
      let t = timeline.date.timeIntervalSinceReferenceDate
      let driftAX = sin(t * 0.21) * 42
      let driftAY = cos(t * 0.17) * 34
      let driftBX = cos(t * 0.19 + 1.4) * 48
      let driftBY = sin(t * 0.23 + 0.8) * 36

      GeometryReader { geo in
        let size = geo.size
        ZStack {
          Theme.canvas

          if let artwork {
            Image(nsImage: artwork)
              .resizable()
              .aspectRatio(contentMode: .fill)
              .frame(width: size.width, height: size.height)
              .scaleEffect(1.45)
              .blur(radius: 90)
              .saturation(isLight ? 1.15 : 1.25)
              .opacity(isLight ? 0.55 : 0.72)

            Image(nsImage: artwork)
              .resizable()
              .aspectRatio(contentMode: .fill)
              .frame(width: size.width * 0.9, height: size.height * 0.9)
              .scaleEffect(1.35)
              .blur(radius: 85)
              .offset(x: driftAX, y: driftAY)
              .opacity(isLight ? 0.24 : 0.28)

            Image(nsImage: artwork)
              .resizable()
              .aspectRatio(contentMode: .fill)
              .frame(width: size.width * 0.85, height: size.height * 0.85)
              .scaleEffect(1.30)
              .blur(radius: 95)
              .rotationEffect(.degrees(sin(t * 0.10) * 14))
              .offset(x: driftBX, y: driftBY)
              .opacity(isLight ? 0.18 : 0.22)
          } else {
            RadialGradient(
              colors: [
                Theme.energyBlue.opacity(isLight ? 0.20 : 0.24),
                Theme.energyIris.opacity(isLight ? 0.12 : 0.14),
                Color.clear
              ],
              center: UnitPoint(x: 0.30 + sin(t * 0.18) * 0.06, y: 0.30 + cos(t * 0.15) * 0.05),
              startRadius: 20,
              endRadius: max(size.width, size.height) * 0.72
            )

            RadialGradient(
              colors: [
                Theme.energyCyan.opacity(isLight ? 0.14 : 0.14),
                Theme.energyCoral.opacity(isLight ? 0.10 : 0.10),
                Color.clear
              ],
              center: UnitPoint(x: 0.74 + cos(t * 0.16) * 0.06, y: 0.72 + sin(t * 0.14) * 0.05),
              startRadius: 20,
              endRadius: max(size.width, size.height) * 0.68
            )
          }

          Rectangle()
            .fill(.ultraThinMaterial)
            .opacity(isLight ? 0.58 : 0.42)

          Rectangle()
            .fill(
              isLight
                ? Color(hex: 0xF7F9FC).opacity(0.64)
                : Color(hex: 0x0A0B0F).opacity(0.48)
            )
        }
        .frame(width: size.width, height: size.height)
      }
    }
    .ignoresSafeArea()
    .allowsHitTesting(false)
  }
}

struct AudioStageView: View {
  @Environment(PlayerModel.self) private var model
  @State private var remoteArtwork: NSImage? = nil
  @State private var isShowNotesExpanded: Bool = false

  private var displayedArtwork: NSImage? {
    model.localAudioArtworkImage ?? remoteArtwork
  }

  var body: some View {
    let metadata = model.audioStageMetadata
    let titleText = metadata?.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
      ? metadata!.title
      : (model.title.isEmpty ? "正在播放" : model.title)
    let presenterText = metadata?.presenter?.trimmingCharacters(in: .whitespacesAndNewlines)
    let publishedText = metadata?.publishedDate?.trimmingCharacters(in: .whitespacesAndNewlines)
    let showNotesText = metadata?.showNotes?.trimmingCharacters(in: .whitespacesAndNewlines)
    let hasTranscript = !model.transcriptCues.isEmpty
    let favoriteState = model.activePluginFavoriteState
    let showNotesAvailable = hasTranscript && (showNotesText?.isEmpty == false)

    ZStack {
      DynamicArtworkBackdrop(artwork: displayedArtwork)

      GeometryReader { geo in
        let topPad: CGFloat = model.isFullscreen ? 58 : 74
        let bottomPad: CGFloat = 94
        let sidePad: CGFloat = min(max(geo.size.width * 0.045, 28), 52)
        let colGap: CGFloat = min(max(geo.size.width * 0.04, 24), 48)
        let contentWidth = max(480, geo.size.width - sidePad * 2 - colGap)
        let leftColWidth = min(max(contentWidth * 0.31, 200), 270)
        let availableHeight = max(240, geo.size.height - topPad - bottomPad)
        let maxArtworkHeight = max(130, availableHeight - (isShowNotesExpanded ? 220 : 150))
        let artworkSize = min(leftColWidth * 0.86, maxArtworkHeight, 224)

        HStack(alignment: .center, spacing: colGap) {
          VStack(alignment: .leading, spacing: 14) {
            Spacer(minLength: 0)

            artworkCard(size: artworkSize)
              .scaleEffect(model.isPaused ? 0.94 : 1.0)
              .animation(.spring(response: 0.42, dampingFraction: 0.78), value: model.isPaused)
              .onTapGesture {
                model.togglePause()
              }
              .pointerCursor()

            VStack(alignment: .leading, spacing: 6) {
              Text(titleText)
                .font(.title3.weight(.bold))
                .foregroundStyle(Theme.primaryText)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)

              let metaLine = [presenterText, publishedText]
                .compactMap { ($0?.isEmpty == false) ? $0 : nil }
                .joined(separator: " · ")
              if !metaLine.isEmpty {
                Text(metaLine)
                  .font(.callout)
                  .foregroundStyle(Theme.secondaryText)
                  .lineLimit(1)
                  .truncationMode(.tail)
              }
            }

            if favoriteState != nil || showNotesAvailable {
              VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                  if let fav = favoriteState {
                    AudioStageFavoriteButton(
                      isFavorited: fav.isFavorited,
                      isRunning: fav.isRunning
                    ) {
                      model.runPluginAction(fav.action, plugin: fav.plugin, video: fav.video)
                    }
                  }

                  if showNotesAvailable {
                    Button {
                      withAnimation(.spring(response: 0.30, dampingFraction: 0.85)) {
                        isShowNotesExpanded.toggle()
                      }
                    } label: {
                      HStack(spacing: 4) {
                        Text(isShowNotesExpanded ? "收起简介" : "节目简介")
                          .font(.caption.weight(.medium))
                        Image(systemName: isShowNotesExpanded ? "chevron.up" : "chevron.down")
                          .font(.system(size: 10, weight: .semibold))
                      }
                      .foregroundStyle(Theme.secondaryText)
                      .padding(.horizontal, 10)
                      .padding(.vertical, 5.5)
                      .background(Capsule(style: .continuous).fill(Theme.pillBg))
                      .overlay(Capsule(style: .continuous).stroke(Theme.surfaceBorder, lineWidth: 1))
                    }
                    .buttonStyle(SnappyButtonStyle())
                    .pointerCursor()
                  }
                }

                if showNotesAvailable, isShowNotesExpanded, let showNotesText {
                  ScrollView(.vertical, showsIndicators: true) {
                    Text(showNotesText)
                      .font(.caption)
                      .foregroundStyle(Theme.secondaryText)
                      .lineSpacing(4)
                      .frame(maxWidth: .infinity, alignment: .leading)
                  }
                  .frame(maxHeight: 112)
                  .transition(.opacity.combined(with: .move(edge: .top)))
                }
              }
            }

            Spacer(minLength: 0)
          }
          .frame(width: leftColWidth, alignment: .leading)

          SyncedTranscriptView()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(.horizontal, sidePad)
        .padding(.top, topPad)
        .padding(.bottom, bottomPad)
        .frame(width: geo.size.width, height: geo.size.height)
        .onContinuousHover { phase in
          switch phase {
          case .active(let location):
            model.handleMouseActivity()
            let edgeZone = min(max(geo.size.width * 0.10, 72), 120)
            let inVerticalBand = location.y > 76 && location.y < geo.size.height - 92
            if inVerticalBand && location.x >= 0 && location.x <= edgeZone {
              model.hoveredVideoEdge = .left
            } else if inVerticalBand && location.x >= geo.size.width - edgeZone && location.x <= geo.size.width {
              model.hoveredVideoEdge = .right
            } else if model.hoveredVideoEdge != .none {
              model.hoveredVideoEdge = .none
            }
          case .ended:
            if model.hoveredVideoEdge != .none {
              model.hoveredVideoEdge = .none
            }
          }
        }
      }
    }
    .task(id: metadata?.artworkURL) {
      guard let url = metadata?.artworkURL else {
        remoteArtwork = nil
        return
      }
      if let cached = PluginImageCache.shared.cachedImage(for: url) {
        remoteArtwork = cached
        return
      }
      remoteArtwork = nil
      let loaded = await PluginImageCache.shared.image(for: url)
      guard !Task.isCancelled else { return }
      remoteArtwork = loaded
    }
    .onChange(of: metadata?.title) { _, _ in
      isShowNotesExpanded = false
    }
  }

  @ViewBuilder
  private func artworkCard(size: CGFloat) -> some View {
    let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
    Group {
      if let image = displayedArtwork {
        Image(nsImage: image)
          .resizable()
          .aspectRatio(contentMode: .fill)
          .frame(width: size, height: size)
          .clipShape(shape)
      } else {
        shape
          .fill(Theme.surfaceHigh)
          .frame(width: size, height: size)
          .overlay {
            Image(systemName: "waveform")
              .font(.system(size: min(size * 0.24, 56), weight: .light))
              .foregroundStyle(Theme.mutedIcon)
          }
      }
    }
    .overlay(
      shape.stroke(Theme.surfaceBorderStrong.opacity(0.6), lineWidth: 1)
    )
    .shadow(color: Color.black.opacity(model.isPaused ? 0.22 : 0.36), radius: model.isPaused ? 12 : 22, x: 0, y: model.isPaused ? 6 : 10)
  }
}

private struct AudioStageFavoriteButton: View {
  let isFavorited: Bool
  let isRunning: Bool
  let action: () -> Void

  @State private var isHovered = false

  private let starGold = Color(hex: 0xF5B82E)

  var body: some View {
    let shape = Circle()
    Button(action: action) {
      Group {
        if isRunning {
          ProgressView().controlSize(.mini)
        } else {
          Image(systemName: isFavorited ? "star.fill" : "star")
            .font(.system(size: 12.5, weight: .semibold))
            .foregroundStyle(isFavorited ? starGold : (isHovered ? Theme.primaryText : Theme.secondaryText))
            .scaleEffect(isFavorited ? 1.04 : 1.0)
            .animation(.spring(response: 0.28, dampingFraction: 0.62), value: isFavorited)
        }
      }
      .frame(width: 28, height: 28)
      .background(
        shape.fill(
          isFavorited
            ? starGold.opacity(isHovered ? 0.24 : 0.18)
            : (isHovered ? Theme.pillHoverBg : Theme.pillBg)
        )
      )
      .overlay(
        shape.stroke(
          isFavorited ? starGold.opacity(0.45) : Theme.surfaceBorder,
          lineWidth: 1
        )
      )
      .contentShape(shape)
    }
    .buttonStyle(SnappyButtonStyle())
    .disabled(isRunning)
    .pointerCursor(!isRunning)
    .help(isFavorited ? "取消收藏" : "收藏")
    .onHover { isHovered = $0 }
  }
}
