import AppKit
import Menus
import Strings
import UILooks

/// The accounts card (the cards' proposal the owner approved on 2026-11-18, "Agent usage"; the
/// new frame's Anatomy, "Usage: a chip, not a page"), over the status bar's usage item and the top
/// bar's account: "Accounts · 2 Claude", then each account with its plan, the session's percent and
/// when it resets, the bar (amber from 80%, as the chip) and "84% of the 5-hour window · 61% of the
/// week"; at the foot Open an agent on…, Add account and Accounts settings, each a command. Built
/// on StatusCard like every other card. The card of before (AgentUsageCard, one block per account
/// with two bars) stayed on the top bar after 2026-11-20 and the owner asked for this one.
@MainActor
public enum AgentAccountsCard {
    /// The amber from here, red from 90, as the title bar and the status bar (one threshold everywhere, 2026-12-15).
    static let warnAt = 70.0

    /// `chosen`: the account of the focused Claude, or of the next `claude` (marked "chosen"; nil:
    /// the active one, marked "active"); `launch`: a click on an account, which the app takes as
    /// choosing it (agents.switch-account); `run`: a foot action's command id.
    /// `inSession`: the chosen account is the focused Claude's ("in this terminal"), not the next
    /// `claude`'s ("next claude").
    public static func make(chosen: String? = nil, inSession: Bool = false, launch: @escaping (AgentAccount) -> Void, run: @escaping (String) -> Void,
                            close: @escaping () -> Void) -> NSView {
        StatusCard.build(blocks(AgentUsageController.shared.visibleAccounts(), chosen: chosen, inSession: inSession, launch: launch, run: run), close: close)
    }

    static func blocks(_ accounts: [AgentAccount], chosen: String? = nil, inSession: Bool = false, launch: @escaping (AgentAccount) -> Void,
                       run: @escaping (String) -> Void) -> [StatusCard.Block] {
        var blocks: [StatusCard.Block] = [.header(T("Accounts", "Contas"), detail: count(accounts))]
        if accounts.isEmpty { blocks.append(.note(T("No account in use on this Mac.", "Nenhuma conta em uso neste Mac."))) }
        for account in ordered(accounts, chosen: chosen) { blocks += self.account(account, chosen: chosen, inSession: inSession, launch: launch) }
        blocks.append(.actions([
            // Short, on one line: the proposal's three long ones wrapped to two (2026-11-20).
            StatusCard.Action(T("Open agent…", "Abrir agente…")) { run("agents.open-account") },
            StatusCard.Action(T("Add account", "Adicionar conta")) { run("agents.add-account") },
            StatusCard.Action(T("Settings", "Configurar")) { run("settings.open-agents") },
        ]))
        return blocks
    }

    /// The chosen account first, then the others from the most room to the least (the most used of
    /// the session and the week), the ones with nothing read last: opened to switch, the best one is
    /// right under the current (the owner, 2026-12-15).
    static func ordered(_ accounts: [AgentAccount], chosen: String?, usage: AgentUsageController = .shared) -> [AgentAccount] {
        func used(_ account: AgentAccount) -> Double {
            guard let numbers = usage.states[account.dir]?.usage else { return 1000 }
            return max(numbers.session?.percent ?? 0, numbers.week?.percent ?? 0)
        }
        let first = accounts.filter { $0.dir == chosen }
        let rest = accounts.enumerated().filter { $0.element.dir != chosen }
            .sorted { (used($0.element), $0.offset) < (used($1.element), $1.offset) }.map(\.element)
        return first + rest
    }

    /// Green, amber from 70 %, red from 90 %: the title bar's and the status bar's colors.
    static func color(_ percent: Double) -> NSColor {
        percent >= 90 ? DesignTokens.Color.stateFailed : percent >= warnAt ? DesignTokens.Color.stateNeeds : DesignTokens.Color.stateDone
    }

    /// "2 Claude · 1 Codex".
    static func count(_ accounts: [AgentAccount]) -> String? {
        let claude = accounts.filter { $0.provider == .claude }.count, codex = accounts.count - claude
        let parts = [claude > 0 ? "\(claude) Claude" : nil, codex > 0 ? "\(codex) Codex" : nil].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// One block per account: "bkdg  Max · active        84%", the session's bar, and one short
    /// line, "resets 8:00 PM · week 61%". Four lines at three insets read as clutter (the owner,
    /// 2026-11-20); an account with nothing read is its name and what to do.
    private static func account(_ account: AgentAccount, chosen: String?, inSession: Bool, launch: @escaping (AgentAccount) -> Void) -> [StatusCard.Block] {
        let usage = AgentUsageController.shared
        let name = (account.provider == .codex ? "Codex · " : "") + account.name
        // The account a click picked shows at once, as the ⌘K list's "chosen" (the owner, 2026-11-30).
        // What the mark means, said (the owner, 2026-12-15: "chosen" said little), as the phone's modal.
        let here = inSession ? T("in this terminal", "neste terminal") : T("next claude", "próximo claude")
        let mark = chosen.map { $0 == account.dir ? here : nil } ?? (usage.activeAccount == account.dir ? T("active", "ativa") : nil)
        let marks = [usage.plans[account.dir]?.capitalized, mark].compactMap { $0 }
        let detail = marks.isEmpty ? nil : marks.joined(separator: " · ")
        let row = { (value: String?, warn: Bool) in StatusCard.Row(name, detail: detail, value: value, warn: warn) { launch(account) } }
        let quiet = DesignTokens.Color.stateWorking
        switch usage.states[account.dir] ?? .loading {
        case .ready(let numbers, let at):
            let session = numbers.session?.percent ?? 0
            let warn = session >= warnAt
            // The same words as the bars (the owner, 2026-12-15): "5h 23:30 · wk 77% Wed 21:10"; the
            // session's number is the row's own on the right.
            // Two bars, the session's and under it a thinner one for the week, each in its color: the week
            // at 78% was gray text under a big blue bar for a 33% session (the owner, 2026-12-15).
            let caption = [numbers.session?.resets.map { T("5h ", "5h ") + AgentResetTime.short($0) },
                           numbers.week.map { week in T("wk ", "sem ") + "\(Int(week.percent.rounded()))%" + (week.resets.map { " " + AgentResetTime.short($0) } ?? "") }].compactMap { $0 }
            // A reading older than a day is less opaque, as the bars; its age is never said.
            let old = account.provider == .claude && Date().timeIntervalSince(at) > agentUsageOld
            return [.meter(row(numbers.session.map { "5h \(Int($0.percent.rounded()))%" } ?? "—", warn), bar: numbers.session.map { $0.percent / 100 },
                           color: color(session), caption: caption.isEmpty ? nil : caption.joined(separator: " · "),
                           second: numbers.week.map { ($0.percent / 100, color($0.percent)) }, dim: old)]
        case .noUsage:
            return [.meter(row(nil, false), bar: nil, color: quiet, caption: T("No usage yet: click to use it here", "Sem uso ainda: clique para usar aqui"))]
        case .expired:
            return [.meter(row(nil, true), bar: nil, color: quiet, caption: T("Login expired: click to renew", "Login vencido: clique para renovar"), captionWarn: true)]
        case .noLogin:
            return [.meter(row(nil, false), bar: nil, color: quiet, caption: T("No login", "Sem login"))]
        case .loading:
            return [.meter(row(nil, false), bar: nil, color: quiet, caption: T("Reading…", "Lendo…"))]
        }
    }
}
