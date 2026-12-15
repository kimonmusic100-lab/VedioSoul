import SwiftUI

struct HomeView: View {
  @Environment(PlayerModel.self) private var model
  @State private var isRecentExpanded: Bool = false
  @State private var isHeroHovered: Bool = false

  private var channelPlugins: [InstalledPlugin] {
    model.pluginManager.enabledChannelPlugins
  }

  private var selectedPlugin: InstalledPlugin? {
    guard let id = model.pluginManager.selectedHomePluginID else { return nil }
    return channelPlugins.first { $0.id == id }
  }

  private var featuredVideo: PluginVideoItem? {
    guard let plugin = selectedPlugin else { return nil }
    return model.pluginManager.feedState(for: plugin.id).videos.first
  }

  var body: some View {
    let recentItems = Array(model.history.filter(\.fileExists).prefix(6))

    ZStack {
      backdropLayer

      Color.clear
        .contentShape(Rectangle())
        .onTapGesture(count: 2) {
          model.handleVideoDoubleClick()
        }

      VStack(spacing: 0) {
        topBar
        Spacer(minLength: 16)
        if !channelPlugins.isEmpty {
          bottomDockArea(recentItems: recentItems)
        } else if !recentItems.isEmpty {
          recentDrawer(items: recentItems)
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }

  private var backdropLayer: some View {
    GeometryReader { geo in
      ZStack {
        PeacockSilkBackdrop()

        if let hero = featuredVideo {
          ZStack {
            PluginImageView(url: hero.parsedHeroImageURL)
              .id(hero.id)
              .frame(width: geo.size.width, height: geo.size.height)
              .clipped()

            LinearGradient(
              colors: [
                Color(hex: 0x102125).opacity(0.62),
                Color(hex: 0x102125).opacity(0.16),
                Color.clear
              ],
              startPoint: .top,
              endPoint: .center
            )

            LinearGradient(
              colors: [
                Color.clear,
                Color(hex: 0x102125).opacity(0.68),
                Color(hex: 0x122429).opacity(0.92)
              ],
              startPoint: .center,
              endPoint: .bottom
            )
          }
          .transition(.opacity)
        }
      }
      .frame(width: geo.size.width, height: geo.size.height)
      .animation(.easeInOut(duration: 0.35), value: featuredVideo?.id)
    }
    .allowsHitTesting(false)
  }

  private var topBar: some View {
    HStack(alignment: .top, spacing: 16) {
      Group {
        if let hero = featuredVideo, let plugin = selectedPlugin {
          Button {
            model.playPluginVideo(hero, from: plugin)
          } label: {
            VStack(alignment: .leading, spacing: 6) {
              Text(hero.title)
                .font(.system(size: 24, weight: .bold))
                .foregroundStyle(Theme.silkBright)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .shadow(color: Color(hex: 0x0A1518).opacity(0.75), radius: 10, y: 2)

              if isHeroHovered {
                HStack(spacing: 6) {
                  Image(systemName: "play.fill")
                    .font(.system(size: 10))
                  Text(hero.resolvedPresenter)
                    .font(.caption.weight(.medium))
                }
                .foregroundStyle(Theme.primaryText)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .peacockGlass(Capsule(style: .continuous))
                .overlay(
                  Capsule(style: .continuous)
                    .stroke(Theme.surfaceBorder, lineWidth: 1)
                )
                .transition(.opacity)
              }
            }
            .frame(maxWidth: 520, alignment: .leading)
            .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
          .onHover { hovering in
            withAnimation(.easeOut(duration: 0.16)) {
              isHeroHovered = hovering
            }
          }
        } else {
          Text("VedioSoul")
            .font(.system(size: 22, weight: .bold))
            .foregroundStyle(Theme.silkBright)
            .shadow(color: Color(hex: 0x0A1518).opacity(0.50), radius: 8, y: 2)
        }
      }
      .padding(.leading, 28)
      .padding(.top, model.isFullscreen ? 18 : 38)

      Spacer(minLength: 16)

      topUtilityCapsule
        .padding(.trailing, 20)
        .padding(.top, model.isFullscreen ? 16 : 36)
    }
  }

  private var topUtilityCapsule: some View {
    HStack(spacing: 4) {
      DockUtilityButton(icon: "folder", helpText: "打开本地文件 (⌘O)") {
        model.presentOpenPanel(append: false)
      }
      if model.pluginManager.hasEnabledURLOpener {
        DockUtilityButton(icon: "globe", helpText: "通过插件打开链接 (⇧⌘U)") {
          model.presentPluginURLOpener()
        }
      }
      DockUtilityButton(
        icon: "list.bullet",
        helpText: "播放列表与历史 (⌘L)",
        active: model.isPlaylistVisible
      ) {
        model.togglePlaylist()
      }
      DockUtilityButton(
        icon: "gearshape",
        helpText: "设置 (⌘,)",
        active: model.isSettingsVisible
      ) {
        model.toggleSettings()
      }
    }
    .padding(.horizontal, 8)
    .padding(.vertical, 5)
    .peacockGlass(Capsule(style: .continuous))
    .overlay(
      Capsule(style: .continuous)
        .stroke(Theme.surfaceBorder, lineWidth: 1)
    )
    .shadow(color: Color(hex: 0x0A1518).opacity(0.36), radius: 12, y: 4)
  }

  private func bottomDockArea(recentItems: [HistoryItem]) -> some View {
    let dockShape = RoundedRectangle(cornerRadius: 26, style: .continuous)

    return VStack(spacing: 0) {
      ScrollView(.horizontal, showsIndicators: false) {
        HStack(spacing: 16) {
          ForEach(channelPlugins) { plugin in
            let isSelected = selectedPlugin?.id == plugin.id
            DockPluginTile(brand: plugin.manifest.effectiveBrand, isSelected: isSelected) {
              if isSelected {
                model.pluginManager.openChannel(plugin.id)
              } else {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.84)) {
                  model.pluginManager.selectHomePlugin(plugin.id)
                }
              }
            }
            .contextMenu {
              Button("进入") {
                model.pluginManager.openChannel(plugin.id)
              }
              Button("刷新内容") {
                model.pluginManager.refresh(pluginID: plugin.id)
              }
              Divider()
              Button("停用插件") {
                model.pluginManager.setEnabled(false, for: plugin.id)
              }
              Button("移除插件", role: .destructive) {
                model.pluginManager.removePlugin(id: plugin.id)
              }
            }
          }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .peacockGlass(dockShape, isDock: true)
      .clipShape(dockShape)
      .overlay(
        dockShape.stroke(
          LinearGradient(
            colors: [Theme.silk.opacity(0.45), Theme.silk.opacity(0.14)],
            startPoint: .top,
            endPoint: .bottom
          ),
          lineWidth: 1
        )
      )
      .shadow(color: Color(hex: 0x0A1518).opacity(0.48), radius: 24, y: 10)
      .padding(.horizontal, 28)
      .padding(.bottom, recentItems.isEmpty ? 26 : 12)

      if !recentItems.isEmpty {
        recentDrawer(items: recentItems)
      }
    }
  }

  private func recentDrawer(items: [HistoryItem]) -> some View {
    VStack(spacing: 0) {
      Button {
        withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) {
          isRecentExpanded.toggle()
        }
      } label: {
        Image(systemName: isRecentExpanded ? "chevron.down" : "chevron.up")
          .font(.system(size: 11, weight: .semibold))
          .foregroundStyle(Theme.secondaryText)
          .frame(width: 44, height: 22)
          .peacockGlass(Capsule(style: .continuous))
          .overlay(
            Capsule(style: .continuous)
              .stroke(Theme.surfaceBorder, lineWidth: 1)
          )
      }
      .buttonStyle(.plain)
      .help(isRecentExpanded ? "收起最近播放" : "展开最近播放")
      .padding(.bottom, isRecentExpanded ? 8 : 12)

      if isRecentExpanded {
        VStack(alignment: .leading, spacing: 10) {
          HStack(alignment: .firstTextBaseline) {
            Text("最近播放")
              .font(.callout.weight(.semibold))
              .foregroundStyle(Theme.primaryText)
            Spacer()
            Button {
              model.toggleHistory()
            } label: {
              Text("查看全部")
                .font(.caption.weight(.medium))
                .foregroundStyle(Theme.secondaryText)
            }
            .buttonStyle(.plain)
          }

          ScrollView(.vertical, showsIndicators: true) {
            LazyVGrid(
              columns: [GridItem(.adaptive(minimum: 300, maximum: 520), spacing: 12)],
              spacing: 10
            ) {
              ForEach(items) { item in
                HomeHistoryCard(item: item) {
                  model.playHistoryItem(item)
                }
              }
            }
          }
          .frame(maxHeight: 190)
        }
        .padding(.horizontal, 28)
        .padding(.top, 14)
        .padding(.bottom, 18)
        .peacockGlass(Rectangle())
        .overlay(alignment: .top) {
          Rectangle()
            .fill(Theme.surfaceBorder)
            .frame(height: 1)
        }
        .transition(.move(edge: .bottom).combined(with: .opacity))
      }
    }
  }
}

private struct DockPluginTile: View {
  let brand: PluginBrand
  let isSelected: Bool
  let action: () -> Void

  @State private var isHovered = false

  var body: some View {
    let brandColor = Color(hex: brand.primaryHex)
    let deepTint = Color(hex: brand.secondaryHex)
    let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
    let elevated = isSelected || isHovered

    VStack(spacing: 6) {
      Button(action: action) {
        ZStack {
          LinearGradient(
            colors: [
              deepTint.opacity(0.92),
              Color(hex: 0x1A2F35)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
          )

          RadialGradient(
            colors: [
              brandColor.opacity(elevated ? 0.36 : 0.18),
              Color.clear
            ],
            center: .center,
            startRadius: 6,
            endRadius: 110
          )

          Text(brand.wordmark)
            .font(.system(size: 36, weight: .black, design: .rounded))
            .tracking(-0.8)
            .lineLimit(1)
            .minimumScaleFactor(0.42)
            .padding(.horizontal, 14)
            .foregroundStyle(brandColor)
            .shadow(color: brandColor.opacity(elevated ? 0.56 : 0.30), radius: elevated ? 14 : 8, y: 2)
        }
        .frame(width: 152, height: 90)
        .clipShape(shape)
        .overlay(
          shape.stroke(
            isSelected
              ? Theme.silkBright.opacity(0.92)
              : brandColor.opacity(isHovered ? 0.65 : 0.32),
            lineWidth: isSelected ? 2.0 : (isHovered ? 1.4 : 1.0)
          )
        )
        .shadow(
          color: isSelected ? Theme.silk.opacity(0.24) : brandColor.opacity(isHovered ? 0.28 : 0.10),
          radius: elevated ? 16 : 8,
          y: elevated ? 6 : 3
        )
        .offset(y: isSelected ? -4 : (isHovered ? -2 : 0))
        .scaleEffect(isSelected ? 1.05 : (isHovered ? 1.025 : 1.0))
        .animation(.spring(response: 0.24, dampingFraction: 0.80), value: isSelected)
        .animation(.spring(response: 0.24, dampingFraction: 0.80), value: isHovered)
        .contentShape(shape)
      }
      .buttonStyle(.plain)
      .onHover { isHovered = $0 }

      Circle()
        .fill(Theme.silkBright.opacity(isSelected ? 0.92 : 0.0))
        .frame(width: 5, height: 5)
        .animation(.easeInOut(duration: 0.18), value: isSelected)
    }
  }
}

private struct DockUtilityButton: View {
  let icon: String
  let helpText: String
  var active: Bool = false
  let action: () -> Void

  @State private var isHovered = false

  var body: some View {
    Button(action: action) {
      Image(systemName: icon)
        .font(.system(size: 12.5, weight: active ? .semibold : .regular))
        .foregroundStyle(active ? Theme.accent : (isHovered ? Theme.primaryText : Theme.secondaryText))
        .frame(width: 28, height: 26)
        .background(
          Capsule(style: .continuous)
            .fill(active ? Theme.activeBadgeBg : (isHovered ? Theme.pillBg : Color.clear))
        )
    }
    .buttonStyle(.plain)
    .help(helpText)
    .onHover { isHovered = $0 }
  }
}

private struct HomeHistoryCard: View {
  let item: HistoryItem
  let action: () -> Void

  @State private var isHovered = false

  var body: some View {
    Button(action: action) {
      let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
      VStack(alignment: .leading, spacing: 7) {
        HStack(spacing: 10) {
          Image(systemName: item.isFinished ? "checkmark.circle" : "play.circle.fill")
            .font(.system(size: 15))
            .foregroundStyle(isHovered ? Theme.accent : Theme.secondaryText)

          VStack(alignment: .leading, spacing: 2) {
            Text(item.displayName)
              .font(.callout.weight(.medium))
              .foregroundStyle(Theme.primaryText)
              .lineLimit(1)

            Text(subtitleText)
              .font(.caption.monospacedDigit())
              .foregroundStyle(Theme.secondaryText)
              .lineLimit(1)
          }
          .frame(maxWidth: .infinity, alignment: .leading)
        }

        if item.progress > 0.01 && !item.isFinished {
          GeometryReader { geo in
            ZStack(alignment: .leading) {
              Capsule()
                .fill(Theme.sliderTrack)
              Capsule()
                .fill(Theme.sliderFill)
                .frame(width: max(4, geo.size.width * item.progress))
            }
          }
          .frame(height: 2.5)
        }
      }
      .padding(.horizontal, 12)
      .padding(.vertical, 10)
      .background(
        shape.fill(isHovered ? Theme.pillHoverBg : Theme.pillBg)
      )
      .overlay(
        shape.stroke(isHovered ? Theme.currentRowBorder : Theme.surfaceBorder, lineWidth: 1)
      )
      .contentShape(shape)
    }
    .buttonStyle(.plain)
    .onHover { isHovered = $0 }
  }

  private var subtitleText: String {
    if item.isFinished {
      return "已看完"
    }
    if item.duration > 0 {
      return "续播 \(TimeFormat.string(from: item.lastPosition)) / \(TimeFormat.string(from: item.duration))"
    }
    return "上次观看至 \(TimeFormat.string(from: item.lastPosition))"
  }
}
