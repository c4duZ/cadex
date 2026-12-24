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
    /// The project's color as on the Mac ("#5B9CF5") and its emoji, for its mark on the phone.
    public var tint: String?
    public var emoji: String?
    /// The project's picture as a small PNG data URL (WebPicture.thumbnail): never a disk path.
    public var picture: String?

    public init(id: String, name: String, terminals: [WebTerminal], tint: String? = nil, emoji: String? = nil, picture: String? = nil) {
        self.picture = picture
        self.id = id
        self.name = name
        self.terminals = terminals
        self.tint = tint
        self.emoji = emoji
    }

    var json: [String: Any] {
        var out: [String: Any] = ["id": id, "name": name, "terminals": terminals.map(\.json)]
        if let tint { out["tint"] = tint }
        if let emoji, !emoji.isEmpty { out["emoji"] = emoji }
        if let picture { out["picture"] = picture }
        return out
    }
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
    /// What its agent says it is doing ("Running tests…"), as it reported it.
    public var doing: String
    /// It ended (done or failed) and the owner has not opened it.
    public var unseen: Bool
    /// What it asks in a sentence, while it needs the owner.
    public var ask: String
    /// The last thing a finished agent said (its first line).
    public var last: String
    /// The command a plain shell runs; `since` is then when it started.
    public var command: String
    /// Its name in the daemon, the same after Cadex opens again: a notice sent before finds it.
    public var kept: String?

    public init(id: String, name: String, state: String? = nil, note: String = "", waiting: String = "", since: Double? = nil,
                account: String? = nil, claude: Bool = false, doing: String = "", unseen: Bool = false, ask: String = "", last: String = "", command: String = "",
                kept: String? = nil) {
        self.kept = kept
        self.ask = ask
        self.last = last
        self.command = command
        self.doing = doing
        self.unseen = unseen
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
        if !doing.isEmpty { out["doing"] = doing }
        if unseen { out["unseen"] = true }
        if !ask.isEmpty { out["ask"] = ask }
        if !last.isEmpty { out["last"] = last }
        if !command.isEmpty { out["command"] = command }
        if let kept { out["kept"] = kept }
        return out
    }
}

public struct WebWaiting: Equatable, Sendable {
    /// The request's id in the app (AgentRequest.id): what the page's answer names.
    public var id: String
    /// The terminal that waits, when the app knows it (a click goes there).
    public var terminal: String?
    public var who: String
    public var project: String
    public var ask: String
    public var since: Double
    /// "permission", "question" or "blocked" (it needs the owner and has no card: only the terminal).
    public var kind: String
    /// For a permission, the tool ("Bash") and the whole command or file, never cut (ADR 0049: the
    /// owner sees what Permitir allows); for a question, its text and options.
    public var title: String
    public var detail: String
    /// Allow and Deny answer it from the phone: its hook waits (ADR 0023).
    public var canAnswer: Bool
    public var options: [String]

    public init(id: String = "", terminal: String?, who: String, project: String, ask: String, since: Double, kind: String = "permission",
                title: String = "", detail: String = "", canAnswer: Bool = false, options: [String] = []) {
        self.id = id
        self.terminal = terminal
        self.who = who
        self.project = project
        self.ask = ask
        self.since = since
        self.kind = kind
        self.title = title
        self.detail = detail
        self.canAnswer = canAnswer
        self.options = options
    }

    var json: [String: Any] {
        var out: [String: Any] = ["id": id, "who": who, "project": project, "ask": ask, "since": since.rounded(), "kind": kind, "title": title]
        if let terminal { out["terminal"] = terminal }
        if !detail.isEmpty { out["detail"] = detail }
        if canAnswer { out["canAnswer"] = true }
        if !options.isEmpty { out["options"] = options }
        return out
    }
}
