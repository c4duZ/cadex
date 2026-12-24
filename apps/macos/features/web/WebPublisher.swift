import Foundation

/// Keeps the phones' Projetos screen in step with the Mac (plan 41 B): a new
/// phone gets the screen at once; while any phone is connected, the app's
/// state is read once a second and sent only when it changed (the spec asks
/// a state change on the page within 1 s). With no phone, nothing runs.
/// The page's requests to run a command are checked against a short list; the
/// only other change it may ask is a terminal's account (WebAccounts.swift).
@MainActor
public final class WebPublisher {
    public static let shared = WebPublisher()

    /// The commands the page may run, by id (ADR 0005); anything else is refused here.
    public static let allowed: Set<String> = ["project.new-terminal", "project.new-claude"]
    static let every: TimeInterval = 1

    /// The screen as the Mac shows it now (set by the app).
    public var home: (() -> WebHome)?
    /// The Mac's theme (and Vidro's blurred wallpaper), as the app has it now (WebTheme.swift).
    public var theme: (() -> WebTheme?)?
    /// Runs an allowed command for a project's folder; the answer goes back to the page.
    public var run: ((_ command: String, _ project: String) -> [String: Any])?
    /// Switches a terminal (by key) to an account (by id), both checked against the home first
    /// (accountAnswer); with `newTerminal`, its Claude goes on in a new terminal of the project
    /// instead (the new one's key in `opened`); with `briefing`, a new conversation that starts from
    /// the memory's briefing instead of the same one. The answer says what happened, for the notice.
    public var switchAccount: ((_ terminal: String, _ account: String, _ newTerminal: Bool, _ briefing: Bool) -> [String: Any])?
    /// True when the first phone connects, false when the last one leaves: the app reads what
    /// the page needs (the agents' sessions, for each terminal's account) only meanwhile.
    public var onPhones: ((Bool) -> Void)?
    /// Answers a request (`approve`, `deny`, or `answer` with an option's index) by its id, as the
    /// app's attention does; false when it no longer waits (WebRequests.swift).
    public var respond: ((_ action: String, _ id: String, _ option: Int?) -> Bool)?
    /// Opens an agent with the owner's words in a new terminal of a project (folder), in an account
    /// (dir, nil: the project's); the answer has `ok`, `terminal` (its key) or `error`.
    public var start: ((_ project: String, _ account: String?, _ text: String) -> [String: Any])?
    /// Types a message of the Leitura into a terminal (by key) as the owner's words; false: not typed.
    public var prompt: ((_ terminal: String, _ text: String) -> Bool)?
    /// A phone said yes to notices (the page's push subscription).
    public var subscribe: ((WebPush.Subscription) -> Void)?
    /// To every phone, and to one (tests put fakes).
    var broadcast: ([String: Any]) -> Void = { WebServer.shared.broadcast($0) }
    var phones: () -> Int = { WebServer.shared.count }

    var last: WebHome?
    private var lastTheme: WebTheme?
    /// The home the phones have now: a request is answered only if they were shown it.
    var lastHome: WebHome? { last }
    private var timer: Timer?

    init() {}

    /// Wires the server's connections to this (once, by the app).
    public func attach(to server: WebServer = .shared) {
        server.onConnect = { connection in
            Task { @MainActor in WebPublisher.shared.connected(connection) }
        }
        server.onDisconnect = { connection in
            Task { @MainActor in
                WebMirror.shared.leave(connection.id)
                WebReading.shared.stop(connection.id)
                WebPublisher.shared.disconnected()
            }
        }
        server.onMessage = { connection, message in
            nonisolated(unsafe) let message = message
            Task { @MainActor in WebPublisher.shared.received(message, from: connection) }
        }
    }

    func connected(_ connection: WebConnection) {
        let now = home?() ?? WebHome()
        last = now
        connection.send(now.message())
        if let look = theme?() {
            lastTheme = look
            connection.send(look.message())
        }
        guard timer == nil else { return }
        onPhones?(true)
        timer = Timer.scheduledTimer(withTimeInterval: Self.every, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
    }

    func disconnected() {
        guard phones() == 0 else { return }
        if timer != nil { onPhones?(false) }
        timer?.invalidate()
        timer = nil
        last = nil
        lastTheme = nil
    }

    /// Sends the screen and the theme, each only if it changed since the last one sent.
    func tick() {
        if let look = theme?(), look != lastTheme {
            lastTheme = look
            broadcast(look.message())
        }
        guard let now = home?(), now != last else { return }
        last = now
        broadcast(now.message())
    }

    func received(_ message: [String: Any], from connection: WebConnection) {
        if message["type"] as? String == "push-subscribe" {
            guard let endpoint = message["endpoint"] as? String, endpoint.hasPrefix("https://"),
                  let p256dh = message["p256dh"] as? String, let auth = message["auth"] as? String else { return }
            subscribe?(WebPush.Subscription(endpoint: endpoint, p256dh: p256dh, auth: auth))
            connection.send(["type": "push-ok"])
            return
        }
        if message["type"] as? String == "start" {
            connection.send(startAnswer(message))
            tick()
            return
        }
        if message["type"] as? String == "prompt" {
            connection.send(promptAnswer(message))
            return
        }
        if WebReading.shared.received(message, from: connection) { return }
        if message["type"] as? String == "request" {
            connection.send(requestAnswer(message))
            tick()
            return
        }
        if message["type"] as? String == "account" {
            connection.send(accountAnswer(message))
            tick()
            return
        }
        guard message["type"] as? String == "run" else { WebMirror.shared.received(message, from: connection); return }
        connection.send(answer(message))
        tick()
    }

    /// The answer to a "run" message: refused unless allowed and with a project.
    func answer(_ message: [String: Any]) -> [String: Any] {
        guard let command = message["command"] as? String, Self.allowed.contains(command) else {
            return ["type": "ran", "ok": false, "error": "not allowed from the phone"]
        }
        guard let project = message["project"] as? String, !project.isEmpty else {
            return ["type": "ran", "ok": false, "error": "no project"]
        }
        var reply = run?(command, project) ?? ["ok": false, "error": "Cadex is closing"]
        reply["type"] = "ran"
        return reply
    }
}
