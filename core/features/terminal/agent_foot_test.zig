//! The empty half under Claude's box (agent_foot.zig), with the bytes the classic renderer sends:
//! a / menu that scrolls the screen, then its rows erased with the cursor left up in the box.

const std = @import("std");
const testing = std.testing;
const Model = @import("model.zig").Model;
const render = @import("render.zig");

const Pane = struct {
    model: *Model,
    view: render.Renderer = .{},
    bottom: render.Renderer = .{},

    /// 10 rows: a conversation of `lines` ("line 1"…), then the box and the status line, the
    /// cursor in the box and one empty row at the end, as Claude leaves it.
    fn init(first: []const u8, lines: usize) !Pane {
        const model = try Model.create(testing.io, testing.allocator, .{ .cols = 30, .rows = 10 });
        model.feed(first);
        var buf: [32]u8 = undefined;
        for (1..lines + 1) |n| model.feed(try std.fmt.bufPrint(&buf, "line {d}\r\n", .{n}));
        model.feed("-----\r\n> \r\n-----\r\nstatus\r\n\x1b[3A\x1b[2C");
        return .{ .model = model };
    }

    fn deinit(self: *Pane) void {
        self.view.deinit(testing.allocator);
        self.bottom.deinit(testing.allocator);
        self.model.destroy();
    }

    /// Six rows of menu under the box in the status line's place, then erased.
    fn openAndCloseMenu(self: *Pane) void {
        self.model.feed("\x1b[2B\r" ++ "menu\x1b[K\r\n" ** 6 ++ "\x1b[8A\x1b[2C");
        self.model.feed("\x1b[2B\r\x1b[Jstatus\r\n\x1b[3A\x1b[2C");
    }

    /// What Session.updateFrame does for a Claude pane.
    fn frame(self: *Pane) !*const render.Frame {
        self.model.foot.follow(&self.model.terminal);
        try self.view.capture(testing.allocator, &self.model.terminal, null);
        self.view.skipped_rows = self.model.foot.rows;
        return self.view.build(testing.allocator, null);
    }

    fn expectRow(f: *const render.Frame, y: usize, want: []const u8) !void {
        var buf: [64]u8 = undefined;
        var n: usize = 0;
        for (f.cells[y * f.cols ..][0..want.len]) |cell| {
            const text = f.text[cell.text_offset..][0..cell.text_len];
            @memcpy(buf[n..][0..text.len], text);
            n += text.len;
        }
        try testing.expectEqualStrings(want, buf[0..n]);
    }
};

fn atBottom(f: *const render.Frame) bool {
    return f.scroll_offset + f.rows == f.scroll_total;
}

test "a menu closed under Claude's box: the history fills the pane, the box on its foot, the cursor in it" {
    var pane = try Pane.init("", 20);
    defer pane.deinit();
    pane.openAndCloseMenu();
    const f = try pane.frame();
    try Pane.expectRow(f, 9, "status");
    try Pane.expectRow(f, 6, "-----");
    try Pane.expectRow(f, 5, "line 20");
    try Pane.expectRow(f, 0, "line 15");
    try testing.expect(f.cursor_visible and f.cursor_y == 7 and f.cursor_x == 2);
    try testing.expect(atBottom(f));
}

test "scrolled up, the pinned bottom has no empty rows either; back down, the view follows the output" {
    var pane = try Pane.init("", 20);
    defer pane.deinit();
    pane.openAndCloseMenu();
    _ = try pane.frame();

    pane.model.scroll(-3);
    const up = try pane.frame();
    try Pane.expectRow(up, 0, "line 12");
    try testing.expect(!atBottom(up));
    try testing.expect(try pane.bottom.captureBottom(testing.allocator, &pane.model.terminal, pane.model.foot.rows));
    const bottom = try pane.bottom.build(testing.allocator, null);
    try Pane.expectRow(bottom, 9, "status");
    try testing.expect(atBottom(bottom));
    // The owner's place is not moved by looking at the bottom.
    try Pane.expectRow(try pane.frame(), 0, "line 12");

    pane.model.scroll(3);
    try testing.expect(atBottom(try pane.frame()));
    // Claude goes on: the box redrawn lower, over the empty rows and past them.
    pane.model.feed("\x1b[1A\r\x1b[J" ++ "more\r\n" ** 12 ++ "-----\r\n> \r\n-----\r\nstatus\r\n\x1b[3A\x1b[2C");
    const on = try pane.frame();
    try Pane.expectRow(on, 4, "more");
    try Pane.expectRow(on, 8, "status");
    try testing.expect(atBottom(on));
}

test "nothing from before Claude's banner, a short conversation and a screen just cleared stay as drawn" {
    var cleared = try Pane.init("old 1\r\nold 2\r\nold 3\r\nold 4\r\nold 5\r\nold 6\r\nold 7\r\nold 8\r\n  ##  Claude\x1b[1CCode v2.1.347\r\n", 2);
    defer cleared.deinit();
    cleared.openAndCloseMenu();
    const f = try cleared.frame();
    for (0..f.rows) |y| try testing.expect(!std.mem.eql(u8, f.text[f.cells[y * f.cols].text_offset..][0..f.cells[y * f.cols].text_len], "o"));

    var short = try Pane.init("", 1);
    defer short.deinit();
    try Pane.expectRow(try short.frame(), 0, "line 1");

    short.model.feed("\x1b[2J\x1b[H");
    _ = try short.frame();
    try testing.expect(!short.model.foot.raised);
}

test "a resize and leaving the agent take the view back to the real bottom" {
    var pane = try Pane.init("", 20);
    defer pane.deinit();
    pane.openAndCloseMenu();
    _ = try pane.frame();
    try testing.expect(pane.model.foot.raised);
    try pane.model.resize(.{ .cols = 30, .rows = 12 });
    try testing.expect(!pane.model.foot.raised);
    try testing.expect(pane.model.terminal.screens.active.pages.viewport == .active);
    _ = try pane.frame();
    pane.model.foot.lower(&pane.model.terminal);
    try testing.expect(pane.model.terminal.screens.active.pages.viewport == .active);
}
