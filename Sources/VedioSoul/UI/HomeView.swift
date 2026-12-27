import SwiftUI

struct HomeView: View {
  @Environment(PlayerModel.self) private var model
  var isDropTargeted: Bool = false

  @State private var isHeroHovered: Bool = false
  @State private var isPrimaryCTAHovered: Bool = false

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

  private var isCoverFlowSelected: Bool {
    selectedPlugin?.manifest.effectiveHomePreviewStyle == .coverFlow
  }

  private var coverFlowItems: [PluginVideoItem] {
    guard isCoverFlowSelected, let plugin = selectedPlugin else { return [] }
    return model.pluginManager.homePreviewItems(for: plugin)
  }

  private var featuredVideo: PluginVideoItem? {
    guard let plugin = selectedPlugin, !isCoverFlowSelected else { return nil }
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

        if isCoverFlowSelected && !coverFlowItems.isEmpty && !isPluginsExpanded,
           let plugin = selectedPlugin {
          HomeCoverFlowView(items: coverFlowItems) { item in
            model.pluginManager.openChannel(plugin.id, resetBrowse: false)
            model.openOrPlayPluginItem(item, from: plugin)
          }
          .id(plugin.id)
          .transition(.opacity.combined(with: .scale(scale: 0.97)))
          Spacer(minLength: 16)
        } else if featuredVideo == nil && !isPluginsExpanded {
          centerActionStage
          Spacer(minLength: 16)
        }

        bottomDockArea(showExpandToggle: !allPlugins.isEmpty)
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)

      if isDropTargeted {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
          .stroke(Theme.energyBeamGradient, lineWidth: 2)
          .padding(10)
          .shadow(color: Theme.energyBlue.opacity(0.45), radius: 14)
          .allowsHitTesting(false)
          .transition(.opacity)
      }

      if isPluginsExpanded {
        allPluginsOverlay
          .zIndex(8)
          .transition(.move(edge: .bottom).combined(with: .opacity))
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .animation(.spring(response: 0.34, dampingFraction: 0.86), value: isPluginsExpanded)
    .animation(.easeInOut(duration: 0.2), value: isDropTargeted)
  }

  private var backdropLayer: some View {
    GeometryReader { geo in
      ZStack {
        EnergyFieldBackdrop(isEnergized: isDropTargeted || isPrimaryCTAHovered)

        if let hero = featuredVideo {
          ZStack {
            PluginImageView(url: hero.parsedHeroImageURL)
              .id(hero.id)
              .frame(width: geo.size.width, height: geo.size.height)
              .clipped()

            LinearGradient(
              colors: [
                Theme.mediaScrim.opacity(0.66),
                Theme.mediaScrim.opacity(0.18),
                Color.clear
              ],
              startPoint: .top,
              endPoint: .center
            )

            LinearGradient(
              colors: [
                Color.clear,
                Theme.mediaScrim.opacity(0.70),
                Theme.canvas.opacity(0.95)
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
                .foregroundStyle(Theme.onMediaText)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .shadow(color: Theme.mediaScrim.opacity(0.78), radius: 10, y: 2)

              if isHeroHovered {
                HStack(spacing: 6) {
                  Image(systemName: "play.fill")
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.accent)
                  Text(hero.resolvedPresenter)
                    .font(.caption.weight(.medium))
                }
                .foregroundStyle(Theme.primaryText)
                .padding(.horizontal, 10)
                .padding(.vertical, 4.5)
                .energySurface(Capsule(style: .continuous), style: .floating)
                .overlay(
                  Capsule(style: .continuous)
                    .stroke(Theme.surfaceBorderStrong, lineWidth: 1)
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
          HStack(spacing: 9) {
            VedioSoulLogoMark(size: 18)
            Text("VedioSoul")
              .font(.system(size: 20, weight: .semibold))
              .tracking(-0.4)
              .foregroundStyle(Theme.primaryText)
          }
        }
      }
      .padding(.leading, 28)
      .padding(.top, model.isFullscreen ? 18 : 38)

      Spacer(minLength: 16)

      let isSidePanelOpen = model.activePanel != .none
      topUtilityCapsule
        .padding(.trailing, 20)
        .padding(.top, model.isFullscreen ? 16 : 36)
        .opacity(isSidePanelOpen ? 0 : 1)
        .scaleEffect(isSidePanelOpen ? 0.92 : 1.0, anchor: .trailing)
        .offset(x: isSidePanelOpen ? 10 : 0)
        .allowsHitTesting(!isSidePanelOpen)
        .animation(.spring(response: 0.30, dampingFraction: 0.86), value: isSidePanelOpen)
    }
  }

  private var topUtilityCapsule: some View {
    HStack(spacing: 4) {
      DockUtilityButton(icon: "folder", helpText: "打开本地文件 (⌘O)") {
        model.presentOpenPanel(append: false)
      }
      DockUtilityButton(
        icon: "list.bullet",
        helpText: "播放列表与历史 (⌘L)",
        active: model.isPlaylistVisible
      ) {
        model.togglePlaylist()
      }
      DockUtilityButton(
        icon: model.appearanceMode.toggleIcon,
        helpText: model.appearanceMode.toggleTooltip
      ) {
        withAnimation(.easeInOut(duration: 0.25)) {
          model.toggleAppearanceMode(showOSD: false)
        }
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
    .energySurface(Capsule(style: .continuous), style: .floating)
    .overlay(
      Capsule(style: .continuous)
        .stroke(Theme.surfaceBorder, lineWidth: 0.75)
    )
    .shadow(color: Theme.shadowColor, radius: 8, y: 2)
  }

  private var centerActionStage: some View {
    VStack(spacing: 14) {
      let ctaShape = Capsule(style: .continuous)
      Button {
        model.presentOpenPanel(append: false)
      } label: {
        HStack(spacing: 8) {
          Image(systemName: "play.fill")
            .font(.system(size: 12, weight: .semibold))
          Text("打开视频")
            .font(.system(size: 14.5, weight: .semibold))
        }
        .foregroundStyle(Theme.primaryActionInk)
        .padding(.horizontal, 24)
        .frame(height: 46)
        .background(ctaShape.fill(Theme.primaryActionFill))
        .overlay(
          ctaShape
            .stroke(
              isPrimaryCTAHovered ? Theme.energySpectrumGradient : LinearGradient(colors: [Color.clear], startPoint: .leading, endPoint: .trailing),
              lineWidth: isPrimaryCTAHovered ? 1.5 : 0
            )
            .padding(-2)
        )
        .shadow(
          color: isPrimaryCTAHovered ? Theme.energyBlue.opacity(0.32) : Theme.shadowColor,
          radius: isPrimaryCTAHovered ? 12 : 8,
          y: 2
        )
        .scaleEffect(isPrimaryCTAHovered ? 1.025 : 1.0)
        .contentShape(ctaShape)
        .animation(.spring(response: 0.26, dampingFraction: 0.80), value: isPrimaryCTAHovered)
      }
      .buttonStyle(SnappyButtonStyle())
      .pointerCursor()
      .onHover { isPrimaryCTAHovered = $0 }
    }
  }

  private func bottomDockArea(showExpandToggle: Bool) -> some View {
    let dockShape = RoundedRectangle(cornerRadius: 28, style: .continuous)

    return VStack(spacing: 0) {
      ScrollView(.horizontal, showsIndicators: false) {
        HStack(alignment: .top, spacing: 16) {
          ForEach(channelPlugins) { plugin in
            let isSelected = selectedPlugin?.id == plugin.id
            DockPluginTile(plugin: plugin, isSelected: isSelected) {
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

          DockAddPluginTile {
            model.presentImportPluginPanel()
          }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .energySurface(dockShape, style: .dock)
      .clipShape(dockShape)
      .overlay(
        dockShape.stroke(Theme.surfaceBorder, lineWidth: 0.75)
      )
      .shadow(color: Theme.shadowColor, radius: 10, y: 3)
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
        .foregroundStyle(Theme.primaryText)
        .frame(width: 44, height: 22)
        .energySurface(Capsule(style: .continuous), style: .floating)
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
        .help("收起全部插件 (Esc)")

        HStack(alignment: .center, spacing: 10) {
          HStack(alignment: .center, spacing: 8) {
            Text("全部插件")
              .font(.title3.weight(.semibold))
              .foregroundStyle(Theme.primaryText)
            Text("\(allPlugins.count)")
              .font(.caption2.monospacedDigit().weight(.semibold))
              .foregroundStyle(Theme.secondaryText)
              .padding(.horizontal, 8)
              .padding(.vertical, 2.5)
              .background(Capsule(style: .continuous).fill(Theme.surfaceHigh))
          }
          Spacer()
          EnergyActionButton(title: "管理插件") {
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
    .energySurface(Rectangle(), style: .panel)
    .overlay(alignment: .top) {
      Rectangle()
        .fill(Theme.surfaceBorder)
        .frame(height: 1)
    }
  }
}

private struct PluginBrandTileCanvas: View {
  let plugin: InstalledPlugin
  let isLight: Bool
  let elevated: Bool
  var isEnabled: Bool = true
  var logoSize: CGFloat = 50
  var circleSize: CGFloat = 92
  var circleOffset: CGSize = CGSize(width: 24, height: 14)
  var blurRadius: CGFloat = 18

  var body: some View {
    let brand = plugin.manifest.effectiveBrand
    let brandColor = Color(hex: brand.primaryHex)
    let secondaryColor = Color(hex: brand.secondaryHex)
    let primaryPlaneAlpha = isEnabled ? (isLight ? (elevated ? 0.30 : 0.18) : (elevated ? 0.32 : 0.18)) : 0.08
    let secondaryPlaneAlpha = isEnabled ? (isLight ? (elevated ? 0.22 : 0.12) : (elevated ? 0.34 : 0.20)) : 0.08

    ZStack {
      (isLight ? Color(hex: 0xFFFFFF).opacity(0.46) : Color(hex: 0x161820).opacity(0.68))
        .opacity(isEnabled ? 1.0 : 0.60)

      Circle()
        .fill(brandColor.opacity(primaryPlaneAlpha))
        .frame(width: circleSize, height: circleSize)
        .offset(x: -circleOffset.width, y: -circleOffset.height)
        .blur(radius: blurRadius)

      Circle()
        .fill(secondaryColor.opacity(secondaryPlaneAlpha))
        .frame(width: circleSize - 6, height: circleSize - 6)
        .offset(x: circleOffset.width + 2, y: circleOffset.height + 4)
        .blur(radius: blurRadius)

      PluginLogoView(plugin: plugin, size: logoSize)
        .opacity(isEnabled ? 1.0 : 0.42)
        .shadow(
          color: isEnabled ? brandColor.opacity(elevated ? 0.26 : 0.12) : .clear,
          radius: elevated ? 8 : 4,
          y: 1
        )
    }
  }
}

private struct DockPluginTile: View {
  @Environment(\.colorScheme) private var colorScheme
  let plugin: InstalledPlugin
  let isSelected: Bool
  let action: () -> Void

  @State private var isHovered = false

  var body: some View {
    let isLight = colorScheme == .light
    let brand = plugin.manifest.effectiveBrand
    let brandColor = Color(hex: brand.primaryHex)
    let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
    let elevated = isSelected || isHovered

    VStack(spacing: 7) {
      Button(action: action) {
        PluginBrandTileCanvas(
          plugin: plugin,
          isLight: isLight,
          elevated: elevated,
          logoSize: 48,
          circleSize: 108,
          circleOffset: CGSize(width: 32, height: 16),
          blurRadius: 16
        )
        .frame(width: 148, height: 84)
        .clipShape(shape)
        .overlay(
          shape.stroke(
            isSelected
              ? Theme.accent.opacity(0.88)
              : (isHovered ? Theme.surfaceBorderStrong : Theme.surfaceBorder),
            lineWidth: isSelected ? 1.5 : 0.75
          )
        )
        .shadow(
          color: isSelected ? Theme.energyBlue.opacity(0.20) : (isHovered ? brandColor.opacity(0.16) : Theme.shadowColor),
          radius: elevated ? 9 : 3,
          y: elevated ? 3 : 1
        )
        .offset(y: isSelected ? -2 : (isHovered ? -1 : 0))
        .scaleEffect(isSelected ? 1.02 : (isHovered ? 1.01 : 1.0))
        .animation(.spring(response: 0.24, dampingFraction: 0.80), value: isSelected)
        .animation(.spring(response: 0.24, dampingFraction: 0.80), value: isHovered)
        .contentShape(shape)
      }
      .buttonStyle(.plain)
      .pointerCursor()
      .onHover { isHovered = $0 }

      Text(plugin.manifest.name)
        .font(.system(size: 12.5, weight: isSelected ? .semibold : .medium))
        .foregroundStyle(elevated ? Theme.primaryText : Theme.secondaryText)
        .lineLimit(1)
        .frame(maxWidth: 148)

      Capsule(style: .continuous)
        .fill(isSelected ? Theme.accent : Color.clear)
        .frame(width: isSelected ? 16 : 5, height: 3)
        .animation(.spring(response: 0.24, dampingFraction: 0.82), value: isSelected)
    }
  }
}

private struct DockAddPluginTile: View {
  @Environment(\.colorScheme) private var colorScheme
  let action: () -> Void

  @State private var isHovered = false

  var body: some View {
    let isLight = colorScheme == .light
    let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
    let fillColor = isLight
      ? Color.white.opacity(isHovered ? 0.58 : 0.38)
      : Color(hex: 0x161820).opacity(isHovered ? 0.78 : 0.56)

    Button(action: action) {
      ZStack {
        shape.fill(fillColor)

        Image(systemName: "plus")
          .font(.system(size: 24, weight: .light))
          .foregroundStyle(isHovered ? Theme.primaryText : Theme.secondaryText)
          .scaleEffect(isHovered ? 1.06 : 1.0)
      }
      .frame(width: 148, height: 84)
      .clipShape(shape)
      .overlay(
        shape.stroke(
          isHovered ? Theme.surfaceBorderStrong : Theme.surfaceBorder,
          lineWidth: 0.75
        )
      )
      .shadow(
        color: Theme.shadowColor,
        radius: isHovered ? 9 : 3,
        y: isHovered ? 3 : 1
      )
      .offset(y: isHovered ? -1 : 0)
      .scaleEffect(isHovered ? 1.01 : 1.0)
      .animation(.spring(response: 0.24, dampingFraction: 0.80), value: isHovered)
      .contentShape(shape)
    }
    .buttonStyle(.plain)
    .pointerCursor()
    .help("导入插件")
    .onHover { isHovered = $0 }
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
        .foregroundStyle(active ? Theme.accent : (isHovered ? Theme.brightText : Theme.primaryText))
        .frame(width: 30, height: 28)
        .background(
          Circle()
            .fill(active ? Theme.energyContainer : (isHovered ? Theme.pillHoverBg : Color.clear))
        )
        .overlay(
          Circle()
            .stroke(active ? Theme.energyContainerBorder : Color.clear, lineWidth: 1)
        )
        .contentShape(Circle())
    }
    .buttonStyle(SnappyButtonStyle())
    .pointerCursor()
    .help(helpText)
    .onHover { isHovered = $0 }
  }
}

private struct HomePluginGridTile: View {
  @Environment(\.colorScheme) private var colorScheme
  let plugin: InstalledPlugin
  let action: () -> Void

  @State private var isHovered = false

  var body: some View {
    let isLight = colorScheme == .light
    let brand = plugin.manifest.effectiveBrand
    let brandColor = Color(hex: brand.primaryHex)
    let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)

    Button(action: action) {
      VStack(alignment: .leading, spacing: 8) {
        ZStack {
          PluginBrandTileCanvas(
            plugin: plugin,
            isLight: isLight,
            elevated: isHovered,
            isEnabled: plugin.isEnabled,
            logoSize: 56,
            circleSize: 122,
            circleOffset: CGSize(width: 34, height: 18),
            blurRadius: 18
          )

          if !plugin.isEnabled {
            VStack {
              HStack {
                Spacer()
                Text("已停用")
                  .font(.caption2.weight(.medium))
                  .foregroundStyle(Theme.secondaryText)
                  .padding(.horizontal, 8)
                  .padding(.vertical, 2.5)
                  .background(
                    isLight ? Theme.surfaceHigh.opacity(0.92) : Theme.mediaScrim.opacity(0.82),
                    in: Capsule()
                  )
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
            isHovered ? Theme.surfaceBorderStrong : Theme.surfaceBorder,
            lineWidth: isHovered ? 1.0 : 0.75
          )
        )
        .shadow(
          color: isHovered ? brandColor.opacity(0.12) : Theme.shadowColor,
          radius: isHovered ? 8 : 3,
          y: isHovered ? 2 : 1
        )
        .scaleEffect(isHovered ? 1.012 : 1.0)
        .offset(y: isHovered ? -1 : 0)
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
