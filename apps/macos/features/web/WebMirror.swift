import Foundation

/// The terminal each phone looks at (plan 41 D, docs/spec/web.md, Um
/// terminal). A phone says which terminal and how many columns and rows fit;
/// the terminal takes that size (the smallest, when two phones look) and
/// gives it back when the last one leaves. Ten times a second, and only while
/// a phone looks, the screen is read and the changed lines sent. What the
/// phone types goes to the terminal as the Mac's keyboard would send it.
@MainActor
public final class WebMirror {
    public static let shared = WebMirror()
    /// At most ten screens a second (the plan's ceiling), so a terminal pouring out output
    /// costs the phone and the Mac a fixed amount.
    static let every: TimeInterval = 0.1

    /// The app's side, by the terminal's key.
    public var screen: ((String) -> WebScreen?)?
    public var resize: ((_ terminal: String, _ cols: Int, _ rows: Int) -> Void)?
    public var release: ((String) -> Void)?
    public var type: ((_ terminal: String, _ text: String) -> Void)?
    public var key: ((_ terminal: String, _ key: String, _ shift: Bool) -> Void)?
    public var control: ((_ terminal: String, _ letter: Character) -> Void)?
    public var scroll: ((_ terminal: String, _ rows: Int?) -> Void)?
    /// A screenful of the history from a row, for the phone to keep (plan 43 F).
    public var history: ((_ terminal: String, _ top: Int) -> WebScreen?)?
    /// A changed line's links: [start, end, "url" or "path", target].
    public var links: ((_ terminal: String, _ row: Int, _ starts: [Int]) -> [[Any]])?
    /// A tapped link opened for the phone: the answer (`opened`) goes back to that phone.
    public var open: ((_ terminal: String, _ col: Int, _ row: Int, _ reply: @escaping @MainActor ([String: Any]) -> Void) -> Void)?

    struct Viewer {
        let connection: WebConnection
        var terminal: String
        var cols: Int
        var rows: Int
        var last: WebScreen?
    }

    /// A phone left this terminal: what ended there was seen (plan 44 A).
    public var left: ((String) -> Void)?

    private(set) var viewers: [UUID: Viewer] = [:]
    private var timer: Timer?
    /// Sends to a phone (tests put a fake).
    var send: (WebConnection, [String: Any]) -> Void = { $0.send($1) }

    init() {}

    /// A phone's message about a terminal; false: not one of these.
    @discardableResult
    func received(_ message: [String: Any], from connection: WebConnection) -> Bool {
        guard let type = message["type"] as? String else { return false }
        if type == "leave" { leave(connection.id); return true }
        guard let terminal = message["terminal"] as? String, !terminal.isEmpty else { return false }
        switch type {
        case "view": view(terminal, cols: message["cols"] as? Int ?? 0, rows: message["rows"] as? Int ?? 0, by: connection)
        case "text":
            guard let text = message["text"] as? String else { break }
            // Past the limit it is said, never dropped in silence (the owner, 2026-12-24).
            guard text.utf8.count <= WebPublisher.mostMessage else {
                send(connection, ["type": "dropped", "terminal": terminal, "error": "Texto longo demais: não foi enviado"])
                return true
            }
            self.type?(terminal, text)
        case "key":
            if let name = message["key"] as? String { key?(terminal, name, message["shift"] as? Bool ?? false) }
        case "ctrl":
            if let letter = (message["letter"] as? String)?.first { control?(terminal, letter) }
        case "scroll": scroll?(terminal, message["rows"] as? Int)
        case "history":
            // The rows go only to the phone that asked; the screen it looks at is not touched.
            guard let top = message["top"] as? Int, let found = history?(terminal, top) else { return true }
            send(connection, ["type": "history", "terminal": terminal, "top": found.top, "total": found.total, "cols": found.cols,
                              "lines": found.lines.map { $0.map(\.json) }])
            return true
        case "open":
            guard let col = message["col"] as? Int, let row = message["row"] as? Int else { return false }
            let send = self.send
            open?(terminal, col, row) { answer in
                var answer = answer
                answer["type"] = "opened"
                send(connection, answer)
            }
        default: return false
        }
        tick()
        return true
    }

    func view(_ terminal: String, cols: Int, rows: Int, by connection: WebConnection) {
        let before = viewers[connection.id]
        viewers[connection.id] = Viewer(connection: connection, terminal: terminal, cols: cols, rows: rows,
                                        last: before?.terminal == terminal ? before?.last : nil)
        if let before, before.terminal != terminal {
            applySize(before.terminal)
            left?(before.terminal)
        }
        applySize(terminal)
        startTimer()
    }

    /// A phone looks at this terminal now (its notices would tell what it sees).
    public func isWatched(_ terminal: String) -> Bool { viewers.values.contains { $0.terminal == terminal } }

    func leave(_ id: UUID) {
        guard let gone = viewers.removeValue(forKey: id) else { return }
        applySize(gone.terminal)
        left?(gone.terminal)
        if viewers.isEmpty { timer?.invalidate(); timer = nil }
    }

    /// The smallest size of the phones on `terminal`, or its own back when none looks.
    func applySize(_ terminal: String) {
        let on = viewers.values.filter { $0.terminal == terminal && $0.cols > 0 && $0.rows > 0 }
        guard let cols = on.map(\.cols).min(), let rows = on.map(\.rows).min() else { return release?(terminal) ?? () }
        resize?(terminal, cols, rows)
    }

    private func startTimer() {
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: Self.every, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
    }

    /// Each phone gets its terminal's changed lines; a terminal that closed is said so.
    func tick() {
        for (id, viewer) in viewers {
            guard let now = screen?(viewer.terminal) else {
                send(viewer.connection, ["type": "gone", "terminal": viewer.terminal])
                viewers[id] = nil
                continue
            }
            let terminal = viewer.terminal
            let links = self.links.map { find in { row, starts in find(terminal, row, starts) } }
            guard let message = now.message(terminal: terminal, before: viewer.last, links: links) else { continue }
            viewers[id]?.last = now
            send(viewer.connection, message)
        }
        if viewers.isEmpty { timer?.invalidate(); timer = nil }
    }
}
