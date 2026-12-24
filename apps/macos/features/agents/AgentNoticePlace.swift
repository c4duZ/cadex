import Foundation

/// Where a click on a notification goes, carried by the notification itself (docs/spec/agents.md,
/// Notificações). It named only the agent's session: with none found at the stop, or ended or
/// changed since, the click did nothing or opened the Files panel (the owner, 2026-12-24).
public struct AgentNoticePlace: Equatable, Sendable {
    /// The terminal's name in the daemon: the same after Cadex opens again.
    public var kept: String?
    /// The terminal's key in the app that posted it, and which run of the app that was: a key is an
    /// address, another terminal's in another run.
    public var terminal: String?
    public var launch: String?
    /// The agent's session, for one that runs outside Cadex's terminals.
    public var session: String?

    /// This run of the app.
    public static let thisLaunch = UUID().uuidString

    public init(terminal: String? = nil, kept: String? = nil, session: String? = nil) {
        self.terminal = terminal.flatMap { $0.isEmpty ? nil : $0 }
        self.kept = kept
        self.session = session
        launch = self.terminal == nil ? nil : Self.thisLaunch
    }

    init(info: [AnyHashable: Any]) {
        kept = info["kept"] as? String
        terminal = info["terminal"] as? String
        launch = info["launch"] as? String
        session = info["session"] as? String
    }

    public var info: [String: String] {
        var out: [String: String] = [:]
        if let kept { out["kept"] = kept }
        if let terminal { out["terminal"] = terminal }
        if let launch { out["launch"] = launch }
        if let session { out["session"] = session }
        return out
    }

    /// It names a terminal of Cadex, open or not.
    public var namesTerminal: Bool { kept != nil || terminal != nil }
    public var isEmpty: Bool { !namesTerminal && session == nil }

    /// Whether the terminal with this name in the daemon and this key is the one.
    public func matches(kept: String?, key: String) -> Bool {
        if let mine = self.kept { return mine == kept }
        return terminal == key && launch == Self.thisLaunch
    }
}
