import SwiftUI

struct ChannelDetailView: View {
  @Environment(PlayerModel.self) private var model
  let plugin: InstalledPlugin

  @State private var isSearchExpanded = false
  @State private var renderedPanel: ChannelSidePanel = .history
  @State private var expandedGroupIDs: Set<String> = []
  @State private var isEditorialShowingAll = false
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
    let panelShape = RoundedRectangle(cornerRadius: 22, style: .continuous)
    let panelWidth: CGFloat = 344
    let activeFilter = model.pluginManager.selectedFilterID(for: pluginID)
    let activeFilterTitle = plugin.manifest.effectiveFilters.first { $0.id == activeFilter }?.title ?? sectionTitle
    let clearAction = model.pluginManager.effectiveClearAction(for: plugin)

    let stageControls: EmbeddedStageControls? = isStageMode
      ? model.embeddedStageControls(for: plugin)
      : nil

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
        EnergyChannelBackdrop()
      }

      if plugin.manifest.usesEmbeddedPlayer {
        ZStack {
          if isStageMode {
            if !model.hasMedia {
              EnergyFieldBackdrop()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .allowsHitTesting(false)
            }

            if model.hasMedia && !isDrawerExpanded && !model.isInFullscreenTransition {
              CenterPauseOverlay()
                .zIndex(4)
              EdgeNavigationOverlay()
                .zIndex(4)
            }

            if model.hasMedia && !isDrawerExpanded {
              VStack {
                Spacer()
                HStack(spacing: 0) {
                  Spacer(minLength: 0)
                  ControlBar(embeddedStage: stageControls)
                    .frame(maxWidth: 860)
                  Spacer(minLength: 0)
                }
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
                    .foregroundStyle(Theme.primaryText)
                    .frame(width: 48, height: 22)
                    .energySurface(Capsule(style: .continuous), style: .floating)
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
                  .energySurface(Rectangle(), style: .panel)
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
            EnergyChannelBackdrop()

            listOnlyFeedScrollView(
              pluginID: pluginID,
              brand: brand,
              feed: feed,
              filteredVideos: filteredVideos,
              isSearching: isSearching,
              activeFilterTitle: activeFilterTitle,
              layout: layout,
              runningActionKey: runningActionKey,
              topPadding: topBarHeight + 8
            )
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
            listOnlyFeedScrollView(
              pluginID: pluginID,
              brand: brand,
              feed: feed,
              filteredVideos: filteredVideos,
              isSearching: isSearching,
              activeFilterTitle: activeFilterTitle,
              layout: layout,
              runningActionKey: runningActionKey,
              topPadding: 20
            )
          } else if layout == .editorial && feed.header == nil && !isSearching {
            PluginEditorialHomeView(
              plugin: plugin,
              brand: brand,
              feed: feed,
              videos: filteredVideos,
              runningActionKey: runningActionKey,
              isShowingAll: $isEditorialShowingAll
            )
          } else {
          ScrollView(.vertical, showsIndicators: true) {
            VStack(alignment: .leading, spacing: 26) {
              if let header = feed.header {
                PluginFeedHeaderBar(
                  header: header,
                  plugin: plugin,
                  runningActionKey: runningActionKey
                ) { action in
                  model.runPluginAction(action, plugin: plugin)
                }
              }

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
                    countText: "共 0 项",
                    pluginID: pluginID,
                    layout: layout,
                    clearAction: nil
                  )
                  emptySearchView(pluginID: pluginID)
                }
              } else {
                let suppressHero = (feed.header != nil) || feed.hideHero
                if !isSearching && !suppressHero, let hero = filteredVideos.first {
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
                      model.openOrPlayPluginItem(hero, from: plugin)
                    },
                    onAction: { action in
                      model.runPluginAction(action, plugin: plugin, video: hero)
                    }
                  )
                }

                let secondaryVideos = (isSearching || suppressHero) ? filteredVideos : Array(filteredVideos.dropFirst())
                if !secondaryVideos.isEmpty || isSearching {
                  let displayCount = isSearching ? secondaryVideos.count : (feed.totalCount ?? filteredVideos.count)
                  VStack(alignment: .leading, spacing: layout == .list ? 10 : 14) {
                    if feed.header == nil && (plugin.manifest.hideSectionToolbar != true || isSearching) {
                      sectionToolbar(
                        title: isSearching ? "筛选结果" : sectionTitle,
                        countText: "共 \(displayCount) 项",
                        pluginID: pluginID,
                        layout: layout,
                        clearAction: clearAction
                      )
                    }

                    videoCollectionView(
                      videos: secondaryVideos,
                      layout: layout,
                      brand: brand,
                      pluginID: pluginID,
                      runningActionKey: runningActionKey
                    )
                  }
                } else if plugin.manifest.hideSectionToolbar != true {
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
        .energySurface(panelShape, style: .panel)
        .clipShape(panelShape)
        .overlay(
          panelShape.stroke(Theme.surfaceBorder, lineWidth: 0.75)
        )
        .shadow(color: Theme.shadowColor, radius: 12, x: 0, y: 4)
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
      if let pendingInput = model.pluginManager.pendingActionInput,
         pendingInput.plugin.id == pluginID {
        PluginActionInputModalHost(pending: pendingInput)
          .zIndex(20)
          .transition(.opacity.combined(with: .scale(scale: 0.96)))
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .animation(.spring(response: 0.24, dampingFraction: 0.88), value: model.pluginManager.pendingActionConfirmation?.id)
    .animation(.spring(response: 0.24, dampingFraction: 0.88), value: model.pluginManager.pendingActionInput?.id)
    .onChange(of: model.pluginManager.activeChannelPanel) { _, newPanel in
      if newPanel != .none {
        renderedPanel = newPanel
        model.hoveredVideoEdge = .none
      }
      model.updateControlsHoldState()
    }
    .onChange(of: plugin.id) { _, _ in
      expandedGroupIDs = []
      isEditorialShowingAll = false
    }
    .onChange(of: model.pluginManager.isStageHistoryExpanded) { _, expanded in
      if expanded {
        model.hoveredVideoEdge = .none
      }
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
              model.openOrPlayPluginItem(video, from: plugin)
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
    } else if layout == .groupedList {
      let groups = Self.groupVideos(videos)
      LazyVStack(spacing: 0) {
        ForEach(Array(groups.enumerated()), id: \.element.id) { index, group in
          let isExpanded = expandedGroupIDs.contains(group.id)
          PluginGroupedAccordionSection(
            group: group,
            isExpanded: isExpanded,
            brand: brand,
            plugin: plugin,
            pluginID: pluginID,
            runningActionKey: runningActionKey,
            onToggle: {
              withAnimation(.spring(response: 0.30, dampingFraction: 0.84)) {
                if expandedGroupIDs.contains(group.id) {
                  expandedGroupIDs.remove(group.id)
                } else {
                  expandedGroupIDs.insert(group.id)
                }
              }
            },
            onPlay: { video in
              model.openOrPlayPluginItem(video, from: plugin)
            },
            onAction: { action, video in
              model.runPluginAction(action, plugin: plugin, video: video)
            }
          )
          if index < groups.count - 1 {
            Rectangle()
              .fill(Theme.surfaceBorder.opacity(0.45))
              .frame(height: 1)
              .padding(.horizontal, 12)
          }
        }
      }
    } else {
      let isSquareCollectionGrid = !videos.isEmpty && videos.allSatisfy {
        ($0.openActionID?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false)
      }
      let gridColumns = isSquareCollectionGrid
        ? [GridItem(.adaptive(minimum: 172, maximum: 210), spacing: 20, alignment: .top)]
        : [GridItem(.adaptive(minimum: 225, maximum: 300), spacing: 18, alignment: .top)]
      LazyVGrid(
        columns: gridColumns,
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
              model.openOrPlayPluginItem(video, from: plugin)
            },
            onAction: { action in
              model.runPluginAction(action, plugin: plugin, video: video)
            }
          )
        }
      }
    }
  }

  private static func groupVideos(_ videos: [PluginVideoItem]) -> [PluginVideoGroup] {
    var order: [String] = []
    var map: [String: (title: String, artworkURL: URL?, items: [PluginVideoItem])] = [:]
    for video in videos {
      let key = (video.groupID?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 }
        ?? (video.groupTitle?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 }
        ?? video.resolvedPresenter
      if map[key] == nil {
        order.append(key)
        let title = (video.groupTitle?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 }
          ?? video.resolvedPresenter
        let artworkURL = video.parsedGroupArtworkURL ?? video.parsedThumbnailURL
        map[key] = (title: title, artworkURL: artworkURL, items: [video])
      } else {
        map[key]?.items.append(video)
      }
    }
    return order.compactMap { id in
      guard let entry = map[id] else { return nil }
      let badges = Set(entry.items.compactMap {
        $0.badge?.trimmingCharacters(in: .whitespacesAndNewlines)
      }.filter { !$0.isEmpty })
      let allHaveBadge = !entry.items.isEmpty && entry.items.allSatisfy {
        ($0.badge?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false)
      }
      let groupBadge = (allHaveBadge && badges.count == 1) ? badges.first : nil
      return PluginVideoGroup(
        id: id,
        title: entry.title,
        artworkURL: entry.artworkURL,
        items: entry.items,
        badge: groupBadge
      )
    }
  }

  private func listOnlySkeletonView(layout: PluginFeedLayout) -> some View {
    Group {
      if layout == .list || layout == .groupedList || layout == .editorial {
        VStack(spacing: 0) {
          ForEach(0..<6, id: \.self) { idx in
            HStack(spacing: 14) {
              RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Theme.surfaceHigh)
                .frame(width: 112, height: 63)
              VStack(alignment: .leading, spacing: 8) {
                RoundedRectangle(cornerRadius: 4)
                  .fill(Theme.surfaceHigh)
                  .frame(maxWidth: 320)
                  .frame(height: 14)
                RoundedRectangle(cornerRadius: 4)
                  .fill(Theme.surface)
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
          columns: [GridItem(.adaptive(minimum: 225, maximum: 300), spacing: 18, alignment: .top)],
          spacing: 22
        ) {
          ForEach(0..<8, id: \.self) { _ in
            VStack(alignment: .leading, spacing: 8) {
              RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Theme.surfaceHigh)
                .aspectRatio(16 / 9, contentMode: .fit)
              RoundedRectangle(cornerRadius: 4)
                .fill(Theme.surfaceHigh)
                .frame(height: 14)
              RoundedRectangle(cornerRadius: 4)
                .fill(Theme.surface)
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
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .frame(width: 188, height: 28)
        .background(
          Capsule(style: .continuous)
            .fill(Theme.surfaceHigh)
        )
        .overlay(
          Capsule(style: .continuous)
            .stroke(isSearchFocused ? Theme.energySky.opacity(0.55) : Theme.surfaceBorder, lineWidth: 1)
        )
        .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .trailing)))
      } else {
        PluginIconButton(icon: "magnifyingglass", helpText: "搜索视频") {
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
        Capsule(style: .continuous)
          .fill(Theme.surfaceHigh)
      )
      .overlay(
        Capsule(style: .continuous)
          .stroke(Theme.surfaceBorder, lineWidth: 1)
      )

      if let folderAction {
        let actionKey = "\(pluginID)::channel::\(folderAction.id)"
        let isRunning = model.pluginManager.runningActionKey == actionKey
        PluginIconButton(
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
        PluginPillButton(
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

  private func selectFilterFromControl(_ filter: PluginFilter, plugin: InstalledPlugin, pluginID: String) {
    var target = filter
    if filter.parent == nil, let firstChild = plugin.manifest.childFilters(for: filter.id).first {
      target = firstChild
    }
    isEditorialShowingAll = false
    if target.mode != "stage" && model.hasMedia && !model.isPaused {
      model.mpv.setFlag("pause", true)
    }
    model.pluginManager.isStageHistoryExpanded = false
    model.pluginManager.selectFilter(target.id, for: pluginID)
  }

  private func isFilterSelected(_ filter: PluginFilter, activeFilter: String, manifest: PluginManifest) -> Bool {
    if filter.id == activeFilter { return true }
    return manifest.childFilters(for: filter.id).contains { $0.id == activeFilter }
  }

  @ViewBuilder
  private func channelUtilityButtons(
    pluginID: String,
    brand: PluginBrand,
    feed: PluginManager.FeedState,
    refreshAction: PluginAction?,
    style: PluginIconButton.Style,
    showHistory: Bool,
    showFeedLoadingSpinner: Bool
  ) -> some View {
    let refreshKey = refreshAction.map { "\(pluginID)::channel::\($0.id)" }
    let isRefreshRunning = refreshKey != nil && model.pluginManager.runningActionKey == refreshKey

    PluginIconButton(
      icon: "arrow.clockwise",
      helpText: refreshAction?.title ?? "刷新内容",
      style: style,
      isLoading: isRefreshRunning || (showFeedLoadingSpinner && refreshAction == nil && feed.isLoading),
      disabled: isRefreshRunning || feed.isLoading || (refreshAction != nil && model.pluginManager.runningActionKey != nil)
    ) {
      if let refreshAction {
        model.runPluginAction(refreshAction, plugin: plugin)
      } else {
        model.pluginManager.refresh(pluginID: pluginID)
      }
    }

    if showHistory {
      PluginIconButton(
        icon: "clock.arrow.circlepath",
        helpText: "播放历史",
        style: style,
        active: model.pluginManager.activeChannelPanel == .history
      ) {
        model.pluginManager.toggleChannelPanel(.history)
      }
    }

    PluginIconButton(
      icon: "gearshape",
      helpText: "\(brand.displayName)设置",
      style: style,
      active: model.pluginManager.activeChannelPanel == .settings
    ) {
      model.pluginManager.toggleChannelPanel(.settings)
    }
  }

  private func stageFloatingTopOverlay(
    pluginID: String,
    brand: PluginBrand,
    feed: PluginManager.FeedState,
    isStageMode: Bool
  ) -> some View {
    let activeFilter = model.pluginManager.selectedFilterID(for: pluginID)
    let allFilters = plugin.manifest.effectiveFilters
    let filters = plugin.manifest.hasHierarchicalFilters ? plugin.manifest.primaryFilters : allFilters
    let channelActions = model.pluginManager.effectiveChannelActions(for: plugin)
    let primaryActions = Array(channelActions.prefix(2))
    let statusAction = model.pluginManager.effectiveStatusAction(for: plugin)
    let statusActionKey = statusAction.map { "\(pluginID)::channel::\($0.id)" }
    let isStatusRunning = statusActionKey != nil && model.pluginManager.runningActionKey == statusActionKey
    let refreshAction = isStageMode ? model.pluginManager.effectiveRefreshAction(for: plugin) : nil

    return ZStack(alignment: .top) {
      if isStageMode && model.hasMedia {
        LinearGradient(
          colors: [
            Theme.mediaScrim.opacity(0.74),
            Theme.mediaScrim.opacity(0.24),
            Color.clear
          ],
          startPoint: .top,
          endPoint: .bottom
        )
        .frame(height: model.isFullscreen ? 72 : 88)
        .allowsHitTesting(false)

        Text(model.title.isEmpty ? brand.displayName : model.title)
          .font(.system(size: 13, weight: .medium))
          .foregroundStyle(Theme.onMediaText)
          .lineLimit(1)
          .truncationMode(.middle)
          .padding(.horizontal, model.isFullscreen ? 120 : 96)
          .frame(maxWidth: .infinity)
          .frame(height: model.isFullscreen ? 44 : 28)
          .allowsHitTesting(false)
      }

      HStack(alignment: .center, spacing: 10) {
        HStack(spacing: 8) {
          PluginPillButton(icon: "chevron.left", title: "首页", style: .floating) {
            model.leaveChannelToHome()
          }

          if filters.count > 1 {
            HStack(spacing: 2) {
              ForEach(filters) { filter in
                PluginSegmentPill(
                  title: filter.title,
                  selected: plugin.manifest.hasHierarchicalFilters
                    ? isFilterSelected(filter, activeFilter: activeFilter, manifest: plugin.manifest)
                    : activeFilter == filter.id,
                  style: .stage
                ) {
                  selectFilterFromControl(filter, plugin: plugin, pluginID: pluginID)
                }
              }
            }
            .padding(3)
            .energySurface(Capsule(style: .continuous), style: .floating)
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

        let isChannelPanelOpen = model.pluginManager.activeChannelPanel != .none
        HStack(spacing: 8) {
          ForEach(primaryActions) { action in
            let actionKey = "\(pluginID)::channel::\(action.id)"
            let isRunning = model.pluginManager.runningActionKey == actionKey
            PluginPillButton(
              icon: action.icon,
              title: action.title,
              style: .floating,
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
            channelUtilityButtons(
              pluginID: pluginID,
              brand: brand,
              feed: feed,
              refreshAction: refreshAction,
              style: .utility,
              showHistory: true,
              showFeedLoadingSpinner: false
            )
          }
          .padding(.horizontal, 7)
          .padding(.vertical, 4)
          .energySurface(Capsule(style: .continuous), style: .floating)
          .overlay(
            Capsule(style: .continuous)
              .stroke(Theme.surfaceBorder, lineWidth: 0.75)
          )
          .shadow(color: Theme.shadowColor, radius: 8, y: 2)
        }
        .opacity(isChannelPanelOpen ? 0 : 1)
        .scaleEffect(isChannelPanelOpen ? 0.92 : 1.0, anchor: .trailing)
        .offset(x: isChannelPanelOpen ? 10 : 0)
        .allowsHitTesting(!isChannelPanelOpen)
        .animation(.spring(response: 0.30, dampingFraction: 0.86), value: isChannelPanelOpen)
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
    let isHierarchical = plugin.manifest.hasHierarchicalFilters
    let primaryFilters = isHierarchical ? plugin.manifest.primaryFilters : []
    let activePrimary = plugin.manifest.activePrimaryFilter(for: activeFilter)
    let secondaryFilters = isHierarchical
      ? (activePrimary.map { plugin.manifest.childFilters(for: $0.id) } ?? [])
      : filters
    let inlineFilters = !isHierarchical && (plugin.manifest.inlineFiltersInTopBar == true)
    let showSecondaryRow = inlineFilters ? false : (isHierarchical ? !secondaryFilters.isEmpty : filters.count > 1)
    let channelActions = model.pluginManager.effectiveChannelActions(for: plugin)
    let primaryActions = Array(channelActions.prefix(2))
    let overflowActions = Array(channelActions.dropFirst(2))

    return VStack(spacing: 0) {
      HStack(spacing: 12) {
        if plugin.logoURL != nil {
          PluginLogoView(plugin: plugin, size: 28)
            .help(brand.displayName)
        }

        if plugin.manifest.compactBackButton == true {
          let headerBackAction = feed.header?.backAction
          let backKey = headerBackAction.map { "\(pluginID)::channel::\($0.id)" }
          let isBackLoading = backKey != nil && model.pluginManager.runningActionKey == backKey
          let backDisabled = headerBackAction != nil && model.pluginManager.runningActionKey != nil && !isBackLoading
          let defaultFilterID = plugin.manifest.defaultFilterID ?? plugin.manifest.effectiveFilters.first?.id ?? "default"
          let backHelpText: String = {
            if isEditorialShowingAll { return "返回上一级" }
            if let title = headerBackAction?.title, !title.isEmpty { return title }
            return "返回上一级"
          }()
          PluginIconButton(
            icon: "chevron.left",
            helpText: backHelpText,
            isLoading: !isEditorialShowingAll && isBackLoading,
            disabled: !isEditorialShowingAll && backDisabled
          ) {
            if isEditorialShowingAll {
              isEditorialShowingAll = false
            } else if let backAction = headerBackAction {
              model.runPluginAction(backAction, plugin: plugin)
            } else if activeFilter != defaultFilterID {
              let defaultMode = plugin.manifest.effectiveFilters.first { $0.id == defaultFilterID }?.mode
              if defaultMode != "stage" && model.hasMedia && !model.isPaused {
                model.mpv.setFlag("pause", true)
              }
              model.pluginManager.isStageHistoryExpanded = false
              model.pluginManager.selectFilter(defaultFilterID, for: pluginID)
            } else {
              model.leaveChannelToHome()
            }
          }
        } else {
          PluginPillButton(icon: "chevron.left", title: "首页") {
            model.leaveChannelToHome()
          }
        }

        if plugin.logoURL == nil {
          Text(brand.wordmark)
            .font(.system(size: 13, weight: .black, design: .rounded))
            .foregroundStyle(.white)
            .padding(.horizontal, 9)
            .padding(.vertical, 3.5)
            .background(
              Capsule(style: .continuous)
                .fill(Color(hex: brand.primaryHex))
            )
        }

        if isHierarchical {
          HStack(spacing: 6) {
            ForEach(primaryFilters) { filter in
              PluginSegmentPill(
                title: filter.title,
                selected: isFilterSelected(filter, activeFilter: activeFilter, manifest: plugin.manifest)
              ) {
                selectFilterFromControl(filter, plugin: plugin, pluginID: pluginID)
              }
            }
          }
        } else if inlineFilters {
          HStack(spacing: 6) {
            ForEach(filters) { filter in
              if filter.iconOnly == true {
                PluginIconButton(
                  icon: filter.icon ?? "minimal.home",
                  helpText: filter.title,
                  active: activeFilter == filter.id
                ) {
                  selectFilterFromControl(filter, plugin: plugin, pluginID: pluginID)
                }
              } else {
                PluginSegmentPill(
                  title: filter.title,
                  selected: activeFilter == filter.id
                ) {
                  selectFilterFromControl(filter, plugin: plugin, pluginID: pluginID)
                }
              }
            }
          }
        }

        if let status = feed.statusText?.trimmingCharacters(in: .whitespacesAndNewlines),
           !status.isEmpty {
          HStack(spacing: 5) {
            Circle()
              .fill(Theme.accent.opacity(0.85))
              .frame(width: 5, height: 5)
            Text(status)
              .font(.caption2)
              .foregroundStyle(Theme.secondaryText)
              .lineLimit(1)
          }
          .padding(.horizontal, 9)
          .padding(.vertical, 4)
          .background(Capsule(style: .continuous).fill(Theme.pillBg))
          .overlay(Capsule(style: .continuous).stroke(Theme.surfaceBorder, lineWidth: 1))
        }

        Spacer(minLength: 12)

        ForEach(primaryActions) { action in
          let actionKey = "\(pluginID)::channel::\(action.id)"
          let isRunning = model.pluginManager.runningActionKey == actionKey
          if action.iconOnly == true {
            PluginIconButton(
              icon: action.icon ?? "magnifyingglass",
              helpText: action.title,
              isLoading: isRunning,
              disabled: model.pluginManager.runningActionKey != nil && !isRunning
            ) {
              model.runPluginAction(action, plugin: plugin)
            }
          } else {
            PluginPillButton(
              icon: action.icon,
              title: action.title,
              isLoading: isRunning,
              disabled: model.pluginManager.runningActionKey != nil && !isRunning
            ) {
              model.runPluginAction(action, plugin: plugin)
            }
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
                Circle()
                  .fill(Theme.pillBg)
              )
              .overlay(
                Circle()
                  .stroke(Theme.surfaceBorder, lineWidth: 1)
              )
          }
          .menuStyle(.borderlessButton)
          .menuIndicator(.hidden)
          .frame(width: 28, height: 28)
          .disabled(model.pluginManager.runningActionKey != nil)
          .help("更多操作")
        }

        let hasStageFilter = model.pluginManager.stageFilterID(for: plugin) != nil
        let refreshAction = (!hasStageFilter || model.pluginManager.selectedFilterMode(for: plugin) == "stage")
          ? model.pluginManager.effectiveRefreshAction(for: plugin)
          : nil
        channelUtilityButtons(
          pluginID: pluginID,
          brand: brand,
          feed: feed,
          refreshAction: refreshAction,
          style: .header,
          showHistory: plugin.manifest.hideHistoryToolbarButton != true,
          showFeedLoadingSpinner: true
        )
      }
      .padding(.horizontal, 20)
      .frame(height: 44)
      .padding(.top, model.isFullscreen ? 6 : 30)
      .contentShape(Rectangle())
      .onTapGesture(count: 2) {
        model.handleVideoDoubleClick()
      }

      if showSecondaryRow {
        ScrollView(.horizontal, showsIndicators: false) {
          HStack(spacing: 8) {
            ForEach(secondaryFilters) { filter in
              PluginSegmentPill(
                title: filter.title,
                selected: activeFilter == filter.id
              ) {
                selectFilterFromControl(filter, plugin: plugin, pluginID: pluginID)
              }
            }
          }
          .padding(.horizontal, 20)
          .padding(.vertical, 7)
        }
        .frame(height: 38)
      }
    }
    .energySurface(Rectangle(), style: .bar)
    .overlay(alignment: .bottom) {
      Rectangle()
        .fill(Theme.surfaceBorder)
        .frame(height: 1)
    }
  }

  private func listOnlyFeedScrollView(
    pluginID: String,
    brand: PluginBrand,
    feed: PluginManager.FeedState,
    filteredVideos: [PluginVideoItem],
    isSearching: Bool,
    activeFilterTitle: String,
    layout: PluginFeedLayout,
    runningActionKey: String?,
    topPadding: CGFloat
  ) -> some View {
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
      .padding(.top, topPadding)
      .padding(.bottom, 36)
    }
  }

  private func skeletonView(layout: PluginFeedLayout) -> some View {
    VStack(alignment: .leading, spacing: 26) {
      RoundedRectangle(cornerRadius: 20, style: .continuous)
        .fill(Theme.surface)
        .frame(height: 276)
        .overlay(ProgressView().controlSize(.regular))

      listOnlySkeletonView(layout: layout)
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
      EnergyActionButton(title: "重新加载") {
        model.pluginManager.refresh(pluginID: pluginID)
      }
    }
    .frame(maxWidth: .infinity)
    .padding(.vertical, 64)
    .background(
      RoundedRectangle(cornerRadius: 18, style: .continuous)
        .fill(Theme.surfaceLow)
    )
    .overlay(
      RoundedRectangle(cornerRadius: 18, style: .continuous)
        .stroke(Theme.surfaceBorder, lineWidth: 1)
    )
  }

  private func emptyFeedView(pluginID: String, statusText: String?) -> some View {
    VStack(spacing: 12) {
      Image(systemName: "tray")
        .font(.system(size: 26, weight: .light))
        .foregroundStyle(Theme.mutedIcon)
      Text(statusText?.isEmpty == false ? statusText! : "暂无内容")
        .font(.callout)
        .foregroundStyle(Theme.secondaryText)
      EnergyActionButton(title: "刷新") {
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
      EnergyActionButton(title: "清除筛选") {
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
          ProgressView().controlSize(.small)
          Text("正在加载更多…")
            .font(.caption)
            .foregroundStyle(Theme.secondaryText)
        }
        .padding(.vertical, 8)
      } else {
        EnergyActionButton(title: "加载更多") {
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
