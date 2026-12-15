import Foundation

/// A terminal's screen as the page draws it (plan 41 D): lines of runs of
/// text with one look each. The app fills it from the terminal feature;
/// `message` sends only the lines that changed since `before`. Pure.
public struct WebScreen: Equatable, Sendable {
    public struct Run: Equatable, Sendable {
        public var text: String
        /// 0xRRGGBB; nil: the screen's own.
        public var fg: UInt32?
        public var bg: UInt32?
        /// Bits: 1 bold, 2 italic, 4 faint, 8 underline, 16 strike.
        public var style: UInt8

        public init(text: String, fg: UInt32?, bg: UInt32?, style: UInt8) {
            self.text = text
            self.fg = fg
            self.bg = bg
            self.style = style
        }

        /// [text, fg, bg, style], -1 for the screen's own color: short on the wire.
        var json: [Any] { [text, fg.map(Int.init) ?? -1, bg.map(Int.init) ?? -1, Int(style)] }
    }

    public var cols: Int
    public var rows: Int
    public var lines: [[Run]]
    /// Per line, where a link may start (the terminal's guess); the app turns them into links.
    public var linkStarts: [[Int]] = []
    public var background: UInt32
    public var foreground: UInt32
    public var cursorX: Int?
    public var cursorY: Int?
    public var atBottom: Bool
    /// The first row shown, from the oldest the history keeps, and how many there are (plan 43 F).
    public var top = 0
    public var total = 0

    public init(cols: Int, rows: Int, lines: [[Run]], background: UInt32, foreground: UInt32,
                cursorX: Int?, cursorY: Int?, atBottom: Bool) {
        self.cols = cols
        self.rows = rows
        self.lines = lines
        self.background = background
        self.foreground = foreground
        self.cursorX = cursorX
        self.cursorY = cursorY
        self.atBottom = atBottom
    }

    /// The `screen` message: every line when there is no `before` or the size changed, else
    /// only the lines that differ; nil when nothing did. `links` gives a changed line's links
    /// ([start, end, kind, target], the columns), asked only for those lines.
    public func message(terminal: String, before: WebScreen?, links: ((Int, [Int]) -> [[Any]])? = nil) -> [String: Any]? {
        if let before, before == self { return nil }
        let full = before == nil || before?.rows != rows || before?.cols != cols || before?.lines.count != lines.count
        var changed: [String: Any] = [:]
        var found: [String: Any] = [:]
        for (index, line) in lines.enumerated() where full || before?.lines[index] != line || before?.linkStarts[safe: index] != linkStarts[safe: index] {
            changed[String(index)] = line.map(\.json)
            if let links, let starts = linkStarts[safe: index], !starts.isEmpty {
                let here = links(index, starts)
                if !here.isEmpty { found[String(index)] = here }
            }
        }
        var out: [String: Any] = ["type": "screen", "terminal": terminal, "cols": cols, "rows": rows, "full": full,
                                  "bg": Int(background), "fg": Int(foreground), "bottom": atBottom, "lines": changed, "links": found,
                                  "top": top, "total": total]
        if let cursorX, let cursorY { out["cursor"] = [cursorX, cursorY] }
        return out
    }
}

extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}
