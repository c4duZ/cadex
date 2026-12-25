import AppKit
@testable import Agents
import Checks

// A conversation from lines given one at a time (AgentTranscriptLines, plan 45), with text around it.

private func part(_ object: [String: Any]) -> AgentTranscriptLines.Part {
    .line(try! JSONSerialization.data(withJSONObject: object, options: .sortedKeys))
}

@MainActor
private func text(_ lines: AgentTranscriptLines) -> String { (lines.view as? AgentTranscriptView)?.textView.string ?? "" }

@MainActor
let linesChecks: [(name: String, body: Checks.Body)] = [
    ("lines given one at a time grow between what stands before and after; no heading and no \"Reading…\"", {
        let lines = AgentTranscriptLines(colors: AgentColors())
        let words = { [AgentTranscriptLines.Part.reply($0)] }
        lines.frame(before: [.prompt("ASKED")], after: words("RESULT"))
        expect(text(lines) == "> ASKED\n● RESULT\n", text(lines))
        lines.append([part(["type": "assistant", "message": ["content": [["type": "text", "text": "First"]]]]), .step("Write: big.swift")])
        expect(await soon { text(lines).contains("Write") })
        lines.append([part(["type": "user", "message": ["content": [["type": "tool_result", "content": "done it"]]]]), .step("something else happened")])
        expect(await soon { text(lines).contains("something else") })
        let said = text(lines)
        let places = ["ASKED", "First", "Write(big.swift)", "done it", "something else happened", "RESULT"].map { (said as NSString).range(of: $0).location }
        expect(!places.contains(NSNotFound) && places == places.sorted(), "\(places) \(said)")
        lines.frame(before: [.prompt("ASKED")], after: words("RESULT AND REPORT"))
        expect(text(lines).hasSuffix("RESULT AND REPORT\n") && !text(lines).contains("RESULT\n") && text(lines).contains("First"), text(lines))
        lines.append([.step("too late")])
        lines.clear()
        try? await Task.sleep(nanoseconds: 200_000_000)
        expect(text(lines).isEmpty, text(lines))
    }),
    ("at the end, what comes after the conversation is followed to its last line; further up, the view stays", {
        let lines = AgentTranscriptLines(colors: AgentColors())
        lines.view.frame = NSRect(x: 0, y: 0, width: 500, height: 300)
        let window = NSWindow(contentRect: lines.view.frame, styleMask: [.borderless], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.contentView = lines.view
        let words = { [AgentTranscriptLines.Part.reply($0)] }, report = (1...12).map { "report line \($0)" }.joined(separator: "\n")
        lines.frame(before: [.prompt("ASKED")], after: words("RESULT"))
        lines.append((1...60).map { .step("step number \($0)") })
        expect(await soon { text(lines).contains("number 60") })
        lines.view.layoutSubtreeIfNeeded()
        guard let view = lines.view as? AgentTranscriptView, let clip = view.textView.enclosingScrollView?.contentView else { return expect(false) }
        let atEnd = { view.layoutSubtreeIfNeeded(); return clip.bounds.maxY >= view.textView.frame.height - 1 }
        expect(await soon(atEnd), "at the end to begin with")
        lines.frame(before: [.prompt("ASKED")], after: words("RESULT\n" + report))
        expect(await soon(atEnd), "the report out of sight: \(clip.bounds.maxY) of \(view.textView.frame.height)")
        clip.scroll(to: .zero)
        lines.frame(before: [.prompt("ASKED")], after: words("RESULT\n" + report + "\nmore"))
        try? await Task.sleep(nanoseconds: 200_000_000)
        expect(clip.bounds.minY == 0, "reading further up, it jumped")
    }),
]

@MainActor private func soon(_ condition: () -> Bool) async -> Bool {
    for _ in 0..<60 {
        if condition() { return true }
        try? await Task.sleep(nanoseconds: 50_000_000)
    }
    return condition()
}
