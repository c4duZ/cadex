import CCadex

/// Where the selection is painted: on the text, not on the blank cells after a row's last letter,
/// and in an agent's pane not on the indent before its first one either, so the highlight shows
/// what ⌘C copies (the copy trims both: selection.zig, agent_copy.zig). Painting every selected
/// cell to the pane's edge read as a terminal, not as an editor (the owner, 2026-12-03, comparing
/// with TextEdit and Google Docs). A selected row with no text keeps one cell: the line break.
extension QuadBuilder {
    static func paintedSelection(_ cells: UnsafePointer<cadex_terminal_cell>, text: UnsafePointer<UInt8>?,
                                 cols: Int, rows: Int, skipIndent: Bool) -> [Int] {
        var painted: [Int] = []
        let selected = UInt16(CADEX_CELL_SELECTED)
        for row in 0..<rows {
            let base = row * cols
            let picked = (0..<cols).filter { cells[base + $0].flags & selected != 0 }
            guard let firstPicked = picked.first else { continue }
            let written = (0..<cols).filter { hasText(cells[base + $0], text) }
            guard let last = written.last else { painted.append(base + firstPicked); continue }
            let first = skipIndent ? written.first ?? 0 : 0
            painted += picked.filter { $0 >= first && $0 <= last }.map { base + $0 }
        }
        return painted
    }

    /// A cell with a letter: not empty, not a space, or a wide letter's spacer.
    private static func hasText(_ cell: cadex_terminal_cell, _ text: UnsafePointer<UInt8>?) -> Bool {
        if cell.flags & UInt16(CADEX_CELL_SPACER) != 0 { return true }
        guard cell.text_len > 0 else { return false }
        guard let text else { return true }
        return !(cell.text_len == 1 && text[Int(cell.text_offset)] == 0x20)
    }
}
