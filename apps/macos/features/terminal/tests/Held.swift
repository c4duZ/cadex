import AppKit
import Checks
import Foundation
@testable import Terminal

/// The owner's message held at a Claude pane's top (TerminalMessageStrip), in a live terminal: a
/// conversation longer than the pane, scrolled, clicked.
@MainActor let heldChecks: [(name: String, body: Checks.Body)] = [
    ("scrolled up, the message of that part is held at the top, a click goes to it, nothing is held at the bottom (2026-12-26)", {
        var preferences = TerminalPreferences.current
        preferences.shell = "/bin/sh"
        let before = TerminalPreferences.current, look = TerminalAppearance.current
        TerminalPreferences.current = preferences
        defer { TerminalPreferences.current = before; TerminalAppearance.current = look }
        let file = NSTemporaryDirectory() + "cadex-held-\(UUID().uuidString)"
        defer { try? FileManager.default.removeItem(atPath: file) }
        func say(_ text: String) -> String { "\u{1b}[48;2;55;55;55m❯ \(text)\u{1b}[K\u{1b}[0m\r\n" }
        let rule = "\u{1b}[38;2;136;136;136m"
        let answer = String(repeating: "answer\r\n", count: 60)
        var text = "\u{1b}]7501;state=working:app=claude-code\u{7}\u{1b}[2J\u{1b}[H" + say("first") + answer + say("second") + answer
        text += rule + "@RULE@" + "\u{1b}[0m\r\n❯\u{a0}\r\n" + rule + "@RULE@" + "\u{1b}[0m\r\n  status\u{1b}[2A"
        let view = TerminalView(frame: CGRect(x: 0, y: 0, width: 800, height: 500), cwd: "/tmp")
        defer { view.closeSession() }
        let cols = Int(view.session?.currentFrame()?.pointee.cols ?? 80)
        try text.replacingOccurrences(of: "@RULE@", with: String(repeating: "─", count: cols)).write(toFile: file, atomically: true, encoding: .utf8)
        view.session?.write("cat \(file); sleep 30\n")
        try await waitFor { view.session.map { screen($0).contains("status") } == true && view.runsClaude }
        view.applyTestPalette()

        view.scrollForSnapshot(rows: 0)
        expect(view.messageStrip == nil, "nothing at the bottom")
        view.scrollForSnapshot(rows: -30)
        guard let strip = view.messageStrip as? TerminalMessageStrip, let held = view.heldMessage else { return expect(false, "nothing held") }
        expect(strip.message?.text == "second" && strip.message?.later == 0, "\(String(describing: strip.message))")
        let window = NSWindow(contentRect: view.frame, styleMask: [.titled], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.contentView?.addSubview(view)
        let middle = strip.convert(NSPoint(x: strip.bounds.midX, y: strip.bounds.midY), to: nil)
        expect(window.contentView?.hitTest(middle) === strip, "the strip takes the click")
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            guard let event = NSEvent.mouseEvent(with: type, location: middle, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber,
                                                 context: nil, eventNumber: 0, clickCount: 1, pressure: 1) else { return expect(false, "no event") }
            type == .leftMouseDown ? strip.mouseDown(with: event) : strip.mouseUp(with: event)
        }
        view.scrollForSnapshot(rows: 0)
        expect(view.session?.currentFrame()?.pointee.scroll_offset ?? 0 < UInt32(held.top), "the view went up")
        expect(view.heldMessage?.message.text != "second", "its message is on the first line, no longer held: \(String(describing: view.heldMessage))")
        view.scrollForSnapshot(rows: -10)
        expect(view.heldMessage?.message.text == "first", "above it, the one before: \(String(describing: view.heldMessage))")
    }),
]

extension TerminalView {
    fileprivate func applyTestPalette() { renderer?.claudePalette = Claude.palette }
}
