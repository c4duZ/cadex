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
        let projects = window.sidebarModel().map { project in
            WebProject(id: project.id, name: project.name, terminals: project.places.map { place in
                WebTerminal(id: String(place.id.dropFirst(WindowSession.terminalPlace.count)), name: place.name,
                            state: place.state?.rawValue)
            })
        }
        let waiting = WindowSession.queueRequests().map { request in
            WebWaiting(terminal: AgentAttention.shared.cards.first { $0.id == request.id }?.key, who: request.who,
                       project: request.project, ask: request.ask, since: request.since.timeIntervalSince1970)
        }
        return WebHome(projects: projects, waiting: waiting)
    }
}
