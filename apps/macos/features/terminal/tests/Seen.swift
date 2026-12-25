import AppKit
import Checks
@testable import Terminal

// "Seen" (plan 44 A, the owner, 2026-12-24): what ended leaves the phone's Terminou when the owner
// opens the terminal and leaves; a done while they are away is not seen, focused or not.

private final class KeyWindow: NSWindow {
    override var isKeyWindow: Bool { true }
}

/// The program in front of the terminal is the test's `sleep`.
@MainActor
private func holdsSleep(_ view: TerminalView) -> Bool {
    let group = view.foregroundGroup
    guard group > 0 else { return false }
    var name = [CChar](repeating: 0, count: 64)
    guard proc_name(group, &name, UInt32(name.count)) > 0 else { return false }
    return String(cString: name) == "sleep"
}

@MainActor
let seenChecks: [(name: String, body: Checks.Body)] = [
    ("done while away is unseen even with the terminal focused; leaving it or the phone leaving sees it", {
        let view = TerminalView(frame: CGRect(x: 0, y: 0, width: 400, height: 300))
        let window = KeyWindow(contentRect: CGRect(x: 0, y: 0, width: 400, height: 300), styleMask: [.borderless], backing: .buffered, defer: true)
        window.contentView = NSView(frame: CGRect(x: 0, y: 0, width: 400, height: 300))
        window.contentView?.addSubview(view)
        window.makeFirstResponder(view)
        // An agent is heard only while a program holds the terminal: a `sleep` stands for it.
        view.session?.write("sleep 30\n")
        // The `sleep` itself: a program the shell runs while it starts also holds the terminal, and it
        // left in the middle of the test (2 runs in 16, 2026-12-25).
        for _ in 0..<250 where !holdsSleep(view) { try await Task.sleep(for: .milliseconds(20)) }
        expect(holdsSleep(view))
        defer { view.session?.close() }
        let before = TerminalView.ownerAway
        defer { TerminalView.ownerAway = before }
        let front = TerminalView.appInFront
        defer { TerminalView.appInFront = front }
        TerminalView.appInFront = { true }
        @MainActor func turn(_ end: TerminalAgentStatus.State) {
            view.noteAgentRecord(TerminalAgentStatus(state: .working, kind: .none, app: "claude", message: "w"))
            view.noteAgentRecord(TerminalAgentStatus(state: end, kind: .none, app: "claude", message: "e"))
        }
        TerminalView.ownerAway = { false }
        turn(.idle)
        expect(!view.agentEndedUnseen, "looked at")
        TerminalView.ownerAway = { true }
        turn(.idle)
        expect(view.agentFinishedUnseen && view.agentEndedUnseen, "away: unseen though focused")
        window.makeFirstResponder(nil)
        expect(view.agentEndedUnseen, "a focus lost while away sees nothing")
        window.makeFirstResponder(view)
        turn(.idle)
        TerminalView.ownerAway = { false }
        window.makeFirstResponder(nil)
        expect(!view.agentEndedUnseen, "opened and left")
        turn(.idle)
        expect(view.agentEndedUnseen)
        view.phoneLeft()
        expect(!view.agentEndedUnseen, "the phone opened it and left")
        turn(.failed)
        expect(view.agentEndedUnseen && !view.agentFinishedUnseen, "a failure waits too, on the phone only")
        view.phoneLeft()
        expect(!view.agentEndedUnseen)
        // Cadex behind another app with the terminal focused in its key window: not looked at.
        TerminalView.ownerAway = { false }
        TerminalView.appInFront = { false }
        window.makeFirstResponder(view)
        turn(.idle)
        expect(view.agentEndedUnseen, "the owner in another app does not see it")
    }),
]
