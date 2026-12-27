import AppKit
import CCadex

/// The agent in this pane changes conversation: the old one leaves the history and the memory (the
/// owner, 2026-12-27). Claude tells it by its hooks, and waits for them. A /clear and a compaction
/// (/compact or its own) draw a new banner, before or right after the SessionStart; a /resume inside Claude writes the other conversation only once
/// the hooks return, so the old one goes at its SessionEnd, never at the SessionStart, which a
/// `claude --resume` typed in the shell has too (measured with 2.1.358).
extension TerminalView {
    /// SessionEnd with reason "resume".
    public func leaveConversation() {
        erase(CADEX_CLEAR_SWITCHED)
        scrollbar.clearMarks()
        switchedConversation = true
    }

    /// SessionStart, after a /clear or a compaction (`redrawn`: a new banner) or anything else.
    public func conversationStarted(redrawn: Bool) {
        let switched = switchedConversation
        switchedConversation = false
        guard redrawn || switched else { return }
        if redrawn {
            erase(CADEX_CLEAR_ALL)
            scrollbar.clearMarks()
        }
        // What the new conversation pushes up while Claude draws it goes once more.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            MainActor.assumeIsolated { self?.erase(redrawn ? CADEX_CLEAR_ABOVE_BANNER : CADEX_CLEAR_LEADING_BLANK) }
        }
    }

    private func erase(_ what: Int32) {
        session?.clearHistory(what)
        needsDisplay = true
    }
}
