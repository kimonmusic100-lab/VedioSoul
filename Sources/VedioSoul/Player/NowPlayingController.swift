import AppKit
import MediaPlayer

final class NowPlayingController {
  var onPlay: (() -> Void)?
  var onPause: (() -> Void)?
  var onTogglePlayPause: (() -> Void)?
  var onNextTrack: (() -> Void)?
  var onPreviousTrack: (() -> Void)?
  var onSeekToTime: ((Double) -> Void)?

  private var commandRegistrations: [(command: MPRemoteCommand, token: Any)] = []
  private var artworkItem: MPMediaItemArtwork?
  private var lastPublishInstant: ContinuousClock.Instant?

  func setupRemoteCommands() {
    guard commandRegistrations.isEmpty else { return }

    let center = MPRemoteCommandCenter.shared()
    registerAction(center.playCommand, enabled: true) { [weak self] _ in
      DispatchQueue.main.async { self?.onPlay?() }
      return .success
    }
    registerAction(center.pauseCommand, enabled: true) { [weak self] _ in
      DispatchQueue.main.async { self?.onPause?() }
      return .success
    }
    registerAction(center.togglePlayPauseCommand, enabled: true) { [weak self] _ in
      DispatchQueue.main.async { self?.onTogglePlayPause?() }
      return .success
    }
    registerAction(center.nextTrackCommand, enabled: false) { [weak self] _ in
      DispatchQueue.main.async { self?.onNextTrack?() }
      return .success
    }
    registerAction(center.previousTrackCommand, enabled: false) { [weak self] _ in
      DispatchQueue.main.async { self?.onPreviousTrack?() }
      return .success
    }
    registerAction(center.changePlaybackPositionCommand, enabled: true) { [weak self] event in
      guard let seekEvent = event as? MPChangePlaybackPositionCommandEvent else {
        return .commandFailed
      }
      let targetTime = seekEvent.positionTime
      DispatchQueue.main.async { self?.onSeekToTime?(targetTime) }
      return .success
    }

    center.skipForwardCommand.isEnabled = false
    center.skipBackwardCommand.isEnabled = false
  }

  func update(
    title: String,
    duration: Double,
    position: Double,
    speed: Double,
    isPaused: Bool,
    hasMedia: Bool,
    canPlayNext: Bool,
    canPlayPrevious: Bool,
    force: Bool
  ) {
    let commandCenter = MPRemoteCommandCenter.shared()
    commandCenter.nextTrackCommand.isEnabled = canPlayNext
    commandCenter.previousTrackCommand.isEnabled = canPlayPrevious

    let infoCenter = MPNowPlayingInfoCenter.default()
    guard hasMedia else {
      infoCenter.nowPlayingInfo = nil
      infoCenter.playbackState = .stopped
      artworkItem = nil
      lastPublishInstant = nil
      return
    }

    let now = ContinuousClock.now
    if !force, let last = lastPublishInstant, now - last < .seconds(5) {
      return
    }
    lastPublishInstant = now

    var metadata: [String: Any] = [
      MPMediaItemPropertyTitle: title.isEmpty ? "VedioSoul" : title,
      MPMediaItemPropertyPlaybackDuration: max(0, duration),
      MPNowPlayingInfoPropertyElapsedPlaybackTime: max(0, position),
      MPNowPlayingInfoPropertyPlaybackRate: isPaused ? 0.0 : speed,
      MPNowPlayingInfoPropertyDefaultPlaybackRate: 1.0
    ]
    if let artworkItem {
      metadata[MPMediaItemPropertyArtwork] = artworkItem
    }

    infoCenter.nowPlayingInfo = metadata
    infoCenter.playbackState = isPaused ? .paused : .playing
  }

  func updateArtwork(_ image: NSImage?) {
    guard let image,
          let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
      artworkItem = nil
      return
    }
    let boundsSize = image.size
    artworkItem = MPMediaItemArtwork(boundsSize: boundsSize) { _ in
      NSImage(cgImage: cgImage, size: boundsSize)
    }
  }

  func resetArtwork() {
    artworkItem = nil
  }

  func teardown() {
    let infoCenter = MPNowPlayingInfoCenter.default()
    infoCenter.nowPlayingInfo = nil
    infoCenter.playbackState = .stopped

    for entry in commandRegistrations {
      entry.command.removeTarget(entry.token)
    }
    commandRegistrations.removeAll()
    lastPublishInstant = nil
  }

  private func registerAction(
    _ command: MPRemoteCommand,
    enabled: Bool,
    handler: @escaping (MPRemoteCommandEvent) -> MPRemoteCommandHandlerStatus
  ) {
    command.isEnabled = enabled
    let token = command.addTarget(handler: handler)
    commandRegistrations.append((command, token))
  }
}
