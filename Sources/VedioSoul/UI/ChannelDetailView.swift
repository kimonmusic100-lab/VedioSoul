import SwiftUI

struct ChannelDetailView: View {
  @Environment(PlayerModel.self) private var model
  let plugin: InstalledPlugin

  var body: some View {
    let pluginID = plugin.id
    let brand = plugin.manifest.effectiveBrand
    let feed = model.pluginManager.feedState(for: pluginID)
    let filteredVideos = model.pluginManager.filteredVideos(for: pluginID)
    let searchQuery = model.pluginManager.searchQuery(for: pluginID)
    let isSearching = !searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

    ZStack(alignment: .top) {
      ChannelAmbientBackdrop()

      VStack(spacing: 0) {
        topBar(pluginID: pluginID, brand: brand, feed: feed)

        ScrollView(.vertical, showsIndicators: true) {
          VStack(alignment: .leading, spacing: 26) {
            if feed.isLoading && feed.videos.isEmpty {
              skeletonView
            } else if feed.videos.isEmpty, let error = feed.errorMessage {
              errorStateView(message: error, pluginID: pluginID, brandName: brand.displayName)
            } else if filteredVideos.isEmpty {
              emptySearchView(pluginID: pluginID)
            } else {
              if !isSearching, let hero = filteredVideos.first {
                HeroVideoBanner(
                  video: hero,
                  brand: brand,
                  isResolving: model.pluginManager.resolvingVideoID == hero.id,
                  historyItem: model.historyItem(for: hero)
                ) {
                  model.playPluginVideo(hero, from: plugin)
                }
              }

              let gridVideos = isSearching ? filteredVideos : Array(filteredVideos.dropFirst())
              if !gridVideos.isEmpty {
                VStack(alignment: .leading, spacing: 14) {
                  HStack(alignment: .firstTextBaseline) {
                    Text(isSearching ? "筛选结果 (\(gridVideos.count))" : "最新视频")
                      .font(.title3.weight(.semibold))
                      .foregroundStyle(Theme.primaryText)
                    Spacer()
                    if !isSearching, let total = feed.totalCount, total > 0 {
                      Text("共 \(total) 个视频")
                        .font(.caption)
                        .foregroundStyle(Theme.mutedIcon)
                    }
                  }

                  LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 225, maximum: 300), spacing: 18)],
                    spacing: 22
                  ) {
                    ForEach(gridVideos) { video in
                      PluginVideoCard(
                        video: video,
                        brand: brand,
                        isResolving: model.pluginManager.resolvingVideoID == video.id,
                        historyItem: model.historyItem(for: video)
                      ) {
                        model.playPluginVideo(video, from: plugin)
                      }
                    }
                  }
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
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .onAppear {
      model.pluginManager.loadIfNeeded(pluginID: pluginID)
    }
  }

  private func topBar(
    pluginID: String,
    brand: PluginBrand,
    feed: PluginManager.FeedState
  ) -> some View {
    let activeFilter = model.pluginManager.selectedFilterID(for: pluginID)
    let filters = plugin.manifest.effectiveFilters
    let searchBinding = Binding<String>(
      get: { model.pluginManager.searchQuery(for: pluginID) },
      set: { model.pluginManager.setSearchQuery($0, for: pluginID) }
    )

    return VStack(spacing: 0) {
      HStack(spacing: 12) {
        HeaderPillButton(icon: "chevron.left", title: "首页") {
          model.pluginManager.returnHome()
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

        Spacer(minLength: 12)

        HStack(spacing: 6) {
          Image(systemName: "magnifyingglass")
            .font(.system(size: 11))
            .foregroundStyle(Theme.mutedIcon)
          TextField("筛选标题或作者…", text: searchBinding)
            .textFieldStyle(.plain)
            .font(.caption)
            .foregroundStyle(Theme.primaryText)
          if !searchBinding.wrappedValue.isEmpty {
            Button {
              searchBinding.wrappedValue = ""
            } label: {
              Image(systemName: "xmark.circle.fill")
                .font(.system(size: 11))
                .foregroundStyle(Theme.mutedIcon)
            }
            .buttonStyle(.plain)
          }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .frame(width: 190)
        .background(
          RoundedRectangle(cornerRadius: 7, style: .continuous)
            .fill(Theme.pillBg)
        )
        .overlay(
          RoundedRectangle(cornerRadius: 7, style: .continuous)
            .stroke(Theme.surfaceBorder, lineWidth: 1)
        )

        HeaderIconButton(
          icon: "arrow.clockwise",
          helpText: "刷新内容",
          disabled: feed.isLoading
        ) {
          model.pluginManager.refresh(pluginID: pluginID)
        }

        HeaderIconButton(icon: "list.bullet", helpText: "播放列表与历史 (⌘L)", active: model.isPlaylistVisible) {
          model.togglePlaylist()
        }

        HeaderIconButton(icon: "gearshape", helpText: "设置 (⌘,)", active: model.isSettingsVisible) {
          model.toggleSettings()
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

  private var skeletonView: some View {
    VStack(alignment: .leading, spacing: 26) {
      RoundedRectangle(cornerRadius: 16, style: .continuous)
        .fill(Theme.silk.opacity(0.09))
        .frame(height: 276)
        .overlay(ProgressView().controlSize(.regular).colorScheme(.dark))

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
  let historyItem: HistoryItem?
  let onPlay: () -> Void

  @State private var isHovered = false

  var body: some View {
    Button(action: onPlay) {
      let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
      let brandColor = Color(hex: brand.primaryHex)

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

        VStack(alignment: .leading, spacing: 10) {
          HStack(spacing: 8) {
            HStack(spacing: 5) {
              Circle().fill(brandColor).frame(width: 6, height: 6)
              Text("推荐内容")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Theme.primaryText)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Color(hex: 0x122327).opacity(0.70), in: Capsule())

            if let context = video.context {
              Text(context)
                .font(.caption2)
                .foregroundStyle(Theme.secondaryText)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Theme.silk.opacity(0.14), in: Capsule())
            }
          }

          Text(video.title)
            .font(.title2.weight(.bold))
            .foregroundStyle(Theme.silkBright)
            .lineLimit(2)
            .frame(maxWidth: 620, alignment: .leading)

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

          if let summary = video.summary {
            Text(summary)
              .font(.caption)
              .foregroundStyle(Theme.silkBright.opacity(0.80))
              .lineLimit(2)
              .frame(maxWidth: 580, alignment: .leading)
          }

          HStack(spacing: 10) {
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

            ForEach((video.topics ?? []).prefix(3), id: \.self) { topic in
              Text(topic)
                .font(.caption2)
                .foregroundStyle(Theme.secondaryText)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(Theme.silk.opacity(0.14), in: Capsule())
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
      .contentShape(shape)
    }
    .buttonStyle(.plain)
    .onHover { isHovered = $0 }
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
  let historyItem: HistoryItem?
  let onPlay: () -> Void

  @State private var isHovered = false

  var body: some View {
    Button(action: onPlay) {
      let thumbShape = RoundedRectangle(cornerRadius: 10, style: .continuous)

      VStack(alignment: .leading, spacing: 9) {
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
                  .background(Color(hex: 0x122327).opacity(0.82), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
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
        .overlay(
          thumbShape.stroke(isHovered ? Theme.silk.opacity(0.48) : Theme.surfaceBorder, lineWidth: 1)
        )
        .scaleEffect(isHovered ? 1.02 : 1.0)
        .animation(.spring(response: 0.22, dampingFraction: 0.85), value: isHovered)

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
      }
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .onHover { isHovered = $0 }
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
    }
    .buttonStyle(.plain)
    .onHover { isHovered = $0 }
  }
}

private struct HeaderPillButton: View {
  let icon: String
  let title: String
  let action: () -> Void

  @State private var isHovered = false

  var body: some View {
    Button(action: action) {
      HStack(spacing: 6) {
        Image(systemName: icon).font(.system(size: 11.5))
        Text(title).font(.caption.weight(.medium))
      }
      .foregroundStyle(Theme.primaryText)
      .padding(.horizontal, 11)
      .padding(.vertical, 6)
      .background(Capsule(style: .continuous).fill(isHovered ? Theme.pillHoverBg : Theme.pillBg))
      .overlay(Capsule(style: .continuous).stroke(Theme.surfaceBorder, lineWidth: 1))
    }
    .buttonStyle(.plain)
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
    }
    .buttonStyle(.plain)
    .disabled(disabled)
    .opacity(disabled ? 0.45 : 1.0)
    .help(helpText)
    .onHover { isHovered = $0 }
  }
}
