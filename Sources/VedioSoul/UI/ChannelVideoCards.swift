import SwiftUI

struct HeroVideoBanner: View {
  let video: PluginVideoItem
  let brand: PluginBrand
  let isResolving: Bool
  let historyItem: PluginHistoryItem?
  let itemActions: [PluginAction]
  let runningActionKey: String?
  let pluginID: String
  let onPlay: () -> Void
  let onAction: (PluginAction) -> Void

  @State private var isHovered = false

  private var primaryItemAction: PluginAction? {
    itemActions.first { $0.destructive != true }
  }

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
    let brandColor = Color(hex: brand.primaryHex)

    ZStack(alignment: .bottomLeading) {
      Button(action: onPlay) {
        ZStack(alignment: .bottomLeading) {
          PluginImageView(url: video.parsedHeroImageURL)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .scaleEffect(isHovered ? 1.02 : 1.0)
            .animation(.easeOut(duration: 0.35), value: isHovered)

          LinearGradient(
            colors: [
              Theme.mediaScrim.opacity(0.92),
              Theme.mediaScrim.opacity(0.64),
              Theme.mediaScrim.opacity(0.18)
            ],
            startPoint: .leading,
            endPoint: .trailing
          )

          LinearGradient(
            colors: [
              Theme.mediaScrim.opacity(0.86),
              Color.clear
            ],
            startPoint: .bottom,
            endPoint: .center
          )
        }
        .contentShape(shape)
      }
      .buttonStyle(.plain)
      .pointerCursor()

      VStack(alignment: .leading, spacing: 10) {
        HStack(spacing: 8) {
          HStack(spacing: 5) {
            Circle().fill(brandColor).frame(width: 6, height: 6)
            Text("最新内容")
              .font(.caption2.weight(.semibold))
              .foregroundStyle(Theme.onMediaText)
          }
          .padding(.horizontal, 9)
          .padding(.vertical, 3.5)
          .background(Theme.mediaScrim.opacity(0.72), in: Capsule())

          if let badge = video.badge, !badge.isEmpty {
            Text(badge)
              .font(.caption2.weight(.medium))
              .foregroundStyle(Theme.onMediaText)
              .padding(.horizontal, 9)
              .padding(.vertical, 3.5)
              .background(Theme.mediaScrim.opacity(0.78), in: Capsule())
              .overlay(Capsule().stroke(Color.white.opacity(0.24), lineWidth: 1))
          }

          if let context = video.context {
            Text(context)
              .font(.caption2)
              .foregroundStyle(Theme.onMediaSecondary)
              .padding(.horizontal, 9)
              .padding(.vertical, 3.5)
              .background(Color.white.opacity(0.14), in: Capsule())
          }
        }
        .allowsHitTesting(false)

        Text(video.title)
          .font(.title2.weight(.bold))
          .foregroundStyle(Theme.onMediaText)
          .lineLimit(2)
          .frame(maxWidth: 620, alignment: .leading)
          .allowsHitTesting(false)

        HStack(spacing: 8) {
          Text(video.resolvedPresenter)
            .font(.callout.weight(.medium))
            .foregroundStyle(Theme.onMediaText)
          if let date = video.resolvedPublishedAt {
            Text("·")
            Text(date)
          }
          if let dur = video.duration, dur > 0 {
            Text("·")
            Text(TimeFormat.string(from: dur)).monospacedDigit()
          }
        }
        .font(.caption)
        .foregroundStyle(Theme.onMediaSecondary)
        .allowsHitTesting(false)

        if let summary = video.summary {
          Text(summary)
            .font(.caption)
            .foregroundStyle(Theme.onMediaSecondary)
            .lineLimit(2)
            .frame(maxWidth: 580, alignment: .leading)
            .allowsHitTesting(false)
        }

        HStack(spacing: 10) {
          Button(action: onPlay) {
            HStack(spacing: 7) {
              if isResolving {
                ProgressView().controlSize(.small).colorScheme(.light)
              } else {
                Image(systemName: "play.fill").font(.system(size: 11))
              }
              Text(playButtonTitle)
                .font(.callout.weight(.semibold))
            }
            .foregroundStyle(Color(hex: 0x0D0E12))
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(Color(hex: 0xF1F3F4), in: Capsule())
            .contentShape(Capsule())
          }
          .buttonStyle(SnappyButtonStyle())
          .pointerCursor()

          if let action = primaryItemAction {
            let actionKey = "\(pluginID)::\(video.id)::\(action.id)"
            let isActionRunning = runningActionKey == actionKey
            Button {
              onAction(action)
            } label: {
              HStack(spacing: 6) {
                if isActionRunning {
                  ProgressView().controlSize(.small).colorScheme(.dark)
                } else if let icon = action.icon, !icon.isEmpty {
                  Image(systemName: icon).font(.system(size: 11.5))
                }
                Text(action.title)
                  .font(.callout.weight(.medium))
              }
              .foregroundStyle(Theme.onMediaText)
              .padding(.horizontal, 14)
              .padding(.vertical, 8)
              .background(Theme.mediaScrim.opacity(0.65), in: Capsule(style: .continuous))
              .overlay(Capsule(style: .continuous).stroke(Color.white.opacity(0.24), lineWidth: 1))
              .contentShape(Capsule(style: .continuous))
            }
            .buttonStyle(SnappyButtonStyle())
            .disabled(runningActionKey != nil && !isActionRunning)
            .pointerCursor(runningActionKey == nil || isActionRunning)
          }

          ForEach((video.topics ?? []).prefix(3), id: \.self) { topic in
            Text(topic)
              .font(.caption2)
              .foregroundStyle(Theme.onMediaSecondary)
              .padding(.horizontal, 9)
              .padding(.vertical, 4)
              .background(Color.white.opacity(0.14), in: Capsule())
              .allowsHitTesting(false)
          }
        }
        .padding(.top, 2)
      }
      .padding(24)
    }
    .frame(height: 276)
    .clipShape(shape)
    .overlay(
      shape.stroke(isHovered ? Theme.surfaceBorderStrong : Theme.surfaceBorder, lineWidth: 1)
    )
    .shadow(color: Theme.shadowColor, radius: 10, y: 3)
    .onHover { isHovered = $0 }
    .pluginVideoContextMenu(itemActions: itemActions, onPlay: onPlay, onAction: onAction)
  }

  private var playButtonTitle: String {
    if isResolving { return "正在解析…" }
    if let historyItem, historyItem.lastPosition > 5, !historyItem.isFinished {
      return "继续观看 (\(TimeFormat.string(from: historyItem.lastPosition)))"
    }
    return "立即观看"
  }
}

struct PluginVideoCard: View {
  let video: PluginVideoItem
  let brand: PluginBrand
  let isResolving: Bool
  let historyItem: PluginHistoryItem?
  let itemActions: [PluginAction]
  let runningActionKey: String?
  let pluginID: String
  let onPlay: () -> Void
  let onAction: (PluginAction) -> Void

  @State private var isHovered = false

  private var primaryItemAction: PluginAction? {
    itemActions.first { $0.destructive != true }
  }

  private var metadataText: String {
    var parts = [video.resolvedPresenter]
    if let date = video.resolvedPublishedAt {
      parts.append(date)
    }
    return parts.joined(separator: " · ")
  }

  var body: some View {
    let isCollectionItem = (video.openActionID?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false)
    let thumbShape = RoundedRectangle(cornerRadius: 14, style: .continuous)

    VStack(alignment: .leading, spacing: 9) {
      Color.clear
        .aspectRatio(isCollectionItem ? 1 : (16 / 9), contentMode: .fit)
        .overlay {
          ZStack(alignment: .topTrailing) {
            Button(action: onPlay) {
              ZStack {
                PluginImageView(url: video.parsedThumbnailURL, fitWideLogo: isCollectionItem)

                if isCollectionItem {
                  if isResolving {
                    Theme.mediaScrim.opacity(0.40)
                    ProgressView().controlSize(.small)
                  }
                } else {
                  if isHovered || isResolving {
                    Theme.mediaScrim.opacity(0.40)
                    ZStack {
                      Circle()
                        .fill(Color.clear)
                        .frame(width: 42, height: 42)
                        .energySurface(Circle(), style: .floating)
                        .overlay(Circle().stroke(Theme.surfaceBorderStrong, lineWidth: 1))
                      if isResolving {
                        ProgressView().controlSize(.small)
                      } else {
                        Image(systemName: "play.fill")
                          .font(.system(size: 14, weight: .semibold))
                          .foregroundStyle(Theme.brightText)
                          .offset(x: 1)
                      }
                    }
                    .transition(.opacity)
                  }

                  if let badge = video.badge, !badge.isEmpty {
                    VStack {
                      HStack {
                        Text(badge)
                          .font(.caption2.weight(.medium))
                          .foregroundStyle(Theme.onMediaText)
                          .padding(.horizontal, 7)
                          .padding(.vertical, 2.5)
                          .background(
                            Theme.mediaScrim.opacity(0.80),
                            in: Capsule(style: .continuous)
                          )
                          .padding(8)
                        Spacer()
                      }
                      Spacer()
                    }
                  }

                  VStack {
                    Spacer()
                    HStack {
                      Spacer()
                      if let dur = video.duration, dur > 0 {
                        Text(TimeFormat.string(from: dur))
                          .font(.caption2.monospacedDigit().weight(.semibold))
                          .foregroundStyle(Theme.onMediaText)
                          .padding(.horizontal, 7)
                          .padding(.vertical, 2.5)
                          .background(
                            Theme.mediaScrim.opacity(0.80),
                            in: Capsule(style: .continuous)
                          )
                          .padding(8)
                      }
                    }
                  }

                  if let progress = historyItem?.progress, progress > 0.02 {
                    MediaProgressStrip(
                      progress: progress,
                      isFinished: historyItem?.isFinished == true,
                      brandHex: brand.primaryHex,
                      height: 3
                    )
                  }
                }
              }
              .frame(maxWidth: .infinity, maxHeight: .infinity)
              .clipShape(thumbShape)
              .contentShape(thumbShape)
            }
            .buttonStyle(.plain)
            .pointerCursor()

            if !isCollectionItem, isHovered, let action = primaryItemAction {
              let actionKey = "\(pluginID)::\(video.id)::\(action.id)"
              let isActionRunning = runningActionKey == actionKey
              Button {
                onAction(action)
              } label: {
                Group {
                  if isActionRunning {
                    ProgressView().controlSize(.mini)
                  } else {
                    Image(systemName: action.icon ?? "ellipsis")
                      .font(.system(size: 12, weight: .semibold))
                      .foregroundStyle(Theme.brightText)
                  }
                }
                .frame(width: 28, height: 28)
                .energySurface(Circle(), style: .floating)
                .overlay(Circle().stroke(Theme.surfaceBorderStrong, lineWidth: 1))
                .contentShape(Circle())
              }
              .buttonStyle(SnappyButtonStyle())
              .disabled(runningActionKey != nil && !isActionRunning)
              .pointerCursor(runningActionKey == nil || isActionRunning)
              .help(action.title)
              .padding(8)
              .transition(.opacity)
            }
          }
        }
        .scaleEffect(isHovered ? 1.02 : 1.0)
        .animation(.spring(response: 0.22, dampingFraction: 0.85), value: isHovered)

      Button(action: onPlay) {
        VStack(alignment: .leading, spacing: 3) {
          Text(video.title)
            .font(.callout.weight(isCollectionItem ? .semibold : .medium))
            .foregroundStyle(Theme.primaryText)
            .lineLimit(isCollectionItem ? 1 : 2)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)

          if isCollectionItem {
            let showParts = [video.context, video.resolvedPublishedAt]
              .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
              .filter { !$0.isEmpty }
            if !showParts.isEmpty {
              Text(showParts.joined(separator: " · "))
                .font(.caption)
                .foregroundStyle(Theme.secondaryText)
                .lineLimit(1)
            }
          } else {
            Text(metadataText)
              .font(.caption)
              .foregroundStyle(Theme.secondaryText)
              .lineLimit(1)
          }
        }
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .pointerCursor()
    }
    .onHover { isHovered = $0 }
    .pluginVideoContextMenu(itemActions: itemActions, onPlay: onPlay, onAction: onAction)
  }
}

struct PluginVideoListRow: View {
  let video: PluginVideoItem
  let brand: PluginBrand
  let isResolving: Bool
  let historyItem: PluginHistoryItem?
  let itemActions: [PluginAction]
  let runningActionKey: String?
  let pluginID: String
  let onPlay: () -> Void
  let onAction: (PluginAction) -> Void

  @State private var isHovered = false

  private var primaryAction: PluginAction? {
    itemActions.first { $0.destructive != true }
  }

  private var destructiveAction: PluginAction? {
    itemActions.first { $0.destructive == true }
  }

  private var metadataParts: [String] {
    var parts = [video.resolvedPresenter]
    if let date = video.resolvedPublishedAt {
      parts.append(date)
    }
    if let context = video.context?.trimmingCharacters(in: .whitespacesAndNewlines), !context.isEmpty {
      parts.append(context)
    }
    return parts
  }

  var body: some View {
    let isCollectionItem = (video.openActionID?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false)
    let thumbWidth: CGFloat = isCollectionItem ? 56 : 112
    let thumbHeight: CGFloat = isCollectionItem ? 56 : 63
    let thumbShape = RoundedRectangle(cornerRadius: isCollectionItem ? 12 : 8, style: .continuous)
    let rowShape = RoundedRectangle(cornerRadius: 12, style: .continuous)

    HStack(spacing: 14) {
      Button(action: onPlay) {
        HStack(spacing: 14) {
          ZStack {
            PluginImageView(url: video.parsedThumbnailURL, fitWideLogo: isCollectionItem)
              .frame(width: thumbWidth, height: thumbHeight)

            if isCollectionItem {
              if isResolving {
                Theme.mediaScrim.opacity(0.42)
                ProgressView().controlSize(.small)
              }
            } else {
              if isHovered || isResolving {
                Theme.mediaScrim.opacity(0.42)
                ZStack {
                  Circle()
                    .fill(Color.clear)
                    .frame(width: 26, height: 26)
                    .energySurface(Circle(), style: .floating)
                    .overlay(Circle().stroke(Theme.surfaceBorderStrong, lineWidth: 1))
                  if isResolving {
                    ProgressView().controlSize(.mini)
                  } else {
                    Image(systemName: "play.fill")
                      .font(.system(size: 10, weight: .semibold))
                      .foregroundStyle(Theme.brightText)
                      .offset(x: 0.5)
                  }
                }
                .transition(.opacity)
              }

              if let progress = historyItem?.progress, progress > 0.02 {
                MediaProgressStrip(
                  progress: progress,
                  isFinished: historyItem?.isFinished == true,
                  brandHex: brand.primaryHex,
                  height: 2.5
                )
              }
            }
          }
          .frame(width: thumbWidth, height: thumbHeight)
          .clipShape(thumbShape)

          VStack(alignment: .leading, spacing: 5) {
            Text(video.title)
              .font(.callout.weight(.medium))
              .foregroundStyle(isHovered ? Theme.brightText : Theme.primaryText)
              .lineLimit(1)
              .truncationMode(.tail)

            HStack(spacing: 6) {
              ForEach(Array(metadataParts.enumerated()), id: \.offset) { idx, part in
                if idx > 0 {
                  Text("·")
                    .foregroundStyle(Theme.mutedIcon)
                }
                Text(part)
                  .lineLimit(1)
              }
            }
            .font(.caption)
            .foregroundStyle(Theme.secondaryText)
          }
          .frame(maxWidth: .infinity, alignment: .leading)

          Spacer(minLength: 8)
        }
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .pointerCursor()

      HStack(spacing: 6) {
        let isDownloadedIcon = primaryAction?.icon == "checkmark.circle"
        if let badge = video.badge?.trimmingCharacters(in: .whitespacesAndNewlines),
           !badge.isEmpty,
           !isDownloadedIcon {
          Text(badge)
            .font(.caption2.weight(.medium))
            .foregroundStyle(Theme.accent)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule(style: .continuous).fill(Theme.energyContainer))
            .overlay(Capsule(style: .continuous).stroke(Theme.energyContainerBorder, lineWidth: 1))
        }

        if let dur = video.duration, dur > 0 {
          Text(TimeFormat.string(from: dur))
            .font(.caption.monospacedDigit())
            .foregroundStyle(Theme.secondaryText)
            .frame(minWidth: 40, alignment: .trailing)
            .padding(.trailing, 4)
        }

        if let action = primaryAction {
          let actionKey = "\(pluginID)::\(video.id)::\(action.id)"
          let isRunning = runningActionKey == actionKey
          let isDisabled = runningActionKey != nil && !isRunning
          let isCompleted = action.icon == "checkmark.circle"
          let isStarFilled = action.icon == "star.fill"
          PluginIconButton(
            icon: action.icon ?? "ellipsis",
            helpText: action.title,
            style: .rowAction,
            isLoading: isRunning,
            disabled: isDisabled,
            tint: isStarFilled ? Color(hex: 0xF5B82E) : (isCompleted ? Theme.accent : nil),
            restingOpacity: (isCompleted || isStarFilled) ? (isHovered || isRunning ? 1.0 : 0.92) : (isHovered || isRunning ? 1.0 : 0.6)
          ) {
            onAction(action)
          }
        }

        if let action = destructiveAction {
          let actionKey = "\(pluginID)::\(video.id)::\(action.id)"
          let isRunning = runningActionKey == actionKey
          let isDisabled = runningActionKey != nil && !isRunning
          PluginIconButton(
            icon: action.icon ?? "trash",
            helpText: action.title,
            style: .rowAction,
            isLoading: isRunning,
            disabled: isDisabled,
            restingOpacity: isHovered || isRunning ? 0.95 : 0.48
          ) {
            onAction(action)
          }
        }

        if isCollectionItem {
          Image(systemName: "chevron.right")
            .font(.system(size: 11.5, weight: .semibold))
            .foregroundStyle(isHovered ? Theme.primaryText : Theme.mutedIcon)
            .padding(.leading, 4)
        }
      }
    }
    .padding(.horizontal, 12)
    .padding(.vertical, 10)
    .background(rowShape.fill(isHovered ? Theme.pillBg : Color.clear))
    .animation(.easeOut(duration: 0.12), value: isHovered)
    .onHover { isHovered = $0 }
    .pluginVideoContextMenu(itemActions: itemActions, onPlay: onPlay, onAction: onAction)
  }
}

private struct MediaProgressStrip: View {
  let progress: Double
  let isFinished: Bool
  let brandHex: UInt32
  let height: CGFloat

  var body: some View {
    VStack {
      Spacer()
      GeometryReader { geo in
        let barWidth = geo.size.width * min(max(progress, 0), 1)
        ZStack(alignment: .leading) {
          Rectangle().fill(Theme.mediaScrim.opacity(0.65))
          if isFinished {
            Rectangle()
              .fill(Color(hex: brandHex))
              .frame(width: barWidth)
          } else {
            Rectangle()
              .fill(Theme.energyBeamGradient)
              .frame(width: barWidth)
          }
        }
      }
      .frame(height: height)
    }
  }
}

extension View {
  func pluginVideoContextMenu(
    itemActions: [PluginAction],
    onPlay: @escaping () -> Void,
    onAction: @escaping (PluginAction) -> Void
  ) -> some View {
    contextMenu {
      Button("播放") {
        onPlay()
      }
      if !itemActions.isEmpty {
        Divider()
        ForEach(itemActions) { action in
          Button(role: action.destructive == true ? .destructive : nil) {
            onAction(action)
          } label: {
            if let icon = action.icon, !icon.isEmpty {
              Label(action.title, systemImage: icon)
            } else {
              Text(action.title)
            }
          }
        }
      }
    }
  }
}

struct PluginVideoGroup: Identifiable {
  let id: String
  let title: String
  let artworkURL: URL?
  let items: [PluginVideoItem]
  var badge: String? = nil
}

struct PluginGroupedAccordionSection: View {
  @Environment(PlayerModel.self) private var model
  let group: PluginVideoGroup
  let isExpanded: Bool
  let brand: PluginBrand
  let plugin: InstalledPlugin
  let pluginID: String
  let runningActionKey: String?
  let onToggle: () -> Void
  let onPlay: (PluginVideoItem) -> Void
  let onAction: (PluginAction, PluginVideoItem) -> Void

  @State private var isHeaderHovered = false

  var body: some View {
    let headerShape = RoundedRectangle(cornerRadius: 12, style: .continuous)
    let thumbShape = RoundedRectangle(cornerRadius: 10, style: .continuous)

    VStack(alignment: .leading, spacing: 0) {
      Button(action: onToggle) {
        HStack(spacing: 14) {
          ZStack {
            if let url = group.artworkURL {
              PluginImageView(url: url)
            } else {
              Rectangle()
                .fill(Theme.surfaceHigh)
                .overlay {
                  Image(systemName: "waveform")
                    .font(.system(size: 16, weight: .light))
                    .foregroundStyle(Theme.mutedIcon)
                }
            }
          }
          .frame(width: 48, height: 48)
          .clipShape(thumbShape)

          VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
              Text(group.title)
                .font(.callout.weight(.semibold))
                .foregroundStyle(isHeaderHovered ? Theme.brightText : Theme.primaryText)
                .lineLimit(1)
                .truncationMode(.tail)

              if let badge = group.badge?.trimmingCharacters(in: .whitespacesAndNewlines),
                 !badge.isEmpty {
                Text(badge)
                  .font(.caption2.weight(.medium))
                  .foregroundStyle(Theme.accent)
                  .padding(.horizontal, 8)
                  .padding(.vertical, 2.5)
                  .background(Capsule(style: .continuous).fill(Theme.energyContainer))
                  .overlay(Capsule(style: .continuous).stroke(Theme.energyContainerBorder, lineWidth: 1))
              }
            }

            Text("\(group.items.count) 集")
              .font(.caption)
              .foregroundStyle(Theme.secondaryText)
              .monospacedDigit()
          }

          Spacer(minLength: 8)

          Image(systemName: "chevron.right")
            .font(.system(size: 11.5, weight: .semibold))
            .foregroundStyle(isHeaderHovered ? Theme.primaryText : Theme.mutedIcon)
            .rotationEffect(.degrees(isExpanded ? 90 : 0))
            .animation(.spring(response: 0.28, dampingFraction: 0.80), value: isExpanded)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(headerShape.fill(isHeaderHovered ? Theme.pillBg : Color.clear))
        .contentShape(headerShape)
      }
      .buttonStyle(.plain)
      .pointerCursor()
      .onHover { isHeaderHovered = $0 }

      if isExpanded {
        VStack(spacing: 0) {
          ForEach(Array(group.items.enumerated()), id: \.element.id) { idx, video in
            let itemActions = model.pluginManager.effectiveItemActions(for: video, plugin: plugin)
            PluginVideoListRow(
              video: video,
              brand: brand,
              isResolving: model.pluginManager.resolvingVideoID == video.id,
              historyItem: model.pluginManager.pluginHistoryItem(for: video.id, pluginID: pluginID),
              itemActions: itemActions,
              runningActionKey: runningActionKey,
              pluginID: pluginID,
              onPlay: { onPlay(video) },
              onAction: { action in onAction(action, video) }
            )
            if idx < group.items.count - 1 {
              Rectangle()
                .fill(Theme.surfaceBorder.opacity(0.32))
                .frame(height: 1)
                .padding(.horizontal, 12)
            }
          }
        }
        .padding(.leading, 22)
        .padding(.bottom, 8)
        .overlay(alignment: .leading) {
          Rectangle()
            .fill(Theme.surfaceBorderStrong.opacity(0.55))
            .frame(width: 1.5)
            .padding(.leading, 14)
            .padding(.top, 2)
            .padding(.bottom, 14)
        }
        .transition(.opacity.combined(with: .move(edge: .top)))
      }
    }
    .clipped()
  }
}
