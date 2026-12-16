import AppKit
import Icons
import Strings
import Menus
import UILooks

/// The status bar's Agent usage item (docs/spec/agents.md; the new frame's StatusBar): the
/// account of the agent in the focused terminal, or the last one shown, as "Claude bkdg 84% ·
/// resets 3h", the amber chip from 80% (plan 26 phase B; the logo and the session's bar of
/// before left with the new frame's mockup).
/// The pointer over it opens a popover with every account of every
/// provider (the owner, 2026-10-21). The app watches the usage while the
/// item shows and says which account the terminal's agent uses.
@MainActor
public final class AgentUsageStrip: NSView {
    public var onClick: (() -> Void)?
    /// A click on an account in the card: the app chooses it, as agents.switch-account does.
    public var onLaunch: ((AgentAccount) -> Void)?
    /// A foot action of the card (Open an agent on…, Add account, Accounts settings): its command id.
    public var onRun: ((String) -> Void)?
    /// The account the card marks "chosen": the focused Claude's, or the next `claude`'s.
    public var chosen: (() -> String?)?
    /// The chosen account is the focused Claude's (the card says "in this terminal"), not the next's.
    public var chosenInSession: (() -> Bool)?

    /// agents.show-accounts: the card at once, without the pointer over the item.
    public func openCard() { card?.openPinned() }
    /// The right click's choice of the active account (docs/spec/agents.md,
    /// Contas gerenciadas: chosen in this item and in ⌘K, plan 18).
    public var onSetActive: ((AgentAccount) -> Void)?
    public var colors = AgentColors() { didSet { render() } }
    /// The focused terminal's agent account, by folder; nil keeps the last.
    /// Set at every output of the focused terminal: drawn again only when
    /// the account changes, or the item flickered as an agent wrote (the
    /// owner, 2026-10-22).
    public var focused: String? {
        didSet {
            if let focused { last = focused }
            if focused != oldValue && (focused != nil || oldValue == nil) { render() }
        }
    }
    private(set) var last: String?
    private let stack = NSStackView()
    private let chip = NSView()
    private var card: HoverCard?

    public init() {
        super.init(frame: .zero)
        HoverHighlight.attach(self)
        // The amber fill on its own view: the hover highlight paints and clears this view's layer,
        // which took the chip's fill away after a hover (review of 2026-11-17).
        chip.wantsLayer = true
        chip.layer?.cornerRadius = UILooks.pt(DesignTokens.StatusBar.UsageChip.radius)
        stack.spacing = UILooks.pt(DesignTokens.StatusBar.iconGap)
        for view in [chip, stack] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            chip.leadingAnchor.constraint(equalTo: leadingAnchor),
            chip.trailingAnchor.constraint(equalTo: trailingAnchor),
            chip.topAnchor.constraint(equalTo: topAnchor),
            chip.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: UILooks.pt(DesignTokens.StatusBar.UsageChip.padding.left)),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -UILooks.pt(DesignTokens.StatusBar.UsageChip.padding.right)),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
            heightAnchor.constraint(equalToConstant: UILooks.pt(DesignTokens.StatusBar.itemHeight)),
        ])
        render()
        card = HoverCard(over: self) { [weak self] in
            AgentAccountsCard.make(chosen: self?.chosen?(), inSession: self?.chosenInSession?() ?? false, launch: { account in self?.onLaunch?(account); self?.card?.close() }, run: { self?.onRun?($0) }, close: { self?.card?.close() })
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("AgentUsageStrip is created in code") }

    /// Which account shows: the focused one, the last one, else the first
    /// with numbers.
    func shown() -> AgentAccount? {
        let usage = AgentUsageController.shared
        let accounts = usage.visibleAccounts()
        let wanted = focused ?? last
        return accounts.first { $0.dir == wanted } ?? accounts.first { usage.states[$0.dir]?.usage != nil }
    }

    public func render() {
        if !stack.arrangedSubviews.isEmpty, window != nil { fade() }
        stack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        let account = shown()
        let text = AgentText.label("", size: DesignTokens.StatusBar.fontSize, color: DesignTokens.StatusBar.color)
        text.attributedStringValue = Self.attributed(for: account)
        // A long account name is cut, not pushing the bar (the owner, 2026-10-22).
        text.lineBreakMode = .byTruncatingMiddle
        text.widthAnchor.constraint(lessThanOrEqualToConstant: UILooks.pt(DesignTokens.Tab.maxTitle) * 2).isActive = true
        stack.addArrangedSubview(text)
        chip.layer?.backgroundColor = nil
        card?.refresh()
    }

    typealias Chip = DesignTokens.StatusBar.UsageChip

    /// "Claude bkdg · 5h 27% 23:30 · wk 77% Wed 21:10": the account, its 5 hour session and its
    /// week, each with when it resets (the approved mockup B, docs/design/accounts-usage/index.html;
    /// the owner, 2026-12-15: a bare "28%" never said which); `warn` from 70 %, as the title bar's.
    static func line(for account: AgentAccount?, usage: AgentUsageController = .shared, now: Date = Date()) -> (text: String, warn: Bool) {
        let parts = self.parts(for: account, usage: usage, now: now)
        return (parts.map(\.text).joined(), parts.contains { $0.level > 0 })
    }

    /// Only the windows, "5h 27% 23:30 · wk 77% Wed 21:10", for a list that already names the account.
    static func windowsText(for account: AgentAccount, usage: AgentUsageController = .shared, now: Date = Date()) -> String {
        let parts = self.parts(for: account, usage: usage, now: now).dropFirst()
        return parts.map(\.text).joined().replacingOccurrences(of: " · ", with: "", options: .anchored)
    }

    /// The same, the numbers colored by how much is used (amber from 70 %, red from 90 %) and the
    /// whole less opaque when no session wrote it for a day (agentUsageOld), its age never said.
    static func attributed(for account: AgentAccount?, usage: AgentUsageController = .shared, now: Date = Date()) -> NSAttributedString {
        let font = UILooks.monospacedDigits(DesignTokens.StatusBar.fontSize)
        let out = NSMutableAttributedString()
        var at: Date?
        if let account, case .ready(_, let read)? = usage.states[account.dir] { at = read }
        let old = at.map { now.timeIntervalSince($0) > agentUsageOld } ?? false
        for part in parts(for: account, usage: usage, now: now) {
            let color: NSColor = part.level == 2 ? DesignTokens.Color.stateFailed : part.level == 1 ? DesignTokens.Color.stateNeeds
                : part.quiet ? DesignTokens.Color.textTertiary : DesignTokens.StatusBar.color
            out.append(NSAttributedString(string: part.text, attributes: [.font: font, .foregroundColor: old ? color.withAlphaComponent(0.5) : color]))
        }
        return out
    }

    /// The line in pieces: level 1 amber, 2 red; quiet, the labels and the times.
    private static func parts(for account: AgentAccount?, usage: AgentUsageController, now: Date) -> [(text: String, level: Int, quiet: Bool)] {
        guard let account else { return [(T("Usage", "Uso"), 0, false)] }
        let who = (account.provider == .codex ? "Codex " : "Claude ") + account.name
        guard let numbers = usage.states[account.dir]?.usage, numbers.session != nil || numbers.week != nil else { return [(who + " –", 0, false)] }
        var parts: [(text: String, level: Int, quiet: Bool)] = [(who, 0, false)]
        for (label, window) in [(T("5h", "5h"), numbers.session), (T("wk", "sem"), numbers.week)] {
            guard let window else { continue }
            let percent = Int(window.percent.rounded())
            parts.append((" · " + label + " ", 0, true))
            parts.append(("\(percent)%", percent >= 90 ? 2 : percent >= 70 ? 1 : 0, false))
            if let resets = window.resets { parts.append((" " + AgentResetTime.short(resets, now: now), 0, true)) }
        }
        return parts
    }

    /// The account's switch fades in, as the bar's other texts do.
    private func fade() {
        stack.wantsLayer = true
        let fade = CATransition()
        fade.type = .fade
        fade.duration = 0.18
        stack.layer?.add(fade, forKey: "fade")
    }

    /// "New sessions use": the Claude accounts in use, the active one checked.
    func activeMenu() -> [MenuEntry] {
        let usage = AgentUsageController.shared
        let accounts = usage.visibleAccounts().filter { $0.provider == .claude }
        let active = usage.activeAccount ?? accounts.first { $0.isDefault }?.dir
        var entries = [MenuEntry(T("New Sessions Use", "Sessões novas usam"), isEnabled: false) {}]
        entries += accounts.map { account in
            MenuEntry(account.name, icon: account.dir == active ? .check : nil) { [weak self] in self?.onSetActive?(account) }
        }
        return entries
    }

    public override func rightMouseDown(with event: NSEvent) {
        card?.close()
        PopupMenu.show(activeMenu(), at: convert(event.locationInWindow, from: nil), in: self, upward: true)
    }

    public override func mouseUp(with event: NSEvent) {
        if onClick != nil, bounds.contains(convert(event.locationInWindow, from: nil)) {
            card?.close()
            onClick?()
        }
    }
}
