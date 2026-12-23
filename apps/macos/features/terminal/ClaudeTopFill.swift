import CCadex

/// The rows the dress moves down (the mode line and Claude's hints not drawn, the empty rows under
/// its foot, ClaudeDress) filled with the history right above the screen, so nothing is left blank
/// at the pane's top: two empty rows there were daily (the owner, 2026-12-15, "por que o terminal
/// sempre corta aqui?"). The composite is that history's last rows and the screen, dressed together
/// (the history in the theme's colors too) and drawn `above` rows higher. With no history above the
/// screen (Claude just opened, a /clear), the foot stays at the pane's bottom with room above it (the
/// owner's choice, 2026-12-15).
struct ClaudeTopFill {
    var cells: [cadex_terminal_cell]
    var text: [UInt8]
    var frame: cadex_terminal_frame
    /// History rows put over the screen's first one.
    var above: Int

    /// The history rows over the screen, copied out of the core's frame. Kept between frames: asking
    /// the core for them makes its next frame rebuild every row (session_history.capture), so they
    /// are asked again only when the screen scrolled (its first row, its place or the size changed).
    struct Rows {
        var key: Key
        var cells: [cadex_terminal_cell]
        var text: [UInt8]
        /// How many there are: the key's, or fewer (`sinceBanner`).
        var above: Int

        /// Those of the conversation on the screen: from Claude's banner on, nil when the banner is on
        /// the screen itself. /clear in the classic renderer erases only the screen's rows, and the old
        /// conversation, still in the history, came back over the new one (the owner, 2026-12-23);
        /// agent_foot.zig stops at the banner too.
        func sinceBanner(view: cadex_terminal_frame) -> Rows? {
            let cols = Int(key.cols)
            guard let viewCells = view.cells, let viewText = view.text,
                  !(0..<Int(view.rows)).contains(where: { ClaudeTopFill.isBanner(viewCells + $0 * cols, text: viewText, cols: cols) }) else { return nil }
            let first = cells.withUnsafeBufferPointer { c in
                text.withUnsafeBufferPointer { t -> Int? in
                    guard let c = c.baseAddress, let t = t.baseAddress else { return nil }
                    return (0..<above).last { ClaudeTopFill.isBanner(c + $0 * cols, text: t, cols: cols) }
                }
            }
            guard let first else { return self }
            return Rows(key: key, cells: Array(cells[(first * cols)...]), text: text, above: above - first)
        }
    }

    private static let banner = Array("Claude Code v".utf8)

    /// "Claude Code v" within the row's first 24 columns, after the mascot (isBanner of agent_foot.zig).
    /// Cell by cell, no strings: asked for every row of each frame.
    private static func isBanner(_ row: UnsafePointer<cadex_terminal_cell>, text: UnsafePointer<UInt8>, cols: Int) -> Bool {
        (0..<24).contains { start in
            start + banner.count <= cols && banner.indices.allSatisfy { i in
                let cell = row[start + i]
                // A jump over a blank leaves the cell empty instead of a space.
                return (cell.text_len == 0 ? UInt8(ascii: " ") : text[Int(cell.text_offset)]) == banner[i]
            }
        }
    }

    struct Key: Equatable {
        var top: UInt32, total: UInt32, cols: UInt16, above: Int
        var firstRow: [UInt8]
    }

    static func key(view: cadex_terminal_frame, moved: Int) -> Key? {
        let cols = Int(view.cols), rows = Int(view.rows)
        let above = min(moved, Int(view.scroll_offset), rows)
        guard above > 0, cols > 0, let cells = view.cells, let text = view.text else { return nil }
        var first: [UInt8] = []
        for c in 0..<cols {
            let cell = cells[c]
            first += UnsafeBufferPointer(start: text + Int(cell.text_offset), count: Int(cell.text_len))
        }
        return Key(top: view.scroll_offset, total: view.scroll_total, cols: view.cols, above: above, firstRow: first)
    }

    /// `history(top)`: a screenful of the history from row `top` (cadex_terminal_history_frame).
    static func rows(for key: Key, history: (Int) -> UnsafePointer<cadex_terminal_frame>?) -> Rows? {
        let top = Int(key.top) - key.above
        guard let older = history(top)?.pointee, older.cols == key.cols, Int(older.scroll_offset) == top,
              Int(older.rows) >= key.above, let cells = older.cells, let text = older.text else { return nil }
        let stale = UInt16(CADEX_CELL_SELECTED | CADEX_CELL_MATCH | CADEX_CELL_MATCH_CURRENT)
        var kept: [cadex_terminal_cell] = []
        var words: [UInt8] = []
        for i in 0..<(key.above * Int(key.cols)) {
            var cell = cells[i]
            let bytes = UnsafeBufferPointer(start: text + Int(cell.text_offset), count: Int(cell.text_len))
            cell.text_offset = UInt32(words.count)
            cell.flags &= ~stale
            words += bytes
            kept.append(cell)
        }
        return Rows(key: key, cells: kept, text: words, above: key.above)
    }

    /// The history rows over the screen as one frame.
    static func compose(view: cadex_terminal_frame, older: Rows) -> ClaudeTopFill? {
        let cols = Int(view.cols), rows = Int(view.rows), above = older.above
        guard let viewCells = view.cells, let viewText = view.text else { return nil }
        var cells = older.cells.map { cell -> cadex_terminal_cell in
            var moved = cell
            moved.text_offset += view.text_len
            return moved
        }
        cells.append(contentsOf: UnsafeBufferPointer(start: viewCells, count: rows * cols))
        let text = Array(UnsafeBufferPointer(start: viewText, count: Int(view.text_len))) + older.text
        var frame = view
        frame.rows = UInt16(rows + above)
        frame.text_len = UInt32(text.count)
        frame.cursor_y = view.cursor_y + UInt16(above)
        frame.scroll_offset = view.scroll_offset - UInt32(above)
        return ClaudeTopFill(cells: cells, text: text, frame: frame, above: above)
    }

    /// The composite's plan drawn `above` rows higher: the history on the pane's top rows, the
    /// screen where the dress put it.
    func lift(_ plan: inout ClaudeDress.Plan) {
        for r in plan.shift.indices { plan.shift[r].dy -= above }
        for i in plan.shapes.indices {
            plan.shapes[i].top -= above
            plan.shapes[i].bottom -= above
        }
    }

    /// The link under the pointer, in the composite's cells: the core counts them from the screen's
    /// first row, and the underline was drawn `above` rows over its link (the owner, 2026-12-20).
    func overlay(_ overlay: DrawOverlay) -> DrawOverlay {
        var moved = overlay
        let over = above * Int(frame.cols)
        moved.linkCells = overlay.linkCells.map { ($0.lowerBound + over)...($0.upperBound + over) }
        return moved
    }

    /// The composite as a frame for `body`, its pointers valid only inside it.
    func with<R>(_ body: (cadex_terminal_frame) -> R) -> R {
        cells.withUnsafeBufferPointer { c in
            text.withUnsafeBufferPointer { t in
                var frame = self.frame
                frame.cells = c.baseAddress
                frame.text = t.baseAddress
                return body(frame)
            }
        }
    }
}
