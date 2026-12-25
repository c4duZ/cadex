import CryptoKit
import Darwin
import Foundation

/// The Cadex Web (docs/spec/web.md, plan 41 A): the page and its WebSocket.
/// The app hands it each connection that came through the tailnet listener
/// on port 47102 (this Mac's 100.x only, the owner's devices only by WhoIs);
/// this serves the page's files and keeps the phones that opened /ws.
public final class WebServer: @unchecked Sendable {
    public static let shared = WebServer()
    public static let port: UInt16 = 47_102
    /// What the page and the app agree on; the page reloads on a new one.
    public static let version = 1

    /// This Mac's VAPID public key for the page's notices (set by the app; empty: no notices).
    public var pushKey: (@Sendable () -> String)?
    /// The tailnet login of this Mac's owner: the only one let in through `tailscale serve`.
    public var ownerLogin = ""
    /// This Mac's name, for the page's title (set by the app).
    public var macName = Host.current().localizedName ?? "Mac"
    /// A message from a phone (a JSON object with "type"), off the main thread.
    public var onMessage: (@Sendable (WebConnection, [String: Any]) -> Void)?
    /// A phone connected (after its hello), and one left; off the main thread.
    public var onConnect: (@Sendable (WebConnection) -> Void)?
    public var onDisconnect: (@Sendable (WebConnection) -> Void)?
    /// The folder with the page's files (tests put another).
    var pageFolder: URL? = WebServer.findPage()

    /// The page's files hashed, sent in the hello: a page that reconnects to a Cadex with other
    /// files reloads, since an open page (the Home Screen app kept in memory) went on with the old
    /// ones after the Mac's Cadex changed (the owner, 2026-12-10).
    var pageStamp: String {
        lock.lock()
        defer { lock.unlock() }
        if let stamp = stampCache { return stamp }
        guard let folder = pageFolder else { return "" }
        var hash = SHA256()
        for name in Set(Self.files.values.map(\.name)).sorted() {
            hash.update(data: Data(name.utf8))
            hash.update(data: (try? Data(contentsOf: folder.appendingPathComponent(name))) ?? Data())
        }
        let stamp = hash.finalize().prefix(8).map { String(format: "%02x", $0) }.joined()
        stampCache = stamp
        return stamp
    }
    private var stampCache: String?

    private let queue = DispatchQueue(label: "cadex.web", qos: .userInitiated, attributes: .concurrent)
    private let lock = NSLock()
    private var connections: [UUID: WebConnection] = [:]

    init() {}

    /// The page's files: loose in Contents/Resources/web-page in Cadex.app
    /// (the build copies them; Bundle.module looks at the .app's root, which
    /// signing refuses), the package's resource in development.
    static func findPage() -> URL? {
        Bundle.main.url(forResource: "web-page", withExtension: nil) ?? Bundle.module.url(forResource: "page", withExtension: nil)
    }

    /// The phones connected now.
    public var count: Int {
        lock.lock()
        defer { lock.unlock() }
        return connections.count
    }

    /// The phone used last, and when: the bar's Phone card says it (2026-12-25). Kept between runs.
    public struct LastPhone: Equatable, Sendable {
        /// "iPhone", "iPad", "Android", or empty when the browser does not say.
        public var device: String
        public var at: Date
    }

    public var lastPhone: LastPhone? {
        let kept = UserDefaults.standard
        guard let at = kept.object(forKey: "web.lastPhoneAt") as? Date else { return nil }
        return LastPhone(device: kept.string(forKey: "web.lastPhone") ?? "", at: at)
    }

    static func device(userAgent: String) -> String {
        ["iPhone", "iPad", "Android"].first { userAgent.contains($0) } ?? ""
    }

    private func notePhone(_ device: String) {
        UserDefaults.standard.set(device, forKey: "web.lastPhone")
        UserDefaults.standard.set(Date(), forKey: "web.lastPhoneAt")
    }

    /// A connection the listener let in; this owns `fd` from here. `viaServe`: it came through
    /// the loopback port of `tailscale serve`, so the request must carry the owner's login.
    public func accept(_ fd: Int32, viaServe: Bool = false) {
        queue.async { [self] in serve(fd, viaServe: viaServe) }
    }

    /// Through `tailscale serve`: the owner's login, set by Tailscale, or nothing gets in.
    func allowed(_ request: WebHTTP.Request, viaServe: Bool) -> Bool {
        guard viaServe else { return true }
        guard !ownerLogin.isEmpty, let login = request.header("tailscale-user-login") else { return false }
        return login.caseInsensitiveCompare(ownerLogin) == .orderedSame
    }

    /// To every phone.
    public func broadcast(_ object: [String: Any]) {
        lock.lock()
        let all = Array(connections.values)
        lock.unlock()
        for connection in all { connection.send(object) }
    }

    /// The Cadex Web turned off: every phone is told and let go.
    public func closeAll() {
        lock.lock()
        let all = Array(connections.values)
        lock.unlock()
        for connection in all { connection.close(1001) }
    }

    func serve(_ fd: Int32, viaServe: Bool = false) {
        var on: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
        var timeout = timeval(tv_sec: 5, tv_usec: 0)
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
        guard let (head, rest) = WebHTTP.readHead(fd), let request = WebHTTP.parse(head) else { Darwin.close(fd); return }
        guard allowed(request, viaServe: viaServe) else {
            WebHTTP.reply(fd, 403, "text/plain", Data("Only this Mac's owner, by Tailscale.".utf8))
            Darwin.close(fd)
            return
        }
        if request.isUpgrade { return upgrade(fd, request, pending: rest) }
        defer { Darwin.close(fd) }
        guard request.method == "GET" || request.method == "HEAD" else {
            return WebHTTP.reply(fd, 405, "text/plain", Data("no".utf8))
        }
        guard let (data, type) = file(request.path) else {
            return WebHTTP.reply(fd, 404, "text/plain", Data("not here".utf8), head: request.method == "HEAD")
        }
        if WebGzip.worthIt(type), WebGzip.accepted(request.header("accept-encoding")), let small = WebGzip.gzip(data) {
            return WebHTTP.reply(fd, 200, type, small, head: request.method == "HEAD", gzipped: true)
        }
        WebHTTP.reply(fd, 200, type, data, head: request.method == "HEAD")
    }

    /// Only the page's own files, by a fixed list: nothing of the disk is reachable by a path.
    static let files: [String: (name: String, type: String)] = [
        "/": ("index.html", "text/html; charset=utf-8"),
        "/app.css": ("app.css", "text/css; charset=utf-8"),
        "/app.js": ("app.js", "text/javascript; charset=utf-8"),
        "/tokens.css": ("tokens.css", "text/css; charset=utf-8"),
        "/home.js": ("home.js", "text/javascript; charset=utf-8"),
        "/home.css": ("home.css", "text/css; charset=utf-8"),
        "/cards.js": ("cards.js", "text/javascript; charset=utf-8"),
        "/new.js": ("new.js", "text/javascript; charset=utf-8"),
        "/swipe.js": ("swipe.js", "text/javascript; charset=utf-8"),
        "/saved.js": ("saved.js", "text/javascript; charset=utf-8"),
        "/icons.js": ("icons.js", "text/javascript; charset=utf-8"),
        "/term.js": ("term.js", "text/javascript; charset=utf-8"),
        "/touch.js": ("touch.js", "text/javascript; charset=utf-8"),
        "/past.js": ("past.js", "text/javascript; charset=utf-8"),
        "/read.js": ("read.js", "text/javascript; charset=utf-8"),
        "/compose.js": ("compose.js", "text/javascript; charset=utf-8"),
        "/read.css": ("read.css", "text/css; charset=utf-8"),
        "/flow.css": ("flow.css", "text/css; charset=utf-8"),
        "/glass.css": ("glass.css", "text/css; charset=utf-8"),
        "/theme.js": ("theme.js", "text/javascript; charset=utf-8"),
        "/markdown.js": ("markdown.js", "text/javascript; charset=utf-8"),
        "/flow.js": ("flow.js", "text/javascript; charset=utf-8"),
        "/subagents.js": ("subagents.js", "text/javascript; charset=utf-8"),
        "/keys.js": ("keys.js", "text/javascript; charset=utf-8"),
        "/menu.js": ("menu.js", "text/javascript; charset=utf-8"),
        "/account.js": ("account.js", "text/javascript; charset=utf-8"),
        "/account.css": ("account.css", "text/css; charset=utf-8"),
        "/viewer.js": ("viewer.js", "text/javascript; charset=utf-8"),
        "/push.js": ("push.js", "text/javascript; charset=utf-8"),
        "/sw.js": ("sw.js", "text/javascript; charset=utf-8"),
        "/manifest.webmanifest": ("manifest.webmanifest", "application/manifest+json"),
        "/icon-180.png": ("icon-180.png", "image/png"),
        "/icon-192.png": ("icon-192.png", "image/png"),
        "/icon-512.png": ("icon-512.png", "image/png"),
    ]

    func file(_ path: String) -> (Data, String)? {
        guard let entry = Self.files[path], let folder = pageFolder,
              let data = try? Data(contentsOf: folder.appendingPathComponent(entry.name)) else { return nil }
        return (data, entry.type)
    }

    private func upgrade(_ fd: Int32, _ request: WebHTTP.Request, pending: Data) {
        guard WebHTTP.sameOrigin(request), let key = request.header("sec-websocket-key") else {
            WebHTTP.reply(fd, 403, "text/plain", Data("no".utf8))
            Darwin.close(fd)
            return
        }
        guard WebHTTP.writeAll(fd, WebHTTP.upgradeReply(key: key)) else { Darwin.close(fd); return }
        let connection = WebConnection(fd: fd)
        lock.lock()
        connections[connection.id] = connection
        lock.unlock()
        var hello: [String: Any] = ["type": "hello", "mac": macName, "version": Self.version, "page": pageStamp]
        if let key = pushKey?(), !key.isEmpty { hello["push"] = key }
        connection.send(hello)
        let device = Self.device(userAgent: request.header("user-agent") ?? "")
        notePhone(device)
        onConnect?(connection)
        connection.run(pending: pending) { data in self.received(data, from: connection) }
        lock.lock()
        connections[connection.id] = nil
        lock.unlock()
        notePhone(device)
        onDisconnect?(connection)
        Darwin.close(fd)
    }

    /// The page's keep-alive is answered here; the rest goes to the app.
    private func received(_ data: Data, from connection: WebConnection) {
        guard let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let type = object["type"] as? String else { return }
        if type == "ping" { connection.send(["type": "pong"]); return }
        onMessage?(connection, object)
    }
}
