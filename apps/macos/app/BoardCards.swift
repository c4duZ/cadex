import Agents
import AppKit
import Orchestration
import Projects
import Sidebar
import StateGlyph
import Strings
import Terminal
import UILooks

/// What the board's cards say (docs/spec/orchestration.md, "O quadro"): gathered from what the app
/// already holds, the terminals' reports, the open requests, the last words of who finished and the
/// numbers read for the panes' headers. No file is read here.
extension WindowSession {
    /// Every task of the window's projects as a card, and every agent running in a project's own
    /// folder: the board only had tasks, and with the owner's Claudes in the projects' main it was
    /// always empty (the owner, 2026-11-20: "o board não funciona").
    func boardCards() -> [BoardCard] {
        let groups = BoardGroups.shared.all()
        let open = projects?.projects ?? []
        let terminals = Dictionary(open.flatMap(\.tabs.allTerminals).map { (AppDelegate.key($0), $0) }, uniquingKeysWith: { first, _ in first })
        // Of each terminal the oldest request: the next one comes when it is answered.
        let asks = Dictionary(AgentAttention.shared.cards.compactMap { card in card.key.map { ($0, card) } }, uniquingKeysWith: { first, _ in first })
        return treeModel().flatMap { node -> [BoardCard] in
            let face = open.first { $0.folder == node.id }.map(boardFace) ?? ProjectFace()
            return node.terminals.compactMap { row -> BoardCard? in
                guard let state = row.state else { return nil }
                let terminal = terminals[row.id], since = terminal?.agentStateSince ?? treeStates[row.id]?.since
                var card = BoardCard(id: Self.boardTerminal + row.id, state: state, name: row.title, age: since.map { Self.age(since: $0) } ?? row.age,
                                     since: since, unseen: terminal?.agentFinishedUnseen == true, face: face, project: node.name,
                                     agent: row.detail.components(separatedBy: " · ").first ?? "")
                fill(&card, from: terminal, ask: asks[row.id], shell: [row.note, row.detail].first { !$0.isEmpty } ?? "")
                return card
            } + node.tasks.map { task -> BoardCard in
                // The task's most urgent terminal speaks for it, as its click goes to it.
                let lead = Self.lead(task.terminals.compactMap { terminals[$0.id] }, asks: asks)
                let since = treeStates[task.id]?.since, group = groups[task.id]
                var card = BoardCard(id: task.id, state: task.state, name: task.name, age: task.age, since: since,
                                     unseen: task.state == .done && task.unread, face: face, project: node.name,
                                     agent: task.agent.components(separatedBy: " · ").first ?? "", group: group?.chip, filter: group?.filter)
                fill(&card, from: lead, ask: lead.flatMap { asks[AppDelegate.key($0)] }, shell: "")
                if card.text.isEmpty, card.ask == nil { card.text = task.comment }
                // The task's own diff, not the conversation's.
                (card.added, card.removed) = (task.added, task.removed)
                return card
            }
        }
    }

    private func boardFace(_ project: ProjectsController.Project) -> ProjectFace {
        WorkProject(id: project.folder, name: project.name, tint: Self.workTint(project.color), image: projects?.imageURL(project.image)?.path,
                    emoji: project.emoji).face
    }

    /// The agent's words, its request and its numbers. A request open makes it wait on you, whatever the
    /// report says yet: its hook is there.
    private func fill(_ card: inout BoardCard, from terminal: TerminalView?, ask: AgentRequest?, shell: String) {
        guard let terminal, let status = terminal.agentStatus else { return card.plain = shell }
        if let ask {
            (card.state, card.since, card.age) = (.needs, ask.at, Self.age(since: ask.at))
            card.ask = Self.boardAsk(ask)
        }
        switch card.state {
        case .needs: card.text = card.ask == nil ? Self.capital(Self.waiting(status) ?? "") : ""
        case .done: card.text = AgentLastWords.shared.said(by: terminal)
        case .review: card.text = status.state == .done ? AgentLastWords.shared.said(by: terminal) : status.message
        case .working, .failed: card.text = status.message
        case .idle: break
        }
        guard let usage = PaneDetails.shared.usage[ObjectIdentifier(terminal)] else { return }
        card.context = usage.context
        card.files = AgentTurns.count(session: usage.session, working: status.state == .working)
        (card.added, card.removed) = (usage.added, usage.removed)
        card.plain = usage.model ?? ""
    }

    /// Nil for one read from Claude's session file, with neither command nor hook: "permission prompt"
    /// is no tool.
    private static func boardAsk(_ request: AgentRequest) -> BoardAsk? {
        guard request.kind == .question || request.canAnswer || !request.detail.isEmpty else { return nil }
        let (lead, body) = askParts(request)
        return BoardAsk(id: request.id, kind: request.kind == .question ? .question : .permission, lead: capital(lead), body: body,
                        options: request.options, message: request.message, canAnswer: request.canAnswer)
    }

    private static func capital(_ words: String) -> String { words.prefix(1).uppercased() + words.dropFirst() }

    private static func lead(_ terminals: [TerminalView], asks: [String: AgentRequest]) -> TerminalView? {
        func rank(_ terminal: TerminalView) -> Int {
            if asks[AppDelegate.key(terminal)] != nil { return 0 }
            return switch terminal.agentStatus?.state { case .blocked: 1; case .working: 2; case .failed: 3; case .done: 4; case .idle: 5; default: 6 }
        }
        return terminals.min { rank($0) < rank($1) }
    }
}

/// The race, run or automation each worktree belongs to: its chip and its filter. Every record was
/// read at each redraw; now only when one may have changed: the database says so itself (its writes and
/// any other process'), and the automations' files by their own watch (2026-12-23).
@MainActor
final class BoardGroups {
    static let shared = BoardGroups()
    private var found: [String: (chip: String, filter: String)]?
    private weak var store: OrchestrationStore?
    private var stamp: [Int] = []

    func forget() { found = nil }

    func all() -> [String: (chip: String, filter: String)] {
        let controller = OrchestrationController.shared
        guard let store = controller.openStore() else { return [:] }
        let now = store.revision + [controller.isEnabled ? 1 : 0, controller.automationsEnabled ? 1 : 0, Strings.language == .pt ? 1 : 0]
        if let found, store === self.store, now == stamp, !store.revision.isEmpty { return found }
        let read = Self.read(controller)
        // Taken before the reading: what is written meanwhile makes the next one read again.
        (found, self.store, stamp) = (read, store, now)
        return read
    }

    private static func read(_ controller: OrchestrationController) -> [String: (chip: String, filter: String)] {
        var found: [String: (chip: String, filter: String)] = [:]
        if controller.isEnabled, let races = controller.races() {
            for race in (try? races.races()) ?? [] {
                for contender in (try? races.contenders(of: race.id)) ?? [] {
                    found[contender.worktree] = (T("Race: \(race.name) #\(contender.index)", "Corrida: \(race.name) #\(contender.index)"),
                                                 T("Race: \(race.name)", "Corrida: \(race.name)"))
                }
            }
        }
        if controller.isEnabled, let runs = controller.runs() {
            for run in ((try? runs.store.all(.runs)) as [Run]?) ?? [] {
                for dispatch in (try? runs.dispatches(of: run.id)) ?? [] {
                    found[dispatch.worktree] = (T("Run: \(run.name)", "Execução: \(run.name)"), T("Run: \(run.name)", "Execução: \(run.name)"))
                }
            }
        }
        if let book = controller.automations() {
            for job in (try? book.automations()) ?? [] {
                for run in (try? book.history(of: job.id)) ?? [] {
                    if let folder = run.folder { found[folder] = (T("Automation: \(job.name)", "Automação: \(job.name)"), T("Automations", "Automações")) }
                }
            }
        }
        return found
    }
}
