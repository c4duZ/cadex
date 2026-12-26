//! The history as the phone scrolls it (plan 43 F, docs/adr/0049-cadex-web-inbox.md): any screenful
//! of rows, by the index of its first row (0 is the oldest the history keeps), read without moving
//! the view the Mac shows. Each phone drag moved the Mac's own view a row at a time and waited for
//! the screen to come back (2026-12-15); now the phone keeps the rows and scrolls them itself.

const std = @import("std");
const session = @import("session.zig");
const Session = session.Session;
const render = @import("render.zig");
const agent_message = @import("agent_message.zig");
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
