import AppKit
import Icons
import Strings
import Menus
import UILooks

/// The status bar's Account item (docs/spec/agents.md): the account of the agent in the focused
/// terminal, or the last one shown, as "Claude personal · 5h 27% · wk 77%". Quiet until a window is
/// almost used up (90%), then amber whole: the bar takes a color only for what stops the work (the
/// owner, 2026-12-25). The pointer or a click opens AgentAccountsCard. The app watches the usage
/// while the item shows and says which account the terminal's agent uses.
@MainActor
public final class AgentUsageStrip: NSView {
    /// A click on an account in the card: the app chooses it, as agents.switch-account does.
    public var onLaunch: ((AgentAccount) -> Void)?
    /// The card's foot action (Add account): its command id.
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
    private let icon = NSImageView(image: Icon.cursorClick.image(size: UILooks.pt(DesignTokens.StatusBar.icon)))
    private let label = AgentText.label("", size: DesignTokens.StatusBar.fontSize, color: DesignTokens.StatusBar.color)
    private var card: HoverCard?

    public init() {
        super.init(frame: .zero)
        HoverHighlight.attach(self)
        label.font = UILooks.monospacedDigits(DesignTokens.StatusBar.fontSize)
        // A long account name is cut, not pushing the bar (the owner, 2026-10-22).
        label.lineBreakMode = .byTruncatingMiddle
        label.widthAnchor.constraint(lessThanOrEqualToConstant: UILooks.pt(DesignTokens.Tab.maxTitle) * 2).isActive = true
        stack.addArrangedSubview(icon)
        stack.addArrangedSubview(label)
        stack.spacing = UILooks.pt(DesignTokens.StatusBar.iconGap)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: UILooks.pt(DesignTokens.StatusBar.itemInset)),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -UILooks.pt(DesignTokens.StatusBar.itemInset)),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
            heightAnchor.constraint(equalToConstant: UILooks.pt(DesignTokens.StatusBar.itemHeight)),
        ])
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        render()
        card = HoverCard(over: self) { [weak self] in
            AgentAccountsCard.make(chosen: self?.chosen?(), inSession: self?.chosenInSession?() ?? false, launch: { account in self?.onLaunch?(account); self?.card?.refresh() }, run: { self?.onRun?($0) }, close: { self?.card?.close() })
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
        let (text, warn) = Self.line(for: shown())
        if text != label.stringValue, window != nil { fade() }
        label.stringValue = text
        let color = warn ? DesignTokens.Color.accentAmberText : DesignTokens.StatusBar.color
        label.textColor = color
        icon.contentTintColor = color
        setAccessibilityLabel(text)
        card?.refresh()
    }

    /// "Claude personal · 5h 27% · wk 77%"; `warn` when a window is almost used up. When each resets
    /// is in the card.
    static func line(for account: AgentAccount?, usage: AgentUsageController = .shared) -> (text: String, warn: Bool) {
        guard let account else { return (T("Account", "Conta"), false) }
        let who = (account.provider == .codex ? "Codex " : "Claude ") + account.name
        let numbers = usage.states[account.dir]?.usage
        let windows = [(T("5h", "5h"), numbers?.session), (T("wk", "sem"), numbers?.week)].compactMap { label, window in window.map { (label, $0.percent) } }
        return (([who] + windows.map { "\($0) \(Int($1.rounded()))%" }).joined(separator: " · "), windows.contains { $1 >= 90 })
    }

    /// Only the windows, "5h 27% 23:30 · wk 77% Wed 21:10", for a list that already names the account.
    static func windowsText(for account: AgentAccount, usage: AgentUsageController = .shared, now: Date = Date()) -> String {
        let numbers = usage.states[account.dir]?.usage
        return [(T("5h", "5h"), numbers?.session), (T("wk", "sem"), numbers?.week)].compactMap { label, window in
            window.map { "\(label) \(Int($0.percent.rounded()))%" + ($0.resets.map { " " + AgentResetTime.short($0, now: now) } ?? "") }
        }.joined(separator: " · ")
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
        if bounds.contains(convert(event.locationInWindow, from: nil)) { card?.click() }
    }

    public override func accessibilityPerformPress() -> Bool {
        card?.openPinned()
        return true
    }
}
