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
            guard let path = self?.webConversationLog(key), let watch = self?.webSubagents(path) else { return nil }
            return Self.webSource(path, watch: watch)
        }
        reading.agentSource = { [weak self] key, agent in
            guard let path = self?.webConversationLog(key), let watch = self?.webSubagents(path),
                  let log = watch.log(of: agent) else { return nil }
            return Self.webSource(log, watch: watch)
        }
        reading.left = { [weak self] key in self?.webTerminal(key)?.phoneLeft() }
        WebPublisher.shared.prompt = { [weak self] key, text in
            guard let terminal = self?.webTerminal(key) else { return false }
            terminal.phonePrompt(text)
            return true
        }
    }

    /// The log of the conversation of the Claude in the terminal with this key, if it has one.
    func webConversationLog(_ key: String) -> String? {
        guard let found = webTerminalsByKey()[key] else { return nil }
        return found.window.conversationFile(found.terminal)?.2
    }

    /// One watch per conversation, so its subagents' logs are read once.
    private func webSubagents(_ log: String) -> AgentSubagentWatch {
        if let watch = WebSubagentWatches.all[log] { return watch }
        if WebSubagentWatches.all.count >= 8 { WebSubagentWatches.all.removeAll() }
        let watch = AgentSubagentWatch(log: log)
        WebSubagentWatches.all[log] = watch
        return watch
    }

    /// A log as the page draws it (the reader keeps more than the Mac's tab), with the subagents.
    nonisolated static func webSource(_ path: String, watch: AgentSubagentWatch) -> WebReading.Source {
        let reader = AgentTranscriptReader(path: path, limits: .web)
        return WebReading.Source(path: path, subagents: { watch.list() }) {
            reader.readDetailed().compactMap { detail in
                if let use = detail.ended { watch.ended(use, at: detail.at) }
                return detail.json
            }
        }
    }
}

@MainActor
enum WebSubagentWatches {
    static var all: [String: AgentSubagentWatch] = [:]
}
