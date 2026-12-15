import Agents
import AppKit
import Terminal
import Web

/// The phone's Leitura (plan 43 E, docs/adr/0049-cadex-web-inbox.md): the log of the Claude in a
/// terminal (the same file the account switch carries, `conversationFile`), read by the agents'
/// reader in pieces, and the Leitura's messages typed into the tab as the owner's words (ADR 0036).
extension AppDelegate {
    func startWebReading() {
        let reading = WebReading.shared
        reading.path = { [weak self] key in self?.webConversationLog(key) }
        reading.source = { [weak self] key in
            guard let path = self?.webConversationLog(key) else { return nil }
            let reader = AgentTranscriptReader(path: path)
            return WebReading.Source(path: path) { reader.readNew().map(Self.webEntry) }
        }
        WebPublisher.shared.prompt = { [weak self] key, text in
            guard let terminal = self?.webTerminal(key) else { return false }
            terminal.phonePrompt(text)
            return true
        }
    }

    /// The log of the conversation of the Claude in the terminal with this key, if it has one.
    func webConversationLog(_ key: String) -> String? {
        guard let found = locate({ Self.key($0) == key }) else { return nil }
        return found.window.conversationFile(found.terminal)?.2
    }

    /// An entry of the log as the page draws it. Long diffs and results are cut: the page shows the
    /// start, the Mac has the rest.
    nonisolated static func webEntry(_ entry: AgentTranscriptEntry) -> [String: Any] {
        switch entry {
        case .prompt(let text): return ["k": "me", "text": text]
        case .reply(let text): return ["k": "say", "text": text]
        case .tool(let name, let subject, let diff, let note):
            let lines = diff.prefix(60).map { [$0.added ? 1 : 0, $0.text] as [Any] }
            return ["k": "tool", "name": name, "subject": subject, "note": note, "diff": lines,
                    "added": diff.filter(\.added).count, "removed": diff.filter { !$0.added }.count]
        case .result(let lines, let more, let failed):
            return ["k": "result", "lines": Array(lines.prefix(20)), "more": more + max(0, lines.count - 20), "failed": failed]
        }
    }
}
