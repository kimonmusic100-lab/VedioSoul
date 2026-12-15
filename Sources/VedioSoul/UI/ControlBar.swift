import SwiftUI

struct ControlBar: View {
  @Environment(PlayerModel.self) private var model
  @State private var sliderValue: Double = 0
  @State private var hoverTime: Double? = nil
  @State private var hoverFraction: CGFloat = 0
  @State private var previewImage: NSImage? = nil

  private var displayedTime: Double {
    model.isSeeking ? sliderValue : model.position
  }

  var body: some View {
    HStack(spacing: 12) {
      Button {
        model.playPrevious()
      } label: {
        Image(systemName: "backward.end.fill")
          .font(.system(size: 13))
          .foregroundStyle(Theme.primaryText)
          .frame(width: 22, height: 22)
      }
      .buttonStyle(.plain)
      .disabled(!model.canPlayPrevious)
      .help("上一个 (⌘←)")

      Button {
        model.togglePause()
      } label: {
        Image(systemName: model.isPaused ? "play.fill" : "pause.fill")
          .font(.system(size: 16, weight: .semibold))
          .foregroundStyle(Theme.primaryText)
          .frame(width: 24, height: 24)
      }
      .buttonStyle(.plain)
      .disabled(!model.hasMedia)

      Button {
        model.playNext()
      } label: {
        Image(systemName: "forward.end.fill")
          .font(.system(size: 13))
          .foregroundStyle(Theme.primaryText)
          .frame(width: 22, height: 22)
      }
      .buttonStyle(.plain)
      .disabled(!model.canPlayNext)
      .help("下一个 (⌘→)")

      Text(TimeFormat.string(from: displayedTime))
        .font(.caption.monospacedDigit())
        .foregroundStyle(Theme.secondaryText)
        .frame(minWidth: 44, alignment: .trailing)

      ScrubSlider(
        value: model.isSeeking ? sliderValue : min(model.position, max(model.duration, 1)),
        range: 0...max(model.duration, 1),
        disabled: !model.hasMedia || model.duration <= 0,
        markers: model.chapterMarkerFractions,
        onChanged: { newValue in
          sliderValue = newValue
          if model.isSeeking {
            model.seek(to: newValue, exact: false)
          }
        },
        onEditingChanged: { editing in
          if editing {
            sliderValue = model.position
            model.setSeeking(true)
          } else {
            model.seek(to: sliderValue, exact: true)
            model.setSeeking(false)
          }
        },
        onHoverChanged: { time, fraction in
          hoverTime = time
          hoverFraction = fraction
          guard model.enableThumbnailPreview, let time else {
            previewImage = nil
            return
          }
          model.requestThumbnail(at: time) { _, img in
            if hoverTime != nil {
              previewImage = img
            }
          }
        }
      )
      .overlay(alignment: .topLeading) {
        GeometryReader { geo in
          if model.enableThumbnailPreview,
             model.hasMedia,
             model.duration > 0,
             let targetTime = hoverTime {
            let cardWidth: CGFloat = 180
            let cardHeight: CGFloat = 101
            let rawX = geo.size.width * hoverFraction - cardWidth / 2
            let clampedX = min(max(rawX, 0), max(geo.size.width - cardWidth, 0))
            thumbnailPreviewCard(image: previewImage, time: targetTime)
              .frame(width: cardWidth, height: cardHeight)
              .offset(x: clampedX, y: -(cardHeight + 14))
          }
        }
        .allowsHitTesting(false)
      }

      if model.isStreamPath && model.duration <= 0 {
        Text("LIVE")
          .font(.caption2.monospacedDigit().weight(.semibold))
          .foregroundStyle(Theme.primaryText)
          .padding(.horizontal, 6)
          .padding(.vertical, 2)
          .background(
            RoundedRectangle(cornerRadius: 4, style: .continuous)
              .fill(Theme.activeBadgeBg)
          )
          .frame(minWidth: 44, alignment: .leading)
      } else {
        Text(TimeFormat.string(from: model.duration))
          .font(.caption.monospacedDigit())
          .foregroundStyle(Theme.secondaryText)
          .frame(minWidth: 44, alignment: .leading)
      }

      if abs(model.speed - 1.0) > 0.01 {
        Button {
          model.resetSpeed()
        } label: {
          Text(String(format: "%.2gx", model.speed))
            .font(.caption2.monospacedDigit().weight(.semibold))
            .foregroundStyle(Theme.accent)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(
              RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(Theme.activeBadgeBg)
            )
        }
        .buttonStyle(.plain)
        .help("点击恢复 1x 倍速")
      }

      Button {
        model.toggleMute()
      } label: {
        Image(systemName: model.isMuted || model.volume <= 0 ? "speaker.slash.fill" : "speaker.wave.2.fill")
          .font(.system(size: 14))
          .foregroundStyle(Theme.primaryText)
          .frame(width: 22, height: 22)
      }
      .buttonStyle(.plain)

      ScrubSlider(
        value: model.isMuted ? 0 : model.volume,
        range: 0...100,
        onChanged: { model.setVolume($0) }
      )
      .frame(width: 96)

      Button {
        model.cycleLoopMode()
      } label: {
        let isActive = model.loopMode != .none
        Image(systemName: model.loopMode.symbolName)
          .font(.system(size: 13, weight: isActive ? .semibold : .regular))
          .foregroundStyle(isActive ? Theme.accent : Theme.mutedIcon)
          .frame(width: 24, height: 24)
          .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
              .fill(isActive ? Theme.activeBadgeBg : Color.clear)
          )
      }
      .buttonStyle(.plain)
      .help(model.loopMode.label)

      Button {
        model.togglePlaylist()
      } label: {
        Image(systemName: "list.bullet")
          .font(.system(size: 14, weight: model.isPlaylistVisible ? .semibold : .regular))
          .foregroundStyle(model.isPlaylistVisible ? Theme.accent : Theme.mutedIcon)
          .frame(width: 24, height: 24)
          .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
              .fill(model.isPlaylistVisible ? Theme.activeBadgeBg : Color.clear)
          )
      }
      .buttonStyle(.plain)
      .help("播放列表与历史 (⌘L)")

      Button {
        model.toggleSettings()
      } label: {
        Image(systemName: "gearshape")
          .font(.system(size: 13, weight: model.isSettingsVisible ? .semibold : .regular))
          .foregroundStyle(model.isSettingsVisible ? Theme.accent : Theme.mutedIcon)
          .frame(width: 24, height: 24)
          .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
              .fill(model.isSettingsVisible ? Theme.activeBadgeBg : Color.clear)
          )
      }
      .buttonStyle(.plain)
      .help("设置 (⌘,)")
    }
    .padding(.horizontal, 14)
    .padding(.vertical, 10)
    .peacockGlass(RoundedRectangle(cornerRadius: 12, style: .continuous))
    .overlay(
      RoundedRectangle(cornerRadius: 12, style: .continuous)
        .stroke(Theme.surfaceBorder, lineWidth: 1)
    )
    .onHover { hovering in
      model.setHoveringControls(hovering)
    }
    .onChange(of: model.controlsVisible) { _, visible in
      if !visible {
        hoverTime = nil
        previewImage = nil
      }
    }
  }

  private func thumbnailPreviewCard(image: NSImage?, time: Double) -> some View {
    ZStack(alignment: .bottom) {
      Theme.peacockDeep

      if let image {
        Image(nsImage: image)
          .resizable()
          .aspectRatio(contentMode: .fit)
      } else {
        Image(systemName: "film")
          .font(.system(size: 20, weight: .light))
          .foregroundStyle(Theme.mutedIcon)
      }

      VStack(spacing: 4) {
        if let chapterTitle = model.chapterTitle(at: time) {
          Text(chapterTitle)
            .font(.system(size: 10, weight: .medium))
            .foregroundStyle(Theme.primaryText)
            .lineLimit(1)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Color(hex: 0x122327).opacity(0.84), in: Capsule())
        }

        Text(TimeFormat.string(from: time))
          .font(.caption2.monospacedDigit().weight(.semibold))
          .foregroundStyle(Theme.accent)
          .padding(.horizontal, 6)
          .padding(.vertical, 2)
          .background(Color(hex: 0x122327).opacity(0.84), in: Capsule())
      }
      .padding(.bottom, 5)
    }
    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    .overlay(
      RoundedRectangle(cornerRadius: 8, style: .continuous)
        .stroke(Theme.surfaceBorder, lineWidth: 1)
    )
    .shadow(color: Color.black.opacity(0.55), radius: 10, y: 4)
  }
}
