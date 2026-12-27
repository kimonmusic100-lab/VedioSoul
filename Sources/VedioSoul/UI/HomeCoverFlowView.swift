import AppKit
import SwiftUI

struct HomeCoverFlowView: View {
  let items: [PluginVideoItem]
  let onOpen: (PluginVideoItem) -> Void

  @State private var selectedIndex: Int = 0
  @State private var isHovered: Bool = false
  @State private var scrollAccumulator: CGFloat = 0
  @State private var scrollMonitor: Any? = nil
  @State private var itemCount: Int = 0

  private var safeIndex: Int {
    guard !items.isEmpty else { return 0 }
    return max(0, min(selectedIndex, items.count - 1))
  }

  var body: some View {
    if items.isEmpty {
      EmptyView()
    } else {
      let activeItem = items[safeIndex]
      VStack(spacing: 16) {
        ZStack {
          ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
            let offset = index - safeIndex
            if abs(offset) <= 4 {
              CoverFlowCard(
                item: item,
                offset: offset,
                isCenter: offset == 0
              ) {
                if offset == 0 {
                  onOpen(item)
                } else {
                  withAnimation(.spring(response: 0.40, dampingFraction: 0.84)) {
                    selectedIndex = index
                  }
                }
              }
              .zIndex(Double(100 - abs(offset)))
            }
          }

          if items.count > 1 && isHovered {
            HStack {
              arrowButton(symbol: "chevron.left", disabled: safeIndex <= 0) {
                step(-1)
              }
              Spacer()
              arrowButton(symbol: "chevron.right", disabled: safeIndex >= items.count - 1) {
                step(1)
              }
            }
            .padding(.horizontal, 28)
            .transition(.opacity)
          }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 204)
        .contentShape(Rectangle())
        .onHover { hovering in
          withAnimation(.easeOut(duration: 0.16)) {
            isHovered = hovering
          }
        }

        VStack(spacing: 4) {
          Text(activeItem.title)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(Theme.primaryText)
            .lineLimit(1)
            .frame(maxWidth: 420)
          if let subtitle = coverFlowSubtitle(for: activeItem) {
            Text(subtitle)
              .font(.system(size: 12, weight: .regular))
              .foregroundStyle(Theme.secondaryText)
              .lineLimit(1)
          }
        }
        .animation(.easeOut(duration: 0.18), value: activeItem.id)
      }
      .onAppear {
        itemCount = items.count
        selectedIndex = min(safeIndex, max(0, items.count - 1))
        installScrollMonitor()
      }
      .onDisappear {
        removeScrollMonitor()
      }
      .onChange(of: items.count) { _, newCount in
        itemCount = newCount
        if newCount == 0 {
          selectedIndex = 0
        } else if selectedIndex >= newCount {
          selectedIndex = newCount - 1
        }
      }
    }
  }

  private func coverFlowSubtitle(for item: PluginVideoItem) -> String? {
    let trimmed = item.presenter?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    guard !trimmed.isEmpty else { return nil }
    let lower = trimmed.lowercased()
    if lower.hasPrefix("http://") || lower.hasPrefix("https://") {
      return nil
    }
    if !trimmed.contains(" ") && trimmed.range(of: #"^[a-z0-9-]+(\.[a-z0-9-]+)+$"#, options: [.regularExpression, .caseInsensitive]) != nil {
      return nil
    }
    return trimmed
  }

  private func step(_ delta: Int) {
    let count = itemCount
    guard count > 1 else { return }
    let current = max(0, min(selectedIndex, count - 1))
    let next = max(0, min(count - 1, current + delta))
    guard next != current else { return }
    withAnimation(.spring(response: 0.38, dampingFraction: 0.84)) {
      selectedIndex = next
    }
  }

  private func arrowButton(symbol: String, disabled: Bool, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Image(systemName: symbol)
        .font(.system(size: 14, weight: .semibold))
        .foregroundStyle(Theme.primaryText)
        .frame(width: 36, height: 36)
        .energySurface(Circle(), style: .floating)
        .overlay(Circle().stroke(Theme.surfaceBorder, lineWidth: 0.75))
        .shadow(color: Theme.shadowColor, radius: 8, y: 2)
    }
    .buttonStyle(SnappyButtonStyle())
    .disabled(disabled)
    .opacity(disabled ? 0.28 : 1.0)
    .pointerCursor(!disabled)
  }

  private func installScrollMonitor() {
    guard scrollMonitor == nil else { return }
    scrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { event in
      guard itemCount > 1 else { return event }
      let model = PlayerModel.shared
      guard !model.hasMedia,
            !model.isWebStageVisible,
            model.activePanel == .none,
            !model.isPluginURLModalPresented,
            model.pendingPluginInstallSetup == nil,
            !model.pluginManager.isHomePluginsExpanded else {
        return event
      }
      if let eventWindow = event.window,
         let keyWindow = NSApp.keyWindow,
         eventWindow !== keyWindow {
        return event
      }

      if event.phase == .began || event.phase == .cancelled
          || event.momentumPhase == .ended || event.momentumPhase == .cancelled {
        scrollAccumulator = 0
      }

      let primaryDelta = abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY)
        ? event.scrollingDeltaX
        : (event.hasPreciseScrollingDeltas ? 0 : event.scrollingDeltaY)
      guard abs(primaryDelta) > 0.01 else { return event }

      scrollAccumulator += primaryDelta
      let threshold: CGFloat = event.hasPreciseScrollingDeltas
        ? (event.momentumPhase.isEmpty ? 36 : 56)
        : 1
      if scrollAccumulator <= -threshold {
        step(1)
        scrollAccumulator = 0
      } else if scrollAccumulator >= threshold {
        step(-1)
        scrollAccumulator = 0
      }
      return nil
    }
  }

  private func removeScrollMonitor() {
    if let scrollMonitor {
      NSEvent.removeMonitor(scrollMonitor)
      self.scrollMonitor = nil
    }
  }
}

private struct CoverFlowCard: View {
  let item: PluginVideoItem
  let offset: Int
  let isCenter: Bool
  let action: () -> Void

  private var xOffset: CGFloat {
    if offset == 0 { return 0 }
    let sign: CGFloat = offset > 0 ? 1 : -1
    let absOff = CGFloat(abs(offset))
    return sign * (116 + (absOff - 1) * 52)
  }

  private var yAngle: Double {
    if offset == 0 { return 0 }
    return offset > 0 ? -52 : 52
  }

  private var scale: CGFloat {
    if offset == 0 { return 1.0 }
    return max(0.68, 0.80 - CGFloat(abs(offset) - 1) * 0.04)
  }

  private var opacity: Double {
    if offset == 0 { return 1.0 }
    return max(0.32, 0.86 - Double(abs(offset) - 1) * 0.18)
  }

  var body: some View {
    let size: CGFloat = 144
    let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)

    Button(action: action) {
      VStack(spacing: 3) {
        PluginImageView(url: item.parsedHeroImageURL, fitWideLogo: true)
          .frame(width: size, height: size)
          .clipShape(shape)
          .shadow(
            color: Color.black.opacity(isCenter ? 0.48 : 0.28),
            radius: isCenter ? 16 : 9,
            y: isCenter ? 9 : 4
          )

        // Subtle iPod-style mirror reflection
        PluginImageView(url: item.parsedHeroImageURL, fitWideLogo: true)
          .frame(width: size, height: size)
          .scaleEffect(y: -1)
          .frame(width: size, height: 34, alignment: .top)
          .clipped()
          .clipShape(shape)
          .mask(
            LinearGradient(
              colors: [Color.black.opacity(isCenter ? 0.26 : 0.14), Color.clear],
              startPoint: .top,
              endPoint: .bottom
            )
          )
          .allowsHitTesting(false)
      }
      .scaleEffect(scale)
      .rotation3DEffect(
        .degrees(yAngle),
        axis: (x: 0, y: 1, z: 0),
        perspective: 0.42
      )
      .offset(x: xOffset)
      .opacity(opacity)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .pointerCursor()
  }
}
