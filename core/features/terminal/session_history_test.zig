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

test "a /clear erases the history and keeps the screen; the second pass keeps the new conversation" {
    const model = try Model.create(testing.io, testing.allocator, .{ .cols = 40, .rows = 5 });
    defer model.destroy();
    const pages = &model.terminal.screens.active.pages;
    var buf: [64]u8 = undefined;
    for (0..3000) |n| model.feed(try std.fmt.bufPrint(&buf, "old {d}\r\n", .{n}));
    const held = pages.page_size;
    model.scroll(-50);
    // No banner: the second pass alone touches nothing.
    try testing.expect(history.erase(&model.terminal, &model.foot, .above_banner) == null);
    try testing.expect(model.scrollbar().total > 3000);

    try testing.expectEqual(@as(?u16, 0), history.erase(&model.terminal, &model.foot, .all));
    try testing.expectEqual(@as(usize, 5), model.scrollbar().total);
    try testing.expect(pages.page_size < held);
    const text = try model.plainText(testing.allocator);
    defer testing.allocator.free(text);
    try testing.expect(std.mem.indexOf(u8, text, "old 2999") != null);

    // The old screen pushed up by the new banner, then the new conversation past the screen.
    model.feed(" * Claude Code v2.1.358\r\n");
    for (0..10) |n| model.feed(try std.fmt.bufPrint(&buf, "new {d}\r\n", .{n}));
    try testing.expect(history.erase(&model.terminal, &model.foot, .above_banner) == null);
    model.scrollToTop();
    const kept = try model.plainText(testing.allocator);
    defer testing.allocator.free(kept);
    try testing.expect(std.mem.startsWith(u8, kept, " * Claude Code v2.1.358\nnew 0"));
    // Again: nothing above the banner is left to erase.
    const total = model.scrollbar().total;
    _ = history.erase(&model.terminal, &model.foot, .above_banner);
    try testing.expectEqual(total, model.scrollbar().total);
}

test "a /resume erases the old conversation, and the one that comes back is whole" {
    const model = try Model.create(testing.io, testing.allocator, .{ .cols = 40, .rows = 6 });
    defer model.destroy();
    var buf: [64]u8 = undefined;
    for (0..100) |n| model.feed(try std.fmt.bufPrint(&buf, "old {d}\r\n", .{n}));
    model.feed("❯ /resume\r\n\r\nResuming session…");
    try testing.expectEqual(@as(?u16, 3), history.erase(&model.terminal, &model.foot, .switched));
    // Claude writes from its /resume row down, moving from where it left the cursor.
    model.feed("\r\x1b[2A\x1b[J! first\r\n");
    for (0..20) |n| model.feed(try std.fmt.bufPrint(&buf, "back {d}\r\n", .{n}));
    try testing.expect(history.erase(&model.terminal, &model.foot, .leading_blank) == null);
    model.scrollToTop();
    const text = try model.plainText(testing.allocator);
    defer testing.allocator.free(text);
    try testing.expect(std.mem.startsWith(u8, text, "! first\nback 0"));
    try testing.expectEqual(@as(usize, 22), model.scrollbar().total);
}
