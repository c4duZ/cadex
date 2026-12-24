import CCadex
import Foundation

/// The terminal as the Cadex Web's page shows it (plan 41 D, docs/spec/web.md,
/// Um terminal): the screen as lines of text with their colors, the size the
/// phone asked for, and the phone's keys. The page draws text; nothing of the
/// renderer goes there.
public struct TerminalScreen: Equatable, Sendable {
    public struct Run: Equatable, Sendable {
        public var text: String
        /// 0xRRGGBB; nil: the screen's own.
        public var fg: UInt32?
        public var bg: UInt32?
        /// TerminalScreen.bold, .italic, .faint, .underline, .strike.
        public var style: UInt8
    }

    public static let bold: UInt8 = 1, italic: UInt8 = 2, faint: UInt8 = 4, underline: UInt8 = 8, strike: UInt8 = 16

    public var cols: Int
    public var rows: Int
    public var lines: [[Run]]
    /// Per line, the columns where a link may start (after a blank or an opening mark): the
    /// core is asked only there (phoneLinks), not at every cell.
    public var linkStarts: [[Int]] = []
    public var background: UInt32
    public var foreground: UInt32
    /// The cursor's cell, nil when hidden or off screen.
    public var cursor: (x: Int, y: Int)?
    /// The view shows the bottom (not the history).
    public var atBottom: Bool
    /// The first row shown, counted from the oldest the history keeps, and how many rows there are:
    /// the phone keeps the history above by these indices (plan 43 F).
    public var top = 0
    public var total = 0

    public static func == (a: TerminalScreen, b: TerminalScreen) -> Bool {
        a.cols == b.cols && a.rows == b.rows && a.lines == b.lines && a.linkStarts == b.linkStarts && a.background == b.background
            && a.foreground == b.foreground && a.cursor?.x == b.cursor?.x && a.cursor?.y == b.cursor?.y && a.atBottom == b.atBottom
            && a.top == b.top && a.total == b.total
    }
}

/// A link on one row of the screen, as ⌘+click finds it (the core's link_at).
public struct TerminalPhoneLink: Equatable, Sendable {
    public enum Kind: String, Sendable { case url, path }
    public var start: Int
    public var end: Int
    public var kind: Kind
    /// The URL, or the absolute path of an existing file or folder.
    public var target: String
}

/// A key the page sends, as the Mac's keyboard would.
public enum TerminalPhoneKey: String, Sendable {
    case enter, tab, backspace, escape, up, down, left, right, home, end
}

extension TerminalView {
    /// While a phone looks, the terminal has the phone's size (the owner chose it, 2026-12-09:
    /// Claude redraws at the phone's width and reads at a normal size); nil gives it back its own.
    public func setPhoneSize(cols: Int, rows: Int) {
        let size = (cols: UInt16(clamping: max(cols, 20)), rows: UInt16(clamping: max(rows, 5)))
        if let phoneSize, phoneSize == size { return }
        phoneSize = size
        resizeSession()
    }

    public func clearPhoneSize() {
        guard phoneSize != nil else { return }
        phoneSize = nil
        resizeSession()
    }

    public var hasPhoneSize: Bool { phoneSize != nil }

    /// The screen now, as lines of runs of the same look.
    public func phoneScreen() -> TerminalScreen? {
        // As the Mac's own drawing asks: no empty half under Claude's box (agent_foot.zig).
        session?.setWantBottom(runsClaude)
        guard let frame = session?.currentFrame()?.pointee else { return nil }
        return Self.screen(frame)
    }

    static func screen(_ frame: cadex_terminal_frame) -> TerminalScreen {
        let cols = Int(frame.cols), rows = Int(frame.rows)
        var lines: [[TerminalScreen.Run]] = []
        var starts: [[Int]] = []
        lines.reserveCapacity(rows)
        for row in 0..<rows {
            var runs: [TerminalScreen.Run] = []
            var rowStarts: [Int] = []
            var before = " "
            for col in 0..<cols {
                guard let cell = frame.cells?[row * cols + col] else { continue }
                let flags = UInt32(cell.flags)
                if flags & UInt32(CADEX_CELL_SPACER) != 0 { continue }
                let text = cell.text_len == 0 || frame.text == nil ? " "
                    : String(decoding: UnsafeBufferPointer(start: frame.text! + Int(cell.text_offset), count: Int(cell.text_len)), as: UTF8.self)
                if text != " ", Self.linkMarks.contains(before) { rowStarts.append(col) }
                before = text
                let fg = cell.fg == frame.foreground ? nil : cell.fg
                let bg = flags & UInt32(CADEX_CELL_HAS_BACKGROUND) != 0 ? cell.bg : nil
                let style = Self.style(flags)
                // A blank with nothing under it looks the same in any color: it joins the run before
                // it, or "Claude Code" went as three runs (measured on the welcome box, 2026-12-09).
                let blank = text == " " && bg == nil && style & (TerminalScreen.underline | TerminalScreen.strike) == 0
                if var last = runs.last, blank && last.bg == nil || last.fg == fg && last.bg == bg && last.style == style {
                    last.text += text
                    runs[runs.count - 1] = last
                } else {
                    runs.append(.init(text: text, fg: fg, bg: bg, style: style))
                }
            }
            // Spaces at the end of a line with nothing behind them say nothing.
            if var last = runs.last, last.bg == nil, last.style & TerminalScreen.underline == 0 {
                while last.text.hasSuffix(" ") { last.text.removeLast() }
                if last.text.isEmpty { runs.removeLast() } else { runs[runs.count - 1] = last }
            }
            lines.append(runs)
            starts.append(rowStarts)
        }
        let atBottom = frame.scroll_offset + UInt32(frame.rows) >= frame.scroll_total
        let cursor = frame.cursor_visible && atBottom && Int(frame.cursor_y) < rows ? (Int(frame.cursor_x), Int(frame.cursor_y)) : nil
        return TerminalScreen(cols: cols, rows: rows, lines: lines, linkStarts: starts, background: frame.background,
                              foreground: frame.foreground, cursor: cursor, atBottom: atBottom,
                              top: Int(frame.scroll_offset), total: Int(frame.scroll_total))
    }

    /// A screenful of the history from row `top`, as the phone keeps it (plan 43 F): the Mac's view
    /// does not move. nil without a session.
    public func phoneHistory(top: Int) -> TerminalScreen? {
        guard let frame = session?.historyFrame(top: top)?.pointee else { return nil }
        return Self.screen(frame)
    }

    /// What may come right before a link: a blank or an opening mark ("(https://…", "file:src/a.ts").
    static let linkMarks: Set<String> = [" ", "(", "[", "{", "<", "\"", "'", "`", "=", ":", ","]

    /// The links on `row`, the core asked at each of `starts` not already inside a link found.
    /// A link wrapped onto the next row is cut at this row's end; the next row finds its part.
    public func phoneLinks(row: Int, starts: [Int]) -> [TerminalPhoneLink] {
        guard let session else { return [] }
        var found: [TerminalPhoneLink] = []
        for col in starts where col > (found.last?.end ?? -1) {
            guard let link = session.link(atCol: col, row: row) else { continue }
            let start = link.start.row < row ? 0 : link.start.col
            let end = link.end.row > row ? 9_999 : link.end.col
            found.append(TerminalPhoneLink(start: start, end: end, kind: link.kind == .url ? .url : .path, target: link.target))
        }
        return found
    }

    /// The link at a cell, for the page's tap (the screen may have moved since it was sent).
    public func phoneLink(col: Int, row: Int) -> TerminalPhoneLink? {
        guard let link = session?.link(atCol: col, row: row) else { return nil }
        return TerminalPhoneLink(start: link.start.col, end: link.end.col, kind: link.kind == .url ? .url : .path, target: link.target)
    }

    static func style(_ flags: UInt32) -> UInt8 {
        var out: UInt8 = 0
        if flags & UInt32(CADEX_CELL_BOLD) != 0 { out |= TerminalScreen.bold }
        if flags & UInt32(CADEX_CELL_ITALIC) != 0 { out |= TerminalScreen.italic }
        if flags & UInt32(CADEX_CELL_FAINT) != 0 { out |= TerminalScreen.faint }
        if (flags >> UInt32(CADEX_CELL_UNDERLINE_SHIFT)) & 7 != 0 { out |= TerminalScreen.underline }
        if flags & UInt32(CADEX_CELL_STRIKETHROUGH) != 0 { out |= TerminalScreen.strike }
        return out
    }

    static let phoneTypedMost = 512

    /// Text the phone typed, as typed on the Mac: what is typed goes to the bottom.
    public func phoneType(_ text: String) {
        guard let session, !text.isEmpty else { return }
        session.scrollToBottom()
        // A long text (Colar) goes as a paste, bracketed where the program asks: typed raw, a
        // program reads it as keys and its line breaks as Enter (plan 44 D, 2026-12-24).
        if text.utf8.count > Self.phoneTypedMost { session.paste(text) } else { session.write(text) }
    }

    /// A key from the page's row (or the iPhone's Return and Delete), with Shift or Ctrl.
    public func phoneKey(_ key: TerminalPhoneKey, shift: Bool = false) {
        guard let session else { return }
        let code: Int32 = switch key {
        case .enter: CADEX_KEY_ENTER
        case .tab: CADEX_KEY_TAB
        case .backspace: CADEX_KEY_BACKSPACE
        case .escape: CADEX_KEY_ESCAPE
        case .up: CADEX_KEY_UP
        case .down: CADEX_KEY_DOWN
        case .left: CADEX_KEY_LEFT
        case .right: CADEX_KEY_RIGHT
        case .home: CADEX_KEY_HOME
        case .end: CADEX_KEY_END
        }
        session.scrollToBottom()
        session.key(UInt16(code), mods: shift ? UInt8(CADEX_MOD_SHIFT) : 0)
    }

    /// Ctrl and a letter (^C, ^D, ^R), as the Mac's keyboard sends it.
    /// A message from the phone's Leitura (plan 43 E, ADR 0036): pasted whole, as the owner's words, then
    /// Enter a moment later, once the program took the paste (Claude Code reads it as one block).
    public func phonePrompt(_ text: String) {
        guard let session, !text.isEmpty else { return }
        session.scrollToBottom()
        session.paste(text)
        // A long paste takes the program longer to take in before the Enter (64 KB: 0.8 s).
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15 + Double(text.utf8.count) / 100_000) { [weak self] in
            MainActor.assumeIsolated { self?.phoneKey(.enter) }
        }
    }

    public func phoneControl(_ letter: Character) {
        guard let session, let scalar = letter.lowercased().unicodeScalars.first, scalar.isASCII else { return }
        session.scrollToBottom()
        session.key(UInt16(CADEX_KEY_NONE), mods: UInt8(CADEX_MOD_CTRL), text: String(scalar), unshifted: scalar.value)
    }

    /// The page scrolls the history: negative goes up; nil goes back to the end.
    public func phoneScroll(_ rows: Int?) {
        guard let session else { return }
        if let rows { session.scroll(rows: Int32(clamping: rows)) } else { session.scrollToBottom() }
        needsDisplay = true
    }
}
