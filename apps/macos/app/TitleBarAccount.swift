import Agents
import AppKit
import Icons
import Menus
import Strings
import UILooks

/// The account on the title bar's right (the owner, 2026-11-18, after the Zed and JetBrains
/// toolbars and the AI usage meters): the provider's logo (ADR 0020), the account's name and, stacked,
/// its 5 hour session and its week, each with a thin bar, the number and when it resets (the approved
/// mockup B, docs/design/accounts-usage/index.html; the owner, 2026-12-15: one unlabeled number, the
/// larger of the two, never said which and hid the session under the week). Green, amber from 70 %,
/// red from 90 %, as the usage card's bars. A number older than a day is less opaque, its age never
/// said (agentUsageOld). The focused agent's account, else the one the next
/// `claude` opens in (said in the tip); a click runs agents.switch-account. Hidden with no account to say.
final class TitleBarAccount: NSView {
    typealias Look = DesignTokens.TitleIconButton

    var onPress: (() -> Void)?
    private let logo = NSImageView()
    private let label = NSTextField(labelWithString: "")
    private let rows = UsageRows()
    private var hovered = false { didSet { restyle() } }
    private var pressed = false { didSet { restyle() } }

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = UILooks.pt(Look.radius)
        label.font = UILooks.font(DesignTokens.Breadcrumb.fontSize)
        label.lineBreakMode = .byTruncatingTail
        // A long name ("Liderhub Development", an e-mail) no wider than a tab's title; whole in the tip.
        label.widthAnchor.constraint(lessThanOrEqualToConstant: UILooks.pt(DesignTokens.Tab.maxTitle)).isActive = true
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let side = UILooks.pt(Look.icon)
        logo.widthAnchor.constraint(equalToConstant: side).isActive = true
        logo.heightAnchor.constraint(equalToConstant: side).isActive = true
        // Nothing beside the rows: the session and the week are the widest it gets (the owner,
        // 2026-12-15: "esse vai ser o máximo"); "next" and an old number's age are in the tip.
        let row = NSStackView(views: [logo, label, rows])
        row.setCustomSpacing(UILooks.pt(DesignTokens.TitleBar.gap) / 2, after: logo)
        row.spacing = UILooks.pt(DesignTokens.TitleBar.gap)
        row.edgeInsets = NSEdgeInsets(top: 0, left: UILooks.pt(DesignTokens.TitleBar.gap), bottom: 0, right: UILooks.pt(DesignTokens.TitleBar.gap))
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: UILooks.pt(Look.size)),
            row.leadingAnchor.constraint(equalTo: leadingAnchor), row.trailingAnchor.constraint(equalTo: trailingAnchor),
            row.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        isHidden = true
        restyle()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("TitleBarAccount is created in code") }

    /// The account's name, its two windows when known and when a session wrote them; `isNext`: no
    /// Claude in the focused terminal, so this is the account the next `claude` opens in. Nil hides it.
    func show(name: String?, usage: AgentUsage?, at: Date?, isNext: Bool = false, provider: ProviderLogo = .claude, now: Date = Date()) {
        guard let name, !name.isEmpty else { isHidden = true; return }
        // The account's name as the rest of the app says it: the organization's, or the one the
        // owner gave it, with the folder only when two share it ("fba. + BKDG · bkdg"); cutting to
        // the part after "·" left only the folder (the owner, 2026-11-18).
        logo.image = provider.image(size: UILooks.pt(Look.icon))
        label.stringValue = name
        rows.show(session: usage?.session, week: usage?.week, now: now)
        rows.isHidden = usage == nil
        let old = at.map { now.timeIntervalSince($0) > agentUsageOld } ?? false
        rows.alphaValue = old ? Self.staleAlpha : 1
        let tip = Self.tip(name: name, usage: usage, isNext: isNext)
        HoverTip.attach(tip, to: self)
        setAccessibilityLabel(tip)
        isHidden = false
    }

    /// How opaque an old number is (agentUsageOld, a day): less, never with its age.
    static let staleAlpha: CGFloat = 0.45

    static func tip(name: String, usage: AgentUsage?, isNext: Bool) -> String {
        var lines = [name + (isNext ? T(" · the next claude", " · o próximo claude") : "")]
        func window(_ title: String, _ part: AgentUsage.Window?) -> String? {
            guard let part else { return nil }
            let resets = part.resets.map { T(" · resets ", " · reinicia ") + AgentResetTime.text($0) } ?? ""
            return title + ": \(Int(part.percent.rounded()))%" + resets
        }
        lines += [window(T("5 hour session", "Sessão de 5 h"), usage?.session), window(T("Week", "Semana"), usage?.week)].compactMap { $0 }
        if usage == nil { lines.append(T("no usage read yet", "uso ainda não lido")) }
        lines.append(T("Click to switch account", "Clique para trocar de conta"))
        return lines.joined(separator: "\n")
    }

    /// From here the bar and the number turn amber; red from `alarm` (the usage card's).
    static let warn = 70, alarm = 90

    static func color(_ used: Int?) -> NSColor {
        guard let used else { return DesignTokens.Color.textSeparator }
        return used >= alarm ? DesignTokens.Color.stateFailed : used >= warn ? DesignTokens.Color.stateNeeds : DesignTokens.Color.stateDone
    }

    private func restyle() {
        let lit = hovered || pressed
        layer?.backgroundColor = pressed ? LineLook.chosen.cgColor : hovered ? LineLook.hover.cgColor : nil
        label.textColor = lit ? Look.Active.color : Look.Inactive.color
        logo.contentTintColor = lit ? Look.Active.color : Look.Inactive.color
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.filter { $0.owner === self }.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }

    override func mouseEntered(with event: NSEvent) { hovered = true }
    override func mouseExited(with event: NSEvent) { hovered = false }
    override var mouseDownCanMoveWindow: Bool { false }
    override func mouseDown(with event: NSEvent) { pressed = true }
    override func mouseUp(with event: NSEvent) {
        pressed = false
        if bounds.contains(convert(event.locationInWindow, from: nil)) { onPress?() }
    }

    override func accessibilityPerformPress() -> Bool {
        onPress?()
        return true
    }
}

/// The two windows stacked: "5h ▬ 27% 23:30" over "sem ▬ 77% qua 21:10", in columns.
final class UsageRows: NSView {
    private let grid: NSGridView
    private let names = [NSTextField(labelWithString: T("5h", "5h")), NSTextField(labelWithString: T("wk", "sem"))]
    private let bars = [UsageBar(), UsageBar()]
    private let numbers = [NSTextField(labelWithString: ""), NSTextField(labelWithString: "")]
    private let times = [NSTextField(labelWithString: ""), NSTextField(labelWithString: "")]

    init() {
        let side = UILooks.pt(DesignTokens.TitleIconButton.icon)
        for index in 0..<2 {
            names[index].font = UILooks.font(DesignTokens.FontSize.caption)
            names[index].textColor = DesignTokens.Color.textTertiary
            numbers[index].font = UILooks.monospacedDigits(DesignTokens.FontSize.caption)
            times[index].font = UILooks.monospacedDigits(DesignTokens.FontSize.caption)
            times[index].textColor = DesignTokens.Color.textTertiary
            // As wide as two glyphs of the bar's text and as thick as the state glyph's line.
            bars[index].widthAnchor.constraint(equalToConstant: side * 2).isActive = true
            bars[index].heightAnchor.constraint(equalToConstant: UILooks.pt(DesignTokens.Stroke.glyph) * 2).isActive = true
        }
        var cells: [[NSView]] = []
        for index in 0..<2 { cells.append([names[index], bars[index], numbers[index], times[index]]) }
        grid = NSGridView(views: cells)
        grid.rowSpacing = UILooks.pt(DesignTokens.Stroke.glyph) * 2
        grid.columnSpacing = UILooks.pt(DesignTokens.TitleBar.gap) / 2
        grid.yPlacement = .center
        grid.column(at: 2).xPlacement = .trailing
        super.init(frame: .zero)
        grid.translatesAutoresizingMaskIntoConstraints = false
        addSubview(grid)
        NSLayoutConstraint.activate([
            grid.leadingAnchor.constraint(equalTo: leadingAnchor), grid.trailingAnchor.constraint(equalTo: trailingAnchor),
            grid.topAnchor.constraint(equalTo: topAnchor), grid.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("UsageRows is created in code") }

    func show(session: AgentUsage.Window?, week: AgentUsage.Window?, now: Date) {
        for (index, part) in [session, week].enumerated() {
            let used = part.map { Int($0.percent.rounded()) }
            bars[index].share = used.map { Double($0) / 100 }
            bars[index].color = TitleBarAccount.color(used)
            numbers[index].stringValue = used.map { "\($0)%" } ?? "–"
            numbers[index].textColor = (used ?? 0) >= TitleBarAccount.warn ? bars[index].color : DesignTokens.Color.textSecondary
            times[index].stringValue = part?.resets.map { AgentResetTime.short($0, now: now) } ?? ""
        }
    }
}

/// A thin rounded bar filled from the left with `share` (0…1) in `color`, over a faint track.
final class UsageBar: NSView {
    var share: Double? { didSet { needsDisplay = true } }
    var color: NSColor = DesignTokens.Color.stateDone { didSet { needsDisplay = true } }

    override func draw(_ dirtyRect: NSRect) {
        let radius = bounds.height / 2
        DesignTokens.Color.lineControl.setFill()
        NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius).fill()
        guard let share, share > 0 else { return }
        color.setFill()
        let width = max(bounds.width * min(share, 1), bounds.height)
        NSBezierPath(roundedRect: NSRect(x: 0, y: 0, width: width, height: bounds.height), xRadius: radius, yRadius: radius).fill()
    }
}
