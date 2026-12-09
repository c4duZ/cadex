//! Spawns real shells: these tests cover the pty, the reader thread and the
//! model working together.

const std = @import("std");
const clock = @import("../../shared/clock.zig");
const testing = std.testing;
const Session = @import("session.zig").Session;

/// Real shells send sequences libghostty-vt logs as "unimplemented" (/bin/sh asks
/// for mode 1034). Harmless, but the build runner reports any test stderr as
/// "failed command", so keep test output to errors.
fn quietLogs() void {
    testing.log_level = .err;
}

/// Polls the session text until it contains `needle` or ~5 s pass.
fn waitForText(session: *Session, needle: []const u8) !void {
    var attempts: u32 = 0;
    while (attempts < 250) : (attempts += 1) {
        const text = try session.copyText(testing.allocator);
        defer testing.allocator.free(text);
        if (std.mem.indexOf(u8, text, needle) != null) return;
        clock.sleepMs(20);
    }
    return error.TextNeverAppeared;
}

test "runs a command in a real shell and shows its output" {
    quietLogs();
    const session = try Session.open(testing.allocator, .{
        .size = .{ .cols = 80, .rows = 24 },
        .shell = "/bin/sh",
    });
    defer session.close();

    // Arithmetic, so the match comes from the shell's output and not from
    // the echo of what we typed.
    try session.write("echo cadex-$((40+2))\n");
    try waitForText(session, "cadex-42");
}

test "starts in the requested directory" {
    quietLogs();
    const session = try Session.open(testing.allocator, .{
        .size = .{ .cols = 80, .rows = 24 },
        .shell = "/bin/sh",
        .cwd = "/usr",
    });
    defer session.close();

    try session.write("pwd\n");
    try waitForText(session, "/usr\n");
}

test "reports a foreground program and the shell exit code" {
    quietLogs();
    const Exit = struct {
        var code: std.atomic.Value(i32) = .init(-1);
        fn onExit(_: ?*anyopaque, exit_code: i32) callconv(.c) void {
            code.store(exit_code, .release);
        }
    };
    Exit.code.store(-1, .release);

    const session = try Session.open(testing.allocator, .{
        .size = .{ .cols = 80, .rows = 24 },
        .shell = "/bin/sh",
        .callbacks = .{ .on_exit = &Exit.onExit },
    });
    defer session.close();

    try session.write("sleep 5\n");
    var attempts: u32 = 0;
    while (!session.hasForegroundProcess() and attempts < 250) : (attempts += 1) clock.sleepMs(20);
    try testing.expect(session.hasForegroundProcess());
    try testing.expect(session.foregroundGroup() > 0);
    // The shell's pid leads its own group, not the foreground one (sleep's).
    const shell = session.child.shellPid();
    try testing.expect(shell > 0 and shell != session.foregroundGroup());

    // Ctrl+C ends sleep; then the shell exits with code 7.
    try session.write("\x03");
    try session.write("exit 7\n");
    attempts = 0;
    while (Exit.code.load(.acquire) < 0 and attempts < 250) : (attempts += 1) clock.sleepMs(20);
    try testing.expectEqual(@as(i32, 7), Exit.code.load(.acquire));
}

test "closing a session with a running program does not hang" {
    quietLogs();
    const session = try Session.open(testing.allocator, .{
        .size = .{ .cols = 80, .rows = 24 },
        .shell = "/bin/sh",
    });
    try session.write("sleep 100\n");
    clock.sleepMs(100);
    session.close();
}

test "closing while a program floods the terminal does not hang" {
    testing.log_level = .err;
    const session = try Session.open(testing.allocator, .{
        .size = .{ .cols = 80, .rows = 24 },
        .shell = "/bin/sh",
    });
    try session.write("yes cadex\n");
    clock.sleepMs(300);

    // Before the fix close() waited forever for the shell to drain its
    // output. Closing the pty first lets it exit within the SIGHUP grace
    // (0.22 s measured); with the old order only the bounded kill wait
    // saved it (1.02 s), which this limit catches.
    const start = monotonicSeconds();
    session.close();
    try testing.expect(monotonicSeconds() - start < 0.6);
}

fn monotonicSeconds() f64 {
    return @as(f64, @floatFromInt(clock.monotonicMs())) / 1000;
}

test "a local server's address in the output is reported once" {
    quietLogs();
    const Seen = struct {
        var count: std.atomic.Value(u32) = .init(0);
        var last: [128]u8 = undefined;
        fn onUrl(_: ?*anyopaque, url: [*:0]const u8) callconv(.c) void {
            const s = std.mem.span(url);
            @memcpy(last[0..s.len], s);
            last[s.len] = 0;
            _ = count.fetchAdd(1, .release);
        }
    };
    const session = try Session.open(testing.allocator, .{
        .size = .{ .cols = 80, .rows = 24 },
        .shell = "/bin/sh",
        .callbacks = .{ .on_local_url = Seen.onUrl },
    });
    defer session.close();
    // Built by the shell, so the echo of the typed command does not match.
    try session.write("p=8000; echo \"Serving on http://0.0.0.0:$p/ now\"; echo \"again 0.0.0.0:$p/\"\n");
    var attempts: u32 = 0;
    while (Seen.count.load(.acquire) == 0 and attempts < 250) : (attempts += 1) clock.sleepMs(20);
    clock.sleepMs(200);
    try testing.expectEqual(@as(u32, 1), Seen.count.load(.acquire));
    try testing.expectEqualStrings("http://localhost:8000/", std.mem.sliceTo(&Seen.last, 0));
}

fn frameHas(session: *Session, needle: []const u8) !bool {
    const frame = try session.updateFrame();
    return std.mem.indexOf(u8, frame.text[0..frame.text_len], needle) != null;
}

test "a synchronized update (DEC 2026) holds the last frame until it ends, or for 200 ms" {
    quietLogs();
    const session = try Session.open(testing.allocator, .{ .size = .{ .cols = 80, .rows = 24 }, .shell = "/bin/sh" });
    defer session.close();
    try session.write("echo ready-$((1+1))\n");
    try waitForText(session, "ready-2");
    _ = try session.updateFrame();
    // Begins an update, draws half of it and waits: the frame stays.
    try session.write("printf '\\033[?2026hhalf-%s' $((2+3)); sleep 0.5; printf '\\033[?2026l'\n");
    try waitForText(session, "half-5");
    try testing.expect(!try frameHas(session, "half-5"));
    try testing.expect(@import("session_view.zig").holdRemainingMs(session) > 0);
    // Past the hold, the frame shows what there is even mid-update.
    clock.sleepMs(@import("session.zig").sync_hold_ms + 20);
    try testing.expect(try frameHas(session, "half-5"));
}

test "a program's desktop notification (OSC 777 and OSC 9) reaches the app" {
    quietLogs();
    const Got = struct {
        var count: std.atomic.Value(u32) = .init(0);
        var title: [64]u8 = undefined;
        var body: [64]u8 = undefined;
        fn on(_: ?*anyopaque, t: [*:0]const u8, b: [*:0]const u8) callconv(.c) void {
            const ts = std.mem.span(t);
            const bs = std.mem.span(b);
            @memcpy(title[0..ts.len], ts);
            title[ts.len] = 0;
            @memcpy(body[0..bs.len], bs);
            body[bs.len] = 0;
            _ = count.fetchAdd(1, .acq_rel);
        }
    };
    Got.count.store(0, .release);
    const session = try Session.open(testing.allocator, .{
        .size = .{ .cols = 80, .rows = 24 },
        .shell = "/bin/sh",
        .callbacks = .{ .on_notification = &Got.on },
    });
    defer session.close();
    try session.write("printf '\\033]777;notify;Build;done in %ss\\007' $((40+2))\n");
    var waited: u32 = 0;
    while (Got.count.load(.acquire) == 0 and waited < 5000) : (waited += 20) clock.sleepMs(20);
    try testing.expectEqualStrings("Build", std.mem.sliceTo(&Got.title, 0));
    try testing.expectEqualStrings("done in 42s", std.mem.sliceTo(&Got.body, 0));
    try session.write("printf '\\033]9;tests %s\\007' ok\n");
    waited = 0;
    while (Got.count.load(.acquire) < 2 and waited < 5000) : (waited += 20) clock.sleepMs(20);
    try testing.expectEqualStrings("tests ok", std.mem.sliceTo(&Got.body, 0));
}

test "the shell keeps none of the app's descriptors, only its pty" {
    quietLogs();
    // A pipe opened the plain way (no close-on-exec), as the app's sockets were: a dev server
    // started in the terminal held the app's socket and the Cadex Web's port (2026-12-09).
    var fds: [2]std.c.fd_t = undefined;
    try testing.expect(std.c.pipe(&fds) == 0);
    defer _ = std.c.close(fds[0]);
    defer _ = std.c.close(fds[1]);
    const session = try Session.open(testing.allocator, .{
        .size = .{ .cols = 80, .rows = 24 },
        .shell = "/bin/sh",
    });
    defer session.close();

    var line: [96]u8 = undefined;
    const command = try std.fmt.bufPrint(&line, "test -e /dev/fd/{d} && echo kept-$((1+1)) || echo gone-$((2+2))\n", .{fds[1]});
    try session.write(command);
    try waitForText(session, "gone-4");
}
