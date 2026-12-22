import Cocoa
import SwiftUI

enum VideoEdgeHover: Equatable {
  case none
  case left
  case right
}

final class MPVVideoView: NSView {
  private enum GestureAxis {
    case horizontal
    case vertical
  }

  let videoLayer: MPVLayer

  var onMouseActivity: (() -> Void)?
  var onMouseExitedWindow: (() -> Void)?
  var onEdgeHoverChanged: ((VideoEdgeHover) -> Void)?
  var onSingleClick: (() -> Void)?
  var onDoubleClick: (() -> Void)?
  var onHorizontalScroll: ((CGFloat) -> Void)?
  var onVerticalScroll: ((CGFloat) -> Void)?
  var onPanVideo: ((CGFloat, CGFloat) -> Void)?
  var onPinchFullscreen: ((Bool) -> Void)?
  var onFullscreenTransitionChanged: ((Bool) -> Void)?
  var onAttachedToWindow: (() -> Void)?
  var onFullscreenStateChanged: ((Bool) -> Void)?

  private var pointerTrackingArea: NSTrackingArea?
  private var windowNotificationTokens: [NSObjectProtocol] = []
  private var clickSuppressionOrigin: NSPoint?
  private var clickSuppressionTimestamp: TimeInterval = 0
  private var activeScrollAxis: GestureAxis?
  private var currentHoveredEdge: VideoEdgeHover = .none
  private var isMousePanning = false
  private var lastMousePanLocation: NSPoint?
  private var threeFingerPrevCenter: CGPoint?
  private var pinchDeltaSum: CGFloat = 0
  private var pinchFired = false

  override var isOpaque: Bool { true }
  override var acceptsFirstResponder: Bool { false }

  init(controller: MPVController) {
    self.videoLayer = MPVLayer(controller: controller)
    super.init(frame: .zero)

    wantsLayer = true
    layer = videoLayer
    autoresizingMask = [.width, .height]
    wantsBestResolutionOpenGLSurface = true
    videoLayer.contentsScale = NSScreen.main?.backingScaleFactor ?? 2.0
    allowedTouchTypes = [.indirect]
    wantsRestingTouches = false
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  deinit {
    detachWindowObservers()
  }

  var isCursorInTitlebarZone: Bool {
    guard let window, !window.styleMask.contains(.fullScreen) else { return false }
    let point = window.mouseLocationOutsideOfEventStream
    return point.x >= 0 && point.x <= window.frame.width
      && point.y >= window.frame.height - 34 && point.y <= window.frame.height
  }

  func setWindowChromeVisible(_ visible: Bool, animated: Bool = true) {
    guard let window, !window.styleMask.contains(.fullScreen) else { return }
    let trafficLights: [NSButton] = [.closeButton, .miniaturizeButton, .zoomButton]
      .compactMap { window.standardWindowButton($0) }
    guard !trafficLights.isEmpty else { return }

    let alpha: CGFloat = visible ? 1.0 : 0.0
    if animated {
      NSAnimationContext.runAnimationGroup { ctx in
        ctx.duration = 0.22
        ctx.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        trafficLights.forEach { $0.animator().alphaValue = alpha }
      }
    } else {
      trafficLights.forEach { $0.alphaValue = alpha }
    }
  }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    detachWindowObservers()
    guard let window else { return }

    applyWindowStyling(window)
    videoLayer.contentsScale = window.backingScaleFactor

    let center = NotificationCenter.default
    let bindings: [(Notification.Name, (MPVVideoView) -> Void)] = [
      (NSWindow.willEnterFullScreenNotification, { view in
        view.setWindowChromeVisible(true, animated: false)
        view.videoLayer.setFullscreenTransition(true)
        view.onFullscreenTransitionChanged?(true)
      }),
      (NSWindow.didEnterFullScreenNotification, { view in
        view.onFullscreenStateChanged?(true)
        view.videoLayer.setFullscreenTransition(false)
        view.onFullscreenTransitionChanged?(false)
      }),
      (NSWindow.willExitFullScreenNotification, { view in
        view.videoLayer.setFullscreenTransition(true)
        view.onFullscreenTransitionChanged?(true)
      }),
      (NSWindow.didExitFullScreenNotification, { view in
        view.onFullscreenStateChanged?(false)
        view.videoLayer.setFullscreenTransition(false)
        view.onFullscreenTransitionChanged?(false)
      }),
      (NSWindow.willStartLiveResizeNotification, { view in
        view.videoLayer.setLiveResize(true)
      }),
      (NSWindow.didEndLiveResizeNotification, { view in
        view.videoLayer.setLiveResize(false)
      })
    ]

    windowNotificationTokens = bindings.map { name, handler in
      center.addObserver(forName: name, object: window, queue: .main) { [weak self] _ in
        guard let self else { return }
        handler(self)
      }
    }
    onAttachedToWindow?()
  }

  override func viewDidChangeBackingProperties() {
    super.viewDidChangeBackingProperties()
    videoLayer.contentsScale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2.0
    videoLayer.requestUpdate(force: true)
  }

  override func setFrameSize(_ newSize: NSSize) {
    super.setFrameSize(newSize)
    if !videoLayer.isInTransition {
      videoLayer.requestUpdate(force: true)
    }
  }

  override func updateTrackingAreas() {
    if let pointerTrackingArea {
      removeTrackingArea(pointerTrackingArea)
    }
    let area = NSTrackingArea(
      rect: .zero,
      options: [.mouseEnteredAndExited, .mouseMoved, .activeInActiveApp, .inVisibleRect],
      owner: self,
      userInfo: nil
    )
    addTrackingArea(area)
    pointerTrackingArea = area
    super.updateTrackingAreas()
  }

  override func mouseMoved(with event: NSEvent) {
    if let origin = clickSuppressionOrigin {
      let distance = hypot(event.locationInWindow.x - origin.x, event.locationInWindow.y - origin.y)
      let age = ProcessInfo.processInfo.systemUptime - clickSuppressionTimestamp
      if distance < 14 || (age < 0.25 && distance < 24) {
        super.mouseMoved(with: event)
        return
      }
      clickSuppressionOrigin = nil
    }
    onMouseActivity?()
    updateHoveredEdge(for: convert(event.locationInWindow, from: nil))
    super.mouseMoved(with: event)
  }

  override func mouseEntered(with event: NSEvent) {
    onMouseActivity?()
    updateHoveredEdge(for: convert(event.locationInWindow, from: nil))
    super.mouseEntered(with: event)
  }

  override func mouseExited(with event: NSEvent) {
    clickSuppressionOrigin = nil
    let localPoint = convert(event.locationInWindow, from: nil)
    if !bounds.contains(localPoint) {
      if currentHoveredEdge != .none {
        currentHoveredEdge = .none
        onEdgeHoverChanged?(.none)
      }
      onMouseExitedWindow?()
    }
    super.mouseExited(with: event)
  }

  private func updateHoveredEdge(for localPoint: NSPoint) {
    let edgeZone = min(max(bounds.width * 0.10, 72), 120)
    let inVerticalBand = localPoint.y > 92 && localPoint.y < bounds.height - 76
    let nextEdge: VideoEdgeHover
    if inVerticalBand && localPoint.x >= 0 && localPoint.x <= edgeZone {
      nextEdge = .left
    } else if inVerticalBand && localPoint.x <= bounds.width && localPoint.x >= bounds.width - edgeZone {
      nextEdge = .right
    } else {
      nextEdge = .none
    }
    if nextEdge != currentHoveredEdge {
      currentHoveredEdge = nextEdge
      onEdgeHoverChanged?(nextEdge)
    }
  }

  override func mouseDown(with event: NSEvent) {
    if event.modifierFlags.contains(.command) {
      isMousePanning = true
      lastMousePanLocation = event.locationInWindow
      clickSuppressionOrigin = nil
      threeFingerPrevCenter = nil
      NSCursor.closedHand.set()
      return
    }
    if event.clickCount == 2 {
      clickSuppressionOrigin = nil
      onDoubleClick?()
      return
    }
    clickSuppressionOrigin = event.locationInWindow
    clickSuppressionTimestamp = ProcessInfo.processInfo.systemUptime
    onSingleClick?()
    super.mouseDown(with: event)
  }

  override func mouseDragged(with event: NSEvent) {
    if isMousePanning {
      let current = event.locationInWindow
      if let last = lastMousePanLocation {
        let dx = current.x - last.x
        let dy = current.y - last.y
        if abs(dx) > 0.01 || abs(dy) > 0.01 {
          onPanVideo?(dx, dy)
        }
      }
      lastMousePanLocation = current
      return
    }
    super.mouseDragged(with: event)
  }

  override func mouseUp(with event: NSEvent) {
    if isMousePanning {
      isMousePanning = false
      lastMousePanLocation = nil
      NSCursor.arrow.set()
      return
    }
    super.mouseUp(with: event)
  }

  private func threeFingerCentroid(in event: NSEvent) -> CGPoint? {
    guard !isMousePanning, event.modifierFlags.contains(.command) else { return nil }
    let touches = event.touches(matching: .touching, in: self).filter { $0.type == .indirect }
    guard touches.count == 3 else { return nil }
    var sumX: CGFloat = 0
    var sumY: CGFloat = 0
    for touch in touches {
      sumX += touch.normalizedPosition.x
      sumY += touch.normalizedPosition.y
    }
    return CGPoint(x: sumX / 3.0, y: sumY / 3.0)
  }

  override func touchesBegan(with event: NSEvent) {
    threeFingerPrevCenter = threeFingerCentroid(in: event)
    super.touchesBegan(with: event)
  }

  override func touchesMoved(with event: NSEvent) {
    if let center = threeFingerCentroid(in: event) {
      if let prev = threeFingerPrevCenter {
        let spanW = max(bounds.width, 640)
        let spanH = max(bounds.height, 420)
        let dx = (center.x - prev.x) * spanW * 1.1
        let dy = (center.y - prev.y) * spanH * 1.1
        if abs(dx) > 0.05 || abs(dy) > 0.05 {
          onPanVideo?(dx, dy)
        }
      }
      threeFingerPrevCenter = center
    } else {
      threeFingerPrevCenter = nil
    }
    super.touchesMoved(with: event)
  }

  override func touchesEnded(with event: NSEvent) {
    threeFingerPrevCenter = threeFingerCentroid(in: event)
    super.touchesEnded(with: event)
  }

  override func touchesCancelled(with event: NSEvent) {
    threeFingerPrevCenter = threeFingerCentroid(in: event)
    super.touchesCancelled(with: event)
  }

  override func scrollWheel(with event: NSEvent) {
    guard event.momentumPhase.isEmpty else {
      super.scrollWheel(with: event)
      return
    }
    if event.modifierFlags.contains(.command) {
      activeScrollAxis = nil
      return
    }

    if event.phase == .began {
      activeScrollAxis = nil
    }

    let dx = event.isDirectionInvertedFromDevice ? event.scrollingDeltaX : -event.scrollingDeltaX
    let dy = event.isDirectionInvertedFromDevice ? -event.scrollingDeltaY : event.scrollingDeltaY

    if event.phase.isEmpty {
      if abs(dx) > abs(dy), abs(dx) > 0.01 {
        onHorizontalScroll?(dx)
      } else if abs(dy) > 0.01 {
        onVerticalScroll?(dy)
      }
      super.scrollWheel(with: event)
      return
    }

    if activeScrollAxis == nil {
      if abs(dx) > abs(dy) * 1.2 && abs(dx) > 1.0 {
        activeScrollAxis = .horizontal
      } else if abs(dy) > abs(dx) * 1.2 && abs(dy) > 1.0 {
        activeScrollAxis = .vertical
      }
    }

    switch activeScrollAxis {
    case .horizontal where abs(dx) > 0.01:
      onHorizontalScroll?(dx)
    case .vertical where abs(dy) > 0.01:
      onVerticalScroll?(dy)
    default:
      break
    }

    if event.phase == .ended || event.phase == .cancelled {
      activeScrollAxis = nil
    }
    super.scrollWheel(with: event)
  }

  override func magnify(with event: NSEvent) {
    if event.phase == .began {
      pinchDeltaSum = 0
      pinchFired = false
    }
    pinchDeltaSum += event.magnification
    if !pinchFired {
      if pinchDeltaSum >= 0.18 {
        pinchFired = true
        onPinchFullscreen?(true)
      } else if pinchDeltaSum <= -0.18 {
        pinchFired = true
        onPinchFullscreen?(false)
      }
    }
    if event.phase == .ended || event.phase == .cancelled {
      pinchDeltaSum = 0
      pinchFired = false
    }
    super.magnify(with: event)
  }

  private func applyWindowStyling(_ window: NSWindow) {
    window.backgroundColor = .black
    window.styleMask.insert(.fullSizeContentView)
    window.titlebarAppearsTransparent = true
    window.titleVisibility = .hidden
    window.titlebarSeparatorStyle = .none
    window.isRestorable = false
    window.setFrameAutosaveName("")
    window.minSize = NSSize(width: 640, height: 420)
  }

  private func detachWindowObservers() {
    let center = NotificationCenter.default
    windowNotificationTokens.forEach { center.removeObserver($0) }
    windowNotificationTokens.removeAll()
  }
}

struct MPVVideoRepresentable: NSViewRepresentable {
  let videoView: MPVVideoView

  func makeNSView(context: Context) -> MPVVideoView {
    videoView
  }

  func updateNSView(_ nsView: MPVVideoView, context: Context) {}
}
