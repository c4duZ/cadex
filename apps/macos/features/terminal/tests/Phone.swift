import CCadex
import Checks
@testable import Terminal

// The screen as the phone's page gets it (plan 41 D): runs of one look, the
// wide character's spacer left out, the blank end of a line dropped.
@MainActor
let phoneChecks: [(name: String, body: Checks.Body)] = [
    ("the phone's screen: runs of one look, wide characters once, trailing blanks gone", {
        // Row 0: "ls" bold red, then "日" wide with its spacer, then 2 blanks.
        // Row 1: "$" plain, then a blank with a background (kept: it is seen).
        let text = Array("ls日$ab".utf8)
        func cell(_ offset: Int, _ len: Int, fg: UInt32 = 0xC9CCD1, bg: UInt32 = 0, flags: Int32 = 0) -> cadex_terminal_cell {
            var c = cadex_terminal_cell()
            c.fg = fg
            c.bg = bg
            c.text_offset = UInt32(offset)
            c.text_len = UInt16(len)
            c.flags = UInt16(flags)
            return c
        }
        let bold = Int32(CADEX_CELL_BOLD)
        let cells = [
            cell(0, 1, fg: 0xEF5B5B, flags: bold), cell(1, 1, fg: 0xEF5B5B, flags: bold),
            cell(2, 3, flags: Int32(CADEX_CELL_WIDE)), cell(0, 0, flags: Int32(CADEX_CELL_SPACER)), cell(0, 0), cell(0, 0),
            cell(5, 1), cell(0, 0, bg: 0x333333, flags: Int32(CADEX_CELL_HAS_BACKGROUND)), cell(0, 0), cell(0, 0), cell(0, 0), cell(0, 0),
            // Row 2: "a", a blank, "b", all green: one run, the blank joined.
            cell(6, 1, fg: 0x3FB97A), cell(0, 0), cell(7, 1, fg: 0x3FB97A), cell(0, 0), cell(0, 0), cell(0, 0),
        ]
        let screen = cells.withUnsafeBufferPointer { c in
            text.withUnsafeBufferPointer { t in
                var f = cadex_terminal_frame()
                f.cells = c.baseAddress
                f.text = t.baseAddress
                f.text_len = UInt32(text.count)
                f.cols = 6
                f.rows = 3
                f.foreground = 0xC9CCD1
                f.cursor_x = 1
                f.cursor_y = 1
                f.cursor_visible = true
                f.scroll_total = 3
                return TerminalView.screen(f)
            }
        }
        expect(screen.lines[0] == [.init(text: "ls", fg: 0xEF5B5B, bg: nil, style: TerminalScreen.bold), .init(text: "日", fg: nil, bg: nil, style: 0)],
               "\(screen.lines[0])")
        expect(screen.lines[1] == [.init(text: "$", fg: nil, bg: nil, style: 0), .init(text: " ", fg: nil, bg: 0x333333, style: 0)],
               "\(screen.lines[1])")
        expect(screen.lines[2] == [.init(text: "a b", fg: 0x3FB97A, bg: nil, style: 0)], "\(screen.lines[2])")
        expect(screen.cursor?.x == 1 && screen.cursor?.y == 1 && screen.atBottom)
    }),
]
