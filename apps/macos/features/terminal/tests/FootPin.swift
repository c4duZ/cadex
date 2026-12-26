import CCadex
import Checks
@testable import Terminal

/// ClaudeFootPin: Claude's input box and status line stay at the pane's foot while the history
/// scrolls (the owner, 2026-11-24), from the screen's bottom the core captures with each frame.
@MainActor let footPinChecks: [(name: String, body: Checks.Body)] = [
    ("the owner's message held at the top: its line left empty, a message half out of sight cut under it, what it says", {
        var screen = FakeScreen(cols: 20)
        screen.row(("❯ one", 0xFFFFFF, 0x373737))
        screen.row(("  two", 0xFFFFFF, 0x373737))
        screen.row(("answer", Claude.text, nil))
        var plan = screen.plan(atBottom: false)
        plan.clearFirstRow(cols: 20)
        expect(plan.hidden.prefix(20).allSatisfy { $0 } && !plan.hidden[20], "the first line only")
        expect(plan.shapes.map(\.top) == [1] && plan.shapes.map(\.bottom) == [1], "the block under the strip: \(plan.shapes)")
        var single = FakeScreen(cols: 20)
        single.row(("❯ one", 0xFFFFFF, 0x373737))
        single.row(("answer", Claude.text, nil))
        var alone = single.plan(atBottom: false)
        alone.clearFirstRow(cols: 20)
        expect(alone.shapes.isEmpty, "a block only on that line goes: \(alone.shapes)")
        let long = OwnerMessage(row: 4, rows: 3, later: 1, text: "one\ntwo\nthree")
        expect(long.title == "❯ one" && long.place.hasPrefix("+2 ") && long.place.contains(" · "), "\(long.title) \(long.place)")
        expect(!OwnerMessage(row: 4, rows: 1, later: 0, text: "one").place.contains("+"), "one line, nothing cut")
    }),
    ("the bottom's box and status line go over the history's last rows, live; the cursor with them", {
        var history = FakeScreen(cols: 30)
        for i in 0..<8 { history.row(("old \(i)", Claude.text, nil)) }
        var bottom = FakeScreen(cols: 30)
        for i in 0..<3 { bottom.row(("answer \(i)", Claude.text, nil)) }
        bottom.row((String(repeating: "─", count: 30), 0x888888, nil))
        bottom.row(("❯\u{00A0}typing", Claude.text, nil))
        bottom.row((String(repeating: "─", count: 30), 0x888888, nil))
        bottom.row(("  Opus 5.5", 0x999999, nil))
        bottom.row(("  ⏵⏵ auto mode on", 0xAF87FF, nil), (" (shift+tab to cycle)", 0x999999, nil))
        let pin = history.withFrame(scrolled: true) { view in
            bottom.withFrame(cursorRow: 4) { ClaudeFootPin.compose(view: view, bottom: $0, palette: Claude.palette) }
        }
        guard let pin else { return expect(false, "no pin") }
        expect(pin.from == 3, "the foot from the box's top rule: \(pin.from)")
        let lines = pin.with { f in (0..<8).map { r in (0..<30).map { c -> String in
            let cell = f.cells![r * 30 + c]
            return cell.text_len == 0 ? " " : String(decoding: UnsafeBufferPointer(start: f.text! + Int(cell.text_offset), count: Int(cell.text_len)), as: UTF8.self)
        }.joined() } }
        expect(lines[0].hasPrefix("old 0") && lines[2].hasPrefix("old 2"), "the history above: \(lines)")
        expect(lines[4].hasPrefix("❯\u{00A0}typing") && lines[6].hasPrefix("  Opus 5.5"), "the foot below: \(lines)")
        expect(pin.frame.cursor_visible && pin.frame.cursor_y == 4, "the cursor in the box")
        let plan = pin.with { f in ClaudeDress.plan(cells: f.cells!, text: f.text!, cols: 30, rows: 8, palette: Claude.palette) }
        expect(plan.shapes.contains { $0.outline && $0.top == 4 && $0.bottom == 6 }, "the box dressed, down into the mode row: \(plan.shapes)")
    }),
    ("a link's underline goes under its own words with history put over the screen (the owner, 2026-12-20: two rows above)", {
        var older = FakeScreen(cols: 20)
        older.row(("old 0", Claude.text, nil))
        older.row(("old 1", Claude.text, nil))
        older.row(("old 2", Claude.text, nil))
        var screen = FakeScreen(cols: 20)
        screen.row(("text", Claude.text, nil))
        screen.row(("cd /Users/me", Claude.text, nil))
        screen.row(("", Claude.text, nil))
        let words = screen.withFrame(scrolled: false) { view -> String? in
            older.withFrame(scrolled: false) { past in
                var view = view, past = past
                view.scroll_offset = 10
                past.scroll_offset = 8
                guard let key = ClaudeTopFill.key(view: view, moved: 2),
                      let rows = withUnsafePointer(to: past, { p in ClaudeTopFill.rows(for: key) { _ in p } }),
                      let fill = ClaudeTopFill.compose(view: view, older: rows),
                      // "/Users/me" on the screen's row 1, from column 3, as the core gives it.
                      let cells = fill.overlay(DrawOverlay(linkCells: 23...31)).linkCells else { return nil }
                return fill.with { f in cells.map { i in
                    let cell = f.cells![i]
                    return String(decoding: UnsafeBufferPointer(start: f.text! + Int(cell.text_offset), count: Int(cell.text_len)), as: UTF8.self)
                }.joined() }
            }
        }
        expect(words == "/Users/me", "underlined: \(String(describing: words))")
    }),
    ("after /clear nothing from before Claude's banner fills the top", {
        // /clear in the classic renderer erases the screen's rows and leaves the history (2.1.357).
        func filled(_ older: [String], _ screen: [String]) -> Int? {
            var past = FakeScreen(cols: 40), now = FakeScreen(cols: 40)
            older.forEach { past.row(($0, Claude.text, nil)) }
            screen.forEach { now.row(($0, Claude.text, nil)) }
            return now.withFrame(scrolled: false) { view in
                past.withFrame(scrolled: false) { frame in
                    var view = view, frame = frame
                    view.scroll_offset = 10
                    frame.scroll_offset = 10 - UInt32(older.count)
                    guard let key = ClaudeTopFill.key(view: view, moved: older.count) else { return nil }
                    let rows = withUnsafePointer(to: frame) { p in ClaudeTopFill.rows(for: key) { _ in p } }
                    guard let rows = rows?.sinceBanner(view: view) else { return nil }
                    return ClaudeTopFill.compose(view: view, older: rows)?.above
                }
            }
        }
        expect(filled(["old 0", "old 1", "old 2"], [" ▐▛███▛█   Claude Code v2.1.357", "", "❯"]) == nil, "the banner on the screen")
        expect(filled(["old 0", " ▐▛███▛█   Claude Code v2.1.357", "Opus"], ["said", "", "❯"]) == 2, "the banner in the history: from it on")
        expect(filled(["said 0", "said 1", "said 2"], ["said", "", "❯"]) == 3, "no banner near: all of them")
    }),
    ("no box at the bottom (a dialog, the / menu), or a foot as tall as the pane: nothing pinned", {
        var history = FakeScreen(cols: 20)
        for i in 0..<6 { history.row(("old \(i)", Claude.text, nil)) }
        var dialog = FakeScreen(cols: 20)
        for i in 0..<6 { dialog.row(("choice \(i)", Claude.text, nil)) }
        let none = history.withFrame(scrolled: true) { view in
            dialog.withFrame { ClaudeFootPin.compose(view: view, bottom: $0, palette: Claude.palette) }
        }
        expect(none == nil, "a dialog: as Claude drew it")
        var tall = FakeScreen(cols: 20)
        tall.row((String(repeating: "─", count: 20), 0x888888, nil))
        for _ in 0..<3 { tall.row(("❯\u{00A0}long", Claude.text, nil)) }
        tall.row((String(repeating: "─", count: 20), 0x888888, nil))
        tall.row(("  Opus 5.5", 0x999999, nil))
        let big = history.withFrame(scrolled: true) { view in
            tall.withFrame { ClaudeFootPin.compose(view: view, bottom: $0, palette: Claude.palette) }
        }
        expect(big == nil, "a foot as tall as the pane hides the history: not pinned")
    }),
]
