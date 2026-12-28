import Foundation

/// Where a line is in the receiver's file: a conversation is read from it when opened, never held.
public struct BotSpan: Equatable, Hashable, Sendable {
    public let offset: UInt64
    public let length: Int
}

/// How late an event came: `wait`, from when it happened to when the robot could send it; `network`,
/// from there to this Mac. Never negative: the Grok machine's clock may be ahead of this one's.
public struct BotDelay: Equatable, Sendable {
    public var wait: TimeInterval = 0
    public var network: TimeInterval = 0
}

/// One line of the receiver's file (docs/spec/bots.md): what the robot, on the Grok Bot's machine,
/// says it did. Its texts are another machine's content: drawn, never obeyed (ADR 0051).
public struct BotEvent: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case started(reason: String, limit: Int?)
        case step(String)
        /// What a tool gave back: only its line, for the conversation.
        case toolResult
        case ended(Ending)
        /// A command the bot ran on the robot: what it asked and all it got back.
        case command(BotCommand)
        /// The routine woke the robot: "aviso" or "faxina".
        case called(BotCall)
    }

    public struct Ending: Equatable, Sendable {
        public var failed = false
        public var cost: Double?
        public var minutes: Double?
        public var needs: [String] = []
        public var result = ""
    }

    /// The places drawn for a bot at most, whatever the event says: it is another machine's number.
    static let mostPlaces = 16

    public let key: String
    /// The conversation line's own id in Claude Code: a resumed session is sent again whole, with new
    /// events, and only this says it is the same line.
    public let lineID: String?
    public let bot: String
    public let company: String
    public let repository: String
    /// The Claude account: a folder's name (".claude-acme") on a machine that enters by token.
    public let account: String
    public let at: Date
    public let arrived: Date?
    public let delay: BotDelay
    public let session: String
    public let phase: String
    public let target: String
    public let task: String
    public let kind: Kind
    public var span: BotSpan
    /// It is part of the conversation.
    public let isPassage: Bool

    /// nil: a broken line, or an event this version does not know.
    public init?(_ data: Data, span: BotSpan) {
        guard let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let at = Self.date(object["quando"]) else { return nil }
        func text(_ key: String) -> String { object[key] as? String ?? "" }
        let state = text("estado"), session = text("sessao")
        switch (text("tipo"), state) {
        case ("sessao", _) where session.isEmpty: return nil
        case ("sessao", "começou"): kind = .started(reason: text("motivo"), limit: (object["paralelo_max"] as? NSNumber).map { min(max($0.intValue, 1), Self.mostPlaces) })
        case ("sessao", "passo"): kind = .step(text("passo"))
        case ("sessao", "resultado"): kind = .toolResult
        case ("sessao", "terminou"), ("sessao", "falhou"):
            kind = .ended(Ending(failed: state == "falhou", cost: (object["custo"] as? NSNumber)?.doubleValue,
                                 minutes: (object["minutos"] as? NSNumber)?.doubleValue,
                                 needs: object["precisa_de_voce"] as? [String] ?? [], result: text("resultado")))
        case ("robo", _):
            if let line = object["comando"] as? String {
                kind = .command(BotCommand(line: line, received: Self.date(object["recebido_em"]) ?? at, answered: at, word: text("palavra"),
                                           text: text("texto"), sessions: object["sessoes"] as? [String]))
            } else if object["origem"] != nil {
                kind = .called(BotCall(origin: text("origem"), waits: !text("rotina").hasPrefix("sai")))
            } else { return nil }
        default: return nil
        }
        let line = object["linha"] as? String
        lineID = line.flatMap(Self.uuid)
        // A repeat (the robot sends again when this Mac was slow to answer) has the same id. Before
        // the ids (b95dc04 of the robot) the content itself tells them apart.
        key = object["id"] as? String ?? [text("quando"), session, state, text("passo"), text("comando"), text("evento"), lineID ?? line.map { String($0.hashValue) } ?? ""]
            .joined(separator: "|")
        (bot, company, account) = (text("bot"), text("empresa"), text("conta"))
        repository = text("repositorio").lowercased()
        (phase, target, task) = (text("fase"), text("alvo"), text("tarefa"))
        self.session = session
        self.at = at
        let sent = Self.date(object["enviado_em"])
        let arrived = Self.date(object["chegou_em"])
        self.arrived = arrived
        delay = BotDelay(wait: max(0, sent.map { $0.timeIntervalSince(at) } ?? 0),
                         network: max(0, sent.flatMap { sent in arrived.map { $0.timeIntervalSince(sent) } } ?? 0))
        isPassage = line != nil || state == "passo"
        self.span = span
    }

    /// What an event adds to the conversation; nil when its place in the file holds another now.
    static func passage(_ data: Data) -> BotPassage? {
        guard let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return nil }
        if let line = object["linha"] as? String { return .line(Data(line.utf8)) }
        return (object["passo"] as? String).map { .step($0) }
    }

    /// The line's own id, found without parsing it again.
    /// The last one: a tool's input may have a uuid of its own, before it. The robot writes a tool's result again with a space after the colon.
    private static func uuid(_ line: String) -> String? {
        guard let start = line.range(of: #""uuid":""#, options: .backwards) ?? line.range(of: #""uuid": ""#, options: .backwards) else { return nil }
        return String(line[start.upperBound...].prefix { $0 != "\"" })
    }

    static func date(_ value: Any?) -> Date? {
        guard let text = value as? String else { return nil }
        return try? Date(text, strategy: .iso8601)
    }
}

/// A part of a conversation: the line as Claude Code wrote it, or, when it was too long for the robot
/// to send (over 60 kB), the step in words.
public enum BotPassage: Equatable, Sendable {
    case line(Data)
    case step(String)
    /// What was asked and what was answered, when it is no line of Claude Code's.
    case prompt(String)
    case reply(String)

    /// The last thing a line says, to know whether the conversation already ends with its result.
    var said: String? {
        guard case .line(let data) = self, let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any], object["type"] as? String == "assistant",
              let parts = (object["message"] as? [String: Any])?["content"] as? [[String: Any]] else { return nil }
        return parts.last { $0["type"] as? String == "text" }?["text"] as? String
    }
}

/// The bot's routine woke the robot, by a notice ("aviso") or the cleanup ("faxina").
public struct BotCall: Equatable, Sendable {
    public let origin: String
    /// It waits for the round and hands its report over; else another routine already does.
    public let waits: Bool
}

/// A command the bot ran, `vez acme` or `pedido acme APP-18 "…"`, and what the robot answered.
public struct BotCommand: Equatable, Sendable {
    public let line: String
    public let received: Date
    public let answered: Date
    /// The protocol's last word: MANDE (send it), FIM, DE NOVO, or empty.
    public let word: String
    public let text: String
    /// The sessions a report covers, exact; nil when the robot did not say.
    public let sessions: [String]?

    /// Read from the line once: the rounds ask for them hundreds of thousands of times, and splitting
    /// the line each time held the app for 1 s with 7 days of events (the owner, 2026-12-28).
    public let verb: String
    /// `vez acme --seguir`: the Grok came back to go on waiting.
    let comesBack: Bool

    init(line: String, received: Date, answered: Date, word: String, text: String, sessions: [String]?) {
        (self.line, self.received, self.answered) = (line, received, answered)
        (self.word, self.text, self.sessions) = (word, text, sessions)
        let words = line.split(whereSeparator: \.isWhitespace)
        verb = words.first.map(String.init) ?? ""
        comesBack = verb == "vez" && words.contains("--seguir")
    }

    /// It holds the wait for the round: the robot is at work until it answers.
    var waits: Bool { verb == "vez" || (isRequest && word == "DE NOVO") }
    /// What the owner asked for a task; a refused one starts nothing.
    var isRequest: Bool { ["pedido", "rodar", "responder"].contains(verb) }
    var isRefused: Bool { isRequest && (word == "MANDE" || text.isEmpty) }
    /// The robot says which session it will run: "vou rodar /qa-pr 35: …", "vai para /triage APP-7".
    func launches(_ session: BotSession) -> Bool {
        guard isRequest, !isRefused else { return false }
        let said = text.split(whereSeparator: \.isWhitespace).map { $0.trimmingCharacters(in: CharacterSet(charactersIn: ":")) }
        guard let index = said.firstIndex(of: "/" + session.phase) else { return false }
        return session.target.isEmpty || (index + 1 < said.count && said[index + 1].lowercased() == session.target.lowercased())
    }
    /// The round's report, handed to the bot to send on.
    public var isDelivery: Bool { verb == "vez" && word == "MANDE" }
}
