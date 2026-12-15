import AppKit
import Agents
import Orchestration
import SessionKit
import Terminal
import Web

/// New work from the phone (plan 43 G, docs/adr/0049-cadex-web-inbox.md): the sheet's words open an
/// agent in a new terminal of the project, as the home screen of the Mac does (ADR 0033: the owner
/// asked, so no orchestration switch; ADR 0036: the words are the prompt, read from a file by
/// `cadex`, never typed into a shell command).
extension AppDelegate {
    func startWebStart() {
        WebPublisher.shared.start = { [weak self] project, account, text in
            self?.webStart(project, account: account, text: text) ?? ["ok": false, "error": "Cadex is closing"]
        }
    }

    func webStart(_ project: String, account dir: String?, text: String) -> [String: Any] {
        guard let account = webStartAccount(dir, cwd: project) else { return ["ok": false, "error": "Nenhuma conta do Claude no Mac"] }
        let agent = AgentChoice(account: account.isDefault ? nil : account.dir, provider: account.provider == .codex ? "codex" : nil)
        let made = RaceLaunch.localCommand(kit: SessionKit.shared, agent: agent, cwd: project, prompt: text,
                                           skipPermissions: settings.store.settings.agents.launchSkipPermissions)
        // No `cadex` to read the prompt file: nothing opens, rather than words in a shell command.
        guard case .success(let launch) = made else { return ["ok": false, "error": "Este Cadex não tem o programa cadex para ler o pedido"] }
        let opened = newRemoteTerminal(project, claude: false, needsKept: false)
        guard opened["ok"] as? Bool == true, let key = opened["terminal"] as? String, let terminal = webTerminal(key) else { return opened }
        terminal.typeWhenReady(launch.command + "\n")
        return ["ok": true, "terminal": key]
    }

    /// The account picked on the phone, else the project's, else the active one (as the home screen).
    private func webStartAccount(_ dir: String?, cwd: String) -> AgentAccount? {
        let every = AgentsController.shared.everyAccount()
        if let dir, let found = every.first(where: { $0.dir == dir }) { return found }
        let agents = settings.store.settings.agents
        let projects = agents.projectAccounts.reduce(into: [String: String]()) { $0[SettingsBridge.expand($1.key)] = SettingsBridge.expand($1.value) }
        return AgentNewSession.account(cwd: cwd, accounts: every.filter { $0.provider == .claude },
                                       active: agents.activeAccount.isEmpty ? nil : SettingsBridge.expand(agents.activeAccount), projects: projects)
    }
}
