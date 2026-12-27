//! Claude's screen without the empty half left when what was under its input box closes.
//!
//! The classic renderer draws where its cursor is. The / menu (or a tall dialog) under the box
//! pushes the conversation into the history; closed, Claude erases its rows and leaves them empty
//! under the box, up to half the pane. The app moved the box down over them and showed the empty
//! half above it, still there over the history when scrolled (the owner, 2026-12-15: "terminal
//! trava na metade, é como se tivesse outro terminal em cima"; reproduced with Claude Code 2.1.347:
//! "/" typed and erased). Here the view goes up by those rows, so the history fills the pane.
//!
//! Only the view moves. Taking the empty rows off the screen looked simpler and broke the box:
//! Claude counts them when it moves its cursor for the next redraw (replayed the same day).

const std = @import("std");
const vt = @import("ghostty-vt");

/// Fewer empty rows than this stay as they are: Claude always keeps one under its status line.
const least_rows = 2;
/// How the first row of Claude's banner goes on after its mascot.
const banner = "Claude Code v";

pub const Foot = struct {
    /// The view is up by `rows`, and follows the output as at the bottom. What moves the view for
    /// the owner (scrolling, find, a selection past the edge) sets it false first.
    raised: bool = false,
    /// The empty rows left out of the view, this frame: the history ends that much before.
    rows: usize = 0,

    /// Before a frame, in the session's lock: the view at the bottom goes up by the empty rows
    /// there are now. One the owner scrolled up stays where it is.
    pub fn follow(self: *Foot, terminal: *vt.Terminal) void {
        self.lower(terminal);
        if (terminal.screens.active_key != .primary) return;
        const pages = &terminal.screens.active.pages;
        const bar = pages.scrollbar();
        const rows = @min(emptyRows(terminal.screens.active) orelse return, bar.total - bar.len);
        const fill = rowsSinceBanner(pages, rows);
        if (fill < least_rows) return;
        self.rows = fill;
        if (bar.offset + bar.len + fill < bar.total) return;
        raise(pages, fill);
        self.raised = true;
    }

    /// The view back at the real bottom (before a resize, or with no agent in the pane).
    pub fn lower(self: *Foot, terminal: *vt.Terminal) void {
        self.rows = 0;
        if (!self.raised) return;
        self.raised = false;
        // The primary one by name: a program may have opened the alternate screen since.
        if (terminal.screens.get(.primary)) |screen| screen.pages.scroll(.{ .active = {} });
    }
};

/// The view `rows` above the bottom.
pub fn raise(pages: *vt.PageList, rows: usize) void {
    pages.scroll(.{ .active = {} });
    if (rows > 0) pages.scroll(.{ .delta_row = -@as(isize, @intCast(rows)) });
}

/// The empty rows at the screen's end, or null when the cursor is among them: there the program is
/// still writing (a screen just cleared).
fn emptyRows(screen: *vt.Screen) ?usize {
    const total: usize = screen.pages.rows;
    var y = total;
    while (y > 0) {
        y -= 1;
        const pin = screen.pages.pin(.{ .active = .{ .y = @intCast(y) } }) orelse return null;
        if (hasText(pin)) return total - 1 - y;
        if (y == screen.cursor.y) return null;
    }
    return null;
}

/// At most `rows` of the history, and none from before Claude's banner: after /clear the old
/// conversation stays out of sight, and a Claude just opened does not show the shell before it.
fn rowsSinceBanner(pages: *vt.PageList, rows: usize) usize {
    if (rows < least_rows) return 0;
    var y: usize = 0;
    while (y < pages.rows) : (y += 1) {
        const pin = pages.pin(.{ .active = .{ .y = @intCast(y) } }) orelse break;
        if (isBanner(pin)) return 0;
    }
    const top = pages.getTopLeft(.active);
    var up: usize = 1;
    while (up <= rows) : (up += 1) {
        const pin = top.up(up) orelse return up - 1;
        if (isBanner(pin)) return up;
    }
    return rows;
}

/// How many history rows the conversation on the screen takes, its banner's row included: 0 with the
/// banner on the screen itself, null with no banner at all.
pub fn rowsFromBanner(pages: *vt.PageList) ?usize {
    var y: usize = 0;
    while (y < pages.rows) : (y += 1) {
        const pin = pages.pin(.{ .active = .{ .y = @intCast(y) } }) orelse break;
        if (isBanner(pin)) return 0;
    }
    const top = pages.getTopLeft(.active);
    var up: usize = 1;
    while (top.up(up)) |pin| : (up += 1) if (isBanner(pin)) return up;
    return null;
}

/// The screen's rows above the last "❯ /resume" (or its alias /continue) typed in Claude; 0 when it
/// is not there.
pub fn rowsAboveResume(pages: *vt.PageList) u16 {
    var y = pages.rows;
    while (y > 0) {
        y -= 1;
        const pin = pages.pin(.{ .active = .{ .y = y } }) orelse return 0;
        if (startsWith(pin, "❯ /resume") or startsWith(pin, "❯ /continue")) return y;
    }
    return 0;
}

fn startsWith(pin: vt.Pin, comptime text: []const u8) bool {
    const want = comptime std.unicode.utf8ToUtf16LeStringLiteral(text);
    const cells = pin.cells(.all);
    if (cells.len < want.len) return false;
    for (want, cells[0..want.len]) |w, cell| {
        const got: u21 = if (cell.hasText()) cell.codepoint() else ' ';
        if (got != w) return false;
    }
    return true;
}

pub fn hasText(pin: vt.Pin) bool {
    for (pin.cells(.all)) |cell| if (cell.hasText() and cell.codepoint() != ' ') return true;
    return false;
}

/// "Claude Code v2.1.347" within the row's first 24 columns, after the mascot (or in its box).
pub fn isBanner(pin: vt.Pin) bool {
    const cells = pin.cells(.all);
    var start: usize = 0;
    while (start < 24 and start + banner.len <= cells.len) : (start += 1) {
        for (banner, cells[start..][0..banner.len]) |want, cell| {
            // A jump over a blank leaves the cell empty instead of a space.
            const got: u21 = if (cell.hasText()) cell.codepoint() else ' ';
            if (got != want) break;
        } else return true;
    }
    return false;
}
