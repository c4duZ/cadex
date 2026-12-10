import AppKit
import Agents
import Terminal
import Web

/// Switching a terminal's account from the phone (the owner, 2026-12-10: "what I missed on the phone
/// is the switch-account button; it's very important"; docs/spec/web.md, Um terminal). The same as
/// a click on an account in the top bar's card (chooseFromCard, AccountSwitchWiring.swift), but
/// aimed at the terminal the phone looks at, by its key, never the Mac's focused one, and without
/// bringing it forward: with a Claude in it, the Claude ends and the same conversation goes on in
/// the other account in the same pane; with none, the account is the next `claude`'s.
extension AppDelegate {
    func startWebAccount() {
        WebPublisher.shared.switchAccount = { [weak self] key, id, newTerminal, briefing in
            self?.webSwitchAccount(key, to: id, newTerminal: newTerminal, carry: briefing ? .briefing : .conversation)
                ?? ["ok": false, "error": "O Cadex está fechando"]
        }
        // Which terminal runs a Claude, and in which account, comes from the agents' sessions, read
        // only while something watches them (the status bar's usage item): with it hidden nothing
        // reads them, the phone would see no Claude anywhere and switching would only set the next
        // `claude`'s account (read in the code, 2026-12-10). Watched while a phone is connected.
        WebPublisher.shared.onPhones = { on in
            if on, WebAccountWatch.token == nil {
                WebAccountWatch.token = AgentsController.shared.watch {}
            } else if !on, let token = WebAccountWatch.token {
                AgentsController.shared.stop(token)
                WebAccountWatch.token = nil
            }
        }
    }

    /// The Claude accounts the card lists, with the usage the title bar shows (the small file the
    /// status line wrote: a few reads a second only while a phone is connected).
    func webAccounts() -> [WebAccount] {
        AgentUsageController.shared.visibleAccounts().filter { $0.provider == .claude }.map { account in
            let usage = AgentUsage.current(of: account)
            func window(_ part: AgentUsage.Window?) -> WebAccount.Window? {
                part.map { WebAccount.Window(used: Int($0.percent.rounded()), resets: $0.resets) }
            }
            return WebAccount(id: account.dir, name: account.name, used: AgentSwitch.used(usage),
                              session: window(usage?.session), week: window(usage?.week))
        }
    }

    /// Each terminal by its key with its window, for the home's account per terminal.
    func webTerminalsByKey() -> [String: (window: WindowSession, terminal: TerminalView)] {
        var out: [String: (window: WindowSession, terminal: TerminalView)] = [:]
        for window in sessions {
            for terminal in (window.projects?.projects ?? []).flatMap(\.tabs.allTerminals) { out[Self.key(terminal)] = (window, terminal) }
        }
        return out
    }

    func webSwitchAccount(_ key: String, to id: String, newTerminal: Bool = false, carry: AgentSwitch.Carry = .conversation) -> [String: Any] {
        guard let (window, terminal) = webTerminalsByKey()[key] else { return ["ok": false, "error": "Esse terminal não está mais aberto no Mac"] }
        guard let account = AgentsController.shared.everyAccount().first(where: { $0.dir == id && $0.provider == .claude }) else {
            return ["ok": false, "error": "Essa conta não está no Mac"]
        }
        // An account to log in again opens its agent on the Mac (/login), which the phone cannot
        // finish: say so instead of opening a tab nobody sees.
        switch AgentUsageController.shared.states[account.dir] {
        case .expired?, .noLogin?: return ["ok": false, "error": "\(account.name) precisa entrar de novo: abra pelo Mac"]
        default: break
        }
        if newTerminal { return webContinueInNewTerminal(terminal, of: window, in: account, carry: carry) }
        let how = carry == .briefing ? " com o briefing" : ""
        if let current = window.claudeAccount(in: terminal) {
            if current.dir == account.dir, carry == .conversation { return ["ok": true, "text": "Já está em \(account.name)"] }
            window.switchAccount(terminal, to: account, carry: carry, focus: false)
            return ["ok": true, "text": "Continuando em \(account.name)\(how)", "account": account.dir]
        }
        window.makeNextAccount(account, cwd: terminal.currentDirectory ?? window.folder.root)
        sessions.forEach { $0.refreshTitleAccount(); $0.showFocusedAccount() }
        return ["ok": true, "text": "O próximo claude vai em \(account.name)", "account": account.dir]
    }

    /// "Terminal novo" (the owner, 2026-12-10: "the continue-in-another-account button is important
    /// too"): the Claude's conversation goes on in `account` in a new tab of the terminal's project
    /// (the same command switching would type: the conversation forked there, else the memory's
    /// "Continue in…"), and this terminal goes on as it is. The phone enters the new one, as after
    /// + Claude; on the Mac it opens in the project's tabs without taking the focus.
    private func webContinueInNewTerminal(_ terminal: TerminalView, of window: WindowSession, in account: AgentAccount,
                                          carry: AgentSwitch.Carry) -> [String: Any] {
        guard window.claudeAccount(in: terminal) != nil else { return ["ok": false, "error": "Não há Claude neste terminal para continuar"] }
        guard let project = window.projects?.projects.first(where: { $0.tabs.allTerminals.contains { $0 === terminal } }) else {
            return ["ok": false, "error": "Esse terminal não está mais aberto no Mac"]
        }
        let command = window.goOnCommand(terminal, in: account, carry: carry)
        project.tabs.newTab(cwd: terminal.currentDirectory ?? project.folder)
        guard let opened = project.tabs.activeTerminal, opened !== terminal else { return ["ok": false, "error": "O terminal novo não abriu"] }
        opened.typeWhenReady(command + "\n")
        let how = carry == .briefing ? " com o briefing" : ""
        return ["ok": true, "text": "Continuando em \(account.name)\(how) num terminal novo", "opened": Self.key(opened)]
    }
}

/// The agents' sessions watched for the connected phones (startWebAccount).
@MainActor
enum WebAccountWatch {
    static var token: UUID?
}
