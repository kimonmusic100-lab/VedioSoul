import SwiftUI

struct TracksTabView: View {
  @Environment(PlayerModel.self) private var model

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 18) {
        audioSection
        sectionDivider
        subtitleSection
        sectionDivider
        subtitleDelaySection
        sectionDivider
        subtitleStyleSection
      }
      .padding(14)
    }
  }

  private var sectionDivider: some View {
    Rectangle()
      .fill(Theme.surfaceBorder)
      .frame(height: 1)
  }

  // MARK: - Audio Tracks

  private var audioSection: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack {
        Text("音轨")
          .font(.subheadline.weight(.semibold))
          .foregroundStyle(Theme.primaryText)
        Spacer()
        if !model.audioTracks.isEmpty {
          Text("\(model.audioTracks.count) 条")
            .font(.caption.monospacedDigit())
            .foregroundStyle(Theme.secondaryText)
        }
      }

      if !model.hasMedia {
        emptyHint("打开视频后可切换音轨")
      } else {
        VStack(spacing: 4) {
          trackRow(
            title: "关闭音轨",
            badge: nil,
            isSelected: model.selectedAudioTrackId == nil
          ) {
            model.selectAudioTrack(nil)
          }

          ForEach(model.audioTracks) { track in
            trackRow(
              title: track.displayTitle,
              badge: nil,
              isSelected: model.selectedAudioTrackId == track.id
            ) {
              model.selectAudioTrack(track.id)
            }
          }
        }

        HStack(spacing: 6) {
          Text("音频延迟")
            .font(.caption)
            .foregroundStyle(Theme.secondaryText)
          Spacer()
          delayButton("-0.1s") { model.adjustAudioDelay(by: -0.1) }
          Text(String(format: "%+.1fs", model.audioDelay))
            .font(.caption.monospacedDigit())
            .foregroundStyle(Theme.primaryText)
            .frame(minWidth: 44, alignment: .center)
          delayButton("+0.1s") { model.adjustAudioDelay(by: 0.1) }
          delayButton("重置", disabled: abs(model.audioDelay) < 0.01) {
            model.resetAudioDelay()
          }
        }
        .padding(.top, 4)
      }
    }
  }

  // MARK: - Subtitle Tracks

  private var subtitleSection: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack(spacing: 6) {
        Text("字幕轨")
          .font(.subheadline.weight(.semibold))
          .foregroundStyle(Theme.primaryText)

        Spacer()

        if model.hasMedia {
          Button {
            model.toggleSubtitleVisibility()
          } label: {
            Text(model.isSubtitleVisible ? "显示" : "隐藏")
              .font(.caption2.weight(.medium))
              .foregroundStyle(model.isSubtitleVisible ? Theme.accent : Theme.mutedIcon)
              .padding(.horizontal, 9)
              .padding(.vertical, 3.5)
              .background(
                Capsule(style: .continuous)
                  .fill(model.isSubtitleVisible ? Theme.energyContainer : Theme.pillBg)
              )
              .overlay(
                Capsule(style: .continuous)
                  .stroke(model.isSubtitleVisible ? Theme.energyContainerBorder : Theme.surfaceBorder, lineWidth: 1)
              )
          }
          .buttonStyle(.plain)
          .pointerCursor()
          .help("显示/隐藏字幕 (V)")

          Button {
            model.presentOpenSubtitlePanel()
          } label: {
            Label("外挂", systemImage: "plus")
              .font(.caption2.weight(.medium))
              .foregroundStyle(Theme.primaryText)
              .padding(.horizontal, 9)
              .padding(.vertical, 3.5)
              .background(
                Capsule(style: .continuous)
                  .fill(Theme.surfaceHigh)
              )
              .overlay(
                Capsule(style: .continuous)
                  .stroke(Theme.surfaceBorder, lineWidth: 1)
              )
          }
          .buttonStyle(.plain)
          .pointerCursor()
          .help("加载外挂字幕 (⌥⌘O)")
        }
      }

      HStack {
        Text("双语显示")
          .font(.caption)
          .foregroundStyle(Theme.secondaryText)
        Spacer()
        HStack(spacing: 4) {
          EnergyChoicePill(title: "关", selected: !model.bilingualSubtitlesEnabled) {
            model.bilingualSubtitlesEnabled = false
          }
          EnergyChoicePill(title: "开", selected: model.bilingualSubtitlesEnabled) {
            model.bilingualSubtitlesEnabled = true
          }
        }
      }

      if !model.hasMedia {
        emptyHint("打开视频后可管理字幕")
      } else {
        VStack(spacing: 4) {
          trackRow(
            title: "关闭字幕",
            badge: nil,
            isSelected: model.selectedSubtitleTrackId == nil
          ) {
            model.selectSubtitleTrack(nil)
          }

          ForEach(model.subtitleTracks) { track in
            trackRow(
              title: track.displayTitle,
              badge: track.isExternal ? "外挂" : nil,
              isSelected: model.selectedSubtitleTrackId == track.id
            ) {
              model.selectSubtitleTrack(track.id)
            }
          }
        }

        if model.bilingualSubtitlesEnabled {
          sectionDivider
            .padding(.vertical, 4)

          HStack {
            Text("副字幕轨")
              .font(.caption.weight(.semibold))
              .foregroundStyle(Theme.primaryText)
            Spacer()
          }

          VStack(spacing: 4) {
            trackRow(
              title: "关闭副字幕",
              badge: nil,
              isSelected: model.selectedSecondarySubtitleTrackId == nil
            ) {
              model.selectSecondarySubtitleTrack(nil)
            }

            ForEach(model.subtitleTracks) { track in
              let isPrimary = track.id == model.selectedSubtitleTrackId
              trackRow(
                title: track.displayTitle,
                badge: isPrimary ? "主字幕" : (track.isExternal ? "外挂" : nil),
                isSelected: model.selectedSecondarySubtitleTrackId == track.id
              ) {
                model.selectSecondarySubtitleTrack(track.id)
              }
              .opacity(isPrimary ? 0.55 : 1.0)
              .disabled(isPrimary)
            }
          }
        }
      }
    }
  }

  // MARK: - Subtitle Delay

  private var subtitleDelaySection: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack {
        Text("字幕延迟")
          .font(.subheadline.weight(.semibold))
          .foregroundStyle(Theme.primaryText)
        Spacer()
        Text(String(format: "%+.1fs", model.subDelay))
          .font(.caption.monospacedDigit())
          .foregroundStyle(Theme.secondaryText)
      }

      HStack(spacing: 6) {
        delayButton("-0.5s", disabled: !model.hasMedia) { model.adjustSubDelay(by: -0.5) }
        delayButton("-0.1s", disabled: !model.hasMedia) { model.adjustSubDelay(by: -0.1) }
        delayButton("重置", disabled: !model.hasMedia || abs(model.subDelay) < 0.01) {
          model.resetSubDelay()
        }
        delayButton("+0.1s", disabled: !model.hasMedia) { model.adjustSubDelay(by: 0.1) }
        delayButton("+0.5s", disabled: !model.hasMedia) { model.adjustSubDelay(by: 0.5) }
      }
    }
  }

  // MARK: - Subtitle Style

  private var subtitleStyleSection: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Text("字幕样式")
          .font(.subheadline.weight(.semibold))
          .foregroundStyle(Theme.primaryText)
        Spacer()
        Button("恢复默认") {
          model.resetSubtitleStyle()
        }
        .font(.caption)
        .foregroundStyle(Theme.secondaryText)
        .buttonStyle(.plain)
        .pointerCursor()
      }

      styleSliderRow(
        title: "缩放",
        valueText: "\(Int((model.subtitleStyle.scale * 100).rounded()))%",
        value: model.subtitleStyle.scale,
        range: 0.5...2.0
      ) { val in
        model.updateSubtitleStyle { $0.scale = (val * 20).rounded() / 20 }
      }

      styleSliderRow(
        title: "垂直位置",
        valueText: "\(Int(model.subtitleStyle.position.rounded()))%",
        value: model.subtitleStyle.position,
        range: 50...100
      ) { val in
        model.updateSubtitleStyle { $0.position = val.rounded() }
      }

      if model.bilingualSubtitlesEnabled {
        styleSliderRow(
          title: "双语间距",
          valueText: "\(Int(model.subtitleStyle.bilingualSpacing.rounded()))pt",
          value: model.subtitleStyle.bilingualSpacing,
          range: 0...20
        ) { val in
          model.updateSubtitleStyle { $0.bilingualSpacing = val.rounded() }
        }

        styleSliderRow(
          title: "副字幕大小",
          valueText: "\(Int((model.subtitleStyle.secondaryScale * 100).rounded()))%",
          value: model.subtitleStyle.secondaryScale,
          range: 0.6...1.0
        ) { val in
          model.updateSubtitleStyle { $0.secondaryScale = (val * 20).rounded() / 20 }
        }
      }

      styleSliderRow(
        title: "描边粗细",
        valueText: String(format: "%.1f", model.subtitleStyle.borderSize),
        value: model.subtitleStyle.borderSize,
        range: 0...6
      ) { val in
        model.updateSubtitleStyle { $0.borderSize = (val * 2).rounded() / 2 }
      }

      HStack {
        Text("文字颜色")
          .font(.caption)
          .foregroundStyle(Theme.secondaryText)
        Spacer()
        HStack(spacing: 10) {
          ForEach(SubtitleStyle.colorPresets) { preset in
            let isSelected = model.subtitleStyle.colorHex == preset.hex
            Button {
              model.updateSubtitleStyle { $0.colorHex = preset.hex }
            } label: {
              Circle()
                .fill(preset.color)
                .frame(width: 18, height: 18)
                .overlay(
                  Circle()
                    .stroke(isSelected ? Theme.accent : Theme.surfaceBorderStrong, lineWidth: isSelected ? 2 : 1)
                    .padding(isSelected ? -3 : 0)
                )
            }
            .buttonStyle(.plain)
            .pointerCursor()
            .help(preset.name)
          }
        }
      }

      HStack {
        Text("背景底框")
          .font(.caption)
          .foregroundStyle(Theme.secondaryText)
        Spacer()
        HStack(spacing: 4) {
          EnergyChoicePill(title: "无", selected: !model.subtitleStyle.hasBackgroundBox) {
            model.updateSubtitleStyle { $0.hasBackgroundBox = false }
          }
          EnergyChoicePill(title: "半透明黑底", selected: model.subtitleStyle.hasBackgroundBox) {
            model.updateSubtitleStyle { $0.hasBackgroundBox = true }
          }
        }
      }

      HStack {
        Text("覆盖 ASS 样式")
          .font(.caption)
          .foregroundStyle(Theme.secondaryText)
        Spacer()
        HStack(spacing: 4) {
          EnergyChoicePill(title: "关", selected: !model.subtitleStyle.overrideASS) {
            model.updateSubtitleStyle { $0.overrideASS = false }
          }
          EnergyChoicePill(title: "开", selected: model.subtitleStyle.overrideASS) {
            model.updateSubtitleStyle { $0.overrideASS = true }
          }
        }
      }
    }
  }

  // MARK: - Subviews

  private func emptyHint(_ text: String) -> some View {
    Text(text)
      .font(.caption)
      .foregroundStyle(Theme.secondaryText)
      .padding(.vertical, 4)
  }

  private func trackRow(
    title: String,
    badge: String?,
    isSelected: Bool,
    action: @escaping () -> Void
  ) -> some View {
    let rowShape = RoundedRectangle(cornerRadius: 10, style: .continuous)
    return Button(action: action) {
      HStack(spacing: 8) {
        Image(systemName: isSelected ? "checkmark" : "circle")
          .font(.system(size: isSelected ? 11 : 6, weight: .semibold))
          .foregroundStyle(isSelected ? Theme.accent : Theme.mutedIcon.opacity(0.6))
          .frame(width: 14)

        Text(title)
          .font(.caption)
          .fontWeight(isSelected ? .semibold : .regular)
          .foregroundStyle(isSelected ? Theme.accent : Theme.primaryText.opacity(0.88))
          .lineLimit(2)
          .multilineTextAlignment(.leading)
          .frame(maxWidth: .infinity, alignment: .leading)

        if let badge {
          Text(badge)
            .font(.system(size: 10, weight: .medium))
            .foregroundStyle(Theme.secondaryText)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(
              Capsule(style: .continuous)
                .fill(Theme.surfaceHigh)
            )
        }
      }
      .padding(.horizontal, 10)
      .padding(.vertical, 6.5)
      .background(
        rowShape
          .fill(isSelected ? Theme.currentRowBg : Color.clear)
          .overlay(
            rowShape
              .stroke(isSelected ? Theme.currentRowBorder : Color.clear, lineWidth: 1)
          )
      )
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .pointerCursor()
  }

  private func delayButton(
    _ label: String,
    disabled: Bool = false,
    action: @escaping () -> Void
  ) -> some View {
    Button(action: action) {
      Text(label)
        .font(.caption2.monospacedDigit().weight(.medium))
        .foregroundStyle(disabled ? Theme.mutedIcon : Theme.primaryText)
        .padding(.horizontal, 7)
        .padding(.vertical, 4.5)
        .frame(maxWidth: .infinity)
        .background(
          Capsule(style: .continuous)
            .fill(disabled ? Theme.pillBg.opacity(0.5) : Theme.surfaceHigh)
        )
    }
    .buttonStyle(SnappyButtonStyle())
    .disabled(disabled)
    .pointerCursor(!disabled)
  }

  private func styleSliderRow(
    title: String,
    valueText: String,
    value: Double,
    range: ClosedRange<Double>,
    onChange: @escaping (Double) -> Void
  ) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      HStack {
        Text(title)
          .font(.caption)
          .foregroundStyle(Theme.secondaryText)
        Spacer()
        Text(valueText)
          .font(.caption.monospacedDigit())
          .foregroundStyle(Theme.primaryText)
      }
      ScrubSlider(value: value, range: range, isEnergy: false, onChanged: onChange)
    }
  }
}
