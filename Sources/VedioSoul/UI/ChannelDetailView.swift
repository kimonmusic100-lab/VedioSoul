import SwiftUI

struct ChannelDetailView: View {
  @Environment(PlayerModel.self) private var model
  let plugin: InstalledPlugin

  @State private var isSearchExpanded = false
  @State private var renderedPanel: ChannelSidePanel = .history
  @FocusState private var isSearchFocused: Bool

  var body: some View {
    let pluginID = plugin.id
    let brand = plugin.manifest.effectiveBrand
    let feed = model.pluginManager.feedState(for: pluginID)
    let filteredVideos = model.pluginManager.filteredVideos(for: pluginID)
    let searchQuery = model.pluginManager.searchQuery(for: pluginID)
    let isSearching = !searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    let runningActionKey = model.pluginManager.runningActionKey
    let layout = model.pluginManager.effectiveLayout(for: plugin)
    let sectionTitle = model.pluginManager.effectiveListSectionTitle(for: plugin)
    let activeFilterMode = model.pluginManager.selectedFilterMode(for: plugin)
    let isStageMode = activeFilterMode == "stage"
    let isListOnlyMode = activeFilterMode == "list"
    let isDrawerExpanded = isStageMode && model.pluginManager.isStageHistoryExpanded
    let isPanelOpen = model.pluginManager.activeChannelPanel != .none
    let currentPanel = isPanelOpen ? model.pluginManager.activeChannelPanel : renderedPanel
    let panelShape = RoundedRectangle(cornerRadius: 14, style: .continuous)
    let panelWidth: CGFloat = 340
    let activeFilter = model.pluginManager.selectedFilterID(for: pluginID)
    let activeFilterTitle = plugin.manifest.effectiveFilters.first { $0.id == activeFilter }?.title ?? sectionTitle
    let clearAction = model.pluginManager.effectiveClearAction(for: plugin)

    let stageControls: EmbeddedStageControls? = {
      guard isStageMode,
            model.hasMedia,
            let originID = model.playbackOriginPluginID,
            originID == pluginID,
            let originVideo = model.playbackOriginVideo else {
        return nil
      }
      let live = model.pluginManager.liveVideo(id: originVideo.id, pluginID: originID) ?? originVideo
      let primary = model.pluginManager.effectiveItemActions(for: live, plugin: plugin)
        .first { $0.destructive != true }
      let isRunning = primary.map { model.pluginManager.runningActionKey == "\(originID)::\(live.id)::\($0.id)" } ?? false
      return EmbeddedStageControls(
        plugin: plugin,
        video: live,
        primaryAction: primary,
        badge: live.badge,
        isActionRunning: isRunning
      )
    }()

    let showStageControlBar = isStageMode
      && model.hasMedia
      && model.controlsVisible
      && !model.isInFullscreenTransition
      && !isDrawerExpanded

    let showStageChrome = !model.hasMedia
      || model.controlsVisible
      || isDrawerExpanded
      || isPanelOpen
      || model.isPaused

    let topBarHeight: CGFloat = model.isFullscreen ? 58 : 76

    ZStack(alignment: .top) {
      if !plugin.manifest.usesEmbeddedPlayer {
        ChannelAmbientBackdrop()
      }

      if plugin.manifest.usesEmbeddedPlayer {
        ZStack {
          if isStageMode {
            if !model.hasMedia {
              PeacockSilkBackdrop()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .allowsHitTesting(false)
            }

            if model.hasMedia && !isDrawerExpanded {
              VStack {
                Spacer()
                ControlBar(embeddedStage: stageControls)
                  .padding(.horizontal, 20)
                  .padding(.bottom, 44)
                  .offset(y: showStageControlBar ? 0 : 12)
                  .opacity(showStageControlBar ? 1 : 0)
                  .allowsHitTesting(showStageControlBar)
                  .animation(.spring(response: 0.28, dampingFraction: 0.88), value: showStageControlBar)
              }
              .zIndex(5)
            }

            VStack {
              Spacer()
              VStack(spacing: 0) {
                Button {
                  withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
                    model.pluginManager.isStageHistoryExpanded.toggle()
                  }
                } label: {
                  Image(systemName: isDrawerExpanded ? "chevron.down" : "chevron.up")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Theme.secondaryText)
                    .frame(width: 48, height: 22)
                    .peacockGlass(Capsule(style: .continuous))
                    .overlay(
                      Capsule(style: .continuous)
                        .stroke(Theme.surfaceBorder, lineWidth: 1)
                    )
                    .contentShape(Capsule(style: .continuous))
                }
                .buttonStyle(SnappyButtonStyle())
                .pointerCursor()
                .help(isDrawerExpanded ? "收起\(sectionTitle)" : "展开\(sectionTitle)")
                .padding(.bottom, isDrawerExpanded ? 8 : 10)
                .opacity(isDrawerExpanded || showStageChrome ? 1 : 0)
                .allowsHitTesting(isDrawerExpanded || showStageChrome)
                .animation(.easeInOut(duration: 0.22), value: showStageChrome)
                .onHover { hovering in
                  model.setHoveringControls(hovering)
                }

                if isDrawerExpanded {
                  VStack(alignment: .leading, spacing: 12) {
                    let displayCount = isSearching ? filteredVideos.count : (feed.totalCount ?? filteredVideos.count)
                    sectionToolbar(
                      title: isSearching ? "筛选结果" : sectionTitle,
                      countText: "共 \(displayCount) 个视频",
                      pluginID: pluginID,
                      layout: layout,
                      clearAction: clearAction
                    )

                    if filteredVideos.isEmpty {
                      if isSearching {
                        emptySearchView(pluginID: pluginID)
                          .frame(maxWidth: .infinity, maxHeight: .infinity)
                      } else {
                        VStack(spacing: 10) {
                          Image(systemName: "clock")
                            .font(.system(size: 26, weight: .light))
                            .foregroundStyle(Theme.mutedIcon)
                          Text("暂无\(sectionTitle)")
                            .font(.callout)
                            .foregroundStyle(Theme.secondaryText)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                      }
                    } else {
                      ScrollView(.vertical, showsIndicators: true) {
                        videoCollectionView(
                          videos: filteredVideos,
                          layout: layout,
                          brand: brand,
                          pluginID: pluginID,
                          runningActionKey: runningActionKey
                        )
                        .padding(.bottom, 16)
                      }
                    }
                  }
                  .padding(.horizontal, 28)
                  .padding(.top, 16)
                  .frame(maxWidth: .infinity, maxHeight: .infinity)
                  .background(Theme.peacockDeep.opacity(0.95))
                  .overlay(alignment: .top) {
                    Rectangle()
                      .fill(Theme.surfaceBorder)
                      .frame(height: 1)
                  }
                  .transition(.move(edge: .bottom).combined(with: .opacity))
                }
              }
              .padding(.top, isDrawerExpanded ? topBarHeight : 0)
              .frame(maxWidth: .infinity, maxHeight: isDrawerExpanded ? .infinity : nil, alignment: .bottom)
            }
            .zIndex(6)
          } else {
            ChannelAmbientBackdrop()

            ScrollView(.vertical, showsIndicators: true) {
              VStack(alignment: .leading, spacing: 14) {
                let displayCount = isSearching ? filteredVideos.count : (feed.totalCount ?? filteredVideos.count)
                sectionToolbar(
                  title: isSearching ? "筛选结果" : activeFilterTitle,
                  countText: "共 \(displayCount) 个视频",
                  pluginID: pluginID,
                  layout: layout,
                  clearAction: nil
                )

                if feed.isLoading && feed.videos.isEmpty {
                  listOnlySkeletonView(layout: layout)
                } else if feed.videos.isEmpty, let error = feed.errorMessage {
                  errorStateView(message: error, pluginID: pluginID, brandName: brand.displayName)
                } else if feed.videos.isEmpty {
                  emptyFeedView(pluginID: pluginID, statusText: "暂无\(activeFilterTitle)视频")
                } else if filteredVideos.isEmpty {
                  emptySearchView(pluginID: pluginID)
                } else {
                  videoCollectionView(
                    videos: filteredVideos,
                    layout: layout,
                    brand: brand,
                    pluginID: pluginID,
                    runningActionKey: runningActionKey
                  )
                }
              }
              .padding(.horizontal, 32)
              .padding(.top, topBarHeight + 8)
              .padding(.bottom, 36)
            }
          }

          VStack(spacing: 0) {
            stageFloatingTopOverlay(pluginID: pluginID, brand: brand, feed: feed, isStageMode: isStageMode)
            Spacer()
          }
          .opacity(!isStageMode || showStageChrome ? 1 : 0)
          .allowsHitTesting(!isStageMode || showStageChrome)
          .animation(.easeInOut(duration: 0.22), value: showStageChrome)
          .zIndex(4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
      } else {
        VStack(spacing: 0) {
          topBar(pluginID: pluginID, brand: brand, feed: feed)

          if isListOnlyMode {
          ScrollView(.vertical, showsIndicators: true) {
            VStack(alignment: .leading, spacing: 14) {
              let displayCount = isSearching ? filteredVideos.count : (feed.totalCount ?? filteredVideos.count)
              sectionToolbar(
                title: isSearching ? "筛选结果" : activeFilterTitle,
                countText: "共 \(displayCount) 个视频",
                pluginID: pluginID,
                layout: layout,
                clearAction: nil
              )

              if feed.isLoading && feed.videos.isEmpty {
                listOnlySkeletonView(layout: layout)
              } else if feed.videos.isEmpty, let error = feed.errorMessage {
                errorStateView(message: error, pluginID: pluginID, brandName: brand.displayName)
              } else if feed.videos.isEmpty {
                emptyFeedView(pluginID: pluginID, statusText: "暂无\(activeFilterTitle)视频")
              } else if filteredVideos.isEmpty {
                emptySearchView(pluginID: pluginID)
              } else {
                videoCollectionView(
                  videos: filteredVideos,
                  layout: layout,
                  brand: brand,
                  pluginID: pluginID,
                  runningActionKey: runningActionKey
                )
              }
            }
            .padding(.horizontal, 32)
            .padding(.top, 20)
            .padding(.bottom, 36)
          }
        } else {
          ScrollView(.vertical, showsIndicators: true) {
            VStack(alignment: .leading, spacing: 26) {
              if feed.isLoading && feed.videos.isEmpty {
                skeletonView(layout: layout)
              } else if feed.videos.isEmpty, let error = feed.errorMessage {
                errorStateView(message: error, pluginID: pluginID, brandName: brand.displayName)
              } else if feed.videos.isEmpty {
                emptyFeedView(pluginID: pluginID, statusText: feed.statusText)
              } else if filteredVideos.isEmpty {
                VStack(alignment: .leading, spacing: 14) {
                  sectionToolbar(
                    title: "筛选结果",
                    countText: "共 0 个视频",
                    pluginID: pluginID,
                    layout: layout,
                    clearAction: nil
                  )
                  emptySearchView(pluginID: pluginID)
                }
              } else {
                if !isSearching, let hero = filteredVideos.first {
                  let heroActions = model.pluginManager.effectiveItemActions(for: hero, plugin: plugin)
                  HeroVideoBanner(
                    video: hero,
                    brand: brand,
                    isResolving: model.pluginManager.resolvingVideoID == hero.id,
                    historyItem: model.pluginManager.pluginHistoryItem(for: hero.id, pluginID: pluginID),
                    itemActions: heroActions,
                    runningActionKey: runningActionKey,
                    pluginID: pluginID,
                    onPlay: {
                      model.playPluginVideo(hero, from: plugin)
                    },
                    onAction: { action in
                      model.runPluginAction(action, plugin: plugin, video: hero)
                    }
                  )
                }

                let secondaryVideos = isSearching ? filteredVideos : Array(filteredVideos.dropFirst())
                if !secondaryVideos.isEmpty || isSearching {
                  let displayCount = isSearching ? secondaryVideos.count : (feed.totalCount ?? filteredVideos.count)
                  VStack(alignment: .leading, spacing: layout == .list ? 10 : 14) {
                    sectionToolbar(
                      title: isSearching ? "筛选结果" : sectionTitle,
                      countText: "共 \(displayCount) 个视频",
                      pluginID: pluginID,
                      layout: layout,
                      clearAction: clearAction
                    )

                    videoCollectionView(
                      videos: secondaryVideos,
                      layout: layout,
                      brand: brand,
                      pluginID: pluginID,
                      runningActionKey: runningActionKey
                    )
                  }
                } else {
                  HStack {
                    Spacer()
                    sectionControls(pluginID: pluginID, layout: layout, clearAction: clearAction)
                  }
                }

                if !isSearching && feed.hasNextPage {
                  paginationFooter(pluginID: pluginID, isLoadingMore: feed.isLoadingMore)
                }
              }
            }
            .padding(.horizontal, 32)
            .padding(.top, 22)
            .padding(.bottom, 36)
          }
        }
        }
      }

      if isPanelOpen {
        Color.black.opacity(0.001)
          .frame(maxWidth: .infinity, maxHeight: .infinity)
          .contentShape(Rectangle())
          .onTapGesture {
            model.pluginManager.closeChannelPanel()
          }
          .zIndex(9)
      }

      HStack(spacing: 0) {
        Spacer()
        Group {
          switch currentPanel {
          case .settings:
            PluginSettingsPanel(plugin: plugin, brand: brand, feed: feed)
          case .history, .none:
            PluginHistoryPanel(plugin: plugin, brand: brand)
          }
        }
        .frame(width: panelWidth)
        .frame(maxHeight: .infinity)
        .peacockGlass(panelShape)
        .clipShape(panelShape)
        .overlay(
          panelShape.stroke(Theme.surfaceBorder, lineWidth: 1)
        )
        .shadow(color: Color(hex: 0x0A1518).opacity(0.45), radius: 18, x: 0, y: 8)
        .padding(.top, model.isFullscreen ? 14 : 38)
        .padding(.bottom, 14)
        .padding(.trailing, 14)
        .offset(x: isPanelOpen ? 0 : panelWidth + 44)
        .scaleEffect(isPanelOpen ? 1.0 : 0.95, anchor: .trailing)
        .opacity(isPanelOpen ? 1 : 0)
        .allowsHitTesting(isPanelOpen)
      }
      .zIndex(10)
      .animation(.spring(response: 0.34, dampingFraction: 0.86), value: model.pluginManager.activeChannelPanel)

      if let pending = model.pluginManager.pendingActionConfirmation,
         pending.plugin.id == pluginID {
        PluginActionConfirmModal(pending: pending) { params in
          model.pluginManager.pendingActionConfirmation = nil
          model.runPluginAction(
            pending.action,
            plugin: pending.plugin,
            video: pending.video,
            params: params,
            skipConfirmation: true
          )
        } onCancel: {
          model.pluginManager.pendingActionConfirmation = nil
        }
        .zIndex(20)
        .transition(.opacity.combined(with: .scale(scale: 0.96)))
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .animation(.spring(response: 0.24, dampingFraction: 0.88), value: model.pluginManager.pendingActionConfirmation?.id)
    .onChange(of: model.pluginManager.activeChannelPanel) { _, newPanel in
      if newPanel != .none {
        renderedPanel = newPanel
      }
      model.updateControlsHoldState()
    }
    .onChange(of: model.pluginManager.isStageHistoryExpanded) { _, _ in
      model.updateControlsHoldState()
    }
    .onAppear {
      model.pluginManager.loadIfNeeded(pluginID: pluginID)
      if !searchQuery.isEmpty {
        isSearchExpanded = true
      }
    }
    .task(id: "\(pluginID)::\(feed.pollInterval ?? 0)") {
      guard let interval = feed.pollInterval, interval >= 0.5 else { return }
      let sleepNs = UInt64(max(interval, 1.0) * 1_000_000_000)
      while !Task.isCancelled {
        try? await Task.sleep(nanoseconds: sleepNs)
        guard !Task.isCancelled else { break }
        model.pluginManager.refreshQuietly(pluginID: pluginID)
      }
    }
  }

  @ViewBuilder
  private func videoCollectionView(
    videos: [PluginVideoItem],
    layout: PluginFeedLayout,
    brand: PluginBrand,
    pluginID: String,
    runningActionKey: String?
  ) -> some View {
    if layout == .list {
      LazyVStack(spacing: 0) {
        ForEach(Array(videos.enumerated()), id: \.element.id) { index, video in
          let itemActions = model.pluginManager.effectiveItemActions(for: video, plugin: plugin)
          PluginVideoListRow(
            video: video,
            brand: brand,
            isResolving: model.pluginManager.resolvingVideoID == video.id,
            historyItem: model.pluginManager.pluginHistoryItem(for: video.id, pluginID: pluginID),
            itemActions: itemActions,
            runningActionKey: runningActionKey,
            pluginID: pluginID,
            onPlay: {
              model.playPluginVideo(video, from: plugin)
            },
            onAction: { action in
              model.runPluginAction(action, plugin: plugin, video: video)
            }
          )
          if index < videos.count - 1 {
            Rectangle()
              .fill(Theme.surfaceBorder.opacity(0.45))
              .frame(height: 1)
              .padding(.horizontal, 12)
          }
        }
      }
    } else {
      LazyVGrid(
        columns: [GridItem(.adaptive(minimum: 225, maximum: 300), spacing: 18)],
        spacing: 22
      ) {
        ForEach(videos) { video in
          let itemActions = model.pluginManager.effectiveItemActions(for: video, plugin: plugin)
          PluginVideoCard(
            video: video,
            brand: brand,
            isResolving: model.pluginManager.resolvingVideoID == video.id,
            historyItem: model.pluginManager.pluginHistoryItem(for: video.id, pluginID: pluginID),
            itemActions: itemActions,
            runningActionKey: runningActionKey,
            pluginID: pluginID,
            onPlay: {
              model.playPluginVideo(video, from: plugin)
            },
            onAction: { action in
              model.runPluginAction(action, plugin: plugin, video: video)
            }
          )
        }
      }
    }
  }

  private func listOnlySkeletonView(layout: PluginFeedLayout) -> some View {
    Group {
      if layout == .list {
        VStack(spacing: 0) {
          ForEach(0..<6, id: \.self) { idx in
            HStack(spacing: 14) {
              RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(Theme.silk.opacity(0.09))
                .frame(width: 112, height: 63)
              VStack(alignment: .leading, spacing: 8) {
                RoundedRectangle(cornerRadius: 4)
                  .fill(Theme.silk.opacity(0.09))
                  .frame(maxWidth: 320)
                  .frame(height: 14)
                RoundedRectangle(cornerRadius: 4)
                  .fill(Theme.silk.opacity(0.06))
                  .frame(width: 180, height: 11)
              }
              Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            if idx < 5 {
              Rectangle()
                .fill(Theme.surfaceBorder.opacity(0.45))
                .frame(height: 1)
                .padding(.horizontal, 12)
            }
          }
        }
      } else {
        LazyVGrid(
          columns: [GridItem(.adaptive(minimum: 225, maximum: 300), spacing: 18)],
          spacing: 22
        ) {
          ForEach(0..<8, id: \.self) { _ in
            VStack(alignment: .leading, spacing: 8) {
              RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Theme.silk.opacity(0.09))
                .aspectRatio(16 / 9, contentMode: .fit)
              RoundedRectangle(cornerRadius: 4)
                .fill(Theme.silk.opacity(0.09))
                .frame(height: 14)
              RoundedRectangle(cornerRadius: 4)
                .fill(Theme.silk.opacity(0.06))
                .frame(width: 140, height: 11)
            }
          }
        }
      }
    }
  }

  private func sectionToolbar(
    title: String,
    countText: String,
    pluginID: String,
    layout: PluginFeedLayout,
    clearAction: PluginAction?
  ) -> some View {
    HStack(alignment: .center, spacing: 12) {
      HStack(alignment: .firstTextBaseline, spacing: 8) {
        Text(title)
          .font(.title3.weight(.semibold))
          .foregroundStyle(Theme.primaryText)
        Text(countText)
          .font(.caption)
          .foregroundStyle(Theme.mutedIcon)
      }

      Spacer(minLength: 12)

      sectionControls(pluginID: pluginID, layout: layout, clearAction: clearAction)
    }
  }

  private func sectionControls(
    pluginID: String,
    layout: PluginFeedLayout,
    clearAction: PluginAction?
  ) -> some View {
    let searchBinding = Binding<String>(
      get: { model.pluginManager.searchQuery(for: pluginID) },
      set: { model.pluginManager.setSearchQuery($0, for: pluginID) }
    )
    let folderAction = model.pluginManager.effectiveFolderAction(for: plugin)

    return HStack(spacing: 8) {
      if isSearchExpanded || !searchBinding.wrappedValue.isEmpty {
        HStack(spacing: 6) {
          Image(systemName: "magnifyingglass")
            .font(.system(size: 11))
            .foregroundStyle(Theme.mutedIcon)
          TextField("搜索标题或作者…", text: searchBinding)
            .textFieldStyle(.plain)
            .font(.caption)
            .foregroundStyle(Theme.primaryText)
            .focused($isSearchFocused)
          Button {
            searchBinding.wrappedValue = ""
            isSearchFocused = false
            withAnimation(.easeOut(duration: 0.16)) {
              isSearchExpanded = false
            }
          } label: {
            Image(systemName: "xmark.circle.fill")
              .font(.system(size: 11))
              .foregroundStyle(Theme.mutedIcon)
              .frame(width: 16, height: 16)
              .contentShape(Circle())
          }
          .buttonStyle(SnappyButtonStyle())
          .pointerCursor()
          .help("清空并收起")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .frame(width: 180, height: 28)
        .background(
          RoundedRectangle(cornerRadius: 7, style: .continuous)
            .fill(Theme.pillBg)
        )
        .overlay(
          RoundedRectangle(cornerRadius: 7, style: .continuous)
            .stroke(Theme.surfaceBorder, lineWidth: 1)
        )
        .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .trailing)))
      } else {
        HeaderIconButton(icon: "magnifyingglass", helpText: "搜索视频") {
          withAnimation(.easeOut(duration: 0.16)) {
            isSearchExpanded = true
          }
          DispatchQueue.main.async {
            isSearchFocused = true
          }
        }
      }

      HStack(spacing: 2) {
        LayoutSegmentButton(icon: "list.bullet", helpText: "列表视图", active: layout == .list) {
          model.pluginManager.setLayout(.list, for: pluginID)
        }
        LayoutSegmentButton(icon: "square.grid.2x2", helpText: "网格视图", active: layout == .grid) {
          model.pluginManager.setLayout(.grid, for: pluginID)
        }
      }
      .padding(2)
      .frame(height: 28)
      .background(
        RoundedRectangle(cornerRadius: 7, style: .continuous)
          .fill(Theme.pillBg)
      )
      .overlay(
        RoundedRectangle(cornerRadius: 7, style: .continuous)
          .stroke(Theme.surfaceBorder, lineWidth: 1)
      )

      if let folderAction {
        let actionKey = "\(pluginID)::channel::\(folderAction.id)"
        let isRunning = model.pluginManager.runningActionKey == actionKey
        HeaderIconButton(
          icon: folderAction.icon ?? "folder",
          helpText: folderAction.title,
          disabled: model.pluginManager.runningActionKey != nil && !isRunning
        ) {
          model.runPluginAction(folderAction, plugin: plugin)
        }
      }

      if let clearAction {
        let actionKey = "\(pluginID)::channel::\(clearAction.id)"
        let isRunning = model.pluginManager.runningActionKey == actionKey
        HeaderPillButton(
          icon: clearAction.icon ?? "trash",
          title: clearAction.title,
          isLoading: isRunning,
          disabled: model.pluginManager.runningActionKey != nil && !isRunning
        ) {
          model.runPluginAction(clearAction, plugin: plugin)
        }
      }
    }
  }

  private func stageFloatingTopOverlay(
    pluginID: String,
    brand: PluginBrand,
    feed: PluginManager.FeedState,
    isStageMode: Bool
  ) -> some View {
    let activeFilter = model.pluginManager.selectedFilterID(for: pluginID)
    let filters = plugin.manifest.effectiveFilters
    let channelActions = model.pluginManager.effectiveChannelActions(for: plugin)
    let primaryActions = Array(channelActions.prefix(2))
    let statusAction = model.pluginManager.effectiveStatusAction(for: plugin)
    let statusActionKey = statusAction.map { "\(pluginID)::channel::\($0.id)" }
    let isStatusRunning = statusActionKey != nil && model.pluginManager.runningActionKey == statusActionKey
    let refreshAction = isStageMode ? model.pluginManager.effectiveRefreshAction(for: plugin) : nil
    let refreshKey = refreshAction.map { "\(pluginID)::channel::\($0.id)" }
    let isRefreshRunning = refreshKey != nil && model.pluginManager.runningActionKey == refreshKey

    return ZStack(alignment: .top) {
      if isStageMode && model.hasMedia {
        LinearGradient(
          colors: [
            Color(hex: 0x102024).opacity(0.68),
            Color(hex: 0x102024).opacity(0.22),
            Color.clear
          ],
          startPoint: .top,
          endPoint: .bottom
        )
        .frame(height: model.isFullscreen ? 72 : 88)
        .allowsHitTesting(false)

        Text(model.title.isEmpty ? brand.displayName : model.title)
          .font(.system(size: 13, weight: .medium))
          .foregroundStyle(Theme.primaryText)
          .lineLimit(1)
          .truncationMode(.middle)
          .padding(.horizontal, model.isFullscreen ? 120 : 96)
          .frame(maxWidth: .infinity)
          .frame(height: model.isFullscreen ? 44 : 28)
          .allowsHitTesting(false)
      }

      HStack(alignment: .center, spacing: 10) {
        HStack(spacing: 8) {
          StageFloatingPillButton(icon: "chevron.left", title: "首页") {
            model.leaveChannelToHome()
          }

          if filters.count > 1 {
            HStack(spacing: 2) {
              ForEach(filters) { filter in
                StageFloatingSegmentPill(
                  title: filter.title,
                  selected: activeFilter == filter.id
                ) {
                  if filter.mode != "stage" && model.hasMedia && !model.isPaused {
                    model.mpv.setFlag("pause", true)
                  }
                  model.pluginManager.isStageHistoryExpanded = false
                  model.pluginManager.selectFilter(filter.id, for: pluginID)
                }
              }
            }
            .padding(3)
            .peacockGlass(Capsule(style: .continuous))
            .overlay(
              Capsule(style: .continuous)
                .stroke(Theme.surfaceBorder, lineWidth: 1)
            )
          }
        }
        .onHover { hovering in
          model.setHoveringControls(hovering)
        }

        Spacer(minLength: 12)

        HStack(spacing: 8) {
          ForEach(primaryActions) { action in
            let actionKey = "\(pluginID)::channel::\(action.id)"
            let isRunning = model.pluginManager.runningActionKey == actionKey
            StageFloatingPillButton(
              icon: action.icon,
              title: action.title,
              isLoading: isRunning,
              disabled: model.pluginManager.runningActionKey != nil && !isRunning
            ) {
              model.runPluginAction(action, plugin: plugin)
            }
          }

          if feed.statusActive != nil || statusAction != nil {
            let isActive = feed.statusActive ?? false
            StageStatusLightButton(
              isActive: isActive,
              isLoading: isStatusRunning,
              disabled: statusAction == nil || (model.pluginManager.runningActionKey != nil && !isStatusRunning),
              helpText: statusAction?.title ?? feed.statusText ?? (isActive ? "监听中" : "未开启监听")
            ) {
              if let statusAction {
                model.runPluginAction(statusAction, plugin: plugin)
              }
            }
          }

          HStack(spacing: 4) {
            StageUtilityIconButton(
              icon: "arrow.clockwise",
              helpText: refreshAction?.title ?? "刷新内容",
              isLoading: isRefreshRunning,
              disabled: isRefreshRunning || feed.isLoading || (refreshAction != nil && model.pluginManager.runningActionKey != nil)
            ) {
              if let refreshAction {
                model.runPluginAction(refreshAction, plugin: plugin)
              } else {
                model.pluginManager.refresh(pluginID: pluginID)
              }
            }

            StageUtilityIconButton(
              icon: "clock.arrow.circlepath",
              helpText: "播放历史",
              active: model.pluginManager.activeChannelPanel == .history
            ) {
              model.pluginManager.toggleChannelPanel(.history)
            }

            StageUtilityIconButton(
              icon: "gearshape",
              helpText: "\(brand.displayName)设置",
              active: model.pluginManager.activeChannelPanel == .settings
            ) {
              model.pluginManager.toggleChannelPanel(.settings)
            }
          }
          .padding(.horizontal, 7)
          .padding(.vertical, 4)
          .peacockGlass(Capsule(style: .continuous))
          .overlay(
            Capsule(style: .continuous)
              .stroke(Theme.surfaceBorder, lineWidth: 1)
          )
          .shadow(color: Color(hex: 0x0A1518).opacity(0.32), radius: 10, y: 3)
        }
        .onHover { hovering in
          model.setHoveringControls(hovering)
        }
      }
      .padding(.horizontal, 18)
      .padding(.top, model.isFullscreen ? 14 : 36)
    }
  }

  private func topBar(
    pluginID: String,
    brand: PluginBrand,
    feed: PluginManager.FeedState
  ) -> some View {
    let activeFilter = model.pluginManager.selectedFilterID(for: pluginID)
    let filters = plugin.manifest.effectiveFilters
    let channelActions = model.pluginManager.effectiveChannelActions(for: plugin)
    let primaryActions = Array(channelActions.prefix(2))
    let overflowActions = Array(channelActions.dropFirst(2))

    return VStack(spacing: 0) {
      HStack(spacing: 12) {
        HeaderPillButton(icon: "chevron.left", title: "首页") {
          model.leaveChannelToHome()
        }

        Text(brand.wordmark)
          .font(.system(size: 13, weight: .black, design: .rounded))
          .foregroundStyle(.white)
          .padding(.horizontal, 8)
          .padding(.vertical, 3)
          .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
              .fill(Color(hex: brand.primaryHex))
          )

        if let status = feed.statusText?.trimmingCharacters(in: .whitespacesAndNewlines),
           !status.isEmpty {
          HStack(spacing: 5) {
            Circle()
              .fill(Theme.silk.opacity(0.75))
              .frame(width: 5, height: 5)
            Text(status)
              .font(.caption2)
              .foregroundStyle(Theme.secondaryText)
              .lineLimit(1)
          }
          .padding(.horizontal, 8)
          .padding(.vertical, 4)
          .background(Capsule(style: .continuous).fill(Theme.pillBg))
          .overlay(Capsule(style: .continuous).stroke(Theme.surfaceBorder, lineWidth: 1))
        }

        Spacer(minLength: 12)

        ForEach(primaryActions) { action in
          let actionKey = "\(pluginID)::channel::\(action.id)"
          let isRunning = model.pluginManager.runningActionKey == actionKey
          HeaderPillButton(
            icon: action.icon,
            title: action.title,
            isLoading: isRunning,
            disabled: model.pluginManager.runningActionKey != nil && !isRunning
          ) {
            model.runPluginAction(action, plugin: plugin)
          }
        }

        if !overflowActions.isEmpty {
          Menu {
            ForEach(overflowActions) { action in
              Button(role: action.destructive == true ? .destructive : nil) {
                model.runPluginAction(action, plugin: plugin)
              } label: {
                if let icon = action.icon, !icon.isEmpty {
                  Label(action.title, systemImage: icon)
                } else {
                  Text(action.title)
                }
              }
            }
          } label: {
            Image(systemName: "ellipsis")
              .font(.system(size: 13))
              .foregroundStyle(Theme.secondaryText)
              .frame(width: 28, height: 28)
              .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                  .fill(Theme.pillBg)
              )
              .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                  .stroke(Theme.surfaceBorder, lineWidth: 1)
              )
          }
          .menuStyle(.borderlessButton)
          .menuIndicator(.hidden)
          .frame(width: 28, height: 28)
          .disabled(model.pluginManager.runningActionKey != nil)
          .help("更多操作")
        }

        let refreshAction = model.pluginManager.selectedFilterMode(for: plugin) == "stage"
          ? model.pluginManager.effectiveRefreshAction(for: plugin)
          : nil
        let refreshKey = refreshAction.map { "\(pluginID)::channel::\($0.id)" }
        let isRefreshRunning = refreshKey != nil && model.pluginManager.runningActionKey == refreshKey
        HeaderIconButton(
          icon: "arrow.clockwise",
          helpText: refreshAction?.title ?? "刷新内容",
          disabled: isRefreshRunning || feed.isLoading || (refreshAction != nil && model.pluginManager.runningActionKey != nil)
        ) {
          if let refreshAction {
            model.runPluginAction(refreshAction, plugin: plugin)
          } else {
            model.pluginManager.refresh(pluginID: pluginID)
          }
        }

        HeaderIconButton(
          icon: "clock.arrow.circlepath",
          helpText: "播放历史",
          active: model.pluginManager.activeChannelPanel == .history
        ) {
          model.pluginManager.toggleChannelPanel(.history)
        }

        HeaderIconButton(
          icon: "gearshape",
          helpText: "\(brand.displayName)设置",
          active: model.pluginManager.activeChannelPanel == .settings
        ) {
          model.pluginManager.toggleChannelPanel(.settings)
        }
      }
      .padding(.horizontal, 20)
      .frame(height: 44)
      .padding(.top, model.isFullscreen ? 6 : 30)
      .contentShape(Rectangle())
      .onTapGesture(count: 2) {
        model.handleVideoDoubleClick()
      }

      if filters.count > 1 {
        ScrollView(.horizontal, showsIndicators: false) {
          HStack(spacing: 8) {
            ForEach(filters) { filter in
              CategoryTabPill(
                title: filter.title,
                selected: activeFilter == filter.id
              ) {
                if filter.mode != "stage" && model.hasMedia && !model.isPaused {
                  model.mpv.setFlag("pause", true)
                }
                model.pluginManager.isStageHistoryExpanded = false
                model.pluginManager.selectFilter(filter.id, for: pluginID)
              }
            }
          }
          .padding(.horizontal, 20)
          .padding(.vertical, 7)
        }
        .frame(height: 38)
      }
    }
    .peacockGlass(Rectangle())
    .overlay(alignment: .bottom) {
      Rectangle()
        .fill(Theme.surfaceBorder)
        .frame(height: 1)
    }
  }

  private func skeletonView(layout: PluginFeedLayout) -> some View {
    VStack(alignment: .leading, spacing: 26) {
      RoundedRectangle(cornerRadius: 16, style: .continuous)
        .fill(Theme.silk.opacity(0.09))
        .frame(height: 276)
        .overlay(ProgressView().controlSize(.regular).colorScheme(.dark))

      if layout == .list {
        VStack(spacing: 0) {
          ForEach(0..<5, id: \.self) { idx in
            HStack(spacing: 14) {
              RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(Theme.silk.opacity(0.09))
                .frame(width: 112, height: 63)
              VStack(alignment: .leading, spacing: 8) {
                RoundedRectangle(cornerRadius: 4)
                  .fill(Theme.silk.opacity(0.09))
                  .frame(maxWidth: 320)
                  .frame(height: 14)
                RoundedRectangle(cornerRadius: 4)
                  .fill(Theme.silk.opacity(0.06))
                  .frame(width: 180, height: 11)
              }
              Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            if idx < 4 {
              Rectangle()
                .fill(Theme.surfaceBorder.opacity(0.45))
                .frame(height: 1)
                .padding(.horizontal, 12)
            }
          }
        }
      } else {
        LazyVGrid(
          columns: [GridItem(.adaptive(minimum: 225, maximum: 300), spacing: 18)],
          spacing: 22
        ) {
          ForEach(0..<8, id: \.self) { _ in
            VStack(alignment: .leading, spacing: 8) {
              RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Theme.silk.opacity(0.09))
                .aspectRatio(16 / 9, contentMode: .fit)
              RoundedRectangle(cornerRadius: 4)
                .fill(Theme.silk.opacity(0.09))
                .frame(height: 14)
              RoundedRectangle(cornerRadius: 4)
                .fill(Theme.silk.opacity(0.06))
                .frame(width: 140, height: 11)
            }
          }
        }
      }
    }
  }

  private func errorStateView(message: String, pluginID: String, brandName: String) -> some View {
    VStack(spacing: 14) {
      Image(systemName: "puzzlepiece.extension")
        .font(.system(size: 30, weight: .light))
        .foregroundStyle(Theme.secondaryText)
      Text("未能加载 \(brandName) 内容")
        .font(.headline)
        .foregroundStyle(Theme.primaryText)
      Text(message)
        .font(.caption)
        .foregroundStyle(Theme.secondaryText)
        .multilineTextAlignment(.center)
        .frame(maxWidth: 420)
      MonochromeActionButton(title: "重新加载") {
        model.pluginManager.refresh(pluginID: pluginID)
      }
    }
    .frame(maxWidth: .infinity)
    .padding(.vertical, 64)
    .background(
      RoundedRectangle(cornerRadius: 14, style: .continuous)
        .fill(Theme.peacockSurface.opacity(0.65))
    )
    .overlay(
      RoundedRectangle(cornerRadius: 14, style: .continuous)
        .stroke(Theme.surfaceBorder, lineWidth: 1)
    )
  }

  private func emptyFeedView(pluginID: String, statusText: String?) -> some View {
    VStack(spacing: 12) {
      Image(systemName: "tray")
        .font(.system(size: 26, weight: .light))
        .foregroundStyle(Theme.mutedIcon)
      Text(statusText?.isEmpty == false ? statusText! : "暂无视频内容")
        .font(.callout)
        .foregroundStyle(Theme.secondaryText)
      MonochromeActionButton(title: "刷新") {
        model.pluginManager.refresh(pluginID: pluginID)
      }
    }
    .frame(maxWidth: .infinity)
    .padding(.vertical, 72)
  }

  private func emptySearchView(pluginID: String) -> some View {
    VStack(spacing: 12) {
      Image(systemName: "magnifyingglass")
        .font(.system(size: 26, weight: .light))
        .foregroundStyle(Theme.mutedIcon)
      Text("当前列表中没有匹配的视频")
        .font(.callout)
        .foregroundStyle(Theme.secondaryText)
      MonochromeActionButton(title: "清除筛选") {
        model.pluginManager.setSearchQuery("", for: pluginID)
      }
    }
    .frame(maxWidth: .infinity)
    .padding(.vertical, 56)
  }

  private func paginationFooter(pluginID: String, isLoadingMore: Bool) -> some View {
    HStack {
      Spacer()
      if isLoadingMore {
        HStack(spacing: 8) {
          ProgressView().controlSize(.small).colorScheme(.dark)
          Text("正在加载更多…")
            .font(.caption)
            .foregroundStyle(Theme.secondaryText)
        }
        .padding(.vertical, 8)
      } else {
        MonochromeActionButton(title: "加载更多") {
          model.pluginManager.loadMore(pluginID: pluginID)
        }
      }
      Spacer()
    }
    .padding(.top, 4)
    .onAppear {
      model.pluginManager.loadMore(pluginID: pluginID)
    }
  }
}

private struct HeroVideoBanner: View {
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
    let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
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
              Color(hex: 0x102125).opacity(0.92),
              Color(hex: 0x102125).opacity(0.64),
              Color(hex: 0x102125).opacity(0.18)
            ],
            startPoint: .leading,
            endPoint: .trailing
          )

          LinearGradient(
            colors: [
              Color(hex: 0x102125).opacity(0.86),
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
              .foregroundStyle(Theme.primaryText)
          }
          .padding(.horizontal, 8)
          .padding(.vertical, 3)
          .background(Color(hex: 0x122327).opacity(0.70), in: Capsule())

          if let badge = video.badge, !badge.isEmpty {
            Text(badge)
              .font(.caption2.weight(.medium))
              .foregroundStyle(Theme.silkBright)
              .padding(.horizontal, 8)
              .padding(.vertical, 3)
              .background(Color(hex: 0x122327).opacity(0.78), in: Capsule())
              .overlay(Capsule().stroke(Theme.silk.opacity(0.28), lineWidth: 1))
          }

          if let context = video.context {
            Text(context)
              .font(.caption2)
              .foregroundStyle(Theme.secondaryText)
              .padding(.horizontal, 8)
              .padding(.vertical, 3)
              .background(Theme.silk.opacity(0.14), in: Capsule())
          }
        }
        .allowsHitTesting(false)

        Text(video.title)
          .font(.title2.weight(.bold))
          .foregroundStyle(Theme.silkBright)
          .lineLimit(2)
          .frame(maxWidth: 620, alignment: .leading)
          .allowsHitTesting(false)

        HStack(spacing: 8) {
          Text(video.resolvedPresenter)
            .font(.callout.weight(.medium))
            .foregroundStyle(Theme.primaryText)
          if let dur = video.duration, dur > 0 {
            Text("·")
            Text(TimeFormat.string(from: dur)).monospacedDigit()
          }
        }
        .font(.caption)
        .foregroundStyle(Theme.secondaryText)
        .allowsHitTesting(false)

        if let summary = video.summary {
          Text(summary)
            .font(.caption)
            .foregroundStyle(Theme.silkBright.opacity(0.80))
            .lineLimit(2)
            .frame(maxWidth: 580, alignment: .leading)
            .allowsHitTesting(false)
        }

        HStack(spacing: 10) {
          Button(action: onPlay) {
            HStack(spacing: 7) {
              if isResolving {
                ProgressView().controlSize(.small)
              } else {
                Image(systemName: "play.fill").font(.system(size: 11))
              }
              Text(playButtonTitle)
                .font(.callout.weight(.semibold))
            }
            .foregroundStyle(Theme.inkOnSilk)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(Theme.silk, in: Capsule())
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
              .foregroundStyle(Theme.primaryText)
              .padding(.horizontal, 14)
              .padding(.vertical, 8)
              .peacockGlass(Capsule(style: .continuous))
              .overlay(Capsule(style: .continuous).stroke(Theme.surfaceBorder, lineWidth: 1))
              .contentShape(Capsule(style: .continuous))
            }
            .buttonStyle(SnappyButtonStyle())
            .disabled(runningActionKey != nil && !isActionRunning)
            .pointerCursor(runningActionKey == nil || isActionRunning)
          }

          ForEach((video.topics ?? []).prefix(3), id: \.self) { topic in
            Text(topic)
              .font(.caption2)
              .foregroundStyle(Theme.secondaryText)
              .padding(.horizontal, 9)
              .padding(.vertical, 4)
              .background(Theme.silk.opacity(0.14), in: Capsule())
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
      shape.stroke(isHovered ? Theme.silk.opacity(0.45) : Theme.surfaceBorder, lineWidth: 1)
    )
    .shadow(color: Color(hex: 0x0A1518).opacity(0.42), radius: 16, y: 6)
    .onHover { isHovered = $0 }
    .contextMenu {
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

  private var playButtonTitle: String {
    if isResolving { return "正在解析…" }
    if let historyItem, historyItem.lastPosition > 5, !historyItem.isFinished {
      return "继续观看 (\(TimeFormat.string(from: historyItem.lastPosition)))"
    }
    return "立即观看"
  }
}

private struct PluginVideoCard: View {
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
    let thumbShape = RoundedRectangle(cornerRadius: 10, style: .continuous)

    VStack(alignment: .leading, spacing: 9) {
      ZStack(alignment: .topTrailing) {
        Button(action: onPlay) {
          ZStack {
            PluginImageView(url: video.parsedThumbnailURL)
              .aspectRatio(16 / 9, contentMode: .fill)

            if isHovered || isResolving {
              Color(hex: 0x102125).opacity(0.36)
              ZStack {
                Circle()
                  .fill(Color.clear)
                  .frame(width: 42, height: 42)
                  .peacockGlass(Circle())
                  .overlay(Circle().stroke(Theme.silk.opacity(0.35), lineWidth: 1))
                if isResolving {
                  ProgressView().controlSize(.small).colorScheme(.dark)
                } else {
                  Image(systemName: "play.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.silkBright)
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
                    .foregroundStyle(Theme.silkBright)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(
                      Color(hex: 0x122327).opacity(0.82),
                      in: RoundedRectangle(cornerRadius: 4, style: .continuous)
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
                    .foregroundStyle(Theme.silkBright)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(
                      Color(hex: 0x122327).opacity(0.82),
                      in: RoundedRectangle(cornerRadius: 4, style: .continuous)
                    )
                    .padding(8)
                }
              }
            }

            if let progress = historyItem?.progress, progress > 0.02 {
              VStack {
                Spacer()
                GeometryReader { geo in
                  ZStack(alignment: .leading) {
                    Rectangle().fill(Color(hex: 0x122327).opacity(0.65))
                    Rectangle()
                      .fill(historyItem?.isFinished == true ? Color(hex: brand.primaryHex) : Theme.silk)
                      .frame(width: geo.size.width * min(max(progress, 0), 1))
                  }
                }
                .frame(height: 3)
              }
            }
          }
          .aspectRatio(16 / 9, contentMode: .fit)
          .clipShape(thumbShape)
          .contentShape(thumbShape)
        }
        .buttonStyle(.plain)
        .pointerCursor()

        if isHovered, let action = primaryItemAction {
          let actionKey = "\(pluginID)::\(video.id)::\(action.id)"
          let isActionRunning = runningActionKey == actionKey
          Button {
            onAction(action)
          } label: {
            Group {
              if isActionRunning {
                ProgressView().controlSize(.mini).colorScheme(.dark)
              } else {
                Image(systemName: action.icon ?? "ellipsis")
                  .font(.system(size: 12, weight: .semibold))
                  .foregroundStyle(Theme.silkBright)
              }
            }
            .frame(width: 28, height: 28)
            .peacockGlass(Circle())
            .overlay(Circle().stroke(Theme.silk.opacity(0.32), lineWidth: 1))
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
      .aspectRatio(16 / 9, contentMode: .fit)
      .overlay(
        thumbShape.stroke(isHovered ? Theme.silk.opacity(0.48) : Theme.surfaceBorder, lineWidth: 1)
          .allowsHitTesting(false)
      )
      .scaleEffect(isHovered ? 1.02 : 1.0)
      .animation(.spring(response: 0.22, dampingFraction: 0.85), value: isHovered)

      Button(action: onPlay) {
        VStack(alignment: .leading, spacing: 4) {
          Text(video.title)
            .font(.callout.weight(.medium))
            .foregroundStyle(Theme.primaryText)
            .lineLimit(2)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)

          Text(video.resolvedPresenter)
            .font(.caption)
            .foregroundStyle(Theme.secondaryText)
            .lineLimit(1)
        }
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .pointerCursor()
    }
    .onHover { isHovered = $0 }
    .contextMenu {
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

private struct PluginVideoListRow: View {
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
    if let context = video.context?.trimmingCharacters(in: .whitespacesAndNewlines), !context.isEmpty {
      parts.append(context)
    }
    return parts
  }

  var body: some View {
    let thumbShape = RoundedRectangle(cornerRadius: 7, style: .continuous)
    let rowShape = RoundedRectangle(cornerRadius: 10, style: .continuous)

    HStack(spacing: 14) {
      Button(action: onPlay) {
        HStack(spacing: 14) {
          ZStack {
            PluginImageView(url: video.parsedThumbnailURL)
              .aspectRatio(16 / 9, contentMode: .fill)
              .frame(width: 112, height: 63)

            if isHovered || isResolving {
              Color(hex: 0x102125).opacity(0.38)
              ZStack {
                Circle()
                  .fill(Color.clear)
                  .frame(width: 26, height: 26)
                  .peacockGlass(Circle())
                  .overlay(Circle().stroke(Theme.silk.opacity(0.35), lineWidth: 1))
                if isResolving {
                  ProgressView().controlSize(.mini).colorScheme(.dark)
                } else {
                  Image(systemName: "play.fill")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Theme.silkBright)
                    .offset(x: 0.5)
                }
              }
              .transition(.opacity)
            }

            if let progress = historyItem?.progress, progress > 0.02 {
              VStack {
                Spacer()
                GeometryReader { geo in
                  ZStack(alignment: .leading) {
                    Rectangle().fill(Color(hex: 0x122327).opacity(0.65))
                    Rectangle()
                      .fill(historyItem?.isFinished == true ? Color(hex: brand.primaryHex) : Theme.silk)
                      .frame(width: geo.size.width * min(max(progress, 0), 1))
                  }
                }
                .frame(height: 2.5)
              }
            }
          }
          .frame(width: 112, height: 63)
          .clipShape(thumbShape)
          .overlay(
            thumbShape.stroke(isHovered ? Theme.silk.opacity(0.45) : Theme.surfaceBorder.opacity(0.8), lineWidth: 1)
          )

          VStack(alignment: .leading, spacing: 5) {
            Text(video.title)
              .font(.callout.weight(.medium))
              .foregroundStyle(isHovered ? Theme.silkBright : Theme.primaryText)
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
            .foregroundStyle(Theme.silkBright)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule(style: .continuous).fill(Theme.activeBadgeBg))
            .overlay(Capsule(style: .continuous).stroke(Theme.surfaceBorder.opacity(0.7), lineWidth: 1))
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
          ListRowActionButton(
            icon: action.icon ?? "ellipsis",
            helpText: action.title,
            isLoading: isRunning,
            disabled: isDisabled,
            tint: isCompleted ? Theme.silkBright : nil,
            restingOpacity: isCompleted ? (isHovered || isRunning ? 1.0 : 0.88) : (isHovered || isRunning ? 1.0 : 0.6)
          ) {
            onAction(action)
          }
        }

        if let action = destructiveAction {
          let actionKey = "\(pluginID)::\(video.id)::\(action.id)"
          let isRunning = runningActionKey == actionKey
          let isDisabled = runningActionKey != nil && !isRunning
          ListRowActionButton(
            icon: action.icon ?? "trash",
            helpText: action.title,
            isLoading: isRunning,
            disabled: isDisabled,
            restingOpacity: isHovered || isRunning ? 0.95 : 0.48
          ) {
            onAction(action)
          }
        }
      }
    }
    .padding(.horizontal, 12)
    .padding(.vertical, 10)
    .background(rowShape.fill(isHovered ? Theme.pillBg : Color.clear))
    .animation(.easeOut(duration: 0.12), value: isHovered)
    .onHover { isHovered = $0 }
    .contextMenu {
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

private struct ListRowActionButton: View {
  let icon: String
  let helpText: String
  var isLoading: Bool = false
  var disabled: Bool = false
  var tint: Color? = nil
  var restingOpacity: Double = 1.0
  let action: () -> Void

  @State private var isHovered = false

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
    Button(action: action) {
      Group {
        if isLoading {
          ProgressView().controlSize(.mini).colorScheme(.dark)
        } else {
          Image(systemName: icon)
            .font(.system(size: 12.5))
            .foregroundStyle(isHovered ? Theme.silkBright : (tint ?? Theme.secondaryText))
        }
      }
      .frame(width: 28, height: 28)
      .background(shape.fill(isHovered && !disabled ? Theme.pillHoverBg : Color.clear))
      .contentShape(shape)
      .animation(.easeOut(duration: 0.12), value: isHovered)
    }
    .buttonStyle(SnappyButtonStyle())
    .disabled(disabled || isLoading)
    .opacity(disabled && !isLoading ? 0.35 : restingOpacity)
    .pointerCursor(!disabled && !isLoading)
    .help(helpText)
    .onHover { isHovered = $0 }
  }
}

private struct LayoutSegmentButton: View {
  let icon: String
  let helpText: String
  let active: Bool
  let action: () -> Void

  @State private var isHovered = false

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: 5, style: .continuous)
    Button(action: action) {
      Image(systemName: icon)
        .font(.system(size: 11.5, weight: active ? .semibold : .regular))
        .foregroundStyle(active ? Theme.accent : (isHovered ? Theme.primaryText : Theme.mutedIcon))
        .frame(width: 26, height: 22)
        .background(
          shape.fill(active ? Theme.activeBadgeBg : (isHovered ? Theme.pillHoverBg.opacity(0.6) : Color.clear))
        )
        .contentShape(shape)
        .animation(.easeOut(duration: 0.12), value: active)
    }
    .buttonStyle(SnappyButtonStyle())
    .pointerCursor()
    .help(helpText)
    .onHover { isHovered = $0 }
  }
}

private struct PluginHistoryPanel: View {
  @Environment(PlayerModel.self) private var model
  let plugin: InstalledPlugin
  let brand: PluginBrand

  var body: some View {
    let items = model.pluginManager.pluginHistory(for: plugin.id)

    VStack(spacing: 0) {
      HStack {
        Text("\(brand.displayName)播放历史")
          .font(.headline)
          .foregroundStyle(Theme.primaryText)
        Spacer()
        if !items.isEmpty {
          Button {
            model.pluginManager.clearPluginHistory(for: plugin.id)
          } label: {
            Text("清空")
              .font(.caption)
              .foregroundStyle(Theme.secondaryText)
              .padding(.horizontal, 8)
              .padding(.vertical, 3)
              .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Theme.pillBg))
              .contentShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
          }
          .buttonStyle(SnappyButtonStyle())
          .pointerCursor()
        }
        Button {
          model.pluginManager.closeChannelPanel()
        } label: {
          Image(systemName: "xmark")
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(Theme.secondaryText)
            .frame(width: 24, height: 24)
            .background(Circle().fill(Theme.pillBg))
            .contentShape(Circle())
        }
        .buttonStyle(SnappyButtonStyle())
        .pointerCursor()
        .help("关闭 (Esc)")
      }
      .padding(.horizontal, 14)
      .padding(.vertical, 12)

      Divider()

      if items.isEmpty {
        VStack(spacing: 10) {
          Image(systemName: "clock.arrow.circlepath")
            .font(.system(size: 26, weight: .light))
            .foregroundStyle(Theme.mutedIcon)
          Text("暂无播放记录")
            .font(.callout)
            .foregroundStyle(Theme.secondaryText)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
      } else {
        ScrollView {
          LazyVStack(spacing: 6) {
            ForEach(items) { item in
              PluginHistoryRowView(item: item) {
                model.playPluginHistoryItem(item, from: plugin)
              } onRemove: {
                model.pluginManager.removePluginHistoryItem(videoID: item.videoID, pluginID: plugin.id)
              }
            }
          }
          .padding(10)
        }
      }
    }
  }
}

private struct PluginHistoryRowView: View {
  let item: PluginHistoryItem
  let onPlay: () -> Void
  let onRemove: () -> Void

  @State private var isHovered = false

  var body: some View {
    let rowShape = RoundedRectangle(cornerRadius: 9, style: .continuous)
    let thumbShape = RoundedRectangle(cornerRadius: 5, style: .continuous)

    HStack(spacing: 10) {
      Button(action: onPlay) {
        HStack(spacing: 10) {
          PluginImageView(url: item.parsedThumbnailURL)
            .aspectRatio(16 / 9, contentMode: .fill)
            .frame(width: 68, height: 38)
            .clipShape(thumbShape)
            .overlay(thumbShape.stroke(Theme.surfaceBorder.opacity(0.6), lineWidth: 1))

          VStack(alignment: .leading, spacing: 3) {
            Text(item.title)
              .font(.caption.weight(.medium))
              .foregroundStyle(Theme.primaryText)
              .lineLimit(1)

            Text(subtitleText)
              .font(.caption2.monospacedDigit())
              .foregroundStyle(Theme.secondaryText)
              .lineLimit(1)

            if item.progress > 0.01 && !item.isFinished {
              GeometryReader { geo in
                ZStack(alignment: .leading) {
                  Capsule().fill(Theme.sliderTrack)
                  Capsule()
                    .fill(Theme.sliderFill)
                    .frame(width: max(4, geo.size.width * item.progress))
                }
              }
              .frame(height: 2)
            }
          }
          .frame(maxWidth: .infinity, alignment: .leading)
        }
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .pointerCursor()

      if isHovered {
        Button(action: onRemove) {
          Image(systemName: "xmark")
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(Theme.secondaryText)
            .frame(width: 22, height: 22)
            .background(Circle().fill(Theme.pillHoverBg))
            .contentShape(Circle())
        }
        .buttonStyle(SnappyButtonStyle())
        .pointerCursor()
        .help("移除此记录")
      }
    }
    .padding(8)
    .background(rowShape.fill(isHovered ? Theme.pillHoverBg : Theme.pillBg))
    .onHover { isHovered = $0 }
  }

  private var subtitleText: String {
    if item.isFinished { return "已看完" }
    if item.duration > 0 {
      return "\(TimeFormat.string(from: item.lastPosition)) / \(TimeFormat.string(from: item.duration))"
    }
    return "上次至 \(TimeFormat.string(from: item.lastPosition))"
  }
}

private struct PluginSettingsPanel: View {
  @Environment(PlayerModel.self) private var model
  let plugin: InstalledPlugin
  let brand: PluginBrand
  let feed: PluginManager.FeedState

  var body: some View {
    VStack(spacing: 0) {
      HStack {
        Text("\(brand.displayName)设置")
          .font(.headline)
          .foregroundStyle(Theme.primaryText)
        Spacer()
        Button {
          model.pluginManager.closeChannelPanel()
        } label: {
          Image(systemName: "xmark")
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(Theme.secondaryText)
            .frame(width: 24, height: 24)
            .background(Circle().fill(Theme.pillBg))
            .contentShape(Circle())
        }
        .buttonStyle(SnappyButtonStyle())
        .pointerCursor()
        .help("关闭 (Esc)")
      }
      .padding(.horizontal, 14)
      .padding(.vertical, 12)

      Divider()

      ScrollView {
        VStack(alignment: .leading, spacing: 14) {
          if feed.settings.isEmpty && feed.settingsActions.isEmpty {
            Text("当前插件暂无可配置项")
              .font(.callout)
              .foregroundStyle(Theme.secondaryText)
              .frame(maxWidth: .infinity, alignment: .center)
              .padding(.vertical, 36)
          } else {
            ForEach(feed.settings) { field in
              settingFieldView(field)
            }

            if !feed.settingsActions.isEmpty {
              Divider().opacity(0.6)
              VStack(spacing: 6) {
                ForEach(feed.settingsActions) { action in
                  let actionKey = "\(plugin.id)::channel::\(action.id)"
                  let isRunning = model.pluginManager.runningActionKey == actionKey
                  let isDisabled = model.pluginManager.runningActionKey != nil && !isRunning
                  PluginSettingsActionRow(
                    action: action,
                    isRunning: isRunning,
                    disabled: isDisabled
                  ) {
                    model.runPluginAction(action, plugin: plugin)
                  }
                }
              }
            }
          }
        }
        .padding(14)
      }
    }
  }

  @ViewBuilder
  private func settingFieldView(_ field: PluginSettingField) -> some View {
    switch field.kind {
    case "toggle":
      let current = field.boolValue ?? false
      HStack {
        Text(field.title)
          .font(.callout)
          .foregroundStyle(Theme.primaryText)
        Spacer()
        HStack(spacing: 4) {
          MonochromeChoicePill(title: "关", selected: !current) {
            if let actionID = field.actionID, current {
              model.runPluginActionID(actionID, plugin: plugin, params: ["value": false], icon: "switch.2")
            }
          }
          MonochromeChoicePill(title: "开", selected: current) {
            if let actionID = field.actionID, !current {
              model.runPluginActionID(actionID, plugin: plugin, params: ["value": true], icon: "switch.2")
            }
          }
        }
      }
    case "path":
      VStack(alignment: .leading, spacing: 6) {
        Text(field.title)
          .font(.callout)
          .foregroundStyle(Theme.primaryText)
        Text(field.stringValue ?? "")
          .font(.caption2)
          .foregroundStyle(Theme.secondaryText)
          .lineLimit(2)
          .truncationMode(.middle)
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(.horizontal, 9)
          .padding(.vertical, 6)
          .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Theme.pillBg))
        HStack(spacing: 8) {
          if let actionID = field.actionID {
            MonochromeActionButton(title: field.buttonTitle ?? "打开") {
              model.runPluginActionID(actionID, plugin: plugin, icon: "folder")
            }
          }
          if let secondaryID = field.secondaryActionID {
            MonochromeActionButton(title: field.secondaryButtonTitle ?? "更改") {
              model.pickDirectoryAndRunPluginAction(actionID: secondaryID, plugin: plugin)
            }
          }
          Spacer()
        }
      }
    default:
      HStack {
        Text(field.title)
          .font(.callout)
          .foregroundStyle(Theme.secondaryText)
        Spacer()
        Text(field.stringValue ?? "")
          .font(.caption.monospacedDigit())
          .foregroundStyle(Theme.primaryText)
      }
    }
  }
}

private struct PluginSettingsActionRow: View {
  let action: PluginAction
  let isRunning: Bool
  let disabled: Bool
  let onTrigger: () -> Void

  @State private var isHovered = false

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
    Button(action: onTrigger) {
      HStack(spacing: 8) {
        if isRunning {
          ProgressView().controlSize(.mini).colorScheme(.dark)
        } else if let icon = action.icon, !icon.isEmpty {
          Image(systemName: icon)
            .font(.system(size: 12))
            .foregroundStyle(Theme.secondaryText)
            .frame(width: 16)
        }
        Text(action.title)
          .font(.caption.weight(.medium))
          .foregroundStyle(action.destructive == true ? Theme.silkWarm : Theme.primaryText)
        Spacer()
      }
      .padding(.horizontal, 10)
      .padding(.vertical, 8)
      .background(shape.fill(isHovered && !disabled ? Theme.pillHoverBg : Theme.pillBg))
      .contentShape(shape)
      .animation(.easeOut(duration: 0.12), value: isHovered)
    }
    .buttonStyle(SnappyButtonStyle())
    .disabled(disabled || isRunning)
    .opacity(disabled && !isRunning ? 0.45 : 1.0)
    .pointerCursor(!disabled && !isRunning)
    .onHover { isHovered = $0 }
  }
}

private struct PluginActionConfirmModal: View {
  let pending: PendingPluginActionConfirmation
  let onConfirm: ([String: Any]?) -> Void
  let onCancel: () -> Void

  @State private var checkboxValue: Bool

  init(
    pending: PendingPluginActionConfirmation,
    onConfirm: @escaping ([String: Any]?) -> Void,
    onCancel: @escaping () -> Void
  ) {
    self.pending = pending
    self.onConfirm = onConfirm
    self.onCancel = onCancel
    self._checkboxValue = State(initialValue: pending.confirmation.checkboxDefault ?? false)
  }

  var body: some View {
    let conf = pending.confirmation
    let cardShape = RoundedRectangle(cornerRadius: 14, style: .continuous)
    let isCheckboxDisabled = conf.checkboxDisabled == true

    ZStack {
      Color(hex: 0x0C1A1D).opacity(0.58)
        .ignoresSafeArea()
        .onTapGesture {
          onCancel()
        }

      VStack(alignment: .leading, spacing: 14) {
        Text(conf.title)
          .font(.headline)
          .foregroundStyle(Theme.primaryText)

        if let message = conf.message?.trimmingCharacters(in: .whitespacesAndNewlines), !message.isEmpty {
          Text(message)
            .font(.callout)
            .foregroundStyle(Theme.secondaryText)
            .lineLimit(2)
            .truncationMode(.tail)
        }

        if let checkboxTitle = conf.checkboxTitle, !checkboxTitle.isEmpty {
          Button {
            guard !isCheckboxDisabled else { return }
            checkboxValue.toggle()
          } label: {
            HStack(spacing: 8) {
              Image(systemName: checkboxValue && !isCheckboxDisabled ? "checkmark.square.fill" : "square")
                .font(.system(size: 14))
                .foregroundStyle(
                  isCheckboxDisabled
                    ? Theme.mutedIcon
                    : (checkboxValue ? Theme.silk : Theme.secondaryText)
                )
              Text(isCheckboxDisabled ? "\(checkboxTitle)（未下载）" : checkboxTitle)
                .font(.callout)
                .foregroundStyle(isCheckboxDisabled ? Theme.mutedIcon : Theme.primaryText)
              Spacer()
            }
            .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
          .disabled(isCheckboxDisabled)
          .pointerCursor(!isCheckboxDisabled)
          .padding(.top, 2)
        }

        HStack(spacing: 8) {
          Spacer()
          Button(action: onCancel) {
            Text("取消")
              .font(.caption.weight(.medium))
              .foregroundStyle(Theme.secondaryText)
              .padding(.horizontal, 14)
              .padding(.vertical, 6)
              .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Theme.pillBg))
              .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
          }
          .buttonStyle(SnappyButtonStyle())
          .pointerCursor()

          Button {
            var params: [String: Any]? = nil
            if let key = conf.checkboxParamKey, !key.isEmpty {
              params = [key: !isCheckboxDisabled && checkboxValue]
            }
            onConfirm(params)
          } label: {
            Text(conf.confirmTitle ?? "确认")
              .font(.caption.weight(.semibold))
              .foregroundStyle(Theme.inkOnSilk)
              .padding(.horizontal, 16)
              .padding(.vertical, 6)
              .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Theme.silk))
              .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
          }
          .buttonStyle(SnappyButtonStyle())
          .pointerCursor()
        }
        .padding(.top, 4)
      }
      .padding(18)
      .frame(width: 380)
      .peacockGlass(cardShape)
      .overlay(
        cardShape.stroke(Theme.surfaceBorder, lineWidth: 1)
      )
      .shadow(color: Color(hex: 0x0A1518).opacity(0.5), radius: 22, x: 0, y: 10)
    }
  }
}

private struct CategoryTabPill: View {
  let title: String
  let selected: Bool
  let action: () -> Void

  @State private var isHovered = false

  var body: some View {
    Button(action: action) {
      Text(title)
        .font(.caption.weight(selected ? .semibold : .medium))
        .foregroundStyle(selected ? Theme.inkOnSilk : (isHovered ? Theme.primaryText : Theme.secondaryText))
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .background(
          Capsule(style: .continuous)
            .fill(selected ? Theme.silk : (isHovered ? Theme.pillHoverBg : Theme.pillBg))
        )
        .overlay(
          Capsule(style: .continuous)
            .stroke(selected ? Color.clear : Theme.surfaceBorder.opacity(0.75), lineWidth: 1)
        )
        .contentShape(Capsule(style: .continuous))
    }
    .buttonStyle(SnappyButtonStyle())
    .pointerCursor()
    .onHover { isHovered = $0 }
  }
}

private struct HeaderPillButton: View {
  let icon: String?
  let title: String
  var isLoading: Bool = false
  var disabled: Bool = false
  let action: () -> Void

  @State private var isHovered = false

  var body: some View {
    Button(action: action) {
      HStack(spacing: 6) {
        if isLoading {
          ProgressView().controlSize(.mini).colorScheme(.dark)
        } else if let icon, !icon.isEmpty {
          Image(systemName: icon).font(.system(size: 11.5))
        }
        Text(title).font(.caption.weight(.medium))
      }
      .foregroundStyle(Theme.primaryText)
      .padding(.horizontal, 11)
      .padding(.vertical, 6)
      .background(Capsule(style: .continuous).fill(isHovered ? Theme.pillHoverBg : Theme.pillBg))
      .overlay(Capsule(style: .continuous).stroke(Theme.surfaceBorder, lineWidth: 1))
      .contentShape(Capsule(style: .continuous))
    }
    .buttonStyle(SnappyButtonStyle())
    .disabled(disabled || isLoading)
    .opacity(disabled && !isLoading ? 0.45 : 1.0)
    .pointerCursor(!disabled && !isLoading)
    .onHover { isHovered = $0 }
  }
}

private struct StageFloatingPillButton: View {
  let icon: String?
  let title: String
  var isLoading: Bool = false
  var disabled: Bool = false
  let action: () -> Void

  @State private var isHovered = false

  var body: some View {
    let capsule = Capsule(style: .continuous)
    Button(action: action) {
      HStack(spacing: 5) {
        if isLoading {
          ProgressView().controlSize(.mini).colorScheme(.dark)
        } else if let icon, !icon.isEmpty {
          Image(systemName: icon)
            .font(.system(size: 11, weight: .semibold))
        }
        Text(title)
          .font(.system(size: 12, weight: .medium))
      }
      .foregroundStyle(isHovered ? Theme.silkBright : Theme.primaryText)
      .padding(.horizontal, 11)
      .padding(.vertical, 5)
      .peacockGlass(capsule)
      .background(capsule.fill(isHovered && !disabled ? Theme.pillHoverBg : Color.clear))
      .overlay(
        capsule.stroke(isHovered && !disabled ? Theme.currentRowBorder : Theme.surfaceBorder, lineWidth: 1)
      )
      .contentShape(capsule)
      .animation(.easeOut(duration: 0.12), value: isHovered)
    }
    .buttonStyle(SnappyButtonStyle())
    .disabled(disabled || isLoading)
    .opacity(disabled && !isLoading ? 0.45 : 1.0)
    .pointerCursor(!disabled && !isLoading)
    .onHover { isHovered = $0 }
  }
}

private struct StageFloatingSegmentPill: View {
  let title: String
  let selected: Bool
  let action: () -> Void

  @State private var isHovered = false

  var body: some View {
    let capsule = Capsule(style: .continuous)
    Button(action: action) {
      Text(title)
        .font(.system(size: 11.5, weight: selected ? .semibold : .medium))
        .foregroundStyle(selected ? Theme.inkOnSilk : (isHovered ? Theme.primaryText : Theme.secondaryText))
        .padding(.horizontal, 10)
        .padding(.vertical, 3.5)
        .background(capsule.fill(selected ? Theme.silk : (isHovered ? Theme.pillHoverBg : Color.clear)))
        .contentShape(capsule)
        .animation(.easeOut(duration: 0.12), value: selected)
    }
    .buttonStyle(SnappyButtonStyle())
    .pointerCursor()
    .onHover { isHovered = $0 }
  }
}

private struct StageStatusLightButton: View {
  let isActive: Bool
  var isLoading: Bool = false
  var disabled: Bool = false
  let helpText: String
  let action: () -> Void

  @State private var isHovered = false

  var body: some View {
    let dotColor = isActive ? Color(hex: 0x22C55E) : Color(hex: 0xEF4444)
    Button(action: action) {
      Group {
        if isLoading {
          ProgressView().controlSize(.mini).colorScheme(.dark)
        } else {
          Circle()
            .fill(dotColor)
            .frame(width: 9.5, height: 9.5)
            .shadow(color: dotColor.opacity(isActive ? 0.78 : 0.50), radius: isHovered ? 6.5 : (isActive ? 5 : 4))
        }
      }
      .frame(width: 28, height: 28)
      .peacockGlass(Circle())
      .background(Circle().fill(isHovered && !disabled ? Theme.pillHoverBg : Color.clear))
      .overlay(
        Circle()
          .stroke(isHovered && !disabled ? Theme.currentRowBorder : Theme.surfaceBorder, lineWidth: 1)
      )
      .contentShape(Circle())
      .animation(.easeOut(duration: 0.14), value: isHovered)
      .animation(.easeInOut(duration: 0.2), value: isActive)
    }
    .buttonStyle(SnappyButtonStyle())
    .disabled(disabled || isLoading)
    .pointerCursor(!disabled && !isLoading)
    .help(helpText)
    .onHover { isHovered = $0 }
  }
}

private struct StageUtilityIconButton: View {
  let icon: String
  let helpText: String
  var active: Bool = false
  var isLoading: Bool = false
  var disabled: Bool = false
  let action: () -> Void

  @State private var isHovered = false

  var body: some View {
    let capsule = Capsule(style: .continuous)
    Button(action: action) {
      Group {
        if isLoading {
          ProgressView().controlSize(.mini).colorScheme(.dark)
        } else {
          Image(systemName: icon)
            .font(.system(size: 12.5, weight: active ? .semibold : .regular))
            .foregroundStyle(active ? Theme.accent : (isHovered ? Theme.primaryText : Theme.secondaryText))
        }
      }
      .frame(width: 28, height: 24)
      .background(
        capsule.fill(active ? Theme.activeBadgeBg : (isHovered && !disabled ? Theme.pillBg : Color.clear))
      )
      .contentShape(capsule)
      .animation(.easeOut(duration: 0.12), value: isHovered)
    }
    .buttonStyle(SnappyButtonStyle())
    .disabled(disabled || isLoading)
    .opacity(disabled && !isLoading ? 0.42 : 1.0)
    .pointerCursor(!disabled && !isLoading)
    .help(helpText)
    .onHover { isHovered = $0 }
  }
}

private struct HeaderIconButton: View {
  let icon: String
  let helpText: String
  var active: Bool = false
  var disabled: Bool = false
  let action: () -> Void

  @State private var isHovered = false

  var body: some View {
    Button(action: action) {
      Image(systemName: icon)
        .font(.system(size: 13, weight: active ? .semibold : .regular))
        .foregroundStyle(active ? Theme.accent : Theme.secondaryText)
        .frame(width: 28, height: 28)
        .background(
          RoundedRectangle(cornerRadius: 7, style: .continuous)
            .fill(active ? Theme.activeBadgeBg : (isHovered ? Theme.pillHoverBg : Theme.pillBg))
        )
        .overlay(
          RoundedRectangle(cornerRadius: 7, style: .continuous)
            .stroke(Theme.surfaceBorder, lineWidth: 1)
        )
        .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
    }
    .buttonStyle(SnappyButtonStyle())
    .disabled(disabled)
    .opacity(disabled ? 0.45 : 1.0)
    .pointerCursor(!disabled)
    .help(helpText)
    .onHover { isHovered = $0 }
  }
}
