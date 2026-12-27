//! The history as the phone scrolls it (plan 43 F, docs/adr/0049-cadex-web-inbox.md): any screenful
//! of rows, by the index of its first row (0 is the oldest the history keeps), read without moving
//! the view the Mac shows. Each phone drag moved the Mac's own view a row at a time and waited for
//! the screen to come back (2026-12-15); now the phone keeps the rows and scrolls them itself.

const std = @import("std");
const session = @import("session.zig");
const Session = session.Session;
const render = @import("render.zig");
const agent_message = @import("agent_message.zig");
const agent_foot = @import("agent_foot.zig");
const vt = @import("ghostty-vt");

/// A screenful of the history whose first row is `top` (clamped to the last screenful), in its own
/// frame: valid until the next call. The view goes back where it was in the same lock; the main
/// frame is built whole on its next capture, because this capture took the rows' dirty marks.
pub fn historyFrame(s: *Session, top: usize) !*const render.Frame {
    s.lock();
    const captured = capture(s.gpa, &s.model.terminal, &s.history, &s.renderer, top);
    s.unlock();
    try captured;
    return s.history.build(s.gpa, null);
}

/// The owner's message that the history's row `top` answers (agent_message.zig).
pub fn messageAbove(s: *Session, gpa: std.mem.Allocator, top: usize, grounds: []const u32, text: *std.ArrayList(u8)) !?agent_message.Message {
    s.lock();
    defer s.unlock();
    return agent_message.above(gpa, &s.model.terminal, top, grounds, text);
}

/// What of an agent's old conversation goes when it changes conversation.
pub const Clear = enum(u8) {
    /// A /clear or a compaction: the whole history. Claude draws a new banner.
    all = 0,
    /// After it: what the new banner pushed up. Without a banner, nothing.
    above_banner = 1,
    /// A /resume inside Claude, before it writes the other conversation from its "❯ /resume" row
    /// down (measured with 2.1.358, 2026-12-27): the whole history, and the rows above that one.
    switched = 2,
    /// After it: those rows, blank, now at the history's start.
    leading_blank = 3,
};

/// The old conversation leaves the history, in the model and in the daemon's copy, and its memory
/// goes back to the system. Claude's classic renderer erases only the screen's rows, so every
/// conversation left behind stayed in memory (the owner, 2026-12-27).
pub fn clear(s: *Session, what: Clear) void {
    s.lock();
    const blanked = erase(&s.model.terminal, &s.model.foot, what);
    s.unlock();
    if (blanked) |rows| s.child.clearHistory(rows);
}

/// Holding the lock. When the whole history went: how many of the screen's first rows went blank.
/// null when some (or all) of it stayed.
pub fn erase(terminal: *vt.Terminal, foot: *agent_foot.Foot, what: Clear) ?u16 {
    const screen = terminal.screens.get(.primary) orelse return null;
    const pages = &screen.pages;
    const bar = pages.scrollbar();
    const above = bar.total - bar.len;
    const gone = switch (what) {
        .all, .switched => above,
        .above_banner => above -| (agent_foot.rowsFromBanner(pages) orelse return null),
        .leading_blank => leadingBlank(pages, above),
    };
    const rows = if (what == .switched) agent_foot.rowsAboveResume(pages) else 0;
    if (gone > 0 or rows > 0) {
        foot.lower(terminal);
        screen.clearSelection();
    }
    if (rows > 0) screen.clearRows(.{ .active = .{} }, .{ .active = .{ .y = rows - 1 } }, false);
    if (gone < above) {
        if (gone > 0) screen.eraseHistory(.{ .history = .{ .y = @intCast(gone - 1) } });
        return null;
    }
    pages.scroll(.{ .active = {} });
    if (gone > 0) screen.eraseHistory(null);
    return rows;
}

/// The empty rows the history starts with, a screenful at most.
fn leadingBlank(pages: *vt.PageList, above: usize) usize {
    const most = @min(above, pages.rows);
    var y: usize = 0;
    while (y < most) : (y += 1) {
        const pin = pages.pin(.{ .history = .{ .y = @intCast(y) } }) orelse break;
        if (agent_foot.hasText(pin)) break;
    }
    return y;
}

/// Holding the lock: `history` captures the screenful at `top`, and `main` will rebuild every row.
pub fn capture(gpa: std.mem.Allocator, terminal: *vt.Terminal, history: *render.Renderer, main: *render.Renderer, top: usize) !void {
    const pages = &terminal.screens.active.pages;
    const was_active = pages.viewport == .active;
    const shown = pages.getTopLeft(.viewport);
    defer if (was_active) pages.scroll(.{ .active = {} }) else pages.scroll(.{ .pin = shown });
    pages.scroll(.{ .top = {} });
    if (top > 0) pages.scroll(.{ .delta_row = @intCast(top) });
    // A size that never matches: every row is built again (Renderer.captureBottom).
    history.state.rows = 0;
    try history.capture(gpa, terminal, null);
    main.state.rows = 0;
}
