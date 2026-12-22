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
  @State private var isPlayHovered: Bool = false

  private var displayedTime: Double {
    model.isSeeking ? sliderValue : model.position
  }

  var body: some View {
    let barShape = RoundedRectangle(cornerRadius: 20, style: .continuous)

    VStack(spacing: 8) {
      // Top Row: Full-Width Living Energy Timeline
      HStack(spacing: 10) {
        Text(TimeFormat.string(from: displayedTime))
          .font(.system(size: 11.5, weight: .medium).monospacedDigit())
          .foregroundStyle(Theme.primaryText)
          .frame(minWidth: 44, alignment: .trailing)

        ScrubSlider(
          value: model.isSeeking ? sliderValue : min(model.position, max(model.duration, 1)),
          range: 0...max(model.duration, 1),
          disabled: !model.hasMedia || model.duration <= 0,
          isEnergy: true,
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
          HStack(spacing: 5) {
            Circle()
              .fill(Theme.energyMint)
              .frame(width: 5, height: 5)
              .shadow(color: Theme.energyMint.opacity(0.75), radius: 4)
            Text("LIVE")
              .font(.caption2.monospacedDigit().weight(.semibold))
              .foregroundStyle(Theme.primaryText)
          }
          .padding(.horizontal, 7)
          .padding(.vertical, 2.5)
          .background(Capsule(style: .continuous).fill(Theme.pillBg))
          .overlay(Capsule(style: .continuous).stroke(Theme.surfaceBorder, lineWidth: 1))
          .frame(minWidth: 44, alignment: .leading)
        } else {
          Text(TimeFormat.string(from: model.duration))
            .font(.system(size: 11.5).monospacedDigit())
            .foregroundStyle(Theme.secondaryText)
            .frame(minWidth: 44, alignment: .leading)
        }
      }

      // Bottom Row: Balanced 3-Zone Spatial Controls
      ZStack {
        // Left Cluster: Volume & Active Status Badges
        HStack(spacing: 6) {
          ControlBarIconButton(size: CGSize(width: 30, height: 30)) {
            model.toggleMute()
          } content: { isHovered in
            Image(systemName: model.isMuted || model.volume <= 0 ? "speaker.slash.fill" : "speaker.wave.2.fill")
              .font(.system(size: 13.5))
              .foregroundStyle(isHovered ? Theme.brightText : Theme.primaryText)
          }

          ScrubSlider(
            value: model.isMuted ? 0 : model.volume,
            range: 0...100,
            isEnergy: false,
            onChanged: { model.setVolume($0) }
          )
          .frame(width: 76)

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

          Spacer(minLength: 0)
        }

        // Center Cluster: Morphing Hero Play/Pause + Track Navigation
        HStack(spacing: 8) {
          if embeddedStage == nil {
            ControlBarIconButton(
              size: CGSize(width: 32, height: 32),
              disabled: !model.canPlayPrevious,
              helpText: "上一个 (⌘←)"
            ) {
              model.playPrevious()
            } content: { isHovered in
              Image(systemName: "backward.end.fill")
                .font(.system(size: 13))
                .foregroundStyle(isHovered ? Theme.brightText : Theme.primaryText)
            }
          }

          heroPlayPauseButton

          if embeddedStage == nil {
            ControlBarIconButton(
              size: CGSize(width: 32, height: 32),
              disabled: !model.canPlayNext,
              helpText: "下一个 (⌘→)"
            ) {
              model.playNext()
            } content: { isHovered in
              Image(systemName: "forward.end.fill")
                .font(.system(size: 13))
                .foregroundStyle(isHovered ? Theme.brightText : Theme.primaryText)
            }
          }
        }

        // Right Cluster: Transform, Stage Action, Loop, Playlist, Settings
        HStack(spacing: 4) {
          Spacer(minLength: 0)

          let isRotateActive = model.videoRotation != 0
          ControlBarIconButton(
            size: CGSize(width: 30, height: 30),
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
                ProgressView().controlSize(.mini)
                Text(stage.badge ?? "下载中")
                  .font(.caption2.monospacedDigit())
                  .foregroundStyle(Theme.secondaryText)
              }
              .padding(.horizontal, 9)
              .frame(height: 30)
              .background(Capsule(style: .continuous).fill(Theme.pillBg))
              .overlay(Capsule(style: .continuous).stroke(Theme.surfaceBorder, lineWidth: 1))
            } else if let action = stage.primaryAction {
              let isCompleted = action.icon == "checkmark.circle"
              ControlBarIconButton(
                size: CGSize(width: 30, height: 30),
                active: isCompleted,
                disabled: stage.isActionRunning,
                helpText: action.title
              ) {
                model.runPluginAction(action, plugin: stage.plugin, video: stage.video)
              } content: { isHovered in
                if stage.isActionRunning {
                  ProgressView().controlSize(.mini)
                } else {
                  Image(systemName: action.icon ?? "arrow.down.circle")
                    .font(.system(size: 13.5, weight: isCompleted ? .semibold : .regular))
                    .foregroundStyle(isCompleted ? Theme.accent : (isHovered ? Theme.brightText : Theme.primaryText))
                }
              }
            }
          } else {
            let isLoopActive = model.loopMode != .none
            ControlBarIconButton(
              size: CGSize(width: 30, height: 30),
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
              size: CGSize(width: 30, height: 30),
              active: model.isPlaylistVisible,
              helpText: "播放列表与历史 (⌘L)"
            ) {
              model.togglePlaylist()
            } content: { isHovered in
              Image(systemName: "list.bullet")
                .font(.system(size: 13.5, weight: model.isPlaylistVisible ? .semibold : .regular))
                .foregroundStyle(model.isPlaylistVisible ? Theme.accent : (isHovered ? Theme.primaryText : Theme.mutedIcon))
            }

            ControlBarIconButton(
              size: CGSize(width: 30, height: 30),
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
    }
    .padding(.horizontal, 16)
    .padding(.top, 10)
    .padding(.bottom, 10)
    .energySurface(barShape, style: .floating)
    .overlay(
      barShape
        .stroke(Theme.surfaceBorder, lineWidth: 0.75)
    )
    .shadow(color: Theme.shadowColor, radius: 12, y: 4)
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

  private var heroPlayPauseButton: some View {
    let cornerRadius: CGFloat = model.isPaused ? 17 : 11
    let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

    return Button {
      model.togglePause()
    } label: {
      Image(systemName: model.isPaused ? "play.fill" : "pause.fill")
        .font(.system(size: 14.5, weight: .semibold))
        .foregroundStyle(Theme.primaryActionInk)
        .offset(x: model.isPaused ? 1 : 0)
        .frame(width: 38, height: 34)
        .background(shape.fill(Theme.primaryActionFill))
        .shadow(
          color: isPlayHovered ? Theme.energySky.opacity(0.36) : Color.clear,
          radius: 9,
          y: 1
        )
        .scaleEffect(isPlayHovered ? 1.05 : 1.0)
        .contentShape(shape)
        .animation(.spring(response: 0.28, dampingFraction: 0.78), value: model.isPaused)
        .animation(.easeOut(duration: 0.14), value: isPlayHovered)
    }
    .buttonStyle(SnappyButtonStyle())
    .disabled(!model.hasMedia)
    .opacity(model.hasMedia ? 1.0 : 0.38)
    .onHover { isPlayHovered = $0 }
    .pointerCursor(model.hasMedia)
  }

  private func thumbnailPreviewCard(image: NSImage?, time: Double) -> some View {
    let cardShape = RoundedRectangle(cornerRadius: 12, style: .continuous)
    return ZStack(alignment: .bottom) {
      Theme.mediaScrim

      if let image {
        Image(nsImage: image)
          .resizable()
          .aspectRatio(contentMode: .fit)
      } else {
        Image(systemName: "film")
          .font(.system(size: 20, weight: .light))
          .foregroundStyle(Theme.onMediaSecondary.opacity(0.6))
      }

      VStack(spacing: 4) {
        if let chapterTitle = model.chapterTitle(at: time) {
          Text(chapterTitle)
            .font(.system(size: 10, weight: .medium))
            .foregroundStyle(Theme.onMediaText)
            .lineLimit(1)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Theme.mediaScrim.opacity(0.84), in: Capsule())
        }

        Text(TimeFormat.string(from: time))
          .font(.caption2.monospacedDigit().weight(.semibold))
          .foregroundStyle(Color(hex: 0xA8C7FA))
          .padding(.horizontal, 7)
          .padding(.vertical, 2)
          .background(Theme.mediaScrim.opacity(0.84), in: Capsule())
      }
      .padding(.bottom, 6)
    }
    .clipShape(cardShape)
    .overlay(
      cardShape.stroke(Theme.surfaceBorderStrong, lineWidth: 1)
    )
    .shadow(color: Color.black.opacity(0.55), radius: 12, y: 5)
  }
}

private struct ControlBarIconButton<Content: View>: View {
  var size: CGSize = CGSize(width: 30, height: 30)
  var active: Bool = false
  var disabled: Bool = false
  var helpText: String? = nil
  let action: () -> Void
  @ViewBuilder let content: (_ isHovered: Bool) -> Content

  @State private var isHovered = false

  var body: some View {
    let shape = Circle()
    let showHover = isHovered && !disabled
    let button = Button(action: action) {
      content(showHover)
        .frame(width: size.width, height: size.height)
        .background(
          shape.fill(active ? Theme.energyContainer : (showHover ? Theme.pillHoverBg : Color.clear))
        )
        .overlay(
          shape.stroke(active ? Theme.energyContainerBorder : Color.clear, lineWidth: 1)
        )
        .contentShape(shape)
        .animation(.easeOut(duration: 0.12), value: showHover)
    }
    .buttonStyle(SnappyButtonStyle())
    .disabled(disabled)
    .opacity(disabled ? 0.36 : 1.0)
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
    let shape = Capsule(style: .continuous)
    Button(action: action) {
      Text(text)
        .font(.caption2.monospacedDigit().weight(.semibold))
        .foregroundStyle(isHovered ? Theme.brightText : Theme.accent)
        .padding(.horizontal, 8)
        .padding(.vertical, 3.5)
        .background(
          shape.fill(isHovered ? Theme.energyContainerHover : Theme.energyContainer)
        )
        .overlay(
          shape.stroke(Theme.energyContainerBorder, lineWidth: 1)
        )
        .contentShape(shape)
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
      Path { path in
        path.move(to: CGPoint(x: 3.8, y: 4.5))
        path.addQuadCurve(
          to: CGPoint(x: 10.6, y: 4.3),
          control: CGPoint(x: 7.2, y: 0.7)
        )
        path.move(to: CGPoint(x: 9.0, y: 4.7))
        path.addLine(to: CGPoint(x: 10.8, y: 4.4))
        path.addLine(to: CGPoint(x: 10.6, y: 2.6))
      }
      .stroke(
        strokeColor,
        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round)
      )

      RoundedRectangle(cornerRadius: 1.8, style: .continuous)
        .stroke(strokeColor, lineWidth: lineWidth)
        .frame(width: 8.6, height: 6.4)
        .offset(y: 2.9)
    }
    .frame(width: 14, height: 14)
  }
}
