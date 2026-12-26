//! The owner's message above a row of the history (agent_message.zig), on rows as Claude writes
//! them: the message on a ground of its own, its first row after "❯ ".

const std = @import("std");
const testing = std.testing;
const Model = @import("model.zig").Model;
const agent_message = @import("agent_message.zig");

const on = "\x1b[48;2;55;55;55m";
const off = "\x1b[0m\r\n";
const grounds = [_]u32{0x373737};

const Found = struct { message: ?agent_message.Message, text: []const u8 };

fn above(model: *Model, top: usize, text: *std.ArrayList(u8)) !Found {
    text.clearRetainingCapacity();
    const message = try agent_message.above(testing.allocator, &model.terminal, top, &grounds, text);
    return .{ .message = message, .text = text.items };
}

fn conversation(model: *Model) void {
    model.feed("Claude Code v2.1\r\n"); // 0
    model.feed(on ++ "❯ first" ++ off); // 1
    model.feed("answer\r\n" ** 8); // 2 to 9
    model.feed(on ++ "❯ longer ação" ++ off ++ on ++ "  goes on" ++ off); // 10, 11
    model.feed("answer\r\n" ** 8); // 12 to 19
    model.feed(on ++ "❯ a" ++ off ++ on ++ "❯ b" ++ off); // 20, 21
    model.feed("answer\r\n" ** 8); // 22 to 29
}

test "each part of the conversation has the message it answers, whole, and how many came after" {
    const model = try Model.create(testing.io, testing.allocator, .{ .cols = 24, .rows = 5 });
    defer model.destroy();
    var text: std.ArrayList(u8) = .empty;
    defer text.deinit(testing.allocator);
    conversation(model);

    const first = try above(model, 6, &text);
    try testing.expectEqual(agent_message.Message{ .row = 1, .rows = 1, .later = 3 }, first.message.?);
    try testing.expectEqualStrings("first", first.text);

    const long = try above(model, 15, &text);
    try testing.expectEqual(agent_message.Message{ .row = 10, .rows = 2, .later = 2 }, long.message.?);
    try testing.expectEqualStrings("longer ação\ngoes on", long.text);
    // Its own second row at the top: the start is out of sight.
    try testing.expect((try above(model, 11, &text)).message.?.row == 10);

    // Two in a row are two messages.
    const last = try above(model, 25, &text);
    try testing.expectEqual(agent_message.Message{ .row = 21, .rows = 1, .later = 0 }, last.message.?);
}

test "none: a message starting at the row, nothing above it, another conversation before the banner" {
    const model = try Model.create(testing.io, testing.allocator, .{ .cols = 24, .rows = 5 });
    defer model.destroy();
    var text: std.ArrayList(u8) = .empty;
    defer text.deinit(testing.allocator);
    conversation(model);
    try testing.expect((try above(model, 10, &text)).message == null);
    try testing.expect((try above(model, 1, &text)).message == null);
    try testing.expect((try above(model, 0, &text)).message == null);
    try testing.expect((try above(model, 9999, &text)).message == null);

    model.feed("Claude Code v2.1\r\n" ++ "hint\r\n" ** 8); // 30, 31 to 38
    try testing.expect((try above(model, 34, &text)).message == null);
}
