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
    public var background: UInt32
    public var foreground: UInt32
    /// The cursor's cell, nil when hidden or off screen.
    public var cursor: (x: Int, y: Int)?
    /// The view shows the bottom (not the history).
    public var atBottom: Bool

    public static func == (a: TerminalScreen, b: TerminalScreen) -> Bool {
        a.cols == b.cols && a.rows == b.rows && a.lines == b.lines && a.background == b.background
            && a.foreground == b.foreground && a.cursor?.x == b.cursor?.x && a.cursor?.y == b.cursor?.y && a.atBottom == b.atBottom
    }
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
        guard let frame = session?.currentFrame()?.pointee else { return nil }
        return Self.screen(frame)
    }

    static func screen(_ frame: cadex_terminal_frame) -> TerminalScreen {
        let cols = Int(frame.cols), rows = Int(frame.rows)
        var lines: [[TerminalScreen.Run]] = []
        lines.reserveCapacity(rows)
        for row in 0..<rows {
            var runs: [TerminalScreen.Run] = []
            for col in 0..<cols {
                guard let cell = frame.cells?[row * cols + col] else { continue }
                let flags = UInt32(cell.flags)
                if flags & UInt32(CADEX_CELL_SPACER) != 0 { continue }
                let text = cell.text_len == 0 || frame.text == nil ? " "
                    : String(decoding: UnsafeBufferPointer(start: frame.text! + Int(cell.text_offset), count: Int(cell.text_len)), as: UTF8.self)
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
        }
        let atBottom = frame.scroll_offset + UInt32(frame.rows) >= frame.scroll_total
        let cursor = frame.cursor_visible && atBottom && Int(frame.cursor_y) < rows ? (Int(frame.cursor_x), Int(frame.cursor_y)) : nil
        return TerminalScreen(cols: cols, rows: rows, lines: lines, background: frame.background,
                              foreground: frame.foreground, cursor: cursor, atBottom: atBottom)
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

    /// Text the phone typed, as typed on the Mac: what is typed goes to the bottom.
    public func phoneType(_ text: String) {
        guard let session, !text.isEmpty else { return }
        session.scrollToBottom()
        session.write(text)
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
