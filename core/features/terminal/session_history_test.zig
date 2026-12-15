//! The phone's history (session_history.zig): any screenful read without moving the Mac's view, and
//! the Mac's frame still right after.

const std = @import("std");
const testing = std.testing;
const Model = @import("model.zig").Model;
const render = @import("render.zig");
const history = @import("session_history.zig");

fn rowText(f: *const render.Frame, y: usize, buf: []u8) []const u8 {
    var n: usize = 0;
    for (f.cells[y * f.cols ..][0..f.cols]) |cell| {
        const text = f.text[cell.text_offset..][0..cell.text_len];
        if (text.len == 0) break;
        @memcpy(buf[n..][0..text.len], text);
        n += text.len;
    }
    return std.mem.trimEnd(u8, buf[0..n], " ");
}

test "a screenful of history at any row, the view left where it was, the Mac's frame still right" {
    const model = try Model.create(testing.io, testing.allocator, .{ .cols = 20, .rows = 5 });
    defer model.destroy();
    var main: render.Renderer = .{};
    defer main.deinit(testing.allocator);
    var past: render.Renderer = .{};
    defer past.deinit(testing.allocator);
    var buf: [64]u8 = undefined;
    for (0..30) |n| model.feed(try std.fmt.bufPrint(&buf, "row {d}\r\n", .{n}));
    try main.capture(testing.allocator, &model.terminal, null);
    _ = try main.build(testing.allocator, null);

    try history.capture(testing.allocator, &model.terminal, &past, &main, 10);
    const f = try past.build(testing.allocator, null);
    try testing.expectEqualStrings("row 10", rowText(f, 0, &buf));
    try testing.expectEqualStrings("row 14", rowText(f, 4, &buf));
    try testing.expect(f.scroll_offset == 10);
    try testing.expect(model.terminal.screens.active.pages.viewport == .active);

    // Past the end: the last screenful.
    try history.capture(testing.allocator, &model.terminal, &past, &main, 999);
    const last = try past.build(testing.allocator, null);
    try testing.expect(last.scroll_offset + last.rows == last.scroll_total);

    // The Mac's frame after it: new output shows, though the history capture took the dirty marks.
    model.feed("new line\r\n");
    try main.capture(testing.allocator, &model.terminal, null);
    const now = try main.build(testing.allocator, null);
    try testing.expectEqualStrings("new line", rowText(now, 3, &buf));

    // A view scrolled up on the Mac stays where it was.
    model.scroll(-7);
    const before = model.terminal.screens.active.pages.getTopLeft(.viewport);
    try history.capture(testing.allocator, &model.terminal, &past, &main, 2);
    try testing.expect(model.terminal.screens.active.pages.getTopLeft(.viewport).eql(before));
}
