//! What the terminal daemon holds (docs/adr/0022-terminal-daemon.md): each
//! session's pty, its kept output and modes, and each connection of the app
//! with what it still has to receive. The loop is `daemon.zig`.

const std = @import("std");
const c = std.c;
const wire = @import("daemon_wire.zig");
const Ring = @import("daemon_ring.zig").Ring;
const Modes = @import("daemon_modes.zig").Modes;
const pty = @import("pty.zig");

pub const Session = struct {
    /// The app's name for it (a pane's id); unique in the daemon.
    id: []u8,
    pid: c.pid_t,
    /// The pty's master; -1 once drained after the program ended.
    master: c_int,
    ring: Ring = .{},
    /// A clear_history that came in the middle of a sequence: its rows.
    clear_waits: ?u16 = null,
    modes: Modes = .{},
    exit_code: ?i32 = null,
    /// The app's connection that holds it (one: the newest attach wins).
    client: ?*Client = null,
    /// Others watching and typing (plan 39 A, `daemon_guests.zig`): they
    /// never take it from the app, and the app never takes it from them.
    guests: std.ArrayList(*Client) = .empty,
    /// The size last set on the pty by the daemon (the smallest screen).
    size: ?pty.Size = null,
    /// The app closed it: SIGKILL at this time if SIGHUP did not end it.
    kill_at: ?i64 = null,
    /// An attached app was told it ended: it goes when that app lets go.
    exit_told: bool = false,

    pub fn alive(self: *const Session) bool {
        return self.exit_code == null;
    }

    pub fn destroy(self: *Session, gpa: std.mem.Allocator) void {
        if (self.master >= 0) _ = c.close(self.master);
        self.ring.deinit(gpa);
        self.guests.deinit(gpa);
        gpa.free(self.id);
        gpa.destroy(self);
    }

    /// The replay erases its history here (CSI 3 J), and the screen's first `rows`; the rest of the
    /// screen stays, since the program does not always draw it again. In the middle of an escape
    /// sequence or a character it waits for the output that ends it (`keepOutput`).
    pub fn clearHistory(self: *Session, gpa: std.mem.Allocator, rows: u16) void {
        const kept = self.ring.contents();
        if (self.modes.state != .ground or (kept.len > 0 and kept[kept.len - 1] >= 0x80)) {
            self.clear_waits = rows;
            return;
        }
        self.clear_waits = null;
        var buf: [64]u8 = undefined;
        // The cursor and its colors are kept around it.
        if (rows > 0) self.ring.append(gpa, std.fmt.bufPrint(&buf, "\x1b7\x1b[m\x1b[{d};9999H\x1b[1J\x1b8", .{rows}) catch unreachable) catch {};
        self.ring.append(gpa, "\x1b[3J") catch {};
    }

    /// New output, kept for the replay.
    pub fn keepOutput(self: *Session, gpa: std.mem.Allocator, bytes: []const u8) void {
        self.ring.append(gpa, bytes) catch {};
        self.modes.feed(bytes);
        if (self.clear_waits) |rows| self.clearHistory(gpa, rows);
    }

    /// What an attach replays: the kept output, then the modes it misses.
    pub fn replay(self: *const Session, gpa: std.mem.Allocator, out: *std.ArrayList(u8)) !void {
        try out.appendSlice(gpa, self.ring.contents());
        var replayed: Modes = .{};
        replayed.feed(self.ring.contents());
        try self.modes.suffix(&replayed, out, gpa);
    }
};

/// Above this much unsent output the daemon stops reading the attached
/// session's pty, so a stuck app slows the program instead of growing
/// the daemon (the kernel's pty buffer then holds the program).
pub const backlog_limit = 8 * 1024 * 1024;

pub const Client = struct {
    fd: c_int,
    inbox: wire.Inbox = .{},
    outbox: std.ArrayList(u8) = .empty,
    sent: usize = 0,
    said_hello: bool = false,
    session: ?*Session = null,
    /// Joined its session as a guest instead of holding it.
    guest: bool = false,
    /// What it said it speaks (wire.revision); 1 sends no size and gets no
    /// guests frame.
    revision: u16 = 1,
    /// Its screen's size (a size frame, or the open's).
    size: ?pty.Size = null,
    /// Close once the outbox is out (a refused hello).
    closing: bool = false,

    pub fn destroy(self: *Client, gpa: std.mem.Allocator) void {
        _ = c.close(self.fd);
        self.inbox.deinit(gpa);
        self.outbox.deinit(gpa);
        gpa.destroy(self);
    }

    pub fn pending(self: *const Client) usize {
        return self.outbox.items.len - self.sent;
    }

    pub fn send(self: *Client, gpa: std.mem.Allocator, kind: wire.Kind, payload: []const u8) !void {
        try wire.frame(gpa, &self.outbox, kind, payload);
    }

    /// Output in frames of at most wire.chunk.
    pub fn sendOutput(self: *Client, gpa: std.mem.Allocator, bytes: []const u8) !void {
        var rest = bytes;
        while (rest.len > 0) {
            const n = @min(rest.len, wire.chunk);
            try self.send(gpa, .output, rest[0..n]);
            rest = rest[n..];
        }
    }

    pub fn refuse(self: *Client, gpa: std.mem.Allocator, reason: []const u8) !void {
        var p: wire.Payload = .{ .gpa = gpa };
        defer p.deinit();
        try p.string(reason);
        try self.send(gpa, .refused, p.bytes.items);
    }

    /// Writes what it can without blocking; false when the app went away.
    pub fn flush(self: *Client, gpa: std.mem.Allocator) bool {
        while (self.pending() > 0) {
            const rest = self.outbox.items[self.sent..];
            const n = c.write(self.fd, rest.ptr, rest.len);
            if (n < 0) switch (c.errno(n)) {
                .INTR => continue,
                .AGAIN => break,
                else => return false,
            };
            self.sent += @intCast(n);
        }
        if (self.pending() == 0) {
            self.outbox.clearRetainingCapacity();
            self.sent = 0;
        } else if (self.sent > wire.chunk * 4) {
            const left = self.pending();
            std.mem.copyForwards(u8, self.outbox.items[0..left], self.outbox.items[self.sent..]);
            self.outbox.shrinkRetainingCapacity(left);
            self.sent = 0;
        }
        _ = gpa;
        return true;
    }
};

/// "ready" for `session`: its pid, whether it runs, the exit code.
pub fn readyPayload(gpa: std.mem.Allocator, session: *const Session) !wire.Payload {
    var p: wire.Payload = .{ .gpa = gpa };
    errdefer p.deinit();
    try p.int(i32, session.pid);
    try p.int(u8, @intFromBool(session.alive()));
    try p.int(i32, session.exit_code orelse 0);
    return p;
}

/// "sessions": the count, then id, pid, running, exit code and attached;
/// for revision 2, also how many guests.
pub fn sessionsPayload(gpa: std.mem.Allocator, sessions: []const *Session, revision: u16) !wire.Payload {
    var p: wire.Payload = .{ .gpa = gpa };
    errdefer p.deinit();
    try p.int(u32, @intCast(sessions.len));
    for (sessions) |s| {
        try p.string(s.id);
        try p.int(i32, s.pid);
        try p.int(u8, @intFromBool(s.alive()));
        try p.int(i32, s.exit_code orelse 0);
        try p.int(u8, @intFromBool(s.client != null));
        if (revision >= 2) try p.int(u8, @intCast(@min(s.guests.items.len, 255)));
    }
    return p;
}

/// Each running session's replay into `<scrollback_dir>/<id>.raw` (0600).
pub fn saveAll(gpa: std.mem.Allocator, sessions: []const *Session, dir: []const u8) void {
    for (sessions) |s| {
        if (!s.alive()) continue;
        var out: std.ArrayList(u8) = .empty;
        defer out.deinit(gpa);
        s.replay(gpa, &out) catch continue;
        var path: [1024]u8 = undefined;
        const p = savedPath(&path, dir, s.id) orelse continue;
        const fd = c.open(p, .{ .ACCMODE = .WRONLY, .CREAT = true, .TRUNC = true }, @as(c.mode_t, 0o600));
        if (fd < 0) continue;
        defer _ = c.close(fd);
        wire.writeAll(fd, out.items) catch {};
    }
}

/// `<dir>/<id>.raw`, NUL-terminated; an id byte that is not a letter, a
/// digit, "-" or "_" becomes "_" (the id is the app's, but it names a file).
pub fn savedPath(out: []u8, dir: []const u8, id: []const u8) ?[*:0]const u8 {
    if (dir.len + id.len + 6 > out.len) return null;
    @memcpy(out[0..dir.len], dir);
    out[dir.len] = '/';
    for (id, 0..) |ch, i| out[dir.len + 1 + i] = if (std.ascii.isAlphanumeric(ch) or ch == '-' or ch == '_') ch else '_';
    const end = dir.len + 1 + id.len;
    @memcpy(out[end .. end + 4], ".raw");
    out[end + 4] = 0;
    return out[0 .. end + 4 :0].ptr;
}
