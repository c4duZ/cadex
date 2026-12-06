import AppKit
import CCadex

/// A click on the text of Claude Code's input box puts its caret there (the owner, 2026-11-30: "não
/// consigo clicar e ir pro meio da linha [...] tenho que apagar uma palavra no meio de um texto
/// enorme"). Claude Code 2.1.332 asks the terminal for no mouse (no mode 1000/1002/1006, checked in
/// a pty that day), so the click becomes its own arrow keys: as many as letters lie between the
/// caret (the terminal cursor, which Claude leaves on it) and the click, then a look at where the
/// caret landed and a correction, since a row break may or may not count as a letter. Only left
/// and right: up and down on the box's first or last row bring back older prompts.
extension WrittenScreen {
    /// The last column with text on a row of the field, nil for a row with none.
    func textEnd(row: Int, from start: Int) -> Int? {
        (start..<cols).last { !isBlank(row, $0) }
    }

    /// Where a cell is in the field's text, counted in letters: each cell with text one (the
    /// spacer of a wide letter none), each row break one; past a row's text, its end.
    func caretIndex(_ cell: InputField.Cell, in field: InputField) -> Int {
        let start = field.start.col
        func letters(_ row: Int, upTo col: Int) -> Int {
            guard let end = textEnd(row: row, from: start) else { return 0 }
            let last = min(col, end + 1)
            guard last > start else { return 0 }
            return (start..<last).filter { flags[row * cols + $0] & UInt16(CADEX_CELL_SPACER) == 0 }.count
        }
        var index = 0
        for row in field.rows.lowerBound..<cell.row where field.rows.contains(row) {
            index += letters(row, upTo: cols) + 1
        }
        return index + letters(cell.row, upTo: max(cell.col, start))
    }

    /// Arrow presses from one cell of the field to another: right when positive.
    func caretSteps(in field: InputField, from: InputField.Cell, to: InputField.Cell) -> Int {
        caretIndex(to, in: field) - caretIndex(from, in: field)
    }
}

extension TerminalView {
    /// The clicked cell when it is on Claude's input text, for mouseUp to move the caret to.
    func caretTarget(at location: CGPoint) -> InputField.Cell? {
        guard agentStatus != nil, let screen = writtenScreen(), let field = screen.claudeInput() else { return nil }
        let g = geometry
        let height = CGFloat(g.cellHeight) / g.scale, width = CGFloat(g.cellWidth) / g.scale
        let cell = InputField.Cell(row: Int(((g.viewSize.height - location.y - g.padding) / height).rounded(.down)),
                                   col: Int(((location.x - g.padding) / width + 0.5).rounded(.down)))
        return field.rows.contains(cell.row) ? cell : nil
    }

    /// Claude's caret to `target` by its arrow keys, then a watch until it stops moving and, if it
    /// stopped off the cell, a small correction (TerminalCaretWatch.swift).
    func placeClaudeCaret(at target: InputField.Cell) {
        mouse.caretPlacement &+= 1
        guard let (screen, field, caret) = claudeCaret(), field.rows.contains(target.row) else { return }
        let steps = screen.caretSteps(in: field, from: caret, to: target)
        guard steps != 0 else { return }
        sendCaretSteps(steps)
        watchClaudeCaret(target, placement: mouse.caretPlacement, last: caret)
    }

    /// The screen, Claude's input box and the caret in it; nil when the caret is out of the box.
    func claudeCaret() -> (WrittenScreen, InputField, InputField.Cell)? {
        guard let session, let screen = writtenScreen(), let field = screen.claudeInput(),
              let frame = session.currentFrame()?.pointee else { return nil }
        let caret = InputField.Cell(row: Int(frame.cursor_y), col: Int(frame.cursor_x))
        return field.rows.contains(caret.row) ? (screen, field, caret) : nil
    }

    /// Arrow presses to Claude: right when positive.
    func sendCaretSteps(_ steps: Int) {
        let key = UInt16(steps < 0 ? CADEX_KEY_LEFT : CADEX_KEY_RIGHT)
        for _ in 0..<abs(steps) { session?.key(key, mods: 0) }
    }
}
