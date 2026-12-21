import SwiftUI

struct EmbeddedStageControls {
  let plugin: InstalledPlugin
  let video: PluginVideoItem
  let primaryAction: PluginAction?
  let badge: String?
  let isActionRunning: Bool
}

struct ControlBar: View {
  @Environment(PlayerModel.self) private var model
  var embeddedStage: EmbeddedStageControls? = nil
  @State private var sliderValue: Double = 0
  @State private var hoverTime: Double? = nil
  @State private var hoverFraction: CGFloat = 0
  @State private var previewImage: NSImage? = nil

  private var displayedTime: Double {
    model.isSeeking ? sliderValue : model.position
  }

  var body: some View {
    HStack(spacing: 10) {
      HStack(spacing: 4) {
        if embeddedStage == nil {
          ControlBarIconButton(
            disabled: !model.canPlayPrevious,
            helpText: "上一个 (⌘←)"
          ) {
            model.playPrevious()
          } content: { isHovered in
            Image(systemName: "backward.end.fill")
              .font(.system(size: 13))
              .foregroundStyle(isHovered ? Theme.accent : Theme.primaryText)
          }
        }

        ControlBarIconButton(
          size: CGSize(width: 30, height: 28),
          disabled: !model.hasMedia
        ) {
          model.togglePause()
        } content: { isHovered in
          Image(systemName: model.isPaused ? "play.fill" : "pause.fill")
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(isHovered ? Theme.accent : Theme.primaryText)
        }

        if embeddedStage == nil {
          ControlBarIconButton(
            disabled: !model.canPlayNext,
            helpText: "下一个 (⌘→)"
          ) {
            model.playNext()
          } content: { isHovered in
            Image(systemName: "forward.end.fill")
              .font(.system(size: 13))
              .foregroundStyle(isHovered ? Theme.accent : Theme.primaryText)
          }
        }
      }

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
        ControlBarBadgeButton(
          text: String(format: "%.2gx", model.speed),
          helpText: "点击恢复 1x 倍速"
        ) {
          model.resetSpeed()
        }
      }

      if model.isVideoTransformed {
        ControlBarBadgeButton(
          text: abs(model.videoZoom) > 0.005 ? "\(model.videoZoomPercent)%" : "居中",
          helpText: "点击恢复原始缩放与位置"
        ) {
          model.resetVideoZoom()
        }
      }

      HStack(spacing: 6) {
        ControlBarIconButton {
          model.toggleMute()
        } content: { isHovered in
          Image(systemName: model.isMuted || model.volume <= 0 ? "speaker.slash.fill" : "speaker.wave.2.fill")
            .font(.system(size: 14))
            .foregroundStyle(isHovered ? Theme.accent : Theme.primaryText)
        }

        ScrubSlider(
          value: model.isMuted ? 0 : model.volume,
          range: 0...100,
          onChanged: { model.setVolume($0) }
        )
        .frame(width: 88)
      }

      HStack(spacing: 4) {
        let isRotateActive = model.videoRotation != 0
        ControlBarIconButton(
          active: isRotateActive,
          disabled: !model.hasMedia,
          helpText: model.videoRotation == 0 ? "顺时针旋转 90° (⌘R)" : "顺时针旋转 90°（当前 \(model.videoRotation)°）"
        ) {
          model.rotateVideoClockwise()
        } content: { isHovered in
          RotateFrameIcon(active: isRotateActive, hovered: isHovered)
        }

        if let stage = embeddedStage {
          let isDownloading = stage.badge?.hasPrefix("下载中") == true
          if isDownloading {
            HStack(spacing: 5) {
              ProgressView().controlSize(.mini).colorScheme(.dark)
              Text(stage.badge ?? "下载中")
                .font(.caption2.monospacedDigit())
                .foregroundStyle(Theme.secondaryText)
            }
            .padding(.horizontal, 8)
            .frame(height: 28)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Theme.pillBg))
          } else if let action = stage.primaryAction {
            let isCompleted = action.icon == "checkmark.circle"
            ControlBarIconButton(
              active: isCompleted,
              disabled: stage.isActionRunning,
              helpText: action.title
            ) {
              model.runPluginAction(action, plugin: stage.plugin, video: stage.video)
            } content: { isHovered in
              if stage.isActionRunning {
                ProgressView().controlSize(.mini).colorScheme(.dark)
              } else {
                Image(systemName: action.icon ?? "arrow.down.circle")
                  .font(.system(size: 14, weight: isCompleted ? .semibold : .regular))
                  .foregroundStyle(isCompleted ? Theme.silkBright : (isHovered ? Theme.accent : Theme.primaryText))
              }
            }
          }
        } else {
          let isLoopActive = model.loopMode != .none
          ControlBarIconButton(
            active: isLoopActive,
            helpText: model.loopMode.label
          ) {
            model.cycleLoopMode()
          } content: { isHovered in
            Image(systemName: model.loopMode.symbolName)
              .font(.system(size: 13, weight: isLoopActive ? .semibold : .regular))
              .foregroundStyle(isLoopActive ? Theme.accent : (isHovered ? Theme.primaryText : Theme.mutedIcon))
          }

          ControlBarIconButton(
            active: model.isPlaylistVisible,
            helpText: "播放列表与历史 (⌘L)"
          ) {
            model.togglePlaylist()
          } content: { isHovered in
            Image(systemName: "list.bullet")
              .font(.system(size: 14, weight: model.isPlaylistVisible ? .semibold : .regular))
              .foregroundStyle(model.isPlaylistVisible ? Theme.accent : (isHovered ? Theme.primaryText : Theme.mutedIcon))
          }

          ControlBarIconButton(
            active: model.isSettingsVisible,
            helpText: "设置 (⌘,)"
          ) {
            model.toggleSettings()
          } content: { isHovered in
            Image(systemName: "gearshape")
              .font(.system(size: 13, weight: model.isSettingsVisible ? .semibold : .regular))
              .foregroundStyle(model.isSettingsVisible ? Theme.accent : (isHovered ? Theme.primaryText : Theme.mutedIcon))
          }
        }
      }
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

private struct ControlBarIconButton<Content: View>: View {
  var size: CGSize = CGSize(width: 28, height: 28)
  var active: Bool = false
  var disabled: Bool = false
  var helpText: String? = nil
  let action: () -> Void
  @ViewBuilder let content: (_ isHovered: Bool) -> Content

  @State private var isHovered = false

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
    let showHover = isHovered && !disabled
    let button = Button(action: action) {
      content(showHover)
        .frame(width: size.width, height: size.height)
        .background(
          shape.fill(active ? Theme.activeBadgeBg : (showHover ? Theme.pillHoverBg : Color.clear))
        )
        .contentShape(shape)
        .animation(.easeOut(duration: 0.12), value: showHover)
    }
    .buttonStyle(SnappyButtonStyle())
    .disabled(disabled)
    .opacity(disabled ? 0.38 : 1.0)
    .onHover { isHovered = $0 }
    .pointerCursor(!disabled)

    if let helpText {
      button.help(helpText)
    } else {
      button
    }
  }
}

private struct ControlBarBadgeButton: View {
  let text: String
  let helpText: String
  let action: () -> Void

  @State private var isHovered = false

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: 5, style: .continuous)
    Button(action: action) {
      Text(text)
        .font(.caption2.monospacedDigit().weight(.semibold))
        .foregroundStyle(isHovered ? Theme.silkBright : Theme.accent)
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .background(
          shape.fill(Theme.activeBadgeBg)
        )
        .overlay(
          shape.stroke(isHovered ? Theme.currentRowBorder : Color.clear, lineWidth: 1)
        )
        .contentShape(shape)
        .brightness(isHovered ? 0.06 : 0)
        .animation(.easeOut(duration: 0.12), value: isHovered)
    }
    .buttonStyle(SnappyButtonStyle())
    .onHover { isHovered = $0 }
    .pointerCursor()
    .help(helpText)
  }
}

private struct RotateFrameIcon: View {
  let active: Bool
  var hovered: Bool = false

  var body: some View {
    let strokeColor = active ? Theme.accent : (hovered ? Theme.primaryText : Theme.mutedIcon)
    let lineWidth: CGFloat = active ? 1.55 : 1.35

    ZStack {
      // Clockwise curved arrow above the square
      Path { path in
        path.move(to: CGPoint(x: 3.8, y: 4.5))
        path.addQuadCurve(
          to: CGPoint(x: 10.6, y: 4.3),
          control: CGPoint(x: 7.2, y: 0.7)
        )
        // Arrowhead pointing down-right
        path.move(to: CGPoint(x: 9.0, y: 4.7))
        path.addLine(to: CGPoint(x: 10.8, y: 4.4))
        path.addLine(to: CGPoint(x: 10.6, y: 2.6))
      }
      .stroke(
        strokeColor,
        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round)
      )

      // Rounded square frame below the curved arrow
      RoundedRectangle(cornerRadius: 1.8, style: .continuous)
        .stroke(strokeColor, lineWidth: lineWidth)
        .frame(width: 8.6, height: 6.4)
        .offset(y: 2.9)
    }
    .frame(width: 14, height: 14)
  }
}
