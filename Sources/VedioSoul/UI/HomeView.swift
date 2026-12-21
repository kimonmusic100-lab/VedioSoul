import SwiftUI

struct HomeView: View {
  @Environment(PlayerModel.self) private var model
  @State private var isHeroHovered: Bool = false

  private var allPlugins: [InstalledPlugin] {
    model.pluginManager.plugins
  }

  private var channelPlugins: [InstalledPlugin] {
    model.pluginManager.enabledChannelPlugins
  }

  private var isPluginsExpanded: Bool {
    model.pluginManager.isHomePluginsExpanded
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
          bottomDockArea(showExpandToggle: !allPlugins.isEmpty)
        } else if !allPlugins.isEmpty {
          pluginsExpandButton
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)

      if isPluginsExpanded {
        allPluginsOverlay
          .zIndex(8)
          .transition(.move(edge: .bottom).combined(with: .opacity))
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .animation(.spring(response: 0.34, dampingFraction: 0.86), value: isPluginsExpanded)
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
          .pointerCursor()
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

  private func bottomDockArea(showExpandToggle: Bool) -> some View {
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
      .padding(.bottom, showExpandToggle ? 12 : 26)

      if showExpandToggle {
        pluginsExpandButton
      }
    }
  }

  private var pluginsExpandButton: some View {
    Button {
      withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
        model.pluginManager.isHomePluginsExpanded = true
      }
    } label: {
      Image(systemName: "chevron.up")
        .font(.system(size: 11, weight: .semibold))
        .foregroundStyle(Theme.secondaryText)
        .frame(width: 44, height: 22)
        .peacockGlass(Capsule(style: .continuous))
        .overlay(
          Capsule(style: .continuous)
            .stroke(Theme.surfaceBorder, lineWidth: 1)
        )
        .contentShape(Capsule(style: .continuous))
    }
    .buttonStyle(SnappyButtonStyle())
    .pointerCursor()
    .help("展开全部插件")
    .padding(.bottom, 12)
  }

  private var allPluginsOverlay: some View {
    VStack(spacing: 0) {
      VStack(spacing: 14) {
        Button {
          withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
            model.pluginManager.isHomePluginsExpanded = false
          }
        } label: {
          Image(systemName: "chevron.down")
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
        .help("收起全部插件 (Esc)")

        HStack(alignment: .center, spacing: 10) {
          HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("全部插件")
              .font(.title3.weight(.semibold))
              .foregroundStyle(Theme.silkBright)
            Text("共 \(allPlugins.count) 个")
              .font(.caption)
              .foregroundStyle(Theme.mutedIcon)
          }
          Spacer()
          MonochromeActionButton(title: "管理插件") {
            model.pluginManager.isHomePluginsExpanded = false
            model.togglePlugins()
          }
        }
      }
      .padding(.horizontal, 32)
      .padding(.top, model.isFullscreen ? 14 : 34)
      .padding(.bottom, 18)

      ScrollView(.vertical, showsIndicators: true) {
        LazyVGrid(
          columns: [GridItem(.adaptive(minimum: 184, maximum: 230), spacing: 20)],
          spacing: 22
        ) {
          ForEach(allPlugins) { plugin in
            HomePluginGridTile(plugin: plugin) {
              if plugin.isEnabled && plugin.manifest.capabilities.contains(.channel) {
                model.pluginManager.isHomePluginsExpanded = false
                model.pluginManager.openChannel(plugin.id)
              } else if plugin.isEnabled && plugin.manifest.capabilities.contains(.urlOpener) {
                model.pluginManager.isHomePluginsExpanded = false
                model.presentPluginURLOpener()
              } else if !plugin.isEnabled {
                model.pluginManager.setEnabled(true, for: plugin.id)
              }
            }
            .contextMenu {
              if plugin.isEnabled && plugin.manifest.capabilities.contains(.channel) {
                Button("进入") {
                  model.pluginManager.isHomePluginsExpanded = false
                  model.pluginManager.openChannel(plugin.id)
                }
                Button("刷新内容") {
                  model.pluginManager.refresh(pluginID: plugin.id)
                }
                Divider()
              }
              Button(plugin.isEnabled ? "停用插件" : "启用插件") {
                model.pluginManager.setEnabled(!plugin.isEnabled, for: plugin.id)
              }
              Button("移除插件", role: .destructive) {
                model.pluginManager.removePlugin(id: plugin.id)
              }
            }
          }
        }
        .padding(.horizontal, 32)
        .padding(.bottom, 32)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(Theme.peacockDeep.opacity(0.92))
    .peacockGlass(Rectangle())
    .overlay(alignment: .top) {
      Rectangle()
        .fill(Theme.surfaceBorder)
        .frame(height: 1)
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
      .pointerCursor()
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
        .contentShape(Capsule(style: .continuous))
    }
    .buttonStyle(SnappyButtonStyle())
    .pointerCursor()
    .help(helpText)
    .onHover { isHovered = $0 }
  }
}

private struct HomePluginGridTile: View {
  let plugin: InstalledPlugin
  let action: () -> Void

  @State private var isHovered = false

  var body: some View {
    let brand = plugin.manifest.effectiveBrand
    let brandColor = Color(hex: brand.primaryHex)
    let deepTint = Color(hex: brand.secondaryHex)
    let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)

    Button(action: action) {
      VStack(alignment: .leading, spacing: 8) {
        ZStack {
          LinearGradient(
            colors: [
              deepTint.opacity(plugin.isEnabled ? 0.92 : 0.45),
              Color(hex: 0x1A2F35).opacity(plugin.isEnabled ? 1.0 : 0.6)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
          )

          RadialGradient(
            colors: [
              brandColor.opacity(plugin.isEnabled ? (isHovered ? 0.34 : 0.18) : 0.08),
              Color.clear
            ],
            center: .center,
            startRadius: 8,
            endRadius: 120
          )

          Text(brand.wordmark)
            .font(.system(size: 34, weight: .black, design: .rounded))
            .tracking(-0.8)
            .lineLimit(1)
            .minimumScaleFactor(0.42)
            .padding(.horizontal, 16)
            .foregroundStyle(brandColor.opacity(plugin.isEnabled ? 1.0 : 0.45))
            .shadow(color: brandColor.opacity(plugin.isEnabled ? (isHovered ? 0.52 : 0.28) : 0.0), radius: isHovered ? 14 : 8, y: 2)

          if !plugin.isEnabled {
            VStack {
              HStack {
                Spacer()
                Text("已停用")
                  .font(.caption2.weight(.medium))
                  .foregroundStyle(Theme.secondaryText)
                  .padding(.horizontal, 7)
                  .padding(.vertical, 2.5)
                  .background(Color(hex: 0x122327).opacity(0.82), in: Capsule())
                  .padding(8)
              }
              Spacer()
            }
          }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 110)
        .clipShape(shape)
        .overlay(
          shape.stroke(
            isHovered ? Theme.silkBright.opacity(0.75) : brandColor.opacity(plugin.isEnabled ? 0.32 : 0.16),
            lineWidth: isHovered ? 1.6 : 1.0
          )
        )
        .shadow(
          color: isHovered ? brandColor.opacity(0.24) : Color(hex: 0x0A1518).opacity(0.32),
          radius: isHovered ? 16 : 8,
          y: isHovered ? 6 : 3
        )
        .scaleEffect(isHovered ? 1.025 : 1.0)
        .offset(y: isHovered ? -2 : 0)
        .animation(.spring(response: 0.24, dampingFraction: 0.80), value: isHovered)

        HStack(alignment: .firstTextBaseline, spacing: 6) {
          Text(plugin.manifest.name)
            .font(.callout.weight(.medium))
            .foregroundStyle(plugin.isEnabled ? Theme.primaryText : Theme.mutedIcon)
            .lineLimit(1)
          Spacer()
          Text("v\(plugin.manifest.version)")
            .font(.caption2.monospacedDigit())
            .foregroundStyle(Theme.mutedIcon)
        }
        .padding(.horizontal, 2)
      }
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .pointerCursor()
    .onHover { isHovered = $0 }
  }
}
