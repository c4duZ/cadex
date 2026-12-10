import Foundation

/// The accounts the page offers to switch a terminal to (the owner, 2026-12-10: "what I missed on
/// the phone is the switch-account button; it's very important"). Only what the sheet shows goes
/// out: an id the Mac maps back, the name the Mac shows and how much of its limit it used; never a
/// token, a login or an e-mail of the login. Pure, for the tests.
public struct WebAccount: Equatable, Sendable {
    /// One of the plan's windows (the 5 hour session, the week): the share used and when it resets.
    public struct Window: Equatable, Sendable {
        /// 0 to 100.
        public var used: Int
        public var resets: Date?

        public init(used: Int, resets: Date? = nil) {
            self.used = used
            self.resets = resets
        }

        var json: [String: Any] {
            var out: [String: Any] = ["used": used]
            if let resets { out["resets"] = Int(resets.timeIntervalSince1970) }
            return out
        }
    }

    /// What the page sends back to choose it (the account's folder on the Mac).
    public var id: String
    public var name: String
    /// 0 to 100, the fuller of the two windows, for the chip; nil when the Mac has not read it.
    public var used: Int?
    /// The sheet's two bars (the owner, 2026-12-10: "show the session against the week").
    public var session: Window?
    public var week: Window?

    public init(id: String, name: String, used: Int? = nil, session: Window? = nil, week: Window? = nil) {
        self.id = id
        self.name = name
        self.used = used
        self.session = session
        self.week = week
    }

    var json: [String: Any] {
        var out: [String: Any] = ["id": id, "name": name]
        if let used { out["used"] = used }
        if let session { out["session"] = session.json }
        if let week { out["week"] = week.json }
        return out
    }
}

/// The page's `{type: "account", terminal, account, new, carry}`: the one thing besides the allowed
/// commands the page may change on the Mac. `new` true is "Terminal novo" (the owner, 2026-12-10:
/// "the continue-in-another-account button is important too"): the terminal's Claude goes on in a
/// new terminal and this one stays as it is; only for a terminal with a Claude. Checked here
/// against the home the Mac sent last, so the page can only name a terminal it was shown and an
/// account it was offered.
extension WebPublisher {
    func accountAnswer(_ message: [String: Any]) -> [String: Any] {
        let home = self.home?() ?? WebHome()
        let shown = home.projects.lazy.flatMap(\.terminals).first { $0.id == message["terminal"] as? String }
        guard let terminal = shown?.id else {
            return ["type": "switched", "ok": false, "error": "Esse terminal não está mais aberto no Mac"]
        }
        guard let account = message["account"] as? String, home.accounts.contains(where: { $0.id == account }) else {
            return ["type": "switched", "ok": false, "error": "Essa conta não está no Mac"]
        }
        let newTerminal = message["new"] as? Bool == true
        // "carry": "briefing" (the owner, 2026-12-10: "continue in another account, with the
        // briefing and with the same conversation"): a new conversation from the memory's briefing.
        let briefing = message["carry"] as? String == "briefing"
        if newTerminal || briefing, shown?.claude != true {
            return ["type": "switched", "ok": false, "error": "Não há Claude neste terminal para continuar"]
        }
        var reply = switchAccount?(terminal, account, newTerminal, briefing) ?? ["ok": false, "error": "O Cadex está fechando"]
        reply["type"] = "switched"
        reply["terminal"] = terminal
        return reply
    }
}
