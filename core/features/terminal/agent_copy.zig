//! The text copied from an agent's pane (Claude Code, Codex) as the agent meant it, not as the
//! screen shows it. In its classic renderer Claude Code wraps every paragraph itself, with a real
//! line break and an indent on each row, so the terminal cannot tell its wraps from the owner's
//! Enter: a copied paragraph came out in as many lines as it took on screen (the owner,
//! 2026-12-03: "se não existe uma quebra de linha, ela tem que ser copiada como uma linha só").
//!
//! The agent wraps greedily: a row ends where the next word does not fit. So a break after a row
//! whose next word would have fit was written on purpose and stays; one where it would not is a
//! wrap and becomes a space. Measured in a pty on 2026-12-03 (Claude Code 2.1.336, 60 to 120
//! columns): its wrap width is between the pane's width minus 2 and the pane's width, hence
//! `slack`. The "⏺ " of an answer and the "❯ " of a prompt go, and the indent common to the rows.

const std = @import("std");

/// Columns under the pane's width where the agent may already have wrapped (see above).
const slack = 4;

/// The agent's `text` (rows joined by "\n", as the selection gives it) with its wraps undone.
/// `first_col`: the column the selection starts at; `cols`: the pane's width. Caller frees.
pub fn unwrap(gpa: std.mem.Allocator, text: []const u8, first_col: usize, cols: usize) ![:0]u8 {
    var rows: std.ArrayList([]const u8) = .empty;
    defer rows.deinit(gpa);
    var it = std.mem.splitScalar(u8, text, '\n');
    while (it.next()) |row| try rows.append(gpa, row);

    var lines: std.ArrayList(std.ArrayList(u8)) = .empty;
    defer {
        for (lines.items) |*line| line.deinit(gpa);
        lines.deinit(gpa);
    }
    const limit = cols -| slack;
    for (rows.items, 0..) |row, i| {
        if (i > 0 and isWrap(rows.items[i - 1], if (i == 1) first_col else 0, row, limit)) {
            const last = &lines.items[lines.items.len - 1];
            const rest = std.mem.trimStart(u8, row, " ");
            if (!glued(rows.items[i - 1])) try last.append(gpa, ' ');
            try last.appendSlice(gpa, rest);
            continue;
        }
        var line: std.ArrayList(u8) = .empty;
        const marker = if (i == 0 and first_col > 0) 0 else markerLen(row);
        if (marker > 0) try line.appendSlice(gpa, "  ");
        try line.appendSlice(gpa, row[marker..]);
        try lines.append(gpa, line);
    }
    return join(gpa, lines.items, if (first_col > 0) 1 else 0);
}

/// Whether the break between `prev` (starting at column `prev_col`) and `next` is the agent's.
fn isWrap(prev: []const u8, prev_col: usize, next: []const u8, limit: usize) bool {
    const prev_text = std.mem.trimEnd(u8, prev, " ");
    const next_text = std.mem.trimStart(u8, next, " ");
    if (std.mem.trimStart(u8, prev_text, " ").len == 0 or next_text.len == 0) return false;
    if (isDrawing(prev_text) or isDrawing(next_text) or startsItem(next_text)) return false;
    const word_end = std.mem.indexOfScalar(u8, next_text, ' ') orelse next_text.len;
    return prev_col + width(prev_text) + 1 + width(next_text[0..word_end]) > limit;
}

/// A row ending in a link or path cut mid-word: the agent breaks a word only when it is longer
/// than the row, and a link is the usual one, so its rest joins without a space.
fn glued(prev: []const u8) bool {
    const text = std.mem.trimEnd(u8, prev, " ");
    const start = if (std.mem.lastIndexOfScalar(u8, text, ' ')) |i| i + 1 else 0;
    const word = text[start..];
    return std.mem.indexOf(u8, word, "://") != null or (start == 0 and std.mem.indexOfScalar(u8, word, '/') != null);
}

/// Rules, boxes and tables: their rows are drawn, never wrapped.
fn isDrawing(text: []const u8) bool {
    const trimmed = std.mem.trimStart(u8, text, " ");
    for ([_][]const u8{ "─", "│", "├", "└", "┌", "┐", "┘", "┤", "╭", "╰", "┃", "━", "═", "║" }) |c| {
        if (std.mem.startsWith(u8, trimmed, c)) return true;
    }
    return false;
}

/// A row that begins a new item (a list, a tool's result, a new message) is never a wrap.
fn startsItem(text: []const u8) bool {
    for ([_][]const u8{ "- ", "* ", "• ", "⏺", "❯", "⎿", "✻", "> " }) |m| {
        if (std.mem.startsWith(u8, text, m)) return true;
    }
    var digits: usize = 0;
    while (digits < text.len and std.ascii.isDigit(text[digits])) digits += 1;
    return digits > 0 and digits + 1 < text.len and text[digits] == '.' and text[digits + 1] == ' ';
}

/// The bytes of the agent's "⏺ " or "❯ " at the row's start, 0 without one: the caller puts two
/// spaces in its place, so the indent stays even with the rows under it.
fn markerLen(row: []const u8) usize {
    for ([_][]const u8{ "⏺ ", "❯ " }) |m| {
        if (std.mem.startsWith(u8, row, m)) return m.len;
    }
    return 0;
}

/// The lines joined by "\n", without the indent every one of them has (the first is left out of
/// the count when the selection cut it: it starts mid-row, with no indent of its own).
fn join(gpa: std.mem.Allocator, lines: []const std.ArrayList(u8), skip: usize) ![:0]u8 {
    var indent: usize = std.math.maxInt(usize);
    for (lines[@min(skip, lines.len)..]) |line| {
        const text = line.items;
        const lead = text.len - std.mem.trimStart(u8, text, " ").len;
        if (lead < text.len) indent = @min(indent, lead);
    }
    if (indent == std.math.maxInt(usize)) indent = 0;
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(gpa);
    for (lines, 0..) |line, i| {
        if (i > 0) try out.append(gpa, '\n');
        const text = line.items;
        const lead = text.len - std.mem.trimStart(u8, text, " ").len;
        try out.appendSlice(gpa, if (i < skip) text else text[@min(indent, lead)..]);
    }
    return out.toOwnedSliceSentinel(gpa, 0);
}

/// Columns a piece of text takes: one per character, two for the wide ones (CJK, emoji).
fn width(text: []const u8) usize {
    var total: usize = 0;
    var view = std.unicode.Utf8View.init(text) catch return text.len;
    var it = view.iterator();
    while (it.nextCodepoint()) |c| total += if (isWide(c)) 2 else 1;
    return total;
}

fn isWide(c: u21) bool {
    return (c >= 0x1100 and c <= 0x115F) or (c >= 0x2E80 and c <= 0xA4CF) or (c >= 0xAC00 and c <= 0xD7A3) or
        (c >= 0xF900 and c <= 0xFAFF) or (c >= 0xFF00 and c <= 0xFF60) or (c >= 0x1F300 and c <= 0x1FAFF);
}
