import AppKit
import Menus
import Strings
import UILooks

/// The accounts card, over the status bar's account and the top bar's (docs/spec/agents.md): does the
/// week last, and which account has room (AgentForecast), then each account with its week and, under
/// it and thinner, its 5 hour session. A click on an account chooses it and the card stays, with the
/// new choice marked; a light button offers the one with room when the current one is short.
@MainActor
public enum AgentAccountsCard {
    /// The amber from here, red from 90, as the title bar (one threshold everywhere, 2026-12-15).
    static let warnAt = 70.0

    /// `chosen`: the account of the focused Claude, or of the next `claude` (nil: the active one);
    /// `launch`: a click on an account, which the app takes as choosing it (agents.switch-account);
    /// `run`: the foot action's command id. `inSession`: the chosen account is the focused Claude's
    /// ("in this terminal"), not the next agent's ("next agent").
    public static func make(chosen: String? = nil, inSession: Bool = false, launch: @escaping (AgentAccount) -> Void, run: @escaping (String) -> Void,
                            close: @escaping () -> Void) -> NSView {
        StatusCard.build(blocks(AgentUsageController.shared.visibleAccounts(), chosen: chosen, inSession: inSession, launch: launch, run: run), close: close)
    }

    static func blocks(_ accounts: [AgentAccount], chosen: String? = nil, inSession: Bool = false, launch: @escaping (AgentAccount) -> Void,
                       run: @escaping (String) -> Void) -> [StatusCard.Block] {
        let usage = AgentUsageController.shared
        var blocks: [StatusCard.Block] = [.header(T("Accounts", "Contas"))]
        var actions = [StatusCard.Action(T("Add account…", "Adicionar conta…")) { run("agents.add-account") }]
        let wanted = chosen ?? usage.activeAccount
        if let current = accounts.first(where: { $0.dir == wanted }) ?? accounts.first(where: \.isDefault) ?? accounts.first {
            let answer = AgentForecast.of(usage.states[current.dir]?.usage)
            let other = ordered(accounts, chosen: current.dir).dropFirst()
                .first { $0.provider == current.provider && AgentForecast.hasRoom(usage.states[$0.dir]?.usage) }
            let short = AgentForecast.isShort(answer)
            blocks.append(.say(AgentForecast.sentence(name(current), answer, other: short ? other.map(name) : nil), warn: short))
            if short, let other {
                actions.insert(StatusCard.Action(T("Use \(name(other))", "Usar a \(name(other))"), primary: true, stays: true) { launch(other) }, at: 0)
            }
        } else {
            blocks.append(.say(T("No account in use on this Mac.", "Nenhuma conta em uso neste Mac.")))
            actions[0].primary = true
        }
        for account in ordered(accounts, chosen: wanted ?? accounts.first(where: \.isDefault)?.dir) { blocks += self.account(account, chosen: chosen, inSession: inSession, launch: launch) }
        blocks.append(.actions(actions))
        return blocks
    }

    static func name(_ account: AgentAccount) -> String { (account.provider == .codex ? "Codex · " : "") + account.name }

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

    /// One block for each account: "personal  Max · next agent     week 77%", its bars, and when each
    /// window resets; one with nothing read is its name and what to do.
    private static func account(_ account: AgentAccount, chosen: String?, inSession: Bool, launch: @escaping (AgentAccount) -> Void) -> [StatusCard.Block] {
        let usage = AgentUsageController.shared
        let name = name(account)
        // The account a click picked shows at once, as the ⌘K list's "chosen" (the owner, 2026-11-30).
        // What the mark means, said (the owner, 2026-12-15: "chosen" said little), as the phone's modal.
        let here = inSession ? T("in this terminal", "neste terminal") : T("next agent", "próximo agente")
        let mark = chosen.map { $0 == account.dir ? here : nil } ?? (usage.activeAccount == account.dir ? T("active", "ativa") : nil)
        let marks = [usage.plans[account.dir]?.capitalized, mark].compactMap { $0 }
        let detail = marks.isEmpty ? nil : marks.joined(separator: " · ")
        let row = { (value: String?, warn: Bool) in StatusCard.Row(name, detail: detail, value: value, warn: warn, stays: true) { launch(account) } }
        let quiet = DesignTokens.Color.stateWorking
        switch usage.states[account.dir] ?? .loading {
        case .ready(let numbers, let at):
            let week = numbers.week?.percent ?? 0
            // The week is the one that runs out; the session, thinner, comes back in hours. The number
            // stays quiet: the bar has the color, and the sentence says when it matters (2026-12-25).
            let resets = [numbers.session?.resets.map { T("5h at ", "5h às ") + AgentResetTime.short($0) },
                          numbers.week?.resets.map { T("week ", "semana ") + AgentResetTime.short($0) }].compactMap { $0 }
            // A reading older than a day is less opaque, as the bars; its age is never said.
            let old = account.provider == .claude && Date().timeIntervalSince(at) > agentUsageOld
            return [.meter(row(numbers.week.map { T("week ", "semana ") + "\(Int($0.percent.rounded()))%" } ?? "—", false), bar: week / 100,
                           color: color(week), caption: resets.isEmpty ? nil : T("resets: ", "reinicia: ") + resets.joined(separator: " · "),
                           second: numbers.session.map { ($0.percent / 100, color($0.percent)) }, dim: old)]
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
