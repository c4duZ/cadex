//! The owner's message a part of the conversation answers: the last one that starts above a row of
//! the history. The app keeps it at the pane's top while the owner scrolls (the owner, 2026-12-26).
//! Read from the rows themselves on each call: a row number kept from when it was sent goes wrong
//! when the history fills up, is cleared or is wrapped again for another width.

const std = @import("std");
const vt = @import("ghostty-vt");
const agent_foot = @import("agent_foot.zig");

/// A message pasted whole can be thousands of rows; the app shows its start.
const most_text = 1200;
/// What Claude puts before the owner's words, on the message's first row.
const prompt = '❯';

/// Mirrors cadex_terminal_message in include/cadex.h.
pub const Message = extern struct {
    /// Its first row, counted from the oldest the history keeps.
    row: u32 = 0,
    /// How many rows it takes; 0: there is none.
    rows: u32 = 0,
    /// The owner's messages after it.
    later: u32 = 0,
};

/// The message that `top` answers, its text appended to `text` (rows joined by "\n", without the
/// prompt), or null: a message starts right at `top`, or none is above it in this conversation.
/// `grounds`: the backgrounds (0xRRGGBB) Claude gives the owner's messages.
pub fn above(gpa: std.mem.Allocator, terminal: *vt.Terminal, top: usize, grounds: []const u32, text: *std.ArrayList(u8)) !?Message {
    const pages = &terminal.screens.active.pages;
    const look: Look = .{ .palette = &terminal.colors.palette.current, .grounds = grounds };
    const at = pages.pin(.{ .screen = .{ .y = @intCast(top) } }) orelse return null;
    if (look.starts(at)) return null;

    var start = at;
    var row = top;
    while (true) {
        start = start.up(1) orelse return null;
        row -= 1;
        // Before the banner is another conversation (after a /clear): its messages are not this one's.
        if (agent_foot.isBanner(start)) return null;
        if (look.starts(start)) break;
    }

    var found: Message = .{ .row = @intCast(row), .rows = 1 };
    try appendRow(gpa, text, start);
    var next = start.down(1);
    while (next) |pin| : (next = pin.down(1)) {
        if (!look.isMessage(pin) or look.starts(pin)) break;
        found.rows += 1;
        if (text.items.len >= most_text) continue;
        try text.append(gpa, '\n');
        try appendRow(gpa, text, pin);
    }
    while (next) |pin| : (next = pin.down(1)) {
        if (look.starts(pin)) found.later += 1;
    }
    return found;
}

const Look = struct {
    palette: *const vt.color.Palette,
    grounds: []const u32,

    fn isMessage(self: Look, pin: vt.Pin) bool {
        const cell = &pin.cells(.all)[0];
        const bg = pin.style(cell).bg(cell, self.palette) orelse return false;
        const rgb = (@as(u32, bg.r) << 16) | (@as(u32, bg.g) << 8) | bg.b;
        return std.mem.indexOfScalar(u32, self.grounds, rgb) != null;
    }

    fn starts(self: Look, pin: vt.Pin) bool {
        return pin.cells(.all)[0].codepoint() == prompt and self.isMessage(pin);
    }
};

fn appendRow(gpa: std.mem.Allocator, text: *std.ArrayList(u8), pin: vt.Pin) !void {
    const from = text.items.len;
    // The prompt, or the indent under it, and its blank: two columns.
    for (pin.cells(.all), 0..) |*cell, x| {
        if (x < 2 or cell.wide == .spacer_tail or cell.wide == .spacer_head) continue;
        try appendCodepoint(gpa, text, if (cell.hasText()) cell.codepoint() else ' ');
        if (cell.hasGrapheme()) for (pin.grapheme(cell) orelse &.{}) |cp| try appendCodepoint(gpa, text, cp);
    }
    text.shrinkRetainingCapacity(from + std.mem.trimEnd(u8, text.items[from..], " ").len);
}

fn appendCodepoint(gpa: std.mem.Allocator, text: *std.ArrayList(u8), cp: u21) !void {
    var buf: [4]u8 = undefined;
    const len = std.unicode.utf8Encode(cp, &buf) catch return;
    try text.appendSlice(gpa, buf[0..len]);
}
