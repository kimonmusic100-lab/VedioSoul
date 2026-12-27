import CMPV
import CoreText
import Darwin
import Foundation
import OpenGL.GL

enum MPVPropertyValue {
  case flag(Bool)
  case int64(Int64)
  case double(Double)
  case string(String)
  case node(MPVNodeValue)
  case none
}

@MainActor
protocol MPVControllerDelegate: AnyObject {
  func mpvDidUpdateProperty(_ name: String, value: MPVPropertyValue)
  func mpvDidLoadFile()
  func mpvDidEndFile(reason: mpv_end_file_reason)
  func mpvDidShutdown()
}

final class MPVController {
  private static let openGLLibraryHandle = dlopen(
    "/System/Library/Frameworks/OpenGL.framework/OpenGL",
    RTLD_LAZY | RTLD_LOCAL
  )

  private static let observedProperties: [(String, mpv_format)] = [
    ("pause", MPV_FORMAT_FLAG),
    ("time-pos", MPV_FORMAT_DOUBLE),
    ("duration", MPV_FORMAT_DOUBLE),
    ("volume", MPV_FORMAT_DOUBLE),
    ("mute", MPV_FORMAT_FLAG),
    ("media-title", MPV_FORMAT_STRING),
    ("eof-reached", MPV_FORMAT_FLAG),
    ("idle-active", MPV_FORMAT_FLAG),
    ("playlist", MPV_FORMAT_NODE),
    ("playlist-pos", MPV_FORMAT_INT64),
    ("playlist-count", MPV_FORMAT_INT64),
    ("loop-playlist", MPV_FORMAT_STRING),
    ("loop-file", MPV_FORMAT_STRING),
    ("path", MPV_FORMAT_STRING),
    ("track-list", MPV_FORMAT_NODE),
    ("aid", MPV_FORMAT_STRING),
    ("sid", MPV_FORMAT_STRING),
    ("secondary-sid", MPV_FORMAT_STRING),
    ("sub-visibility", MPV_FORMAT_FLAG),
    ("secondary-sub-visibility", MPV_FORMAT_FLAG),
    ("sub-text", MPV_FORMAT_STRING),
    ("secondary-sub-text", MPV_FORMAT_STRING),
    ("sub-delay", MPV_FORMAT_DOUBLE),
    ("audio-delay", MPV_FORMAT_DOUBLE),
    ("speed", MPV_FORMAT_DOUBLE),
    ("chapter-list", MPV_FORMAT_NODE),
    ("chapter", MPV_FORMAT_INT64),
    ("dwidth", MPV_FORMAT_INT64),
    ("dheight", MPV_FORMAT_INT64),
    ("paused-for-cache", MPV_FORMAT_FLAG)
  ]

  private var handle: OpaquePointer?
  private(set) var renderContext: OpaquePointer?
  private var activeGLContext: CGLContextObj?
  private let eventQueue = DispatchQueue(label: "vediosoul.mpv.events")
  private let renderLock = NSRecursiveLock()
  private var isTerminated = false
  private var persistWatchLater = true

  weak var delegate: MPVControllerDelegate?

  init() {
    guard let created = mpv_create() else {
      fatalError("mpv_create returned nil")
    }
    self.handle = created

    configureDefaults(created)
    verifyStatus(mpv_request_log_messages(created, "warn"), label: "mpv_request_log_messages")
    registerPropertyObservers(created)

    let rawSelf = Unmanaged.passUnretained(self).toOpaque()
    mpv_set_wakeup_callback(created, { ctx in
      guard let ctx else { return }
      let owner = Unmanaged<MPVController>.fromOpaque(ctx).takeUnretainedValue()
      owner.eventQueue.async {
        owner.processEventQueue()
      }
    }, rawSelf)

    verifyStatus(mpv_initialize(created), label: "mpv_initialize")
    Log.info("mpv initialized successfully")
  }

  deinit {
    shutdown()
  }

  func createRenderContext(cglContext: CGLContextObj, layer: MPVLayer) {
    renderLock.lock()
    defer { renderLock.unlock() }

    guard let handle, !isTerminated, renderContext == nil else { return }
    activeGLContext = cglContext

    let apiPointer = UnsafeMutableRawPointer(mutating: (MPV_RENDER_API_TYPE_OPENGL as NSString).utf8String)
    var initParams = mpv_opengl_init_params(
      get_proc_address: { _, symbolName in
        guard let symbolName, let lib = MPVController.openGLLibraryHandle else { return nil }
        return dlsym(lib, symbolName)
      },
      get_proc_address_ctx: nil
    )

    withUnsafeMutablePointer(to: &initParams) { glInitPtr in
      var params: [mpv_render_param] = [
        mpv_render_param(type: MPV_RENDER_PARAM_API_TYPE, data: apiPointer),
        mpv_render_param(type: MPV_RENDER_PARAM_OPENGL_INIT_PARAMS, data: UnsafeMutableRawPointer(glInitPtr)),
        mpv_render_param()
      ]
      verifyStatus(mpv_render_context_create(&renderContext, handle, &params), label: "mpv_render_context_create")
    }

    if let rc = renderContext {
      let rawLayer = Unmanaged.passUnretained(layer).toOpaque()
      mpv_render_context_set_update_callback(rc, { ctx in
        guard let ctx else { return }
        let target = Unmanaged<MPVLayer>.fromOpaque(ctx).takeUnretainedValue()
        target.requestUpdate()
      }, rawLayer)
      Log.info("mpv render context created")
    }
  }

  func withRenderContext<T>(_ body: (OpaquePointer?) -> T) -> T {
    renderLock.lock()
    defer { renderLock.unlock() }
    return body(isTerminated ? nil : renderContext)
  }

  func shouldRenderUpdateFrame() -> Bool {
    withRenderContext { rc in
      guard let rc else { return false }
      return (mpv_render_context_update(rc) & UInt64(MPV_RENDER_UPDATE_FRAME.rawValue)) != 0
    }
  }

  func skipRenderFrame() {
    withRenderContext { rc in
      guard let rc else { return }
      let flags = mpv_render_context_update(rc)
      guard (flags & UInt64(MPV_RENDER_UPDATE_FRAME.rawValue)) != 0 else { return }

      var skip: Int32 = 1
      var nonBlocking: Int32 = 0
      withUnsafeMutablePointer(to: &skip) { skipPtr in
        withUnsafeMutablePointer(to: &nonBlocking) { blockPtr in
          var params: [mpv_render_param] = [
            mpv_render_param(type: MPV_RENDER_PARAM_SKIP_RENDERING, data: UnsafeMutableRawPointer(skipPtr)),
            mpv_render_param(type: MPV_RENDER_PARAM_BLOCK_FOR_TARGET_TIME, data: UnsafeMutableRawPointer(blockPtr)),
            mpv_render_param()
          ]
          mpv_render_context_render(rc, &params)
        }
      }
    }
  }

  func command(_ args: [String]) {
    eventQueue.async { [weak self] in
      guard let self, let handle = self.handle, !self.isTerminated else { return }
      self.executeCommand(handle, args)
    }
  }

  func setDouble(_ name: String, _ value: Double) {
    setScalarProperty(name, format: MPV_FORMAT_DOUBLE, value: value)
  }

  func setFlag(_ name: String, _ value: Bool) {
    setScalarProperty(name, format: MPV_FORMAT_FLAG, value: Int32(value ? 1 : 0))
  }

  func setInt(_ name: String, _ value: Int64) {
    setScalarProperty(name, format: MPV_FORMAT_INT64, value: value)
  }

  func setString(_ name: String, _ value: String) {
    eventQueue.async { [weak self] in
      guard let self, let handle = self.handle, !self.isTerminated else { return }
      let status = mpv_set_property_string(handle, name, value)
      if status < 0 {
        Log.warn("mpv_set_property_string(\(name)=\(value)) failed: \(String(cString: mpv_error_string(status)))")
      }
    }
  }

  func setNetworkProxy(_ proxyURL: String?) {
    eventQueue.async { [weak self] in
      guard let self, let handle = self.handle, !self.isTerminated else { return }
      mpv_set_property_string(handle, "http-proxy", proxyURL ?? "")
    }
  }

  func setNetworkHeaders(referrer: String?, userAgent: String?) {
    eventQueue.async { [weak self] in
      guard let self, let handle = self.handle, !self.isTerminated else { return }
      mpv_set_property_string(handle, "referrer", referrer ?? "")
      mpv_set_property_string(handle, "user-agent", userAgent ?? "libmpv")
    }
  }

  func setResumePlayback(_ enabled: Bool) {
    eventQueue.async { [weak self] in
      guard let self, let handle = self.handle, !self.isTerminated else { return }
      self.persistWatchLater = enabled
      var flag: Int32 = enabled ? 1 : 0
      mpv_set_property(handle, "resume-playback", MPV_FORMAT_FLAG, &flag)
      mpv_set_property(handle, "save-position-on-quit", MPV_FORMAT_FLAG, &flag)
    }
  }

  func saveWatchLater() {
    command(["write-watch-later-config"])
  }

  func deleteWatchLater(for path: String? = nil) {
    if let path {
      command(["delete-watch-later-config", path])
    } else {
      command(["delete-watch-later-config"])
    }
  }

  func applySubtitleStyle(_ style: SubtitleStyle) {
    setDouble("sub-scale", style.scale)
    setDouble("sub-pos", style.position)
    setDouble("secondary-sub-pos", style.secondaryPosition)
    setDouble("sub-border-size", style.borderSize)
    setString("sub-color", style.colorHex)
    setString("sub-back-color", style.hasBackgroundBox ? "#99000000" : "#00000000")
    let overrideMode = style.overrideASS ? "force" : "no"
    setString("sub-ass-override", overrideMode)
    setString("secondary-sub-ass-override", overrideMode)
  }

  func enqueueSiblings(before: [String], after: [String], expectedCurrentPath: String) {
    eventQueue.async { [weak self] in
      guard let self, let handle = self.handle, !self.isTerminated else { return }
      guard self.isCurrentPath(handle, equalTo: expectedCurrentPath) else { return }

      var playlistCount: Int64 = 0
      guard mpv_get_property(handle, "playlist-count", MPV_FORMAT_INT64, &playlistCount) >= 0,
            playlistCount == 1 else {
        return
      }

      for path in after {
        guard !self.isTerminated else { return }
        self.executeCommand(handle, ["loadfile", path, "append"])
      }

      for path in before {
        guard !self.isTerminated else { return }
        var count: Int64 = 0
        var activePos: Int64 = -1
        guard mpv_get_property(handle, "playlist-count", MPV_FORMAT_INT64, &count) >= 0,
              mpv_get_property(handle, "playlist-pos", MPV_FORMAT_INT64, &activePos) >= 0,
              activePos >= 0 else {
          continue
        }
        self.executeCommand(handle, ["loadfile", path, "append"])
        self.executeCommand(handle, ["playlist-move", "\(count)", "\(activePos)"])
      }
    }
  }

  func addExternalSubtitle(
    path: String,
    title: String,
    lang: String,
    expectedCurrentPath: String
  ) {
    eventQueue.async { [weak self] in
      guard let self, let handle = self.handle, !self.isTerminated else { return }
      guard self.isCurrentPath(handle, equalTo: expectedCurrentPath) else { return }

      let loadedIdentifiers = self.existingExternalSubtitleKeys(handle)
      let url = URL(fileURLWithPath: path)
      let stdPath = url.standardizedFileURL.path
      let lowerFilename = url.lastPathComponent.lowercased()
      guard !loadedIdentifiers.contains(stdPath),
            !loadedIdentifiers.contains(lowerFilename) else {
        return
      }
      self.executeCommand(handle, ["sub-add", path, "auto", title, lang])
    }
  }

  func addExternalSubtitlesIfMissing(_ paths: [String], expectedCurrentPath: String) {
    eventQueue.async { [weak self] in
      guard let self, let handle = self.handle, !self.isTerminated else { return }
      guard self.isCurrentPath(handle, equalTo: expectedCurrentPath) else { return }

      var loadedIdentifiers = self.existingExternalSubtitleKeys(handle)
      for path in paths {
        guard !self.isTerminated else { return }
        let url = URL(fileURLWithPath: path)
        let stdPath = url.standardizedFileURL.path
        let lowerFilename = url.lastPathComponent.lowercased()
        guard !loadedIdentifiers.contains(stdPath),
              !loadedIdentifiers.contains(lowerFilename) else {
          continue
        }
        self.executeCommand(handle, ["sub-add", path, "auto"])
        loadedIdentifiers.insert(stdPath)
        loadedIdentifiers.insert(lowerFilename)
      }
    }
  }

  func shutdown(deleteWatchLaterOnQuit: Bool = false) {
    let glCtx = activeGLContext
    if let glCtx {
      CGLLockContext(glCtx)
      CGLSetCurrentContext(glCtx)
    }

    renderLock.lock()
    if isTerminated {
      renderLock.unlock()
      if let glCtx { CGLUnlockContext(glCtx) }
      return
    }
    isTerminated = true

    if let rc = renderContext {
      mpv_render_context_set_update_callback(rc, nil, nil)
      mpv_render_context_free(rc)
      renderContext = nil
    }
    renderLock.unlock()

    if let glCtx {
      CGLUnlockContext(glCtx)
    }

    eventQueue.sync {
      guard let handle = self.handle else { return }
      if deleteWatchLaterOnQuit {
        self.executeCommand(handle, ["delete-watch-later-config"])
      } else if self.persistWatchLater {
        self.executeCommand(handle, ["write-watch-later-config"])
      }
      mpv_set_wakeup_callback(handle, nil, nil)
      self.handle = nil
      mpv_terminate_destroy(handle)
    }
    Log.info("mpv shutdown complete")
  }

  private func configureDefaults(_ target: OpaquePointer) {
    let logsDirectory = FileManager.default.homeDirectoryForCurrentUser
      .appendingPathComponent("Library/Logs/VedioSoul", isDirectory: true)
    try? FileManager.default.createDirectory(at: logsDirectory, withIntermediateDirectories: true)

    let defaultSubFont = Self.pickSystemSubtitleFont()
    var pairs: [(String, String)] = [
      ("vo", "libmpv"),
      ("hwdec", "auto-safe"),
      ("keep-open", "yes"),
      ("idle", "yes"),
      ("config", "no"),
      ("osc", "no"),
      ("input-default-bindings", "no"),
      ("input-vo-keyboard", "no"),
      ("input-media-keys", "no"),
      ("terminal", "no"),
      ("keepaspect", "yes"),
      ("gpu-hwdec-interop", "auto"),
      ("sub-auto", "fuzzy"),
      ("sub-file-paths", "subs:sub:subtitles:Subs:Sub:Subtitles"),
      ("sub-codepage", "auto"),
      ("sub-font", defaultSubFont),
      ("sub-font-size", "44"),
      ("sub-margin-y", "18"),
      ("osd-font", defaultSubFont),
      ("slang", "zh-cn,zh-Hans,zh,zh-tw,zh-hk,zh-Hant,zho,chi,chs,cht,en,eng"),
      ("alang", "zh,zho,chi,en,eng,ja,jpn"),
      ("cache", "yes"),
      ("demuxer-max-bytes", "80MiB"),
      ("demuxer-max-back-bytes", "24MiB"),
      ("watch-later-directory", HistoryStore.watchLaterDir.path),
      ("save-position-on-quit", "yes"),
      ("resume-playback", "yes"),
      ("watch-later-options", "start,aid,sid,sub-visibility,sub-delay,audio-delay"),
      ("log-file", logsDirectory.appendingPathComponent("mpv.log").path)
    ]

    #if DEBUG
    pairs.append(("msg-level", "all=v"))
    #else
    pairs.append(("msg-level", "all=warn"))
    #endif

    for (key, value) in pairs {
      verifyStatus(mpv_set_option_string(target, key, value), label: "option \(key)=\(value)")
    }
  }

  private func registerPropertyObservers(_ target: OpaquePointer) {
    for (property, format) in Self.observedProperties {
      verifyStatus(mpv_observe_property(target, 0, property, format), label: "observe \(property)")
    }
  }

  private static func pickSystemSubtitleFont() -> String {
    let preferredFamilies = ["Hiragino Sans GB", "Heiti SC", "Heiti TC", "Arial Unicode MS"]
    let fm = FileManager.default
    for familyName in preferredFamilies {
      let descriptor = CTFontDescriptorCreateWithAttributes(
        [kCTFontFamilyNameAttribute: familyName] as CFDictionary
      )
      let ctFont = CTFontCreateWithFontDescriptor(descriptor, 16, nil)
      let resolvedName = CTFontCopyFamilyName(ctFont) as String
      guard resolvedName == familyName,
            let fontURL = CTFontCopyAttribute(ctFont, kCTFontURLAttribute) as? URL,
            !fontURL.path.contains("/Reserved/"),
            fm.fileExists(atPath: fontURL.path) else {
        continue
      }
      return familyName
    }
    return "Hiragino Sans GB"
  }

  private func setScalarProperty<T>(_ name: String, format: mpv_format, value: T) {
    eventQueue.async { [weak self] in
      guard let self, let handle = self.handle, !self.isTerminated else { return }
      var copy = value
      let status = withUnsafeMutablePointer(to: &copy) { ptr in
        mpv_set_property(handle, name, format, ptr)
      }
      if status < 0 {
        Log.warn("mpv_set_property(\(name)=\(value)) failed: \(String(cString: mpv_error_string(status)))")
      }
    }
  }

  private func executeCommand(_ target: OpaquePointer, _ args: [String]) {
    var ownedCArgs = args.map { strdup($0) }
    ownedCArgs.append(nil)
    defer {
      for ptr in ownedCArgs where ptr != nil {
        free(ptr)
      }
    }

    var constCArgs: [UnsafePointer<CChar>?] = ownedCArgs.map { $0.map { UnsafePointer($0) } }
    constCArgs.withUnsafeMutableBufferPointer { buffer in
      let status = mpv_command(target, buffer.baseAddress)
      if status < 0 {
        Log.warn("mpv_command \(args) failed: \(String(cString: mpv_error_string(status)))")
      }
    }
  }

  private func isCurrentPath(_ target: OpaquePointer, equalTo expectedPath: String) -> Bool {
    guard let rawPath = mpv_get_property_string(target, "path") else { return false }
    defer { mpv_free(rawPath) }
    let current = String(cString: rawPath)
    let resolvedCurrent = LocalMediaProxyServer.shared.originalURL(for: current) ?? current
    let resolvedExpected = LocalMediaProxyServer.shared.originalURL(for: expectedPath) ?? expectedPath
    if expectedPath.contains("://") || current.contains("://") {
      return current == expectedPath || resolvedCurrent == resolvedExpected
    }
    let standardized = URL(fileURLWithPath: resolvedCurrent).standardizedFileURL.path
    return standardized == resolvedExpected
  }

  private func existingExternalSubtitleKeys(_ target: OpaquePointer) -> Set<String> {
    var result = Set<String>()
    var rawNode = mpv_node()
    guard mpv_get_property(target, "track-list", MPV_FORMAT_NODE, &rawNode) >= 0 else {
      return result
    }
    defer { mpv_free_node_contents(&rawNode) }

    for item in MPVNodeValue.from(rawNode).arrayValue ?? [] {
      guard let fields = item.mapValue,
            fields["type"]?.stringValue == "sub",
            fields["external"]?.boolValue == true,
            let externalPath = fields["external-filename"]?.stringValue else {
        continue
      }
      let url = URL(fileURLWithPath: externalPath)
      result.insert(url.standardizedFileURL.path)
      result.insert(url.lastPathComponent.lowercased())
    }
    return result
  }

  private func processEventQueue() {
    while let target = handle, !isTerminated {
      guard let eventPtr = mpv_wait_event(target, 0) else { break }
      let event = eventPtr.pointee
      if event.event_id == MPV_EVENT_NONE {
        break
      }
      dispatchEvent(event)
      if event.event_id == MPV_EVENT_SHUTDOWN {
        break
      }
    }
  }

  private func dispatchEvent(_ event: mpv_event) {
    switch event.event_id {
    case MPV_EVENT_PROPERTY_CHANGE:
      guard let dataPtr = event.data else { return }
      let prop = dataPtr.assumingMemoryBound(to: mpv_event_property.self).pointee
      guard let namePtr = prop.name else { return }
      let propName = String(cString: namePtr)
      let propValue = extractPropertyValue(prop)
      DispatchQueue.main.async { [weak self] in
        MainActor.assumeIsolated {
          self?.delegate?.mpvDidUpdateProperty(propName, value: propValue)
        }
      }

    case MPV_EVENT_FILE_LOADED:
      DispatchQueue.main.async { [weak self] in
        MainActor.assumeIsolated {
          self?.delegate?.mpvDidLoadFile()
        }
      }

    case MPV_EVENT_END_FILE:
      let reason: mpv_end_file_reason
      if let dataPtr = event.data {
        reason = dataPtr.assumingMemoryBound(to: mpv_event_end_file.self).pointee.reason
      } else {
        reason = MPV_END_FILE_REASON_STOP
      }
      DispatchQueue.main.async { [weak self] in
        MainActor.assumeIsolated {
          self?.delegate?.mpvDidEndFile(reason: reason)
        }
      }

    case MPV_EVENT_LOG_MESSAGE:
      guard let dataPtr = event.data else { return }
      let message = dataPtr.assumingMemoryBound(to: mpv_event_log_message.self).pointee
      let moduleName = message.prefix.map { String(cString: $0) } ?? "mpv"
      let levelName = message.level.map { String(cString: $0) } ?? "info"
      let body = message.text.map { String(cString: $0).trimmingCharacters(in: .newlines) } ?? ""
      if levelName == "fatal" || levelName == "error" {
        Log.error("[\(moduleName)] \(body)")
      } else {
        Log.warn("[\(moduleName)] \(levelName): \(body)")
      }

    case MPV_EVENT_SHUTDOWN:
      DispatchQueue.main.async { [weak self] in
        MainActor.assumeIsolated {
          self?.delegate?.mpvDidShutdown()
        }
      }

    default:
      break
    }
  }

  private func extractPropertyValue(_ prop: mpv_event_property) -> MPVPropertyValue {
    guard let dataPtr = prop.data, prop.format != MPV_FORMAT_NONE else {
      return .none
    }
    switch prop.format {
    case MPV_FORMAT_FLAG:
      return .flag(dataPtr.assumingMemoryBound(to: Int32.self).pointee != 0)
    case MPV_FORMAT_INT64:
      return .int64(dataPtr.assumingMemoryBound(to: Int64.self).pointee)
    case MPV_FORMAT_DOUBLE:
      return .double(dataPtr.assumingMemoryBound(to: Double.self).pointee)
    case MPV_FORMAT_STRING:
      guard let strPtr = dataPtr.assumingMemoryBound(to: UnsafePointer<CChar>?.self).pointee else {
        return .none
      }
      return .string(String(cString: strPtr))
    case MPV_FORMAT_NODE:
      return .node(MPVNodeValue.from(dataPtr.assumingMemoryBound(to: mpv_node.self).pointee))
    default:
      return .none
    }
  }

  private func verifyStatus(_ status: Int32, label: String) {
    if status < 0 {
      Log.error("mpv error (\(label)): \(String(cString: mpv_error_string(status))) [\(status)]")
    }
  }
}
