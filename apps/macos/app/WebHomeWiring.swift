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
                return WebTerminal(id: key, name: place.name, state: place.state?.rawValue,
                                   account: found.flatMap { $0.window.accountDir(of: $0.terminal) },
                                   claude: found.map { $0.window.claudeAccount(in: $0.terminal) != nil } ?? false)
            })
        }
        let waiting = WindowSession.queueRequests().map { request in
            WebWaiting(terminal: AgentAttention.shared.cards.first { $0.id == request.id }?.key, who: request.who,
                       project: request.project, ask: request.ask, since: request.since.timeIntervalSince1970)
        }
        return WebHome(projects: projects, waiting: waiting, accounts: webAccounts())
    }
}
