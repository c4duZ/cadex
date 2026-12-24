import Foundation

/// The phone's Leitura (plan 43 E, docs/adr/0049-cadex-web-inbox.md): the work of the agent in a
/// terminal as text, from its session's log. A phone says which terminal it reads; the app gives the
/// log's path and a reader of it; the last entries go at once, then once a second only the new ones,
/// and all again when the terminal's conversation changes (a /clear, a resume). Nothing runs without
/// a phone reading, and reading never resizes the terminal on the Mac.
@MainActor
public final class WebReading {
    public static let shared = WebReading()
    static let every: TimeInterval = 1
    /// The first answer keeps the conversation's end: a long session's log has thousands of entries.
    static let keep = 300

    /// A log being read: its path, and the entries added since the last call, already as the page's
    /// JSON (`{k: "me" | "say" | "tool" | "result", ...}`). Called on a background queue.
    public struct Source: @unchecked Sendable {
        public let path: String
        public let readNew: () -> [[String: Any]]
        /// The conversation's subagents now, as the page's JSON (also on the background queue).
        public let subagents: (() -> [[String: Any]])?

        public init(path: String, subagents: (() -> [[String: Any]])? = nil, readNew: @escaping () -> [[String: Any]]) {
            self.subagents = subagents
            self.path = path
            self.readNew = readNew
        }
    }

    /// The app's side: the log of the terminal's conversation, by key; nil when it has none to read.
    public var path: ((String) -> String?)?
    public var source: ((String) -> Source?)?
    /// The log of one subagent (its id) of the terminal's conversation; nil: it has none by that id.
    public var agentSource: ((_ terminal: String, _ agent: String) -> Source?)?
    /// A phone stopped reading this terminal: what ended there was seen (plan 44 A).
    public var left: ((String) -> Void)?
    /// Sends to a phone (tests put a fake).
    var send: @Sendable (WebConnection, [String: Any]) -> Void = { $0.send($1) }

    struct Reader {
        let connection: WebConnection
        let terminal: String
        /// The subagent it reads instead of the conversation.
        var agent: String?
        var source: Source?
        /// The conversation's log when `source` was made: another one starts over.
        var main: String?
        var sent = Sent()
        /// "Nothing to read here" was said: once, not every second.
        var saidNone = false
    }

    /// The subagents' list as last sent; touched only on `queue`.
    final class Sent: @unchecked Sendable { var subagents: NSArray? }

    private(set) var readers: [UUID: Reader] = [:]
    private var timer: Timer?
    private let queue = DispatchQueue(label: "cadex.web.reading")

    init() {}

    /// `read` (a terminal) and `unread`; false: not one of these.
    @discardableResult
    func received(_ message: [String: Any], from connection: WebConnection) -> Bool {
        switch message["type"] as? String {
        case "unread":
            stop(connection.id)
        case "read":
            guard let terminal = message["terminal"] as? String, !terminal.isEmpty else { return false }
            if let before = readers[connection.id], before.terminal != terminal { left?(before.terminal) }
            let agent = (message["agent"] as? String).flatMap { $0.isEmpty ? nil : $0 }
            readers[connection.id] = Reader(connection: connection, terminal: terminal, agent: agent)
            tick()
            startTimer()
        default:
            return false
        }
        return true
    }

    func stop(_ id: UUID) {
        if let gone = readers.removeValue(forKey: id) { left?(gone.terminal) }
        if readers.isEmpty { timer?.invalidate(); timer = nil }
    }

    private func startTimer() {
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: Self.every, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
    }

    /// Each reading phone gets its log's new entries; a new log (another conversation) starts over.
    func tick() {
        for (id, reader) in readers {
            guard let now = path?(reader.terminal) else {
                if !reader.saidNone { sayNone(reader) }
                readers[id]?.source = nil
                readers[id]?.main = nil
                readers[id]?.saidNone = true
                continue
            }
            readers[id]?.saidNone = false
            var full = false
            if reader.main != now {
                let made = reader.agent.map { agentSource?(reader.terminal, $0) } ?? source?(reader.terminal)
                readers[id]?.source = made
                readers[id]?.main = now
                full = true
                if made == nil, reader.agent != nil { sayNone(reader) }
            }
            guard let source = readers[id]?.source else { continue }
            read(source, for: reader, full: full)
        }
        if readers.isEmpty { timer?.invalidate(); timer = nil }
    }

    private func sayNone(_ reader: Reader) {
        var message: [String: Any] = ["type": "transcript", "terminal": reader.terminal, "full": true, "entries": [], "none": true]
        if let agent = reader.agent { message["agent"] = agent }
        send(reader.connection, message)
    }

    private func read(_ source: Source, for reader: Reader, full: Bool) {
        let connection = reader.connection
        let terminal = reader.terminal
        let agent = reader.agent
        let sent = reader.sent
        let send = self.send
        queue.async {
            var entries = source.readNew()
            if full && entries.count > Self.keep { entries = Array(entries.suffix(Self.keep)) }
            if full || !entries.isEmpty {
                var message: [String: Any] = ["type": "transcript", "terminal": terminal, "full": full, "entries": entries]
                if let agent { message["agent"] = agent }
                send(connection, message)
            }
            guard let list = source.subagents?() else { return }
            guard full || sent.subagents?.isEqual(to: list) != true else { return }
            sent.subagents = list as NSArray
            send(connection, ["type": "subagents", "terminal": terminal, "agents": list])
        }
    }
}
