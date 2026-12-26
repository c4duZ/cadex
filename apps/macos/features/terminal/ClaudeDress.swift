import CCadex

/// Claude Code's screen in the theme's colors and the pane's shapes (plan 33; the colors and
/// shapes measured on Claude Code 2.1.327 are in docs/spec/terminal.md, "As cores e as formas do
/// Claude Code"). Pure: it reads the frame's cells and returns what the drawing changes. Only
/// while Claude runs in front (it reports itself by OSC 7501); what it does not recognize stays as
/// Claude drew it, so a new Claude version can only bring back Claude's own look.
struct ClaudeDress {
    /// The theme's colors for Claude's fixed ones, worked out from the terminal's own colors so
    /// every theme gets them (0xRRGGBB).
    struct Palette: Equatable {
        var userBackground, strong, dim, separator: UInt32
        var addBackground, addText, addSign, deleteBackground, deleteText, deleteSign: UInt32
        /// The diff's own hues, for its rows as veils over glass (GlassText.diff).
        var addHue, deleteHue: UInt32
        var toolDone, toolRunning, live, accent, modeEdits, modePlan, boxLine, boxFill: UInt32

        init(_ a: TerminalAppearance) {
            let bg = a.background, fg = a.foreground
            func ansi(_ i: Int) -> UInt32 { i < a.ansi.count ? a.ansi[i] : fg }
            // The mixes give the mockup's tokens on Cadex Night (bg.userMessage, diff.*, text.tertiary,
            // line.control), measured against tokens.json on 2026-11-18.
            userBackground = mix(bg, fg, 0.07)
            // On a light theme the "white" is a pale gray: the strongest there is the plain text (the
            // held message vanished on Cadex Day, the owner, 2026-12-26).
            strong = isLight(bg) ? fg : ansi(15)
            addHue = ansi(2)
            deleteHue = ansi(1)
            dim = mix(fg, bg, 0.42)
            separator = ansi(8)
            // Over glass the quiet grays go up as the frame's own do (DesignTokens.applyTheme, 0.45).
            if a.glass != nil {
                dim = mix(dim, strong, 0.45)
                separator = mix(separator, strong, 0.45)
            }
            addBackground = mix(bg, ansi(2), 0.13)
            addText = mix(fg, ansi(2), 0.35)
            addSign = ansi(10)
            deleteBackground = mix(bg, ansi(1), 0.13)
            deleteText = mix(fg, ansi(1), 0.35)
            deleteSign = ansi(9)
            toolDone = ansi(2)
            toolRunning = ansi(3)
            live = ansi(12)
            accent = ansi(14)
            modeEdits = ansi(13)
            modePlan = ansi(6)
            boxLine = mix(bg, fg, 0.13)
            // The mockup's input: a shade over the terminal (bg.card on Cadex Night).
            boxFill = mix(bg, fg, 0.03)
        }
    }

    /// A rounded rectangle in cell coordinates: rows and columns it covers, filled or outlined.
    struct Shape: Equatable {
        var top: Int, bottom: Int, left: Int, right: Int
        var color: UInt32
        var outline: Bool
        /// From the middle of the first row to the middle of the last (the input box sits on its rules).
        var midRows: Bool
    }

    /// The changes for one frame: the cells with new colors, the cells not drawn, the shapes under
    /// the text, and the mode's words on the status line's row.
    struct Plan {
        var cells: [cadex_terminal_cell]
        var hidden: [Bool]
        var shapes: [Shape] = []
        /// The diff rows' backgrounds and the hue each one is of.
        var hues: [UInt32: UInt32] = [:]
        var labels: [Label] = []
        /// Where each row is drawn, in cells from where Claude wrote it: the banner moved left into
        /// the mascot's room, the input and the status line moved down into the mode line's.
        var shift: [(dx: Int, dy: Int)]
        /// The row of the last input box's top rule, as Claude wrote it: where its foot starts (the
        /// box and the status line under it), which stays at the pane's bottom as the owner scrolls
        /// (ClaudeFootPin).
        var footTop: Int?
        /// The row of that box's bottom rule: the status line, the mode line and Claude's hints are
        /// under it (modeLine).
        var footBottom: Int?
    }

    /// Words drawn over a row from a column: the mode at the status line's right end, the
    /// background shells right after its last word.
    struct Label: Equatable { var text: String, row: Int, col: Int, color: UInt32 }

    /// `atBottom`: the view shows the screen, not the history above it (the mode line is the
    /// screen's last row only then).
    static func plan(cells source: UnsafePointer<cadex_terminal_cell>, text: UnsafePointer<UInt8>,
                     cols: Int, rows: Int, palette p: Palette, atBottom: Bool = true, cursorRow: Int? = nil) -> Plan {
        let count = cols * rows
        var plan = Plan(cells: Array(UnsafeBufferPointer(start: source, count: count)), hidden: Array(repeating: false, count: count),
                        shift: Array(repeating: (0, 0), count: rows))
        // The text from the frame's own cells: the plan's change while they are read.
        func string(_ i: Int) -> String {
            let c = source[i]
            return String(decoding: UnsafeBufferPointer(start: text + Int(c.text_offset), count: Int(c.text_len)), as: UTF8.self)
        }
        func row(_ r: Int) -> String { (0..<cols).map { string(r * cols + $0) }.map { $0.isEmpty ? " " : $0 }.joined() }
        let lines = (0..<rows).map(row)
        hideMascot(&plan, lines: lines, cols: cols)
        box(&plan, lines: lines, cols: cols, palette: p)
        userMessage(&plan, cols: cols, rows: rows, palette: p)
        if atBottom {
            modeLine(&plan, lines: lines, cols: cols, palette: p)
            toFoot(&plan, lines: lines, cursorRow: cursorRow)
        }
        recolor(&plan, string: string, palette: p)
        return plan
    }
}

extension ClaudeDress {
    /// The mascot: block elements in Claude's orange at the start of a banner row ("▐▛███▜▌"), in
    /// the three rows from the one that says "Claude Code". Blocks of another color or elsewhere are
    /// not it: /usage's bars start their rows with blocks, and were hidden and their rows moved left
    /// (2026-11-20).
    static func hideMascot(_ plan: inout Plan, lines: [String], cols: Int) {
        var banner: [Int] = []
        let named = lines.indices.filter { lines[$0].contains("Claude Code") }
        for (r, line) in lines.enumerated() {
            guard named.contains(where: { r >= $0 && r <= $0 + 2 }) else { continue }
            let head = Array(line.prefix(10))
            guard head.filter(isBlock).count >= 2, head.allSatisfy({ $0 == " " || isBlock($0) }),
                  (0..<min(10, cols)).contains(where: { isBlock(head[$0]) && plan.cells[r * cols + $0].fg == Mascot.color }) else { continue }
            for c in 0..<min(10, cols) where plan.cells[r * cols + c].fg == Mascot.color || head[c] == " " {
                plan.hidden[r * cols + c] = true
            }
            banner.append(r)
        }
        // The banner's words to where the conversation starts: the column of the first one ("Claude
        // Code"), for every banner row, so the three stay aligned.
        guard let first = banner.first else { return }
        let chars = Array(lines[first])
        guard let start = chars.indices.first(where: { $0 >= 10 && chars[$0] != " " }) else { return }
        for r in banner { plan.shift[r].dx = -start }
    }

    /// A character of the Unicode block "Block Elements" (U+2580 to U+259F), the mascot's.
    static func isBlock(_ c: Character) -> Bool {
        c.unicodeScalars.count == 1 && (0x2580...0x259F).contains(c.unicodeScalars.first!.value)
    }

    /// The input: two whole rows of "─" in the rules' color around rows starting with "❯".
    static func box(_ plan: inout Plan, lines: [String], cols: Int, palette p: Palette) {
        func isRule(_ r: Int) -> Bool {
            lines[r].allSatisfy { $0 == "─" } && Rules.colors.contains(plan.cells[r * cols].fg)
        }
        var r = 0
        while r < lines.count {
            // `max`: a rule on the screen's last row gave 29..<28, and a range whose start passes its
            // end stops the app, on every frame (a friend's crash on 3.0.0, 2026-11-20).
            guard isRule(r), let end = (r + 2..<max(r + 2, min(lines.count, r + 12))).first(where: isRule),
                  lines[r + 1].hasPrefix("❯") else { r += 1; continue }
            for row in [r, end] { for c in 0..<cols { plan.hidden[row * cols + c] = true } }
            plan.shapes.append(Shape(top: r, bottom: end, left: 0, right: cols - 1, color: p.boxFill, outline: false, midRows: true))
            plan.shapes.append(Shape(top: r, bottom: end, left: 0, right: cols - 1, color: p.boxLine, outline: true, midRows: true))
            plan.footTop = r
            plan.footBottom = end
            r = end + 1
        }
    }

    /// The owner's message: its background drawn as one rounded block instead of cell by cell.
    static func userMessage(_ plan: inout Plan, cols: Int, rows: Int, palette p: Palette) {
        var r = 0
        while r < rows {
            guard Background.user.contains(plan.cells[r * cols].bg), hasBackground(plan.cells[r * cols]) else { r += 1; continue }
            var end = r
            while end + 1 < rows, Background.user.contains(plan.cells[(end + 1) * cols].bg) { end += 1 }
            for i in (r * cols)..<((end + 1) * cols) where Background.user.contains(plan.cells[i].bg) {
                plan.cells[i].flags &= ~UInt16(CADEX_CELL_HAS_BACKGROUND)
            }
            plan.shapes.append(Shape(top: r, bottom: end, left: 0, right: cols - 1, color: p.userBackground, outline: false, midRows: false))
            r = end + 1
        }
    }

    /// The mode line ("⏵⏵ accept edits on (shift+tab to cycle) · 1 shell · ↓ to manage") read, not
    /// drawn: its mode at the status line's right end and what follows it right after the folder, but
    /// only in the clean case: whole on one row under the status line, nothing but blank rows and
    /// Claude's list of agents under it, and all of it fitting on the status line. Anything else (a
    /// narrow pane where Claude cuts or wraps it, its keys' hint while the list has the focus, a
    /// hint under it): as Claude draws it, in the theme's colors. Moving it in those cases broke a new
    /// way each time (the owner, 2026-12-16: "corrigindo situaçãozinha por situaçãozinha").
    static func modeLine(_ plan: inout Plan, lines: [String], cols: Int, palette p: Palette) {
        func blank(_ r: Int) -> Bool { lines[r].trimmingCharacters(in: .whitespaces).isEmpty }
        guard let last = lines.indices.last(where: { !blank($0) }), last > 0 else { return }
        // Under the box, the row after the status line; without one (a test's screen), the last row.
        let r = plan.footBottom.map { $0 + 2 } ?? last
        guard r <= last, r >= 1, isMode(lines[r]), !blank(r - 1), r - 1 != plan.footBottom,
              r == last || ((r + 1)...last).allSatisfy({ blank($0) || isListRow(lines[$0]) }) else { return }
        let line = lines[r].trimmingCharacters(in: .whitespaces)
        guard let on = line.range(of: " on") else { return }
        let words = String(line[line.index(line.startIndex, offsetBy: 2)..<on.lowerBound]).trimmingCharacters(in: .whitespaces)
        guard !words.isEmpty, words.count < 30 else { return }
        // The counts only ("1 shell", "2 background tasks"): the keys' hints ("↓ to manage", "enter to
        // view tasks") left out, so the clean case holds in narrower panes too (the owner, 2026-12-16);
        // the keys work the same.
        let extras = modeExtras(String(line[on.upperBound...])).filter { !$0.contains(" to ") && !$0.hasSuffix(" to") }
            .joined(separator: " · ")
        let status = r - 1
        let above = Array(lines[status])
        let start = (above.lastIndex(where: { $0 != " " }) ?? -1) + 3
        let room = extras.isEmpty ? start : start + extras.count + 2
        guard above.suffix(words.count + 2).allSatisfy({ $0 == " " }), room + words.count + 1 <= cols else { return }
        let first = Array(lines[r]).firstIndex(where: { $0 != " " }) ?? 0
        let color = plan.cells[r * cols + min(first, cols - 1)].fg
        for c in 0..<cols { plan.hidden[r * cols + c] = true }
        // Everything above, down into the mode line's row: the status line and the box sit at the
        // pane's foot, as in the mockup. Only the box and the status line went down at first, and
        // the empty row they left above the box doubled Claude's own gap under the last answer
        // (the owner, 2026-11-24: "um espaço entre Baked for 2m 11s e a caixa").
        for row in 0..<r { plan.shift[row].dy += 1 }
        for j in plan.shapes.indices {
            plan.shapes[j].top += 1
            plan.shapes[j].bottom += 1
        }
        // On the status line's row (drawn with its shift). ↓ on Claude's "1 shell" gives it a
        // background in the mode line: the words lit, Enter opens.
        let picked = (0..<cols).contains { c in
            let cell = plan.cells[r * cols + c]
            return cell.flags & UInt16(CADEX_CELL_HAS_BACKGROUND) != 0 && !Background.user.contains(cell.bg)
        }
        if !extras.isEmpty { plan.labels.append(Label(text: extras, row: status, col: start, color: picked ? p.strong : p.dim)) }
        plan.labels.append(Label(text: words, row: status, col: cols - words.count - 1,
                                 color: Fixed.mode[color].map { $0 == .plan ? p.modePlan : p.modeEdits } ?? p.modeEdits))
    }

    /// "⏵⏵ accept edits on…", "⏸ plan mode on…" ("▸▸" where the font draws ⏵⏵ so).
    static func isMode(_ line: String) -> Bool {
        let text = line.trimmingCharacters(in: .whitespaces)
        return ["⏵⏵ ", "▸▸ ", "⏸ "].contains(where: text.hasPrefix) && text.contains(" on")
    }

    /// A row of Claude's list of agents and shells under its foot ("● main", "○ general-purpose …").
    static func isListRow(_ line: String) -> Bool {
        let text = line.trimmingCharacters(in: .whitespaces)
        let item = text.hasPrefix("❯") ? String(text.dropFirst()).trimmingCharacters(in: .whitespaces) : text
        return ["⏺ ", "◯ ", "● ", "○ "].contains(where: item.hasPrefix)
    }

    /// Everything down by the empty rows under Claude's last one, so its input box and status line
    /// sit on the pane's foot. The classic renderer (the kit asks for it) draws where the cursor is
    /// and, when its foot shrinks (the / menu, a dialog, a two-line input sent), erases the rows it
    /// left without moving the rest down: the box floated rows above the foot and only came down as
    /// the conversation grew (the owner, 2026-11-22). Rows above the cursor only: the cursor is in
    /// the box, and an empty row under it may be where Claude writes next.
    static func toFoot(_ plan: inout Plan, lines: [String], cursorRow: Int?) {
        guard let last = lines.lastIndex(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }) else { return }
        let empty = lines.count - 1 - last
        guard empty > 0, (cursorRow ?? 0) <= last else { return }
        for r in plan.shift.indices { plan.shift[r].dy += empty }
        for i in plan.shapes.indices {
            plan.shapes[i].top += empty
            plan.shapes[i].bottom += empty
        }
    }

    /// The parts after the mode's "on", without the cycling hint: "(shift+tab to cycle) · 1 shell ·
    /// ↓ to manage" gives ["1 shell", "↓ to manage"].
    static func modeExtras(_ rest: String) -> [String] {
        rest.components(separatedBy: " · ").map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !$0.contains("shift+tab") && !$0.hasPrefix("(") }
    }

    /// Claude's fixed colors to the theme's (the table in the spec), the text color by its background.
    static func recolor(_ plan: inout Plan, string: (Int) -> String, palette p: Palette) {
        plan.hues = [p.addBackground: p.addHue, p.deleteBackground: p.deleteHue]
        for i in plan.cells.indices {
            var cell = plan.cells[i]
            let bg = hasBackground(cell) ? cell.bg : nil
            switch bg {
            case let b? where Background.delete.contains(b): cell.bg = p.deleteBackground
            case let b? where Background.add.contains(b): cell.bg = p.addBackground
            default: break
            }
            cell.fg = Fixed.color(cell.fg, background: bg, text: string(i), palette: p) ?? cell.fg
            plan.cells[i] = cell
        }
    }

    static func hasBackground(_ c: cadex_terminal_cell) -> Bool { c.flags & UInt16(CADEX_CELL_HAS_BACKGROUND) != 0 }
}

/// The measured colors (docs/spec/terminal.md), "dark" and "light" together: they do not collide.
enum Mascot { static let color: UInt32 = 0xD77757 }
enum Rules { static let colors: Set<UInt32> = [0x888888, 0x8A8A8A] }
enum Background {
    static let user: Set<UInt32> = [0x373737, 0xF0F0F0]
    static let delete: Set<UInt32> = [0x3D0100, 0xFFDCDC]
    static let add: Set<UInt32> = [0x022800, 0xDCFFDC]
}

enum Fixed {
    enum Mode { case edits, plan }
    static let mode: [UInt32: Mode] = [0xAF87FF: .edits, 0x8700FF: .edits, 0x48968C: .plan]

    static func color(_ fg: UInt32, background bg: UInt32?, text: String, palette p: ClaudeDress.Palette) -> UInt32? {
        if let bg, Background.delete.contains(bg) { return [0xDC5A5A, 0xCF222E].contains(fg) ? p.deleteSign : p.deleteText }
        if let bg, Background.add.contains(bg) { return [0x50C850, 0x248A3D].contains(fg) ? p.addSign : p.addText }
        switch fg {
        case 0xFFFFFF: return p.strong
        case 0x000000 where bg.map({ Background.user.contains($0) }) ?? false: return p.strong
        case 0x999999, 0x666666: return text == "⏺" ? p.toolRunning : p.dim
        case 0x505050, 0xAFAFAF: return p.separator
        case Mascot.color: return p.live
        case 0x4EBA65, 0x2C7A39: return p.toolDone
        case 0xB1B9F9, 0x5769F7: return p.accent
        case 0xAF87FF, 0x8700FF: return p.modeEdits
        case 0x48968C: return p.modePlan
        default: return nil
        }
    }
}

/// A light theme's ground.
func isLight(_ c: UInt32) -> Bool { (c >> 16 & 0xFF) + (c >> 8 & 0xFF) + (c & 0xFF) > 3 * 128 }

/// `a` moved toward `b` by `t` (0…1), per channel.
func mix(_ a: UInt32, _ b: UInt32, _ t: Double) -> UInt32 {
    func ch(_ v: UInt32, _ s: UInt32) -> Double { Double((v >> s) & 0xFF) }
    func part(_ s: UInt32) -> UInt32 { UInt32((ch(a, s) + (ch(b, s) - ch(a, s)) * t).rounded()) << s }
    return part(16) | part(8) | part(0)
}

extension ClaudeDress {
    /// The cell Claude wrote that is drawn at (`row`, `col`), from a plan's `shift`: the dressing
    /// draws the input box a row lower and the banner further left, and a click went to the cell
    /// under the pointer, a row above the input (its rule): clicking in the prompt never moved
    /// Claude's cursor, and its selection started a row off (owner, 2026-11-18).
    static func source(row: Int, col: Int, shift: [(dx: Int, dy: Int)]) -> (row: Int, col: Int) {
        for r in shift.indices where shift[r] != (0, 0) && r + shift[r].dy == row {
            return (r, col - shift[r].dx)
        }
        // The history over the screen (ClaudeTopFill): rows before its first one, below zero. As they
        // were, the pointer there took the link of a row further down (2026-12-20).
        if let down = shift.first?.dy, row < down { return (row - down, col) }
        return (row, col)
    }
}
