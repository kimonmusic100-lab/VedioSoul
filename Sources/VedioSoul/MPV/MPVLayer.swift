import CMPV
import Cocoa
import OpenGL.GL
import OpenGL.GL3
import QuartzCore
import os

final class MPVLayer: CAOpenGLLayer {
  private struct RenderState {
    var hasPendingFrame = false
    var forceDraw = false
    var inLiveResize = false
    var inFullscreenTransition = false
  }

  private weak var controller: MPVController?
  private let pixelFormat: CGLPixelFormatObj
  private let glContext: CGLContextObj
  private let drawLock: NSRecursiveLock
  private let ownsGLResources: Bool
  private let renderQueue: DispatchQueue
  private let renderSignal: DispatchSourceUserDataOr?
  private let state = OSAllocatedUnfairLock(initialState: RenderState())
  private var activeFBO: GLint = 1

  var isInTransition: Bool {
    state.withLock { $0.inLiveResize || $0.inFullscreenTransition }
  }

  init(controller: MPVController) {
    let pf = Self.buildPixelFormat()
    let ctx = Self.buildContext(pixelFormat: pf)
    let queue = DispatchQueue(label: "vediosoul.gl.render", qos: .userInteractive)
    let signal = DispatchSource.makeUserDataOrSource(queue: queue)

    self.controller = controller
    self.pixelFormat = pf
    self.glContext = ctx
    self.drawLock = NSRecursiveLock()
    self.ownsGLResources = true
    self.renderQueue = queue
    self.renderSignal = signal

    super.init()

    autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
    backgroundColor = NSColor.black.cgColor
    isAsynchronous = false
    needsDisplayOnBoundsChange = false
    contentsGravity = .resizeAspect

    signal.setEventHandler { [weak self] in
      self?.display()
    }
    signal.resume()

    CGLLockContext(ctx)
    CGLSetCurrentContext(ctx)
    controller.createRenderContext(cglContext: ctx, layer: self)
    CGLUnlockContext(ctx)
  }

  override init(layer: Any) {
    let source = layer as! MPVLayer
    self.controller = source.controller
    self.pixelFormat = source.pixelFormat
    self.glContext = source.glContext
    self.drawLock = source.drawLock
    self.ownsGLResources = false
    self.renderQueue = source.renderQueue
    self.renderSignal = nil

    super.init(layer: layer)

    autoresizingMask = source.autoresizingMask
    backgroundColor = source.backgroundColor
    isAsynchronous = source.isAsynchronous
    needsDisplayOnBoundsChange = source.needsDisplayOnBoundsChange
    contentsGravity = source.contentsGravity
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  deinit {
    if ownsGLResources {
      renderSignal?.cancel()
      CGLReleaseContext(glContext)
      CGLReleasePixelFormat(pixelFormat)
    }
  }

  override func copyCGLPixelFormat(forDisplayMask mask: UInt32) -> CGLPixelFormatObj {
    pixelFormat
  }

  override func copyCGLContext(forPixelFormat pf: CGLPixelFormatObj) -> CGLContextObj {
    glContext
  }

  override func canDraw(
    inCGLContext ctx: CGLContextObj,
    pixelFormat pf: CGLPixelFormatObj,
    forLayerTime t: CFTimeInterval,
    displayTime ts: UnsafePointer<CVTimeStamp>?
  ) -> Bool {
    let snapshot = state.withLock { $0 }
    let transitioning = snapshot.inLiveResize || snapshot.inFullscreenTransition
    if transitioning && Thread.isMainThread {
      return false
    }
    if !snapshot.inLiveResize && isAsynchronous {
      isAsynchronous = false
    }
    return snapshot.forceDraw || (controller?.shouldRenderUpdateFrame() ?? false)
  }

  override func draw(
    inCGLContext ctx: CGLContextObj,
    pixelFormat pf: CGLPixelFormatObj,
    forLayerTime t: CFTimeInterval,
    displayTime ts: UnsafePointer<CVTimeStamp>?
  ) {
    let skipBlocking = state.withLock { current -> Bool in
      current.hasPendingFrame = false
      current.forceDraw = false
      return current.inLiveResize || current.inFullscreenTransition || Thread.isMainThread
    }

    glClearColor(0, 0, 0, 1)
    glClear(GLbitfield(GL_COLOR_BUFFER_BIT))

    var boundFBO: GLint = 0
    glGetIntegerv(GLenum(GL_DRAW_FRAMEBUFFER_BINDING), &boundFBO)
    if boundFBO != 0 {
      activeFBO = boundFBO
    }

    var viewport: [GLint] = [0, 0, 0, 0]
    glGetIntegerv(GLenum(GL_VIEWPORT), &viewport)

    controller?.withRenderContext { renderContext in
      guard let renderContext else { return }

      var fboConfig = mpv_opengl_fbo(
        fbo: Int32(activeFBO),
        w: Int32(viewport[2]),
        h: Int32(viewport[3]),
        internal_format: 0
      )
      var flipY: Int32 = 1
      var noBlock: Int32 = 0

      withUnsafeMutablePointer(to: &fboConfig) { fboPtr in
        withUnsafeMutablePointer(to: &flipY) { flipPtr in
          withUnsafeMutablePointer(to: &noBlock) { blockPtr in
            var renderParams: [mpv_render_param] = [
              mpv_render_param(type: MPV_RENDER_PARAM_OPENGL_FBO, data: UnsafeMutableRawPointer(fboPtr)),
              mpv_render_param(type: MPV_RENDER_PARAM_FLIP_Y, data: UnsafeMutableRawPointer(flipPtr))
            ]
            if skipBlocking {
              renderParams.append(mpv_render_param(
                type: MPV_RENDER_PARAM_BLOCK_FOR_TARGET_TIME,
                data: UnsafeMutableRawPointer(blockPtr)
              ))
            }
            renderParams.append(mpv_render_param())
            mpv_render_context_render(renderContext, &renderParams)
            _ = glGetError()
          }
        }
      }
    }

    glFlush()
  }

  override func display() {
    if Thread.isMainThread {
      drawLock.lock()
    } else if isInTransition {
      guard drawLock.try() else { return }
    } else {
      drawLock.lock()
    }
    defer { drawLock.unlock() }

    if Thread.isMainThread {
      super.display()
    } else {
      CATransaction.begin()
      super.display()
      CATransaction.commit()
    }
    CATransaction.flush()

    let skippedDraw = state.withLock { current -> Bool in
      guard current.hasPendingFrame else { return false }
      current.hasPendingFrame = false
      return true
    }

    if skippedDraw {
      CGLLockContext(glContext)
      CGLSetCurrentContext(glContext)
      controller?.skipRenderFrame()
      CGLUnlockContext(glContext)
    }
  }

  func requestUpdate(force: Bool = false) {
    state.withLock { current in
      if force {
        current.forceDraw = true
      }
      current.hasPendingFrame = true
    }
    renderSignal?.or(data: force ? 2 : 1)
  }

  func setLiveResize(_ active: Bool) {
    state.withLock { $0.inLiveResize = active }
    if active {
      isAsynchronous = true
    }
    requestUpdate(force: true)
  }

  func setFullscreenTransition(_ active: Bool) {
    state.withLock { $0.inFullscreenTransition = active }
    if !active {
      requestUpdate(force: true)
    }
  }

  private static func buildPixelFormat() -> CGLPixelFormatObj {
    let attributeSets: [[CGLPixelFormatAttribute]] = [
      [
        kCGLPFAOpenGLProfile, CGLPixelFormatAttribute(kCGLOGLPVersion_3_2_Core.rawValue),
        kCGLPFAAccelerated,
        kCGLPFADoubleBuffer,
        kCGLPFAAllowOfflineRenderers,
        kCGLPFASupportsAutomaticGraphicsSwitching,
        _CGLPixelFormatAttribute(rawValue: 0)
      ],
      [
        kCGLPFAOpenGLProfile, CGLPixelFormatAttribute(kCGLOGLPVersion_3_2_Core.rawValue),
        kCGLPFADoubleBuffer,
        kCGLPFAAllowOfflineRenderers,
        kCGLPFASupportsAutomaticGraphicsSwitching,
        _CGLPixelFormatAttribute(rawValue: 0)
      ]
    ]

    var lastError = kCGLNoError
    for attrs in attributeSets {
      var format: CGLPixelFormatObj?
      var virtualScreenCount: GLint = 0
      lastError = CGLChoosePixelFormat(attrs, &format, &virtualScreenCount)
      if lastError == kCGLNoError, let format {
        return format
      }
    }
    fatalError("Failed to choose CGLPixelFormat: \(lastError.rawValue)")
  }

  private static func buildContext(pixelFormat: CGLPixelFormatObj) -> CGLContextObj {
    var ctx: CGLContextObj?
    let err = CGLCreateContext(pixelFormat, nil, &ctx)
    guard err == kCGLNoError, let ctx else {
      fatalError("Failed to create CGLContext: \(err.rawValue)")
    }
    var vsync: GLint = 1
    CGLSetParameter(ctx, kCGLCPSwapInterval, &vsync)
    CGLEnable(ctx, kCGLCEMPEngine)
    return ctx
  }
}
