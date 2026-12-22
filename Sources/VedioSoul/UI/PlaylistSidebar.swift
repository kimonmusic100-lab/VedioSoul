import SwiftUI

struct PlaylistSidebar: View {
  @Environment(PlayerModel.self) private var model

  private var activeTab: PlaylistTab {
    if model.playlistTab == .chapters && model.chapters.isEmpty {
      return .playlist
    }
    return model.playlistTab
  }

  private var headerTitle: String {
    switch activeTab {
    case .playlist: "播放列表"
    case .history: "播放历史"
    case .chapters: "章节"
    }
  }

  private var countText: String {
    switch activeTab {
    case .history:
      return "\(model.history.count)"
    case .chapters:
      guard !model.chapters.isEmpty else { return "0" }
      let cur = max(0, min(model.currentChapterIndex, model.chapters.count - 1))
      return "\(cur + 1)/\(model.chapters.count)"
    case .playlist:
      guard !model.playlist.isEmpty else { return "0" }
      if model.playlistPos >= 0 && model.playlistPos < model.playlist.count {
        return "\(model.playlistPos + 1)/\(model.playlist.count)"
      }
      return "\(model.playlist.count)"
    }
  }

  var body: some View {
    VStack(spacing: 0) {
      header
      Rectangle()
        .fill(Theme.surfaceBorder)
        .frame(height: 1)

      switch activeTab {
      case .history:
        HistoryTabView()
      case .chapters:
        chaptersBody
      case .playlist:
        listBody
        Rectangle()
          .fill(Theme.surfaceBorder)
          .frame(height: 1)
        footer
      }
    }
    .frame(width: 344)
    .frame(maxHeight: .infinity)
    .contentShape(Rectangle())
    .dropDestination(for: URL.self) { urls, _ in
      guard !urls.isEmpty else { return false }
      model.appendToPlaylist(urls)
      return true
    }
    .onHover { hovering in
      model.setHoveringSidePanel(hovering)
    }
  }

  private var header: some View {
    VStack(spacing: 10) {
      HStack(spacing: 8) {
        Text(headerTitle)
          .font(.system(size: 16, weight: .semibold))
          .foregroundStyle(Theme.primaryText)

        Text(countText)
          .font(.caption2.monospacedDigit().weight(.semibold))
          .foregroundStyle(Theme.secondaryText)
          .padding(.horizontal, 8)
          .padding(.vertical, 2.5)
          .background(Capsule(style: .continuous).fill(Theme.surfaceHigh))

        Spacer()

        Menu {
          if activeTab == .history {
            Toggle(
              "自动断点续播",
              isOn: Binding(
                get: { model.resumePlayback },
                set: { model.resumePlayback = $0 }
              )
            )
            Divider()
            Button("清空历史记录", role: .destructive) {
              model.clearHistory()
            }
            .disabled(model.history.isEmpty)
          } else {
            if model.pluginManager.hasEnabledURLOpener {
              Button("通过插件打开链接…") {
                model.presentPluginURLOpener()
              }
              Divider()
            }
            Toggle(
              "同目录视频自动入列",
              isOn: Binding(
                get: { model.autoLoadSameDirectory },
                set: { model.autoLoadSameDirectory = $0 }
              )
            )
          }
        } label: {
          Image(systemName: "ellipsis.circle")
            .font(.system(size: 14))
            .foregroundStyle(Theme.secondaryText)
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .help(activeTab == .history ? "播放历史选项" : "播放列表选项")
      }
      .frame(height: 22)

      HStack(spacing: 2) {
        EnergySegmentPill(title: "列表 (\(model.playlist.count))", active: activeTab == .playlist) {
          model.playlistTab = .playlist
        }
        EnergySegmentPill(title: "历史 (\(model.history.count))", active: activeTab == .history) {
          model.playlistTab = .history
        }
        if !model.chapters.isEmpty {
          EnergySegmentPill(title: "章节 (\(model.chapters.count))", active: activeTab == .chapters) {
            model.playlistTab = .chapters
          }
        }
      }
      .padding(3)
      .background(Capsule(style: .continuous).fill(Theme.surfaceHigh.opacity(0.65)))
    }
    .padding(.horizontal, 14)
    .padding(.vertical, 12)
  }

  private var chaptersBody: some View {
    ScrollViewReader { proxy in
      ScrollView {
        LazyVStack(spacing: 4) {
          ForEach(model.chapters) { chapter in
            let isCurrent = chapter.index == model.currentChapterIndex
            let rowShape = RoundedRectangle(cornerRadius: 10, style: .continuous)
            Button {
              model.selectChapter(at: chapter.index)
            } label: {
              HStack(spacing: 8) {
                Group {
                  if isCurrent {
                    Image(systemName: "play.fill")
                      .font(.system(size: 10))
                      .foregroundStyle(Theme.accent)
                  } else {
                    Text("\(chapter.index + 1)")
                      .font(.caption.monospacedDigit())
                      .foregroundStyle(Theme.secondaryText)
                  }
                }
                .frame(width: 22, alignment: .center)

                Text(chapter.title)
                  .font(.callout)
                  .fontWeight(isCurrent ? .semibold : .regular)
                  .foregroundStyle(isCurrent ? Theme.accent : Theme.primaryText.opacity(0.88))
                  .lineLimit(2)
                  .multilineTextAlignment(.leading)
                  .frame(maxWidth: .infinity, alignment: .leading)

                Text(TimeFormat.string(from: chapter.time))
                  .font(.caption.monospacedDigit())
                  .foregroundStyle(Theme.secondaryText)
              }
              .padding(.horizontal, 10)
              .padding(.vertical, 7)
              .background(
                rowShape
                  .fill(isCurrent ? Theme.currentRowBg : Color.clear)
                  .overlay(
                    rowShape.stroke(isCurrent ? Theme.currentRowBorder : Color.clear, lineWidth: 1)
                  )
              )
              .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .pointerCursor()
            .id(chapter.id)
          }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 8)
      }
      .onAppear {
        if model.currentChapterIndex >= 0 {
          proxy.scrollTo(model.currentChapterIndex, anchor: .center)
        }
      }
      .onChange(of: model.currentChapterIndex) { _, idx in
        if idx >= 0 {
          withAnimation(.easeInOut(duration: 0.2)) {
            proxy.scrollTo(idx, anchor: .center)
          }
        }
      }
    }
  }

  @ViewBuilder
  private var listBody: some View {
    if model.playlist.isEmpty {
      VStack(spacing: 8) {
        Image(systemName: "list.bullet")
          .font(.system(size: 28, weight: .light))
          .foregroundStyle(Theme.mutedIcon)
        Text("暂无播放项")
          .font(.callout)
          .foregroundStyle(Theme.secondaryText)
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    } else {
      ScrollViewReader { proxy in
        List {
          ForEach(model.playlist) { item in
            PlaylistRowView(
              item: item,
              onSelect: { model.playItem(at: item.index) },
              onRemove: { model.removePlaylistItem(at: item.index) }
            )
            .id(item.id)
            .listRowInsets(EdgeInsets(top: 4, leading: 8, bottom: 4, trailing: 8))
            .listRowBackground(
              RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(item.isCurrent ? Theme.currentRowBg : Color.clear)
                .overlay(
                  RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(item.isCurrent ? Theme.currentRowBorder : Color.clear, lineWidth: 1)
                )
                .padding(.horizontal, 4)
            )
          }
          .onMove { source, destination in
            model.movePlaylistItems(fromOffsets: source, toOffset: destination)
          }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .onAppear {
          scrollToCurrent(proxy)
        }
        .onChange(of: model.playlistPos) { _, _ in
          scrollToCurrent(proxy)
        }
      }
    }
  }

  private var footer: some View {
    HStack(spacing: 8) {
      footerIconButton(icon: "plus", helpText: "添加到播放列表 (⇧⌘O)") {
        model.presentOpenPanel(append: true)
      }

      footerIconButton(
        icon: "shuffle",
        disabled: model.playlist.count <= 1,
        helpText: "随机打乱"
      ) {
        model.shufflePlaylist()
      }

      let isLoopActive = model.loopMode != .none
      footerIconButton(
        icon: model.loopMode.symbolName,
        active: isLoopActive,
        helpText: model.loopMode.label
      ) {
        model.cycleLoopMode()
      }

      Spacer()

      footerIconButton(
        icon: "trash",
        disabled: model.playlist.count <= 1,
        helpText: "清空其余项目"
      ) {
        model.clearPlaylist()
      }
    }
    .padding(.horizontal, 12)
    .padding(.vertical, 9)
  }

  private func footerIconButton(
    icon: String,
    active: Bool = false,
    disabled: Bool = false,
    helpText: String,
    action: @escaping () -> Void
  ) -> some View {
    Button(action: action) {
      Image(systemName: icon)
        .font(.system(size: 13, weight: active ? .semibold : .regular))
        .foregroundStyle(active ? Theme.accent : (disabled ? Theme.mutedIcon : Theme.primaryText))
        .frame(width: 28, height: 28)
        .background(
          Circle()
            .fill(active ? Theme.energyContainer : Theme.pillBg)
        )
        .overlay(
          Circle()
            .stroke(active ? Theme.energyContainerBorder : Color.clear, lineWidth: 1)
        )
        .contentShape(Circle())
    }
    .buttonStyle(SnappyButtonStyle())
    .disabled(disabled)
    .opacity(disabled ? 0.42 : 1.0)
    .pointerCursor(!disabled)
    .help(helpText)
  }

  private func scrollToCurrent(_ proxy: ScrollViewProxy) {
    if let current = model.playlist.first(where: { $0.isCurrent }) {
      withAnimation(.easeInOut(duration: 0.2)) {
        proxy.scrollTo(current.id, anchor: .center)
      }
    }
  }
}

private struct PlaylistRowView: View {
  let item: PlaylistItem
  let onSelect: () -> Void
  let onRemove: () -> Void
  @State private var isHovered = false

  var body: some View {
    HStack(spacing: 8) {
      Group {
        if item.isCurrent {
          Image(systemName: item.isPlaying ? "speaker.wave.2.fill" : "play.fill")
            .font(.system(size: 11))
            .foregroundStyle(Theme.accent)
        } else {
          Text("\(item.index + 1)")
            .font(.caption.monospacedDigit())
            .foregroundStyle(Theme.secondaryText)
        }
      }
      .frame(width: 22, alignment: .center)

      Text(item.displayName)
        .font(.callout)
        .fontWeight(item.isCurrent ? .semibold : .regular)
        .foregroundStyle(item.isCurrent ? Theme.accent : Theme.primaryText.opacity(0.88))
        .lineLimit(2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .help(item.displayName)

      if isHovered {
        Button {
          onRemove()
        } label: {
          Image(systemName: "xmark.circle.fill")
            .font(.system(size: 13))
            .foregroundStyle(Theme.secondaryText)
        }
        .buttonStyle(.plain)
        .pointerCursor()
        .help("从列表移除")
      }
    }
    .padding(.vertical, 3)
    .contentShape(Rectangle())
    .onTapGesture(perform: onSelect)
    .onHover { hovering in
      isHovered = hovering
    }
  }
}
