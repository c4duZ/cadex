import AppKit

/// The check after a click on Claude's input moved its caret (TerminalCaret.swift). It used to look
/// once 0.12 s after the arrows and send the difference: with a long text Claude Code takes longer
/// than that to go through a hundred arrows, the look caught the caret halfway, the difference sent
/// more arrows the same way, and the caret ran to the text's start, then flickered back and forth
/// over the next rounds; a second click, a few arrows away, landed (the owner, 2026-12-03). Now the
/// correction waits for the caret to stand still, and is at most the row breaks it is there for.
extension TerminalView {
    /// Pace of the looks at the caret.
    private static let caretLookInterval: TimeInterval = 0.04
    /// Looks in a row with the caret in the same cell before it counts as arrived (0.16 s).
    private static let caretStillLooks = 4
    /// Looks before giving up on a caret that keeps moving (3 s).
    private static let caretMaxLooks = 75
    /// Corrections after the first arrows.
    private static let caretMaxRounds = 2

    /// Looks at the caret until it stands still, then corrects it to `target` if needed. A newer
    /// click or a key (`mouse.caretPlacement`) ends the watch.
    func watchClaudeCaret(_ target: InputField.Cell, placement: Int, last: InputField.Cell,
                          still: Int = 0, looks: Int = 0, round: Int = 0) {
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.caretLookInterval) { [weak self] in
            guard let self, placement == mouse.caretPlacement, looks < Self.caretMaxLooks,
                  let (screen, field, caret) = claudeCaret(), field.rows.contains(target.row) else { return }
            let stillNow = caret == last ? still + 1 : 0
            guard stillNow >= Self.caretStillLooks else {
                return watchClaudeCaret(target, placement: placement, last: caret,
                                        still: stillNow, looks: looks + 1, round: round)
            }
            let steps = screen.caretSteps(in: field, from: caret, to: target)
            guard steps != 0, round < Self.caretMaxRounds,
                  abs(steps) <= InputField.caretCorrectionLimit(field) else { return }
            sendCaretSteps(steps)
            watchClaudeCaret(target, placement: placement, last: caret, round: round + 1)
        }
    }
}

extension InputField {
    /// The most a correction may move the caret: the count misses by at most one per row break
    /// (Claude may or may not take one as a letter). More means the caret was read before it
    /// arrived, or the text changed: arrows then would throw it elsewhere, so none are sent.
    static func caretCorrectionLimit(_ field: InputField) -> Int { field.rows.count + 1 }
}
