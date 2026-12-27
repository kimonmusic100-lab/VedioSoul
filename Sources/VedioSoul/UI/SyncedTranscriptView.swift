import AppKit
import SwiftUI

struct SyncedTranscriptView: View {
  @Environment(PlayerModel.self) private var model
  @State private var isAutoFollowPaused = false
  @State private var isHoveringTranscript = false
  @State private var resumeFollowTask: Task<Void, Never>? = nil
  @State private var scrollMonitor: Any? = nil

  var body: some View {
    let cues = model.transcriptCues

    let isActivelyTranscribing =
      model.isLoadingTranscript
      || model.activeTranscriptSession != nil
      || model.isWaitingForInitialTranscript
      || model.audioTranscriptTasks[model.currentAudioTranscriptCacheKey] != nil

    Group {
      if !cues.isEmpty {
        syncedCuesContent(cues: cues)
      } else if isActivelyTranscribing {
        transcribingPlaceholder
      } else {
        emptyTranscriptPlaceholder
      }
    }
    .onAppear {
      installScrollMonitor()
    }
    .onDisappear {
      removeScrollMonitor()
      resumeFollowTask?.cancel()
      resumeFollowTask = nil
    }
    .onChange(of: model.openTicket) { _, _ in
      isAutoFollowPaused = false
      resumeFollowTask?.cancel()
      resumeFollowTask = nil
    }
  }

  private var emptyTranscriptPlaceholder: some View {
    Text("暂无逐字稿")
      .font(.callout)
      .foregroundStyle(Theme.secondaryText)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
  }

  private var transcribingPlaceholder: some View {
    VStack(spacing: 14) {
      ProgressView()
        .controlSize(.regular)
      Text("文字转录中")
        .font(.callout.weight(.medium))
        .foregroundStyle(Theme.primaryText)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }

  @ViewBuilder
  private func syncedCuesContent(cues: [TranscriptCue]) -> some View {
    let grouped = TranscriptCue.grouped(cues)
    let slotMap = SpeakerPalette.slotMap(for: cues)
    let isMultiSpeaker = Set(cues.compactMap(\.speakerId)).count > 1
    let activeID = model.activeTranscriptCueID

    GeometryReader { geo in
      let verticalBuffer = max(64, geo.size.height * 0.24)

      ZStack(alignment: .bottomTrailing) {
        ScrollViewReader { proxy in
          ScrollView(.vertical, showsIndicators: false) {
            LazyVStack(alignment: .leading, spacing: 18) {
              Color.clear.frame(height: verticalBuffer)

              ForEach(grouped) { item in
                let isActive = (item.id == activeID)
                let slot = SpeakerPalette.slot(for: item.cue.speakerId, in: slotMap)
                TranscriptCueRow(
                  item: item,
                  isActive: isActive,
                  isMultiSpeaker: isMultiSpeaker,
                  slotIndex: slot.rawValue,
                  speakerColor: slot.color
                ) {
                  resumeAutoFollowImmediately(proxy: proxy, targetID: item.id)
                  model.seek(to: item.cue.startSec, exact: true)
                }
                .id(item.id)
              }

              Color.clear.frame(height: verticalBuffer)
            }
            .padding(.horizontal, 8)
          }
          .mask(
            LinearGradient(
              stops: [
                .init(color: .clear, location: 0.0),
                .init(color: .black, location: 0.10),
                .init(color: .black, location: 0.86),
                .init(color: .clear, location: 1.0)
              ],
              startPoint: .top,
              endPoint: .bottom
            )
          )
          .onAppear {
            if let activeID {
              DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                proxy.scrollTo(activeID, anchor: UnitPoint(x: 0.5, y: 0.36))
              }
            }
          }
          .onChange(of: cues.count) { _, _ in
            guard !isAutoFollowPaused, let targetID = model.activeTranscriptCueID ?? cues.first?.id else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
              withAnimation(.spring(response: 0.45, dampingFraction: 0.86)) {
                proxy.scrollTo(targetID, anchor: UnitPoint(x: 0.5, y: 0.36))
              }
            }
          }
          .onChange(of: activeID) { _, newID in
            guard !isAutoFollowPaused, let newID else { return }
            withAnimation(.spring(response: 0.45, dampingFraction: 0.86)) {
              proxy.scrollTo(newID, anchor: UnitPoint(x: 0.5, y: 0.36))
            }
          }

          if isAutoFollowPaused {
            Button {
              resumeAutoFollowImmediately(proxy: proxy, targetID: model.activeTranscriptCueID ?? cues.first?.id)
            } label: {
              let capsule = Capsule(style: .continuous)
              HStack(spacing: 5) {
                Image(systemName: "arrow.uturn.down")
                  .font(.system(size: 10.5, weight: .semibold))
                Text("回到当前进度")
                  .font(.caption.weight(.medium))
              }
              .foregroundStyle(Theme.primaryText)
              .padding(.horizontal, 12)
              .padding(.vertical, 6)
              .energySurface(capsule, style: .floating)
              .overlay(capsule.stroke(Theme.surfaceBorderStrong, lineWidth: 1))
            }
            .buttonStyle(SnappyButtonStyle())
            .pointerCursor()
            .padding(.trailing, 8)
            .padding(.bottom, 12)
            .transition(.opacity.combined(with: .scale(scale: 0.94)))
          }
        }
      }
      .animation(.easeOut(duration: 0.2), value: isAutoFollowPaused)
      .onHover { hovering in
        isHoveringTranscript = hovering
      }
    }
  }

  private func resumeAutoFollowImmediately(proxy: ScrollViewProxy, targetID: String?) {
    resumeFollowTask?.cancel()
    resumeFollowTask = nil
    isAutoFollowPaused = false
    if let targetID {
      withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) {
        proxy.scrollTo(targetID, anchor: UnitPoint(x: 0.5, y: 0.36))
      }
    }
  }

  private func pauseAutoFollowTemporarily() {
    isAutoFollowPaused = true
    resumeFollowTask?.cancel()
    resumeFollowTask = Task { @MainActor in
      try? await Task.sleep(nanoseconds: 6_000_000_000)
      guard !Task.isCancelled else { return }
      isAutoFollowPaused = false
    }
  }

  private func installScrollMonitor() {
    guard scrollMonitor == nil else { return }
    scrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { event in
      if isHoveringTranscript && abs(event.scrollingDeltaY) > 0.5 {
        Task { @MainActor in
          pauseAutoFollowTemporarily()
        }
      }
      return event
    }
  }

  private func removeScrollMonitor() {
    if let monitor = scrollMonitor {
      NSEvent.removeMonitor(monitor)
      scrollMonitor = nil
    }
  }
}

private struct TranscriptCueRow: View {
  let item: TranscriptCueGroupItem
  let isActive: Bool
  let isMultiSpeaker: Bool
  let slotIndex: Int
  let speakerColor: Color
  let onTap: () -> Void

  @State private var isHovered = false

  var body: some View {
    let isTrailingAligned = isMultiSpeaker && (slotIndex % 2 == 1)

    Button(action: onTap) {
      HStack(alignment: .top, spacing: 10) {
        if isMultiSpeaker && item.isContinuation && !isTrailingAligned {
          Capsule(style: .continuous)
            .fill(speakerColor.opacity(isActive ? 0.90 : 0.34))
            .frame(width: 2.5)
            .padding(.vertical, 3)
        }

        Text(item.cue.text)
          .font(.system(size: 23, weight: isActive ? .bold : .semibold, design: .rounded))
          .lineSpacing(5)
          .multilineTextAlignment(isTrailingAligned ? .trailing : .leading)
          .foregroundStyle(
            isMultiSpeaker
              ? (isActive ? speakerColor : speakerColor.opacity(isHovered ? 0.78 : 0.42))
              : (isActive ? Theme.brightText : Theme.primaryText.opacity(isHovered ? 0.78 : 0.40))
          )
          .blur(radius: (isActive || isHovered) ? 0 : 0.65)
          .scaleEffect(isActive ? 1.12 : 1.0, anchor: isTrailingAligned ? .trailing : .leading)
          .frame(maxWidth: .infinity, alignment: isTrailingAligned ? .trailing : .leading)

        if isMultiSpeaker && item.isContinuation && isTrailingAligned {
          Capsule(style: .continuous)
            .fill(speakerColor.opacity(isActive ? 0.90 : 0.34))
            .frame(width: 2.5)
            .padding(.vertical, 3)
        }
      }
      .padding(.leading, isTrailingAligned ? 56 : 8)
      .padding(.trailing, isTrailingAligned ? 8 : 56)
      .padding(.vertical, 4)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .pointerCursor()
    .onHover { isHovered = $0 }
    .animation(.spring(response: 0.36, dampingFraction: 0.84), value: isActive)
    .animation(.easeOut(duration: 0.14), value: isHovered)
  }
}
