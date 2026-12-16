import Agents
import AppKit
import UILooks
import Customize
import Icons
import Settings
import Strings
import Themes

/// Hiding accounts, Customize › Accounts and opening an account's agent
/// (docs/spec/agents.md). Opening is the one thing Cadex starts, at the
/// owner's request (2026-10-21, ADR 0019): it types the agent's command in a
/// terminal, as ssh.connect types ssh; it never sends a prompt or reads an
/// answer.
extension WindowSession {
    /// Hide or show an account; a hidden one keeps its login of now, so it
    /// comes back when that login changes.
    func hideAccount(_ account: AgentAccount, _ hide: Bool) {
        let key = SettingsBridge.tilde(account.dir)
        Task { [weak self] in
            let login = hide ? await AgentUsageController.shared.fingerprint(account) : nil
            self?.settings.store.update { s in
                s.agents.hiddenAccounts.removeAll { $0 == key }
                s.agents.hiddenLogins[key] = login
                if hide { s.agents.hiddenAccounts.append(key) }
            }
        }
    }

    /// A click on an account: its agent already running in a Cadex terminal
    /// comes to the front, the terminal used last when there are several,
    /// in any window (the owner, 2026-10-21: a click should not open another
    /// one). Else it opens in the focused terminal when its shell is at the
    /// prompt, or in a new tab in that terminal's folder.
    /// agents.open-account (⌘K's Agent…) with no Claude in the focused terminal: the account becomes
    /// the next `claude`'s, as the title bar's click makes it, and `claude` is typed there, or in a new
    /// tab when a program runs in it: the same as typing it, with the kit, the memory and the flags of
    /// any session (the owner, 2026-12-15). A login to renew, or none, and Codex still open the
    /// account's agent.
    func startClaude(in account: AgentAccount) {
        switch AgentUsageController.shared.states[account.dir] {
        case .expired?, .noLogin?: return launchAgent(for: account)
        default: break
        }
        guard account.provider == .claude, let tabs else { return launchAgent(for: account) }
        let cwd = tabs.activeTerminal?.currentDirectory ?? folder.root
        makeNextAccount(account, cwd: cwd)
        refreshTitleAccount()
        showFocusedAccount()
        if let terminal = tabs.activeTerminal, !terminal.hasForegroundProcess {
            terminal.session?.write("claude\n")
            tabs.focus(terminal)
            return
        }
        tabs.newTab(cwd: cwd)
        tabs.activeTerminal?.typeWhenReady("claude\n")
    }

    func launchAgent(for account: AgentAccount) {
        if let session = lastUsedSession(of: account) { return openAgent(session) }
        guard let tabs else { return }
        let skip = settings.store.settings.agents.launchSkipPermissions
        let cwd = tabs.activeTerminal?.currentDirectory
        if let terminal = tabs.activeTerminal, !terminal.hasForegroundProcess {
            terminal.session?.write(AgentLaunch.command(for: account, skipPermissions: skip, cwd: cwd) + "\n")
            tabs.focus(terminal)
            return
        }
        tabs.newTab(cwd: cwd)
        tabs.activeTerminal?.typeWhenReady(AgentLaunch.command(for: account, skipPermissions: skip, cwd: cwd) + "\n")
    }

    /// The account's live session whose terminal was used last: this
    /// window's first, then the others'; nil when none runs in Cadex.
    private func lastUsedSession(of account: AgentAccount) -> AgentSession? {
        let sessions = AgentsController.shared.sessions.filter { $0.account.dir == account.dir }
        guard !sessions.isEmpty else { return nil }
        let windows = [self] + app.sessions.filter { $0 !== self }
        for window in windows {
            let order = window.tabs?.agentTerminals ?? []
            let found = sessions.compactMap { session in
                window.terminal(of: session).flatMap { found in order.firstIndex { $0 === found.terminal }.map { ($0, session) } }
            }
            if let best = found.min(by: { $0.0 < $1.0 }) { return best.1 }
        }
        return nil
    }

    /// Customize › Accounts: every account with a switch to show it, the
    /// state under its name, and how a click opens its agent.
    func accountsPage() -> CustomizePage {
        let hidden = AgentsController.shared.hidden
        let rows = AgentsController.shared.everyAccount().map { account -> CustomizeEntry in
            var row = CustomizeRow(id: account.dir, title: account.name, subtitle: Self.accountState(account), on: !hidden.contains(account.dir))
            row.logo = account.logo
            return .row(row)
        }
        let skip = settings.store.settings.agents.launchSkipPermissions
        let entries: [CustomizeEntry] = [.header(T("Accounts", "Contas"))] + rows + [
            .header(T("Opening an agent", "Abrir um agente")),
            .row(CustomizeRow(id: "launch.skipPermissions", icon: .lockKey, title: T("Without permission prompts", "Sem pedir permissões"),
                              subtitle: T("Every claude Cadex opens or you type in a tab runs with --dangerously-skip-permissions (codex: --dangerously-bypass-approvals-and-sandbox)",
                                          "Todo claude que o Cadex abre ou que você digita numa aba roda com --dangerously-skip-permissions (codex: --dangerously-bypass-approvals-and-sandbox)"),
                              on: skip)),
        ]
        return CustomizePage(id: "accounts", title: T("Accounts", "Contas"), icon: .sparkle,
                             note: T("Shown accounts appear in the usage item, its card and the New Task sheet. One with no login, or out for over a day, stays out until it is used again; a hidden one comes back when its login changes.",
                                     "As contas que aparecem estão no item de uso, no cartão dele e na folha Nova tarefa. Uma sem login, ou vencida há mais de um dia, fica de fora até ser usada de novo; uma escondida volta quando o login dela muda."),
                             entries: entries) { [weak self] entries in
            guard let self else { return }
            let rows = entries.compactMap(\.row)
            for account in AgentsController.shared.everyAccount() {
                guard let row = rows.first(where: { $0.id == account.dir }) else { continue }
                if row.on == AgentsController.shared.hidden.contains(account.dir) { self.hideAccount(account, !row.on) }
            }
            if let flag = rows.first(where: { $0.id == "launch.skipPermissions" }), flag.on != self.settings.store.settings.agents.launchSkipPermissions {
                self.settings.store.update { $0.agents.launchSkipPermissions = flag.on }
            }
        }
    }

    /// "Team · 55% of the session", "No login", "Login out for 3 days".
    static func accountState(_ account: AgentAccount) -> String {
        let usage = AgentUsageController.shared
        let plan = usage.plans[account.dir].map { $0.capitalized + " · " } ?? ""
        switch usage.states[account.dir] {
        case .ready(let numbers, _):
            return plan + (numbers.session.map { T("\(Int($0.percent.rounded()))% of the session", "\(Int($0.percent.rounded()))% da sessão") } ?? "")
        case .expired:
            let since = usage.expiredSince[account.dir].map { " " + AgentResetTime.relative($0) } ?? ""
            return T("Login out", "Login vencido") + since
        case .noLogin: return T("No login", "Sem login")
        case .noUsage: return plan + T("Usage shows once opened from Cadex", "O uso aparece ao abrir pelo Cadex")
        default: return plan.isEmpty ? T("Not read yet", "Ainda não lido") : String(plan.dropLast(3))
        }
    }
}
