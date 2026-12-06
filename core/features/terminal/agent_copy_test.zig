//! The copy of an agent's text: its wraps joined, the owner's line breaks kept (agent_copy.zig).
//! Rows taken from Claude Code 2.1.336 in a pty, 2026-12-03.

const std = @import("std");
const testing = std.testing;
const agent_copy = @import("agent_copy.zig");

fn expectCopy(text: []const u8, first_col: usize, cols: usize, expected: []const u8) !void {
    const out = try agent_copy.unwrap(testing.allocator, text, first_col, cols);
    defer testing.allocator.free(out);
    try testing.expectEqualStrings(expected, out);
}

test "an answer's paragraph wrapped by Claude copies as one line, without its ⏺ and indent" {
    try expectCopy(
        "⏺ 1. Lorem ipsum dolor sit amet, consectetur adipiscing\n" ++
            "     elit.\n" ++
            "  2. Sed do eiusmod tempor incididunt ut labore et dolore\n" ++
            "     magna aliqua.",
        0,
        60,
        "1. Lorem ipsum dolor sit amet, consectetur adipiscing elit.\n" ++
            "2. Sed do eiusmod tempor incididunt ut labore et dolore magna aliqua.",
    );
}

test "the owner's own line break stays: the next word fit on the row" {
    try expectCopy("⏺ Primeira linha curta.\n  Segunda linha.", 0, 60, "Primeira linha curta.\nSegunda linha.");
    try expectCopy("  linha um\n\n  linha dois", 0, 60, "linha um\n\nlinha dois");
}

test "a prompt typed in the box: its wraps join, the ❯ goes" {
    try expectCopy(
        "❯ este e um texto bem comprido para testar o clique no meio\n" ++
            "  da caixa de entrada do claude em tela cheia, com varias",
        0,
        60,
        "este e um texto bem comprido para testar o clique no meio da caixa de entrada do claude em tela cheia, com varias",
    );
}

test "a selection starting mid-row measures its first row from that column" {
    // "comprido para testar o clique no meio" starts at column 22 of a 60-column row.
    try expectCopy("comprido para testar o clique no meio\n  da caixa", 22, 60, "comprido para testar o clique no meio da caixa");
    // Without the column it would look short, and the break would stay.
    try expectCopy("comprido para testar o clique no meio\n  da caixa", 0, 60, "comprido para testar o clique no meio\n  da caixa");
}

test "a link cut mid-word joins without a space" {
    try expectCopy(
        "  veja https://example.com/um/caminho/muito/comprido/que/nao/cabe/na/linh\n" ++
            "  a/inteira",
        0,
        74,
        "veja https://example.com/um/caminho/muito/comprido/que/nao/cabe/na/linha/inteira",
    );
}

test "drawn rows and new items never join" {
    const rule = "─" ** 58;
    try expectCopy("  " ++ rule ++ "\n  texto", 0, 60, rule ++ "\ntexto");
    try expectCopy(
        "  - um item que enche a linha quase toda ate o fim da largura\n  - outro item",
        0,
        64,
        "- um item que enche a linha quase toda ate o fim da largura\n- outro item",
    );
}

test "code keeps its relative indent" {
    try expectCopy("  def f():\n      return 1", 0, 60, "def f():\n    return 1");
}
