import SwiftUI

struct HistoryTabView: View {
  @Environment(PlayerModel.self) private var model
  @State private var searchText: String = ""

  private var filteredItems: [HistoryItem] {
    let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    guard !query.isEmpty else { return model.history }
    return model.history.filter {
      $0.displayName.lowercased().contains(query) || $0.path.lowercased().contains(query)
    }
  }

  var body: some View {
    VStack(spacing: 0) {
      searchBar
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
      listBody
    }
  }

  private var searchBar: some View {
    let pillShape = Capsule(style: .continuous)
    return HStack(spacing: 7) {
      Image(systemName: "magnifyingglass")
        .font(.system(size: 12))
        .foregroundStyle(Theme.secondaryText)
      TextField("搜索历史…", text: $searchText)
        .textFieldStyle(.plain)
        .font(.caption)
        .foregroundStyle(Theme.primaryText)
      if !searchText.isEmpty {
        Button {
          searchText = ""
        } label: {
          Image(systemName: "xmark.circle.fill")
            .font(.system(size: 12))
            .foregroundStyle(Theme.secondaryText)
        }
        .buttonStyle(.plain)
        .pointerCursor()
      }
    }
    .padding(.horizontal, 11)
    .padding(.vertical, 7)
    .background(
      pillShape
        .fill(Theme.surfaceHigh)
        .overlay(
          pillShape.stroke(Theme.surfaceBorder, lineWidth: 1)
        )
    )
  }

  @ViewBuilder
  private var listBody: some View {
    if filteredItems.isEmpty {
      VStack(spacing: 8) {
        Image(systemName: "clock.arrow.circlepath")
          .font(.system(size: 28, weight: .light))
          .foregroundStyle(Theme.mutedIcon)
        Text(model.history.isEmpty ? "暂无播放历史" : "无匹配记录")
          .font(.callout)
          .foregroundStyle(Theme.secondaryText)
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    } else {
      ScrollView {
        LazyVStack(spacing: 4) {
          ForEach(filteredItems) { item in
            HistoryRowView(
              item: item,
              onPlay: { model.playHistoryItem(item) },
              onPlayFromBeginning: { model.playHistoryItem(item, fromBeginning: true) },
              onRevealInFinder: { model.revealInFinder(item) },
              onRemove: { model.removeHistoryItem(item) }
            )
          }
        }
        .padding(.horizontal, 8)
        .padding(.bottom, 10)
      }
    }
  }
}

private struct HistoryRowView: View {
  let item: HistoryItem
  let onPlay: () -> Void
  let onPlayFromBeginning: () -> Void
  let onRevealInFinder: () -> Void
  let onRemove: () -> Void

  @State private var isHovered = false

  private var statusText: String {
    if !item.fileExists {
      return "文件不存在"
    }
    if item.isFinished {
      return "已看完"
    }
    if item.duration > 0 {
      return "已播 \(TimeFormat.string(from: item.lastPosition)) / \(TimeFormat.string(from: item.duration))"
    }
    return "已播 \(TimeFormat.string(from: item.lastPosition))"
  }

  private var relativeTimeText: String {
    let formatter = RelativeDateTimeFormatter()
    formatter.locale = Locale(identifier: "zh_CN")
    formatter.unitsStyle = .abbreviated
    return formatter.localizedString(for: item.lastPlayedAt, relativeTo: Date())
  }

  var body: some View {
    let rowShape = RoundedRectangle(cornerRadius: 12, style: .continuous)

    VStack(alignment: .leading, spacing: 5) {
      HStack(alignment: .top, spacing: 6) {
        Text(item.displayName)
          .font(.callout)
          .foregroundStyle(item.fileExists ? Theme.primaryText : Theme.mutedIcon)
          .lineLimit(2)
          .frame(maxWidth: .infinity, alignment: .leading)
          .help(item.path)

        if isHovered {
          Button(action: onRemove) {
            Image(systemName: "xmark.circle.fill")
              .font(.system(size: 13))
              .foregroundStyle(Theme.secondaryText)
          }
          .buttonStyle(.plain)
          .pointerCursor()
          .help("删除记录")
        }
      }

      HStack(spacing: 6) {
        Text(statusText)
          .font(.caption2.monospacedDigit())
          .foregroundStyle(Theme.secondaryText)
        Spacer()
        Text(relativeTimeText)
          .font(.caption2)
          .foregroundStyle(Theme.mutedIcon)
      }

      GeometryReader { geo in
        let width = max(geo.size.width, 1)
        ZStack(alignment: .leading) {
          Capsule()
            .fill(Theme.sliderTrack)
            .frame(height: 2.5)
          Capsule()
            .fill(Theme.energyBeamGradient)
            .frame(width: width * item.progress, height: 2.5)
        }
      }
      .frame(height: 3)
    }
    .padding(.horizontal, 10)
    .padding(.vertical, 8)
    .background(
      rowShape.fill(isHovered ? Theme.pillBg : Color.clear)
    )
    .contentShape(Rectangle())
    .onTapGesture {
      if item.fileExists {
        onPlay()
      }
    }
    .onHover { hovering in
      isHovered = hovering
    }
    .contextMenu {
      Button("继续播放", action: onPlay)
        .disabled(!item.fileExists)
      Button("从头播放", action: onPlayFromBeginning)
        .disabled(!item.fileExists)
      if !item.path.contains("://") {
        Button("在访达中显示", action: onRevealInFinder)
          .disabled(!item.fileExists)
      }
      Divider()
      Button("删除记录", role: .destructive, action: onRemove)
    }
  }
}
