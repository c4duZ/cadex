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

        public init(path: String, readNew: @escaping () -> [[String: Any]]) {
            self.path = path
            self.readNew = readNew
        }
    }

    /// The app's side: the log of the terminal's conversation, by key; nil when it has none to read.
    public var path: ((String) -> String?)?
    public var source: ((String) -> Source?)?
    /// Sends to a phone (tests put a fake).
    var send: @Sendable (WebConnection, [String: Any]) -> Void = { $0.send($1) }

    struct Reader {
        let connection: WebConnection
        let terminal: String
        var source: Source?
        /// "Nothing to read here" was said: once, not every second.
        var saidNone = false
    }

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
            readers[connection.id] = Reader(connection: connection, terminal: terminal, source: nil)
            tick()
            startTimer()
        default:
            return false
        }
        return true
    }

    func stop(_ id: UUID) {
        readers[id] = nil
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
            let now = path?(reader.terminal)
            guard let now else {
                if !reader.saidNone { send(reader.connection, ["type": "transcript", "terminal": reader.terminal, "full": true, "entries": [], "none": true]) }
                readers[id]?.source = nil
                readers[id]?.saidNone = true
                continue
            }
            readers[id]?.saidNone = false
            var full = false
            if reader.source?.path != now {
                readers[id]?.source = source?(reader.terminal)
                full = true
            }
            guard let source = readers[id]?.source else { continue }
            let connection = reader.connection
            let terminal = reader.terminal
            let send = self.send
            queue.async {
                var entries = source.readNew()
                guard full || !entries.isEmpty else { return }
                if full && entries.count > Self.keep { entries = Array(entries.suffix(Self.keep)) }
                send(connection, ["type": "transcript", "terminal": terminal, "full": full, "entries": entries])
            }
        }
        if readers.isEmpty { timer?.invalidate(); timer = nil }
    }
}
