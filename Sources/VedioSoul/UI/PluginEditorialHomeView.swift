import SwiftUI

struct PluginEditorialHomeView: View {
  @Environment(PlayerModel.self) private var model
  @Environment(\.colorScheme) private var colorScheme

  let plugin: InstalledPlugin
  let brand: PluginBrand
  let feed: PluginManager.FeedState
  let videos: [PluginVideoItem]
  let runningActionKey: String?
  @Binding var isShowingAll: Bool

  private let topStageHeight: CGFloat = 344

  private struct HeroAutoCycleKey: Equatable {
    let isHovered: Bool
    let isShowingAll: Bool
    let candidateCount: Int
    let nonce: Int
    let hasMedia: Bool
    let isPanelOpen: Bool
  }

  @State private var heroIndex: Int = 0
  @State private var isHeroHovered: Bool = false
  @State private var heroSlideDirection: CGFloat = 1
  @State private var heroCycleNonce: Int = 0
  @State private var renderAllOverlay: Bool = false
  @State private var wipeProgress: CGFloat = 0
  @State private var wipeTask: Task<Void, Never>? = nil

  private var heroAutoCycleKey: HeroAutoCycleKey {
    HeroAutoCycleKey(
      isHovered: isHeroHovered,
      isShowingAll: isShowingAll,
      candidateCount: heroCandidates.count,
      nonce: heroCycleNonce,
      hasMedia: model.hasMedia,
      isPanelOpen: model.pluginManager.activeChannelPanel != .none
    )
  }

  private var heroCandidates: [PluginVideoItem] {
    Array(videos.prefix(5))
  }

  private var safeHeroIndex: Int {
    guard !heroCandidates.isEmpty else { return 0 }
    return min(max(heroIndex, 0), heroCandidates.count - 1)
  }

  private var activeHero: PluginVideoItem? {
    guard !heroCandidates.isEmpty else { return nil }
    return heroCandidates[safeHeroIndex]
  }

  private var leftRecentVideos: [PluginVideoItem] {
    guard videos.count > 1 else { return [] }
    return Array(videos.dropFirst(1).prefix(3))
  }

  private var bottomEpisodes: [PluginVideoItem] {
    if videos.count > 4 {
      return Array(videos.dropFirst(4))
    }
    if videos.count > 1 {
      return Array(videos.dropFirst(1))
    }
    return []
  }

  private var continueItems: [PluginHistoryItem] {
    let all = model.pluginManager.pluginHistory(for: plugin.id)
    let unfinished = all.filter {
      $0.lastPosition > 5 && !$0.isFinished && ($0.duration <= 0 || $0.progress < 0.95)
    }
    if !unfinished.isEmpty {
      return Array(unfinished.prefix(3))
    }
    return Array(all.prefix(3))
  }

  var body: some View {
    Group {
      if feed.isLoading && videos.isEmpty {
        bentoSkeleton
      } else if videos.isEmpty, let error = feed.errorMessage {
        bentoError(error)
      } else if let hero = activeHero {
        ZStack {
          ScrollView(.vertical, showsIndicators: true) {
            VStack(alignment: .leading, spacing: 20) {
              // Row 1: Left "最近更新" + Right Hero (both strictly topStageHeight)
              HStack(alignment: .top, spacing: 20) {
                if !leftRecentVideos.isEmpty {
                  leftRecentPanel
                    .frame(width: 272)
                }

                SpatialHeroCard(
                  video: hero,
                  height: topStageHeight,
                  canGoPrev: heroCandidates.count > 1,
                  canGoNext: heroCandidates.count > 1,
                  slideDirection: heroSlideDirection,
                  isHovered: $isHeroHovered,
                  historyItem: model.pluginManager.pluginHistoryItem(for: hero.id, pluginID: plugin.id),
                  isResolving: model.pluginManager.resolvingVideoID == hero.id,
                  itemActions: model.pluginManager.effectiveItemActions(for: hero, plugin: plugin),
                  runningActionKey: runningActionKey,
                  pluginID: plugin.id,
                  onPlay: {
                    model.openOrPlayPluginItem(hero, from: plugin)
                  },
                  onAction: { action in
                    model.runPluginAction(action, plugin: plugin, video: hero)
                  },
                  onPrev: {
                    heroSlideDirection = -1
                    heroCycleNonce &+= 1
                    withAnimation(.timingCurve(0.22, 0.88, 0.30, 1.0, duration: 0.85)) {
                      heroIndex = (safeHeroIndex - 1 + heroCandidates.count) % heroCandidates.count
                    }
                  },
                  onNext: {
                    heroSlideDirection = 1
                    heroCycleNonce &+= 1
                    withAnimation(.timingCurve(0.22, 0.88, 0.30, 1.0, duration: 0.85)) {
                      heroIndex = (safeHeroIndex + 1) % heroCandidates.count
                    }
                  }
                )
                .frame(maxWidth: .infinity, alignment: .leading)
              }

              // Row 2: Left "继续收听" + Right "最新单集" (flush top & bottom at every window size)
              HStack(alignment: .top, spacing: 20) {
                continueListeningPanel
                  .frame(width: 272)
                  .frame(maxHeight: .infinity, alignment: .top)

                if !bottomEpisodes.isEmpty {
                  bottomEpisodesSection
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                } else {
                  Spacer(minLength: 0)
                }
              }
              .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 28)
            .padding(.top, 18)
            .padding(.bottom, 28)
            .frame(maxWidth: 1320, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
          }
          .scaleEffect(1 - wipeProgress * 0.024)
          .opacity(Double(1 - wipeProgress * 0.55))
          .allowsHitTesting(!isShowingAll)

          if renderAllOverlay {
            allRecentEpisodesStage
              .modifier(BottomUpWipeModifier(progress: wipeProgress))
              .zIndex(5)
          }
        }
        .onChange(of: videos.count) { _, _ in
          if heroIndex >= heroCandidates.count {
            heroIndex = 0
          }
        }
        .onChange(of: isShowingAll) { _, showing in
          wipeTask?.cancel()
          if showing {
            renderAllOverlay = true
            wipeProgress = 0
            withAnimation(.timingCurve(0.16, 1.0, 0.30, 1.0, duration: 0.42)) {
              wipeProgress = 1
            }
          } else {
            withAnimation(.timingCurve(0.4, 0.0, 0.2, 1.0, duration: 0.30)) {
              wipeProgress = 0
            }
            wipeTask = Task { @MainActor in
              try? await Task.sleep(nanoseconds: 320_000_000)
              guard !Task.isCancelled, !isShowingAll else { return }
              renderAllOverlay = false
            }
          }
        }
        .onAppear {
          if isShowingAll {
            renderAllOverlay = true
            wipeProgress = 1
          }
        }
        .onDisappear {
          wipeTask?.cancel()
          isHeroHovered = false
        }
        .task(id: heroAutoCycleKey) {
          guard heroCandidates.count > 1,
                !isHeroHovered,
                !isShowingAll,
                !model.hasMedia,
                model.pluginManager.activeChannelPanel == .none else {
            return
          }
          while !Task.isCancelled {
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            guard !Task.isCancelled,
                  heroCandidates.count > 1,
                  !isHeroHovered else {
              break
            }
            heroSlideDirection = 1
            withAnimation(.timingCurve(0.22, 0.88, 0.30, 1.0, duration: 0.85)) {
              heroIndex = (safeHeroIndex + 1) % heroCandidates.count
            }
          }
        }
      } else {
        bentoEmpty
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }

  private var leftRecentPanel: some View {
    let isLight = colorScheme == .light
    let panelShape = RoundedRectangle(cornerRadius: 22, style: .continuous)
    let panelFill = isLight ? Color.white.opacity(0.88) : Theme.surfaceLow

    return VStack(alignment: .leading, spacing: 12) {
      Text("最近更新")
        .font(.system(size: 14, weight: .semibold))
        .foregroundStyle(Theme.primaryText)
        .frame(height: 18, alignment: .leading)

      VStack(spacing: 10) {
        ForEach(leftRecentVideos) { video in
          LeftRecentVisualCard(
            video: video,
            height: 87,
            isResolving: model.pluginManager.resolvingVideoID == video.id,
            onPlay: {
              model.openOrPlayPluginItem(video, from: plugin)
            }
          )
        }
      }

      Spacer(minLength: 0)
    }
    .padding(16)
    .frame(maxWidth: .infinity, alignment: .topLeading)
    .frame(height: topStageHeight, alignment: .top)
    .background(panelShape.fill(panelFill))
    .overlay(panelShape.stroke(Theme.surfaceBorder, lineWidth: 1))
  }

  private var continueListeningPanel: some View {
    let isLight = colorScheme == .light
    let panelShape = RoundedRectangle(cornerRadius: 22, style: .continuous)
    let panelFill = isLight ? Color.white.opacity(0.88) : Theme.surfaceLow

    return VStack(alignment: .leading, spacing: 12) {
      Text("继续收听")
        .font(.system(size: 14, weight: .semibold))
        .foregroundStyle(Theme.primaryText)
        .frame(height: 18, alignment: .leading)

      if continueItems.isEmpty {
        Spacer(minLength: 0)
        Text("暂无收听记录")
          .font(.system(size: 12))
          .foregroundStyle(Theme.mutedIcon)
          .frame(maxWidth: .infinity, alignment: .center)
        Spacer(minLength: 0)
      } else {
        VStack(spacing: 0) {
          ForEach(Array(continueItems.enumerated()), id: \.element.id) { idx, item in
            if idx > 0 {
              Spacer(minLength: 6)
            }
            ContinueListeningRow(item: item) {
              model.playPluginHistoryItem(item, from: plugin)
            }
          }
          if continueItems.count < 3 {
            Spacer(minLength: 0)
          }
        }
        .frame(maxHeight: .infinity, alignment: .top)
      }
    }
    .padding(16)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .background(panelShape.fill(panelFill))
    .overlay(panelShape.stroke(Theme.surfaceBorder, lineWidth: 1))
  }

  private func episodeCard(for video: PluginVideoItem) -> some View {
    SpatialEpisodeCard(
      video: video,
      isResolving: model.pluginManager.resolvingVideoID == video.id,
      historyItem: model.pluginManager.pluginHistoryItem(for: video.id, pluginID: plugin.id),
      itemActions: model.pluginManager.effectiveItemActions(for: video, plugin: plugin),
      runningActionKey: runningActionKey,
      pluginID: plugin.id,
      onPlay: {
        model.openOrPlayPluginItem(video, from: plugin)
      },
      onAction: { action in
        model.runPluginAction(action, plugin: plugin, video: video)
      }
    )
  }

  private var bottomEpisodesSection: some View {
    let displayed = Array(bottomEpisodes.prefix(4))
    let canShowAll = videos.count > 4

    return VStack(alignment: .leading, spacing: 14) {
      HStack(alignment: .center) {
        Text("最新单集")
          .font(.system(size: 18, weight: .bold))
          .foregroundStyle(Theme.primaryText)

        Spacer()

        if canShowAll {
          Button {
            isShowingAll = true
          } label: {
            Text("全部")
              .font(.system(size: 12, weight: .medium))
              .foregroundStyle(Theme.secondaryText)
              .padding(.horizontal, 12)
              .padding(.vertical, 5)
              .background(Capsule(style: .continuous).fill(Theme.pillBg))
              .overlay(Capsule(style: .continuous).stroke(Theme.surfaceBorder, lineWidth: 1))
          }
          .buttonStyle(SnappyButtonStyle())
          .pointerCursor()
        }
      }

      HStack(alignment: .top, spacing: 16) {
        ForEach(0..<4, id: \.self) { idx in
          if idx < displayed.count {
            episodeCard(for: displayed[idx])
              .frame(maxWidth: .infinity)
          } else {
            Color.clear
              .aspectRatio(0.84, contentMode: .fit)
              .frame(maxWidth: .infinity)
          }
        }
      }
    }
  }

  private var allRecentEpisodesStage: some View {
    ZStack {
      Theme.canvas

      ScrollView(.vertical, showsIndicators: true) {
        VStack(alignment: .leading, spacing: 18) {
          HStack(alignment: .center) {
            Text("最新单集")
              .font(.system(size: 20, weight: .bold))
              .foregroundStyle(Theme.brightText)

            Spacer()

            CollapseAllCircleButton {
              isShowingAll = false
            }
          }

          LazyVGrid(
            columns: [GridItem(.adaptive(minimum: 220, maximum: 280), spacing: 18)],
            spacing: 18
          ) {
            ForEach(videos) { video in
              episodeCard(for: video)
            }
          }

          if feed.hasNextPage {
            HStack {
              Spacer()
              Button {
                model.pluginManager.loadMore(pluginID: plugin.id)
              } label: {
                HStack(spacing: 6) {
                  if feed.isLoadingMore {
                    ProgressView().controlSize(.mini)
                  }
                  Text(feed.isLoadingMore ? "加载中…" : "加载更多")
                    .font(.system(size: 12.5, weight: .medium))
                }
                .foregroundStyle(Theme.primaryText)
                .padding(.horizontal, 18)
                .padding(.vertical, 7)
                .background(Capsule(style: .continuous).fill(Theme.pillBg))
                .overlay(Capsule(style: .continuous).stroke(Theme.surfaceBorder, lineWidth: 1))
              }
              .buttonStyle(SnappyButtonStyle())
              .disabled(feed.isLoadingMore)
              .pointerCursor(!feed.isLoadingMore)
              Spacer()
            }
            .padding(.top, 6)
          }
        }
        .padding(.horizontal, 28)
        .padding(.top, 20)
        .padding(.bottom, 36)
        .frame(maxWidth: 1320, alignment: .leading)
        .frame(maxWidth: .infinity, alignment: .center)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }

  private var bentoSkeleton: some View {
    ScrollView(.vertical, showsIndicators: false) {
      VStack(alignment: .leading, spacing: 20) {
        HStack(alignment: .top, spacing: 20) {
          RoundedRectangle(cornerRadius: 22, style: .continuous)
            .fill(Theme.surfaceLow)
            .frame(width: 272, height: topStageHeight)
          RoundedRectangle(cornerRadius: 26, style: .continuous)
            .fill(Theme.surfaceLow)
            .frame(height: topStageHeight)
            .frame(maxWidth: .infinity)
        }

        HStack(alignment: .top, spacing: 20) {
          RoundedRectangle(cornerRadius: 22, style: .continuous)
            .fill(Theme.surfaceLow)
            .frame(width: 272)
            .frame(maxHeight: .infinity)

          VStack(alignment: .leading, spacing: 14) {
            RoundedRectangle(cornerRadius: 5, style: .continuous)
              .fill(Theme.surfaceLow)
              .frame(width: 92, height: 22)
            HStack(spacing: 16) {
              ForEach(0..<4, id: \.self) { _ in
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                  .fill(Theme.surfaceLow)
                  .aspectRatio(0.84, contentMode: .fit)
                  .frame(maxWidth: .infinity)
              }
            }
          }
          .frame(maxWidth: .infinity)
        }
        .fixedSize(horizontal: false, vertical: true)
      }
      .padding(.horizontal, 28)
      .padding(.top, 18)
      .frame(maxWidth: 1320, alignment: .leading)
      .frame(maxWidth: .infinity, alignment: .center)
    }
  }

  private func bentoError(_ message: String) -> some View {
    VStack(spacing: 14) {
      Text(message)
        .font(.callout)
        .foregroundStyle(Theme.secondaryText)
        .multilineTextAlignment(.center)
        .frame(maxWidth: 420)
      EnergyActionButton(title: "重新加载") {
        model.pluginManager.refresh(pluginID: plugin.id)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }

  private var bentoEmpty: some View {
    let primaryChannelAction = model.pluginManager.effectiveChannelActions(for: plugin).first
    return VStack(spacing: 16) {
      Text("还没有订阅内容")
        .font(.system(size: 16, weight: .semibold))
        .foregroundStyle(Theme.primaryText)

      if let action = primaryChannelAction {
        Button {
          model.runPluginAction(action, plugin: plugin)
        } label: {
          HStack(spacing: 6) {
            if let icon = action.icon, !icon.isEmpty {
              Image(systemName: icon)
                .font(.system(size: 12.5, weight: .semibold))
            }
            Text(action.title)
              .font(.system(size: 13.5, weight: .semibold))
          }
          .foregroundStyle(Theme.primaryActionInk)
          .padding(.horizontal, 20)
          .padding(.vertical, 9)
          .background(Capsule(style: .continuous).fill(Theme.primaryActionFill))
        }
        .buttonStyle(SnappyButtonStyle())
        .pointerCursor()
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }
}
