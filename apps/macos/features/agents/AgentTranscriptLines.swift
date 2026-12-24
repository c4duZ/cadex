import AppKit

/// A conversation drawn from lines given one at a time, for one whose log is not a file here (a
/// robot's session on another machine, plan 45): the tab's own drawing, with what stands before and
/// after it. The lines are read off the main thread, in order.
@MainActor
public final class AgentTranscriptLines {
    /// A line of Claude Code's log, or a step in words when the line itself did not come.
    public enum Part: Sendable {
        case line(Data)
        case step(String)
    }

    public var view: NSView { transcript }
    public var colors: AgentColors { didSet { transcript.colors = colors } }
    private let transcript: AgentTranscriptView
    private let queue = DispatchQueue(label: "cadex.agents.lines", qos: .userInitiated)
    /// Cleared: what was being read is dropped.
    private var round = 0

    public init(colors: AgentColors) {
        self.colors = colors
        transcript = AgentTranscriptView(title: "", detail: "", colors: colors)
    }

    public func frame(before: NSAttributedString, after: NSAttributedString) { transcript.frame(before: before, after: after) }

    public func append(_ parts: [Part]) {
        let round = self.round
        queue.async { [weak self] in
            let entries = parts.flatMap(Self.entries)
            guard !entries.isEmpty else { return }
            DispatchQueue.main.async {
                MainActor.assumeIsolated { if let self, self.round == round { self.transcript.append(entries) } }
            }
        }
    }

    public func clear() {
        round += 1
        transcript.clear()
    }

    public func focus() { transcript.window?.makeFirstResponder(transcript.textView) }

    /// "Bash: make check" is the tool and what it ran on.
    nonisolated static func entries(_ part: Part) -> [AgentTranscriptEntry] {
        switch part {
        case .line(let data): return AgentTranscriptReader.details(data, limits: .web).compactMap(\.entry)
        case .step(let words):
            let sides = words.components(separatedBy: ": ")
            guard sides.count > 1, sides[0].allSatisfy({ $0.isLetter || $0 == "_" }) else { return [.reply(words)] }
            return [.tool(name: sides[0], subject: sides.dropFirst().joined(separator: ": "), diff: [])]
        }
    }
}
