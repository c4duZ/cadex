import AppKit
import Agents
import Sidebar
import Strings
import Terminal
import Web

/// The phone's Projetos screen (plan 41 B, docs/spec/web.md, Projetos): what
/// each window's sidebar lists (the projects in its order, one line per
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

    /// Every window's projects and drawer (plan 44 A: only the first window's went, and agents
    /// vanished from the phone), one project per folder; the terminals of no project last.
    func webHome() -> WebHome {
        guard !sessions.isEmpty else { return WebHome() }
        let terminals = webTerminalsByKey()
        let cards = AgentAttention.shared.cards
        let asks = Dictionary(cards.compactMap { card in card.key.map { ($0, card) } }, uniquingKeysWith: { first, _ in first })
        func line(_ key: String, _ name: String, _ state: String?) -> WebTerminal {
            webLine(key, name, state, found: terminals[key], ask: asks[key])
        }
        let looseID = sessions.flatMap { $0.projects?.projects ?? [] }.first { WindowSession.isLoose($0.folder) }?.folder ?? NSHomeDirectory()
        let noProject = T("No project", "Sem projeto")
        var projects: [WebProject] = []
        for window in sessions {
            let loose = window.looseTerminalRows().map { WorkPlace(id: WindowSession.terminalPlace + $0.id, name: $0.title, isMain: true, state: $0.state) }
            projects += window.sidebarModel().map { project in
                let isLoose = WindowSession.isLoose(project.id)
                let places = project.places.isEmpty && isLoose ? loose : project.places
                return WebProject(id: isLoose ? looseID : project.id, name: project.name, terminals: places.map { place in
                    line(String(place.id.dropFirst(WindowSession.terminalPlace.count)), place.name, place.state?.rawValue)
                }, tint: project.tint.map(Self.hexColor), emoji: project.emoji == "~" ? nil : project.emoji,
                                  picture: project.image.flatMap(WebPicture.thumbnail))
            }
            // The drawer's quick terminals are no project's (plan 30 C).
            let drawer = window.drawer?.tabs.allTerminals ?? []
            if !drawer.isEmpty {
                projects.append(WebProject(id: looseID, name: noProject, terminals: drawer.map { terminal in
                    let row = WindowSession.treeRow(terminal)
                    return line(Self.key(terminal), row.title, row.state?.rawValue)
                }))
            }
        }
        let waiting = WindowSession.queueRequests().map { request in
            let card = cards.first { $0.id == request.id }
            return WebWaiting(id: request.id, terminal: card?.key, who: request.who, project: request.project, ask: request.ask,
                              since: request.since.timeIntervalSince1970, kind: card?.kind == .question ? "question" : "permission",
                              title: card?.title ?? "", detail: card?.detail ?? "", canAnswer: card?.canAnswer ?? false,
                              options: card?.options ?? [])
        }
        return WebHome(projects: WebHome.merged(projects, last: looseID), waiting: waiting, accounts: webAccounts()).addingBlocked()
    }

    /// One terminal's line: what its agent does or asks, what it said last, or the shell's command
    /// and since when it runs.
    private func webLine(_ key: String, _ name: String, _ state: String?, found: (window: WindowSession, terminal: TerminalView)?,
                         ask card: AgentRequest?) -> WebTerminal {
        let terminal = found?.terminal
        let agent = terminal?.agentStatus
        let command = agent == nil ? terminal?.command.running : nil
        let since = command == nil ? terminal?.agentStateSince : terminal?.command.startedAt
        // The account chip on the phone (WebAccountWiring.swift): the terminal's Claude's, else
        // the next `claude`'s there, as the title bar says it for the focused terminal.
        return WebTerminal(id: key, name: name, state: state, since: since?.timeIntervalSince1970,
                           account: found.flatMap { $0.window.accountDir(of: $0.terminal) },
                           claude: found.map { $0.window.claudeAccount(in: $0.terminal) != nil } ?? false,
                           doing: agent?.message ?? "", unseen: terminal?.agentEndedUnseen ?? false,
                           ask: agent?.state == .blocked ? WindowSession.says(terminal, ask: card) : "",
                           last: terminal.map { AgentLastWords.shared.said(by: $0) } ?? "",
                           command: command.map(TerminalCommand.shortName) ?? "", kept: terminal?.keptID)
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
