import CCadex
import Checks
import Foundation
@testable import Terminal

/// Rows of ASCII cells, all selected: a space is a written blank, past the text an empty cell.
private func cells(_ rows: [String], cols: Int) -> ([cadex_terminal_cell], [UInt8]) {
    var out: [cadex_terminal_cell] = [], text: [UInt8] = []
    for row in rows {
        let bytes = Array(row.utf8)
        for col in 0..<cols {
            var cell = cadex_terminal_cell()
            cell.flags = UInt16(CADEX_CELL_SELECTED)
            if col < bytes.count {
                cell.text_offset = UInt32(text.count)
                cell.text_len = 1
                text.append(bytes[col])
            }
            out.append(cell)
        }
    }
    return (out, text)
}

@MainActor let highlightChecks: [(name: String, body: Checks.Body)] = [
    ("the selection is painted on the text, not past a row's end; in an agent's pane not on its indent", {
        let (grid, text) = cells(["  ab  ", "", "  c"], cols: 6)
        let painted = text.withUnsafeBufferPointer { t in
            grid.withUnsafeBufferPointer {
                QuadBuilder.paintedSelection($0.baseAddress!, text: t.baseAddress, cols: 6, rows: 3, skipIndent: false)
            }
        }
        expect(painted == [0, 1, 2, 3, 6, 12, 13, 14], "\(painted)")
        let agent = text.withUnsafeBufferPointer { t in
            grid.withUnsafeBufferPointer {
                QuadBuilder.paintedSelection($0.baseAddress!, text: t.baseAddress, cols: 6, rows: 3, skipIndent: true)
            }
        }
        expect(agent == [2, 3, 6, 14], "\(agent)")
    }),
]
