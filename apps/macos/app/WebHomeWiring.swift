import AppKit
import Agents
import Sidebar
import Strings
import Web

/// The phone's Projetos screen (plan 41 B, docs/spec/web.md, Projetos): what
/// the main window's sidebar lists (the projects in its order, one line per
/// terminal open, its state) and the requests waiting on the owner, as the
/// queue shows them. The page's Novo terminal and Novo Claude run the same
/// commands as the project's menu (ADR 0005), by the same path as `cadex attach`.
extension AppDelegate {
    func startWebHome() {
        let publisher = WebPublisher.shared
        publisher.home = { [weak self] in self?.webHome() ?? WebHome() }
        publisher.run = { [weak self] command, project in
            self?.newRemoteTerminal(project, claude: command == "project.new-claude", needsKept: false)
                ?? ["ok": false, "error": "Cadex is closing"]
        }
        publisher.respond = { [weak self] action, id, option in self?.webRespond(action, id, option) ?? false }
        publisher.attach()
    }

    func webHome() -> WebHome {
        guard let window = sessions.first else { return WebHome() }
        let terminals = webTerminalsByKey()
        let loose = window.looseTerminalRows().map { WorkPlace(id: WindowSession.terminalPlace + $0.id, name: $0.title, isMain: true, state: $0.state) }
        let projects = window.sidebarModel().map { project in
            let places = project.places.isEmpty && WindowSession.isLoose(project.id) ? loose : project.places
            return WebProject(id: project.id, name: project.name, terminals: places.map { place in
                let key = String(place.id.dropFirst(WindowSession.terminalPlace.count))
                // The account chip on the phone (WebAccountWiring.swift): the terminal's Claude's, else
                // the next `claude`'s there, as the title bar says it for the focused terminal.
                let found = terminals[key]
                let agent = found?.terminal.agentStatus
                return WebTerminal(id: key, name: place.name, state: place.state?.rawValue,
                                   since: found?.terminal.agentStateSince?.timeIntervalSince1970,
                                   account: found.flatMap { $0.window.accountDir(of: $0.terminal) },
                                   claude: found.map { $0.window.claudeAccount(in: $0.terminal) != nil } ?? false,
                                   doing: agent?.message ?? "", unseen: found?.terminal.agentFinishedUnseen ?? false)
            }, tint: project.tint.map(Self.hexColor), emoji: project.emoji == "~" ? nil : project.emoji)
        }
        let cards = AgentAttention.shared.cards
        let waiting = WindowSession.queueRequests().map { request in
            let card = cards.first { $0.id == request.id }
            return WebWaiting(id: request.id, terminal: card?.key, who: request.who, project: request.project, ask: request.ask,
                              since: request.since.timeIntervalSince1970, kind: card?.kind == .question ? "question" : "permission",
                              title: card?.title ?? "", detail: card?.detail ?? "", canAnswer: card?.canAnswer ?? false,
                              options: card?.options ?? [])
        }
        return WebHome(projects: projects, waiting: waiting, accounts: webAccounts())
    }

    /// The phone's answer to a request (ADR 0049), as the bell's buttons and ⌘K answer it.
    func webRespond(_ action: String, _ id: String, _ option: Int?) -> Bool {
        let attention = AgentAttention.shared
        guard let card = attention.cards.first(where: { $0.id == id }) else { return false }
        switch action {
        case "approve" where card.canAnswer: attention.approve(id)
        case "deny" where card.canAnswer: attention.deny(id)
        case "answer":
            guard let option, card.kind == .question else { return false }
            attention.answerQuestion(id, asked: card.message, .option(option))
            // Typed only if the agent still asks it: then its card goes (answered).
            return !attention.cards.contains { $0.id == id && $0.message == card.message }
        default: return false
        }
        return true
    }

    /// [r, g, b] from 0 to 1 as "#RRGGBB".
    static func hexColor(_ rgb: [Double]) -> String {
        let bytes: [Int] = rgb.prefix(3).map { value in min(255, max(0, Int((value * 255).rounded()))) }
        return "#" + bytes.map { String(format: "%02X", $0) }.joined()
    }
}
