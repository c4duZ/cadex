import Foundation

/// What the page's Projetos screen shows (docs/spec/web.md, Projetos): the
/// projects in the Mac's order, the terminals open in each, and the ones
/// waiting for the owner. The app fills it from what its sidebar shows; this
/// turns it into the page's message. Pure, for the tests.
public struct WebHome: Equatable, Sendable {
    public var projects: [WebProject]
    public var waiting: [WebWaiting]
    /// The Claude accounts a terminal can switch to (WebAccounts.swift).
    public var accounts: [WebAccount]

    public init(projects: [WebProject] = [], waiting: [WebWaiting] = [], accounts: [WebAccount] = []) {
        self.projects = projects
        self.waiting = waiting
        self.accounts = accounts
    }

    /// The `home` message the page draws.
    public func message() -> [String: Any] {
        ["type": "home", "projects": projects.map(\.json), "waiting": waiting.map(\.json), "accounts": accounts.map(\.json)]
    }
}

public struct WebProject: Equatable, Sendable {
    /// The project's folder: what Novo terminal and Novo Claude name.
    public var id: String
    public var name: String
    public var terminals: [WebTerminal]

    public init(id: String, name: String, terminals: [WebTerminal]) {
        self.id = id
        self.name = name
        self.terminals = terminals
    }

    var json: [String: Any] { ["id": id, "name": name, "terminals": terminals.map(\.json)] }
}

public struct WebTerminal: Equatable, Sendable {
    /// The terminal's key in the app (the page asks for its screen by it).
    public var id: String
    public var name: String
    /// working, needs, done, failed, idle; nil: a plain shell.
    public var state: String?
    /// ":3000", "38s", "Opus".
    public var note: String
    /// What it waits for ("wants to run git push"), when it waits.
    public var waiting: String
    /// When the state last changed, in seconds since 1970; nil for a plain shell.
    public var since: Double?
    /// The account its Claude runs in, else the one a `claude` typed there opens in (an id of
    /// `WebHome.accounts`); nil when the Mac has none to say.
    public var account: String?
    /// A Claude runs in it now: choosing another account goes on with the same conversation.
    public var claude: Bool

    public init(id: String, name: String, state: String? = nil, note: String = "", waiting: String = "", since: Double? = nil,
                account: String? = nil, claude: Bool = false) {
        self.account = account
        self.claude = claude
        self.id = id
        self.name = name
        self.state = state
        self.note = note
        self.waiting = waiting
        self.since = since
    }

    var json: [String: Any] {
        var out: [String: Any] = ["id": id, "name": name]
        if let state { out["state"] = state }
        if !note.isEmpty { out["note"] = note }
        if !waiting.isEmpty { out["waiting"] = waiting }
        if let since { out["since"] = since.rounded() }
        if let account { out["account"] = account }
        if claude { out["claude"] = true }
        return out
    }
}

public struct WebWaiting: Equatable, Sendable {
    /// The terminal that waits, when the app knows it (a click goes there).
    public var terminal: String?
    public var who: String
    public var project: String
    public var ask: String
    public var since: Double

    public init(terminal: String?, who: String, project: String, ask: String, since: Double) {
        self.terminal = terminal
        self.who = who
        self.project = project
        self.ask = ask
        self.since = since
    }

    var json: [String: Any] {
        var out: [String: Any] = ["who": who, "project": project, "ask": ask, "since": since.rounded()]
        if let terminal { out["terminal"] = terminal }
        return out
    }
}
