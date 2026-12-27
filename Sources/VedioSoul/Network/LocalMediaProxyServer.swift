import CFNetwork
import Darwin
import Foundation

final class LocalMediaProxyServer: @unchecked Sendable {
  static let shared = LocalMediaProxyServer()
  static let systemProxySentinel = "__system__"

  static func hasActiveSystemProxy() -> Bool {
    guard let settings = CFNetworkCopySystemProxySettings()?.takeRetainedValue() as? [String: Any] else {
      return false
    }
    let keys = ["HTTPEnable", "HTTPSEnable", "SOCKSEnable", "ProxyAutoConfigEnable"]
    return keys.contains { key in
      if let num = settings[key] as? NSNumber {
        return num.intValue != 0
      }
      return false
    }
  }

  static func isLoopbackURL(_ raw: String) -> Bool {
    guard let url = URL(string: raw),
          let host = url.host?.lowercased() else {
      return false
    }
    return host == "127.0.0.1" || host == "localhost" || host == "::1" || host == "[::1]"
  }

  private struct Route {
    let url: URL
    let proxy: String?
    let userAgent: String?
    let referrer: String?
  }

  private struct InlinePlaylist {
    let data: Data
    let originalURL: URL
  }

  private let lock = NSLock()
  private let acceptQueue = DispatchQueue(label: "vediosoul.media-proxy.accept")
  private let clientQueue = DispatchQueue(label: "vediosoul.media-proxy.client", attributes: .concurrent)

  private var listenFD: Int32 = -1
  private var listenSource: DispatchSourceRead?
  private var port: UInt16 = 0

  private var routeOrder: [String] = []
  private var routes: [String: Route] = [:]
  private var inlineOrder: [String] = []
  private var inlinePlaylists: [String: InlinePlaylist] = [:]
  private let maxRoutes = 32

  private struct RelayKey: Hashable {
    let sessionID: ObjectIdentifier
    let taskID: Int
  }

  private var sessions: [String: URLSession] = [:]
  private var relays: [RelayKey: ClientRelay] = [:]
  private lazy var sessionDelegate = RelaySessionDelegate(owner: self)

  private init() {}

  func register(
    urlString: String,
    proxy: String?,
    userAgent: String?,
    referrer: String?
  ) -> String? {
    guard let url = URL(string: urlString),
          let scheme = url.scheme?.lowercased(),
          scheme == "http" || scheme == "https" else {
      return nil
    }

    lock.lock()
    defer { lock.unlock() }

    guard ensureListenerLocked() else {
      return nil
    }

    let token = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
    routes[token] = Route(
      url: url,
      proxy: proxy?.trimmingCharacters(in: .whitespacesAndNewlines),
      userAgent: userAgent?.trimmingCharacters(in: .whitespacesAndNewlines),
      referrer: referrer?.trimmingCharacters(in: .whitespacesAndNewlines)
    )
    routeOrder.append(token)
    while routeOrder.count > maxRoutes {
      let oldest = routeOrder.removeFirst()
      routes.removeValue(forKey: oldest)
    }

    return "http://127.0.0.1:\(port)/stream/\(token)"
  }

  func registerInlinePlaylist(_ content: String, originalURL: URL) -> String? {
    guard let data = content.data(using: .utf8), !data.isEmpty else {
      return nil
    }

    lock.lock()
    defer { lock.unlock() }

    guard ensureListenerLocked() else {
      return nil
    }

    let token = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
    inlinePlaylists[token] = InlinePlaylist(data: data, originalURL: originalURL)
    inlineOrder.append(token)
    while inlineOrder.count > maxRoutes {
      let oldest = inlineOrder.removeFirst()
      inlinePlaylists.removeValue(forKey: oldest)
    }

    return "http://127.0.0.1:\(port)/hls/\(token).m3u8"
  }

  func originalURL(for proxiedPath: String) -> String? {
    lock.lock()
    defer { lock.unlock() }
    guard port != 0 else { return nil }
    let streamPrefix = "http://127.0.0.1:\(port)/stream/"
    if proxiedPath.hasPrefix(streamPrefix) {
      let token = String(proxiedPath.dropFirst(streamPrefix.count))
      return routes[token]?.url.absoluteString
    }
    let hlsPrefix = "http://127.0.0.1:\(port)/hls/"
    if proxiedPath.hasPrefix(hlsPrefix) {
      var token = String(proxiedPath.dropFirst(hlsPrefix.count))
      if let q = token.firstIndex(of: "?") {
        token = String(token[..<q])
      }
      if token.lowercased().hasSuffix(".m3u8") {
        token = String(token.dropLast(5))
      }
      return inlinePlaylists[token]?.originalURL.absoluteString
    }
    return nil
  }

  private func ensureListenerLocked() -> Bool {
    if listenFD >= 0 && port != 0 {
      return true
    }

    let fd = Darwin.socket(AF_INET, SOCK_STREAM, 0)
    guard fd >= 0 else { return false }

    var reuse: Int32 = 1
    setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &reuse, socklen_t(MemoryLayout<Int32>.size))

    var addr = sockaddr_in()
    addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
    addr.sin_family = sa_family_t(AF_INET)
    addr.sin_port = in_port_t(0).bigEndian
    addr.sin_addr = in_addr(s_addr: inet_addr("127.0.0.1"))

    let bindOK = withUnsafePointer(to: &addr) { ptr in
      ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
        Darwin.bind(fd, sockPtr, socklen_t(MemoryLayout<sockaddr_in>.size)) == 0
      }
    }
    guard bindOK, Darwin.listen(fd, 32) == 0 else {
      Darwin.close(fd)
      return false
    }

    var boundAddr = sockaddr_in()
    var addrLen = socklen_t(MemoryLayout<sockaddr_in>.size)
    let nameOK = withUnsafeMutablePointer(to: &boundAddr) { ptr in
      ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
        Darwin.getsockname(fd, sockPtr, &addrLen) == 0
      }
    }
    guard nameOK else {
      Darwin.close(fd)
      return false
    }

    let flags = fcntl(fd, F_GETFL, 0)
    if flags >= 0 {
      _ = fcntl(fd, F_SETFL, flags | O_NONBLOCK)
    }

    let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: acceptQueue)
    source.setEventHandler { [weak self] in
      self?.acceptPendingConnections()
    }
    source.setCancelHandler {
      Darwin.close(fd)
    }
    source.resume()

    listenFD = fd
    listenSource = source
    port = UInt16(bigEndian: boundAddr.sin_port)
    return true
  }

  private func acceptPendingConnections() {
    while true {
      let fd: Int32 = lock.withLock { listenFD }
      guard fd >= 0 else { return }

      var clientAddr = sockaddr()
      var clientLen = socklen_t(MemoryLayout<sockaddr>.size)
      let clientFD = Darwin.accept(fd, &clientAddr, &clientLen)
      if clientFD < 0 {
        if errno == EAGAIN || errno == EWOULDBLOCK {
          return
        }
        return
      }

      var noSigPipe: Int32 = 1
      setsockopt(clientFD, SOL_SOCKET, SO_NOSIGPIPE, &noSigPipe, socklen_t(MemoryLayout<Int32>.size))
      var sndTimeout = timeval(tv_sec: 10, tv_usec: 0)
      setsockopt(clientFD, SOL_SOCKET, SO_SNDTIMEO, &sndTimeout, socklen_t(MemoryLayout<timeval>.size))

      let flags = fcntl(clientFD, F_GETFL, 0)
      if flags >= 0 {
        _ = fcntl(clientFD, F_SETFL, flags & ~O_NONBLOCK)
      }

      clientQueue.async { [weak self] in
        self?.handleClient(fd: clientFD)
      }
    }
  }

  private func handleClient(fd: Int32) {
    guard let requestText = readRequestHeaders(fd: fd) else {
      Darwin.close(fd)
      return
    }

    let lines = requestText.components(separatedBy: "\r\n")
    guard let requestLine = lines.first else {
      sendSimpleError(fd: fd, status: 400, reason: "Bad Request")
      return
    }

    let parts = requestLine.split(separator: " ")
    guard parts.count >= 2 else {
      sendSimpleError(fd: fd, status: 400, reason: "Bad Request")
      return
    }

    let method = String(parts[0]).uppercased()
    let target = String(parts[1])
    guard method == "GET" || method == "HEAD" else {
      sendSimpleError(fd: fd, status: 405, reason: "Method Not Allowed")
      return
    }

    let hlsPrefix = "/hls/"
    if target.hasPrefix(hlsPrefix) {
      let rawToken = String(target.dropFirst(hlsPrefix.count))
      var token = rawToken.split(separator: "?", maxSplits: 1).first.map(String.init) ?? rawToken
      if token.lowercased().hasSuffix(".m3u8") {
        token = String(token.dropLast(5))
      }
      let playlist: InlinePlaylist? = lock.withLock { inlinePlaylists[token] }
      guard let playlist else {
        sendSimpleError(fd: fd, status: 404, reason: "Not Found")
        return
      }
      let headers = [
        "HTTP/1.1 200 OK",
        "Content-Type: application/vnd.apple.mpegurl; charset=utf-8",
        "Content-Length: \(playlist.data.count)",
        "Cache-Control: no-store",
        "Connection: close"
      ].joined(separator: "\r\n") + "\r\n\r\n"
      if let headerData = headers.data(using: .utf8), Self.writeAll(fd: fd, data: headerData) {
        if method == "GET" {
          _ = Self.writeAll(fd: fd, data: playlist.data)
        }
      }
      Darwin.close(fd)
      return
    }

    let prefix = "/stream/"
    guard target.hasPrefix(prefix) else {
      sendSimpleError(fd: fd, status: 404, reason: "Not Found")
      return
    }
    let rawToken = String(target.dropFirst(prefix.count))
    let token = rawToken.split(separator: "?", maxSplits: 1).first.map(String.init) ?? rawToken

    let route: Route? = lock.withLock { routes[token] }
    guard let route else {
      sendSimpleError(fd: fd, status: 404, reason: "Not Found")
      return
    }

    var rangeHeader: String? = nil
    for line in lines.dropFirst() {
      guard let sep = line.firstIndex(of: ":") else { continue }
      let name = line[..<sep].trimmingCharacters(in: .whitespaces).lowercased()
      if name == "range" {
        let value = line[line.index(after: sep)...].trimmingCharacters(in: .whitespaces)
        if !value.isEmpty {
          rangeHeader = value
        }
      }
    }

    var upstream = URLRequest(url: route.url)
    upstream.httpMethod = method
    upstream.cachePolicy = .reloadIgnoringLocalCacheData
    upstream.timeoutInterval = 30
    upstream.setValue("identity", forHTTPHeaderField: "Accept-Encoding")
    if let rangeHeader {
      upstream.setValue(rangeHeader, forHTTPHeaderField: "Range")
    }
    if let ua = route.userAgent, !ua.isEmpty {
      upstream.setValue(ua, forHTTPHeaderField: "User-Agent")
    }
    if let ref = route.referrer, !ref.isEmpty {
      upstream.setValue(ref, forHTTPHeaderField: "Referer")
    }

    let session = sessionForProxy(route.proxy)
    let task = session.dataTask(with: upstream)
    let relay = ClientRelay(fd: fd, task: task)
    let key = RelayKey(sessionID: ObjectIdentifier(session), taskID: task.taskIdentifier)

    lock.withLock {
      relays[key] = relay
    }

    task.resume()
  }

  private func sessionForProxy(_ proxyRaw: String?) -> URLSession {
    let key = proxyRaw?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    return lock.withLock {
      if let existing = sessions[key] {
        return existing
      }
      let config = URLSessionConfiguration.ephemeral
      config.waitsForConnectivity = false
      config.timeoutIntervalForRequest = 30
      config.timeoutIntervalForResource = 36_000
      config.httpShouldUsePipelining = false
      if key == Self.systemProxySentinel {
        // Leave connectionProxyDictionary unset so CFNetwork tracks live macOS System Proxy settings.
      } else if let dict = Self.buildProxyDictionary(from: key) {
        config.connectionProxyDictionary = dict
      } else {
        config.connectionProxyDictionary = [:]
      }
      let created = URLSession(configuration: config, delegate: sessionDelegate, delegateQueue: nil)
      sessions[key] = created
      return created
    }
  }

  private static func buildProxyDictionary(from raw: String) -> [AnyHashable: Any]? {
    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty,
          let components = URLComponents(string: trimmed),
          let scheme = components.scheme?.lowercased(),
          let host = components.host,
          !host.isEmpty,
          let port = components.port else {
      return nil
    }

    if scheme == "http" || scheme == "https" {
      return [
        "HTTPEnable": 1,
        "HTTPProxy": host,
        "HTTPPort": port,
        "HTTPSEnable": 1,
        "HTTPSProxy": host,
        "HTTPSPort": port
      ]
    }
    if scheme == "socks5" || scheme == "socks5h" || scheme == "socks" {
      return [
        "SOCKSEnable": 1,
        "SOCKSProxy": host,
        "SOCKSPort": port
      ]
    }
    return nil
  }

  private func readRequestHeaders(fd: Int32) -> String? {
    var tv = timeval(tv_sec: 5, tv_usec: 0)
    setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))

    var buffer = Data()
    var chunk = [UInt8](repeating: 0, count: 2048)
    let terminator = Data([13, 10, 13, 10]) // \r\n\r\n

    while buffer.count < 16_384 {
      let n = Darwin.recv(fd, &chunk, chunk.count, 0)
      if n <= 0 { break }
      buffer.append(chunk, count: n)
      if let range = buffer.range(of: terminator) {
        let headerData = buffer[..<range.lowerBound]
        return String(data: headerData, encoding: .utf8)
      }
    }
    return nil
  }

  private func sendSimpleError(fd: Int32, status: Int, reason: String) {
    let resp = "HTTP/1.1 \(status) \(reason)\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
    if let data = resp.data(using: .utf8) {
      _ = Self.writeAll(fd: fd, data: data)
    }
    Darwin.close(fd)
  }

  fileprivate static func writeAll(fd: Int32, data: Data) -> Bool {
    guard !data.isEmpty else { return true }
    return data.withUnsafeBytes { rawBuffer in
      guard let base = rawBuffer.baseAddress?.assumingMemoryBound(to: UInt8.self) else {
        return true
      }
      var offset = 0
      let total = rawBuffer.count
      while offset < total {
        let written = Darwin.send(fd, base.advanced(by: offset), total - offset, 0)
        if written <= 0 {
          if written < 0 && errno == EINTR {
            continue
          }
          return false
        }
        offset += written
      }
      return true
    }
  }

  fileprivate func relay(for session: URLSession, taskID: Int) -> ClientRelay? {
    let key = RelayKey(sessionID: ObjectIdentifier(session), taskID: taskID)
    return lock.withLock { relays[key] }
  }

  fileprivate func removeRelay(for session: URLSession, taskID: Int) -> ClientRelay? {
    let key = RelayKey(sessionID: ObjectIdentifier(session), taskID: taskID)
    return lock.withLock { relays.removeValue(forKey: key) }
  }

  fileprivate final class ClientRelay: @unchecked Sendable {
    private let stateLock = NSLock()
    private let writeQueue = DispatchQueue(label: "vediosoul.media-proxy.relay-write")
    private var fd: Int32
    private var sentHeaders = false
    private var closed = false
    let task: URLSessionDataTask

    init(fd: Int32, task: URLSessionDataTask) {
      self.fd = fd
      self.task = task
    }

    func sendResponseHeaders(from response: URLResponse, completion: @escaping (Bool) -> Void) {
      writeQueue.async { [weak self] in
        guard let self else {
          completion(false)
          return
        }
        let ok = self.sendResponseHeadersSync(from: response)
        completion(ok)
      }
    }

    private func sendResponseHeadersSync(from response: URLResponse) -> Bool {
      stateLock.lock()
      defer { stateLock.unlock() }
      guard !closed, !sentHeaders else { return !closed }

      guard let http = response as? HTTPURLResponse else {
        return false
      }

      let status = http.statusCode
      let reason = HTTPURLResponse.localizedString(forStatusCode: status)
      var lines: [String] = ["HTTP/1.1 \(status) \(reason)"]

      let contentEncoding = http.value(forHTTPHeaderField: "Content-Encoding")?
        .trimmingCharacters(in: .whitespacesAndNewlines)
        .lowercased()
      let isEncoded = (contentEncoding?.isEmpty == false && contentEncoding != "identity")

      let forwardKeys = isEncoded
        ? ["content-type", "content-range", "accept-ranges"]
        : ["content-type", "content-length", "content-range", "accept-ranges"]
      var sawAcceptRanges = false
      for (k, v) in http.allHeaderFields {
        let key = String(describing: k).lowercased()
        if forwardKeys.contains(key) {
          if key == "accept-ranges" { sawAcceptRanges = true }
          lines.append("\(k): \(v)")
        }
      }
      if !sawAcceptRanges {
        lines.append("Accept-Ranges: bytes")
      }
      lines.append("Connection: close")
      let headerStr = lines.joined(separator: "\r\n") + "\r\n\r\n"
      guard let data = headerStr.data(using: .utf8), LocalMediaProxyServer.writeAll(fd: fd, data: data) else {
        closeLocked()
        return false
      }
      sentHeaders = true
      return true
    }

    func enqueueBody(_ data: Data) {
      writeQueue.async { [weak self] in
        guard let self else { return }
        self.stateLock.lock()
        guard !self.closed else {
          self.stateLock.unlock()
          return
        }
        let ok = LocalMediaProxyServer.writeAll(fd: self.fd, data: data)
        if !ok {
          self.closeLocked()
        }
        self.stateLock.unlock()
        if !ok {
          self.task.cancel()
        }
      }
    }

    func finish(withError: Bool) {
      writeQueue.async { [weak self] in
        guard let self else { return }
        self.stateLock.lock()
        defer { self.stateLock.unlock() }
        guard !self.closed else { return }
        if withError && !self.sentHeaders {
          let resp = "HTTP/1.1 502 Bad Gateway\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
          if let data = resp.data(using: .utf8) {
            _ = LocalMediaProxyServer.writeAll(fd: self.fd, data: data)
          }
        }
        self.closeLocked()
      }
    }

    private func closeLocked() {
      guard !closed else { return }
      closed = true
      if fd >= 0 {
        Darwin.close(fd)
        fd = -1
      }
    }
  }

  private final class RelaySessionDelegate: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    weak var owner: LocalMediaProxyServer?

    init(owner: LocalMediaProxyServer) {
      self.owner = owner
    }

    func urlSession(
      _ session: URLSession,
      dataTask: URLSessionDataTask,
      didReceive response: URLResponse,
      completionHandler: @escaping (URLSession.ResponseDisposition) -> Void
    ) {
      guard let relay = owner?.relay(for: session, taskID: dataTask.taskIdentifier) else {
        completionHandler(.cancel)
        return
      }
      relay.sendResponseHeaders(from: response) { ok in
        completionHandler(ok ? .allow : .cancel)
      }
    }

    func urlSession(
      _ session: URLSession,
      dataTask: URLSessionDataTask,
      didReceive data: Data
    ) {
      guard let relay = owner?.relay(for: session, taskID: dataTask.taskIdentifier) else {
        dataTask.cancel()
        return
      }
      relay.enqueueBody(data)
    }

    func urlSession(
      _ session: URLSession,
      task: URLSessionTask,
      didCompleteWithError error: Error?
    ) {
      guard let relay = owner?.removeRelay(for: session, taskID: task.taskIdentifier) else { return }
      relay.finish(withError: error != nil)
    }
  }
}

enum HLSStreamResolver {
  struct ResolvedHLSStream {
    let playbackURL: URL
    let audioRenditionURL: URL?
    let subtitleTracks: [(lang: String, title: String, playlistURL: URL)]
  }

  private struct AudioRendition {
    let index: Int
    let groupID: String
    let isDefault: Bool
    let isAutoSelect: Bool
    let channels: Int
    let rewrittenLine: String
    let absoluteURI: String
  }

  private struct SubtitleRendition {
    let lang: String
    let title: String
    let priority: Int
    let absoluteURI: String
  }

  private struct VideoVariant {
    let bandwidth: Int
    let width: Int
    let height: Int
    let audioGroup: String?
    let rawAttributes: String
    let absoluteURI: String
  }

  static func isHLSURL(_ url: URL) -> Bool {
    if url.pathExtension.lowercased() == "m3u8" {
      return true
    }
    return url.absoluteString.lowercased().contains(".m3u8")
  }

  static func resolveStream(
    url: URL,
    referrer: String?,
    userAgent: String?
  ) async -> ResolvedHLSStream {
    let fallback = ResolvedHLSStream(playbackURL: url, audioRenditionURL: nil, subtitleTracks: [])
    guard isHLSURL(url),
          let scheme = url.scheme?.lowercased(),
          scheme == "http" || scheme == "https" else {
      return fallback
    }

    let config = URLSessionConfiguration.ephemeral
    config.timeoutIntervalForRequest = 6
    config.timeoutIntervalForResource = 8
    config.waitsForConnectivity = false
    let session = URLSession(configuration: config)
    defer { session.invalidateAndCancel() }

    var request = URLRequest(url: url)
    request.cachePolicy = .reloadIgnoringLocalCacheData
    if let referrer, !referrer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
      request.setValue(referrer, forHTTPHeaderField: "Referer")
    }
    if let userAgent, !userAgent.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
      request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
    }

    guard let (data, response) = try? await session.data(for: request),
          let body = String(data: data, encoding: .utf8),
          body.hasPrefix("#EXTM3U"),
          body.contains("#EXT-X-STREAM-INF:") else {
      return fallback
    }

    let baseURL = (response as? HTTPURLResponse)?.url ?? url
    guard let result = trimMasterPlaylist(body, baseURL: baseURL),
          let proxied = LocalMediaProxyServer.shared.registerInlinePlaylist(result.playlist, originalURL: baseURL),
          let resolvedURL = URL(string: proxied) else {
      return fallback
    }
    return ResolvedHLSStream(
      playbackURL: resolvedURL,
      audioRenditionURL: result.audioRenditionURL,
      subtitleTracks: result.subtitleTracks
    )
  }

  static func fetchHLSSubtitleVTT(
    playlistURL: URL,
    referrer: String?,
    userAgent: String?
  ) async -> URL? {
    let config = URLSessionConfiguration.ephemeral
    config.timeoutIntervalForRequest = 8
    config.timeoutIntervalForResource = 20
    config.waitsForConnectivity = false
    let session = URLSession(configuration: config)
    defer { session.invalidateAndCancel() }

    func makeRequest(_ target: URL) -> URLRequest {
      var req = URLRequest(url: target)
      req.cachePolicy = .reloadIgnoringLocalCacheData
      if let referrer, !referrer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        req.setValue(referrer, forHTTPHeaderField: "Referer")
      }
      if let userAgent, !userAgent.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        req.setValue(userAgent, forHTTPHeaderField: "User-Agent")
      }
      return req
    }

    guard let (plData, plResp) = try? await session.data(for: makeRequest(playlistURL)),
          let plBody = String(data: plData, encoding: .utf8) else {
      return nil
    }
    let baseURL = (plResp as? HTTPURLResponse)?.url ?? playlistURL
    if !plBody.hasPrefix("#EXTM3U") {
      if plBody.contains("-->") {
        let dest = FileManager.default.temporaryDirectory
          .appendingPathComponent("vs-sub-\(abs(playlistURL.absoluteString.hashValue)).vtt")
        let content = plBody.hasPrefix("WEBVTT") ? plBody : "WEBVTT\n\n\(plBody)"
        if (try? content.write(to: dest, atomically: true, encoding: .utf8)) != nil {
          return dest
        }
      }
      return nil
    }

    let lines = plBody
      .replacingOccurrences(of: "\r\n", with: "\n")
      .replacingOccurrences(of: "\r", with: "\n")
      .components(separatedBy: "\n")
    var segmentURLs: [URL] = []
    for raw in lines {
      let line = raw.trimmingCharacters(in: .whitespaces)
      if line.isEmpty || line.hasPrefix("#") { continue }
      if let segURL = URL(string: line, relativeTo: baseURL)?.absoluteURL {
        segmentURLs.append(segURL)
      }
      if segmentURLs.count >= 120 { break }
    }
    guard !segmentURLs.isEmpty else { return nil }

    var combinedCues: [String] = []
    for segURL in segmentURLs {
      guard let (segData, _) = try? await session.data(for: makeRequest(segURL)),
            let segText = String(data: segData, encoding: .utf8) else {
        continue
      }
      let normalized = segText
        .replacingOccurrences(of: "\r\n", with: "\n")
        .replacingOccurrences(of: "\r", with: "\n")
      var bodyText = normalized
      if bodyText.hasPrefix("WEBVTT") {
        if let firstBlank = bodyText.range(of: "\n\n") {
          bodyText = String(bodyText[firstBlank.upperBound...])
        } else {
          continue
        }
      }
      let trimmed = bodyText.trimmingCharacters(in: .whitespacesAndNewlines)
      if !trimmed.isEmpty {
        combinedCues.append(trimmed)
      }
    }
    guard !combinedCues.isEmpty else { return nil }

    let dest = FileManager.default.temporaryDirectory
      .appendingPathComponent("vs-hls-sub-\(abs(playlistURL.absoluteString.hashValue)).vtt")
    let finalVTT = "WEBVTT\n\n" + combinedCues.joined(separator: "\n\n") + "\n"
    do {
      try finalVTT.write(to: dest, atomically: true, encoding: .utf8)
      return dest
    } catch {
      return nil
    }
  }

  private struct TrimmedMasterResult {
    let playlist: String
    let audioRenditionURL: URL?
    let subtitleTracks: [(lang: String, title: String, playlistURL: URL)]
  }

  private static func trimMasterPlaylist(_ body: String, baseURL: URL) -> TrimmedMasterResult? {
    let rawLines = body
      .replacingOccurrences(of: "\r\n", with: "\n")
      .replacingOccurrences(of: "\r", with: "\n")
      .components(separatedBy: "\n")

    var headerLines: [String] = ["#EXTM3U"]
    var audioEntries: [AudioRendition] = []
    var zhSubCandidates: [SubtitleRendition] = []
    var enSubCandidates: [SubtitleRendition] = []
    var variants: [VideoVariant] = []

    var i = 0
    while i < rawLines.count {
      let line = rawLines[i].trimmingCharacters(in: .whitespaces)
      i += 1
      if line.isEmpty { continue }

      if line.hasPrefix("#EXT-X-VERSION:") || line == "#EXT-X-INDEPENDENT-SEGMENTS" {
        if !headerLines.contains(line) {
          headerLines.append(line)
        }
        continue
      }

      if line.hasPrefix("#EXT-X-MEDIA:") {
        let attrText = String(line.dropFirst("#EXT-X-MEDIA:".count))
        let attrs = parseAttributes(attrText)
        let type = attrs["TYPE"]?.uppercased() ?? ""
        if type == "AUDIO",
           let groupID = attrs["GROUP-ID"], !groupID.isEmpty,
           let rawURI = attrs["URI"], !rawURI.isEmpty,
           let absURI = URL(string: rawURI, relativeTo: baseURL)?.absoluteURL.absoluteString {
          let rewritten = replaceQuotedAttribute(in: line, key: "URI", with: absURI)
          let isDefault = attrs["DEFAULT"]?.uppercased() == "YES"
          let isAutoSelect = attrs["AUTOSELECT"]?.uppercased() == "YES"
          let channelsRaw = attrs["CHANNELS"] ?? "0"
          let channelPrefix = channelsRaw.prefix { $0.isNumber }
          let channels = Int(channelPrefix) ?? 0
          audioEntries.append(AudioRendition(
            index: audioEntries.count,
            groupID: groupID,
            isDefault: isDefault,
            isAutoSelect: isAutoSelect,
            channels: channels,
            rewrittenLine: rewritten,
            absoluteURI: absURI
          ))
        } else if type == "SUBTITLES",
                  let rawURI = attrs["URI"], !rawURI.isEmpty,
                  let absURI = URL(string: rawURI, relativeTo: baseURL)?.absoluteURL.absoluteString {
          let rawLang = (attrs["LANGUAGE"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
          if rawLang == "zh-cn" || rawLang == "zh-hans" || rawLang == "chs" {
            zhSubCandidates.append(SubtitleRendition(lang: "zh-cn", title: "中文", priority: 3, absoluteURI: absURI))
          } else if rawLang == "zh" || rawLang == "zho" || rawLang == "chi" {
            zhSubCandidates.append(SubtitleRendition(lang: "zh-cn", title: "中文", priority: 2, absoluteURI: absURI))
          } else if rawLang.hasPrefix("zh-") {
            zhSubCandidates.append(SubtitleRendition(lang: "zh-tw", title: "中文（繁体）", priority: 1, absoluteURI: absURI))
          } else if rawLang == "en" || rawLang == "eng" {
            enSubCandidates.append(SubtitleRendition(lang: "en", title: "English", priority: 2, absoluteURI: absURI))
          } else if rawLang.hasPrefix("en-") {
            enSubCandidates.append(SubtitleRendition(lang: "en", title: "English", priority: 1, absoluteURI: absURI))
          }
        }
        continue
      }

      if line.hasPrefix("#EXT-X-STREAM-INF:") {
        let attrText = String(line.dropFirst("#EXT-X-STREAM-INF:".count))
        var uriLine: String? = nil
        while i < rawLines.count {
          let next = rawLines[i].trimmingCharacters(in: .whitespaces)
          i += 1
          if next.isEmpty { continue }
          if next.hasPrefix("#") { continue }
          uriLine = next
          break
        }
        guard let rawURI = uriLine,
              let absURI = URL(string: rawURI, relativeTo: baseURL)?.absoluteURL.absoluteString else {
          continue
        }
        let attrs = parseAttributes(attrText)
        let bandwidth = Int(attrs["BANDWIDTH"] ?? "") ?? Int(attrs["AVERAGE-BANDWIDTH"] ?? "") ?? 0
        let (width, height) = parseResolution(attrs["RESOLUTION"])
        let audioGroup = attrs["AUDIO"].flatMap { $0.isEmpty ? nil : $0 }
        variants.append(VideoVariant(
          bandwidth: bandwidth,
          width: width,
          height: height,
          audioGroup: audioGroup,
          rawAttributes: attrText,
          absoluteURI: absURI
        ))
      }
    }

    guard !variants.isEmpty else { return nil }

    let videoVariants = variants.filter { $0.height > 0 }
    let pool = videoVariants.isEmpty ? variants : videoVariants
    let cappedPool = pool.filter { $0.height <= 1080 }
    let selectionPool = cappedPool.isEmpty ? pool : cappedPool
    guard let chosen = selectionPool.max(by: { lhs, rhs in
      if lhs.bandwidth != rhs.bandwidth { return lhs.bandwidth < rhs.bandwidth }
      return lhs.height < rhs.height
    }) else {
      return nil
    }

    var selectedAudio: AudioRendition? = nil
    if let group = chosen.audioGroup {
      let matches = audioEntries.filter { $0.groupID == group }
      selectedAudio = matches.max(by: { lhs, rhs in
        if lhs.isDefault != rhs.isDefault { return !lhs.isDefault && rhs.isDefault }
        if lhs.isAutoSelect != rhs.isAutoSelect { return !lhs.isAutoSelect && rhs.isAutoSelect }
        if lhs.channels != rhs.channels { return lhs.channels < rhs.channels }
        return lhs.index < rhs.index
      })
    }

    var cleanedAttrs = removeAttribute(from: chosen.rawAttributes, key: "SUBTITLES")
    if selectedAudio == nil {
      cleanedAttrs = removeAttribute(from: cleanedAttrs, key: "AUDIO")
    }

    var output = headerLines
    if let selectedAudio {
      output.append(selectedAudio.rewrittenLine)
    }
    output.append("#EXT-X-STREAM-INF:\(cleanedAttrs)")
    output.append(chosen.absoluteURI)

    var subTracks: [(lang: String, title: String, playlistURL: URL)] = []
    if let bestZH = zhSubCandidates.max(by: { $0.priority < $1.priority }),
       let zhURL = URL(string: bestZH.absoluteURI) {
      subTracks.append((lang: bestZH.lang, title: bestZH.title, playlistURL: zhURL))
    }
    if let bestEN = enSubCandidates.max(by: { $0.priority < $1.priority }),
       let enURL = URL(string: bestEN.absoluteURI) {
      subTracks.append((lang: bestEN.lang, title: bestEN.title, playlistURL: enURL))
    }

    let audioURL = selectedAudio.flatMap { URL(string: $0.absoluteURI) }
    return TrimmedMasterResult(
      playlist: output.joined(separator: "\n") + "\n",
      audioRenditionURL: audioURL,
      subtitleTracks: subTracks
    )
  }

  private static func parseResolution(_ raw: String?) -> (Int, Int) {
    guard let raw else { return (0, 0) }
    let parts = raw.lowercased().split(separator: "x")
    guard parts.count == 2,
          let w = Int(parts[0]),
          let h = Int(parts[1]) else {
      return (0, 0)
    }
    return (w, h)
  }

  private static func splitAttributePairs(_ input: String) -> [String] {
    var result: [String] = []
    var current = ""
    var inQuotes = false
    for ch in input {
      if ch == "\"" {
        inQuotes.toggle()
        current.append(ch)
      } else if ch == "," && !inQuotes {
        let trimmed = current.trimmingCharacters(in: .whitespaces)
        if !trimmed.isEmpty { result.append(trimmed) }
        current = ""
      } else {
        current.append(ch)
      }
    }
    let trimmed = current.trimmingCharacters(in: .whitespaces)
    if !trimmed.isEmpty { result.append(trimmed) }
    return result
  }

  private static func parseAttributes(_ input: String) -> [String: String] {
    var map: [String: String] = [:]
    for pair in splitAttributePairs(input) {
      guard let eq = pair.firstIndex(of: "=") else { continue }
      let key = pair[..<eq].trimmingCharacters(in: .whitespaces).uppercased()
      var value = pair[pair.index(after: eq)...].trimmingCharacters(in: .whitespaces)
      if value.hasPrefix("\""), value.hasSuffix("\""), value.count >= 2 {
        value = String(value.dropFirst().dropLast())
      }
      map[key] = value
    }
    return map
  }

  private static func replaceQuotedAttribute(in line: String, key: String, with newValue: String) -> String {
    guard let colon = line.firstIndex(of: ":") else { return line }
    let prefix = String(line[...colon])
    let rest = String(line[line.index(after: colon)...])
    let upperKey = key.uppercased()
    let updated = splitAttributePairs(rest).map { pair -> String in
      guard let eq = pair.firstIndex(of: "=") else { return pair }
      let k = pair[..<eq].trimmingCharacters(in: .whitespaces).uppercased()
      if k == upperKey {
        return "\(pair[..<eq])=\"\(newValue)\""
      }
      return pair
    }
    return prefix + updated.joined(separator: ",")
  }

  private static func removeAttribute(from attrText: String, key: String) -> String {
    let upperKey = key.uppercased()
    let kept = splitAttributePairs(attrText).filter { pair in
      guard let eq = pair.firstIndex(of: "=") else { return true }
      let k = pair[..<eq].trimmingCharacters(in: .whitespaces).uppercased()
      return k != upperKey
    }
    return kept.joined(separator: ",")
  }
}
