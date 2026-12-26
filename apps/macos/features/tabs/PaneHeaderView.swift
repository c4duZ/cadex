import AppKit
import Icons
import Menus
import StateGlyph
import Strings
import UILooks

/// The header of every pane (the owner's choice of 2026-12-26, over a mockup): on the pane's own
/// ground, with no line under it. On the left the state's glyph, the conversation's name and, dimmer,
/// the project and its branch; under the pointer they open a card with the model, the account and the
/// cost (`Info.facts`). On the right the time, or "Needs you". The buttons come in on the time's own
/// place, by a fade: they used to push the cost aside each time the pointer passed.
@MainActor
final class PaneHeaderView: NSView {
    typealias H = DesignTokens.Pane.Header
    static var height: CGFloat { UILooks.rowHeight(H.height) }
    typealias Lane = DesignTokens.Race.Lane

    /// Its height: one line, or a lane's three (the line, its status and the cap bar).
    var preferredHeight: CGFloat {
        guard info.lane != nil else { return Self.height }
        return Self.height + UILooks.pt(DesignTokens.FontSize.meta) * 1.5 + UILooks.pt(Lane.Header.gap) * 2 + UILooks.pt(Lane.Cap.height)
    }

    struct Info: Equatable {
        var title: String
        var icon: Icon
        var iconColor: NSColor?
        var image: NSImage?
        var dirty = false
        /// What runs in the pane (an agent's state): the glyph before the name.
        var state: GlyphState?
        /// "portfolio · main": where it is, after the name.
        var detail = ""
        /// "4 min", "Needs you": on the right.
        var trailing = ""
        /// A terminal: its text gets the mockup's room inside the box (components.pane.bodyPadding).
        var padded = false
        /// The pane's own bar is its header (a preview): this one is not shown.
        var hidden = false
        /// A page: alone in its tab, it fills the center with no box (TabDocument.isPage).
        var page = false
        /// A race contender's lane: a second line and the cap's bar under the first.
        var lane: PaneLane?
        /// "Open :5173 in preview": the blue chip on the right (a command serving an address).
        var offer = ""
        /// An agent's account can be switched: a click on the detail (where the account is) lists the
        /// accounts (plan 33 E).
        var accountSwitch = false
        /// The card's rows, under the pointer; none: no card.
        var facts: [PaneFact] = []
    }

    enum DragPhase { case began, moved, ended }
    enum Action { case focus, close, zoom, split, menu(NSView), drag(DragPhase, NSPoint), offer, account(NSView) }

    var info = Info(title: "", icon: .terminalWindow) { didSet { if info != oldValue { refresh() } } }
    /// The only pane of its tab: nothing to maximize over.
    var alone = false { didSet { if alone != oldValue { refresh() } } }
    var focused = false { didSet { if focused != oldValue { refresh() } } }
    var zoomed = false { didSet { if zoomed != oldValue { refresh() } } }
    var style = TabBarView.Style(activeFill: .controlBackgroundColor, hoverFill: .quaternaryLabelColor,
                                 text: .labelColor, secondaryText: .secondaryLabelColor) { didSet { refresh() } }
    var onAction: ((Action) -> Void)?

    private let glyph = StateGlyphView(size: H.glyph)
    private let label = NSTextField(labelWithString: "")
    private let detail = NSTextField(labelWithString: "")
    private let trailing = NSTextField(labelWithString: "")
    private let offer = PaneHeaderOffer()
    private let laneLine = NSTextField(labelWithString: "")
    private let capTrack = NSView()
    private let capFill = NSView()
    private let splitButton = PaneHeaderButton(icon: .squareSplitHorizontal)
    private let menuButton = PaneHeaderButton(icon: .dotsThree)
    private let zoomButton = PaneHeaderButton(icon: .cornersOut)
    private let closeButton = PaneHeaderButton(icon: .x)
    private let buttons: PaneHeaderButtons
    /// The state, the name and where it is: what opens the card.
    private let name = PaneHeaderName()
    private let slot = NSView()
    /// The buttons over the time, or beside "Needs you", which stays in sight.
    private var over: [NSLayoutConstraint] = [], beside: [NSLayoutConstraint] = []
    private(set) var card: HoverCard?
    /// A narrow pane: only "…" and close, over the words, so the name keeps its room (the glyph still
    /// says "needs you").
    private var narrow = false { didSet { if narrow != oldValue { refresh() } } }
    private var hovering = false { didSet { if hovering != oldValue { fade() } } }

    override init(frame: NSRect) {
        buttons = PaneHeaderButtons(views: [splitButton, menuButton, zoomButton, closeButton])
        super.init(frame: frame)
        label.font = UILooks.font(H.fontSize, weight: H.name)
        for field in [label, detail, trailing] {
            field.lineBreakMode = .byTruncatingTail
            field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        }
        // The place gives way before the name does.
        detail.setContentCompressionResistancePriority(.init(200), for: .horizontal)
        detail.font = UILooks.font(H.fontSize)
        trailing.font = UILooks.font(H.fontSize)
        trailing.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)
        glyph.widthAnchor.constraint(equalToConstant: UILooks.pt(H.glyph)).isActive = true
        glyph.heightAnchor.constraint(equalToConstant: UILooks.pt(H.glyph)).isActive = true
        splitButton.onPress = { [weak self] in self?.onAction?(.split) }
        menuButton.onPress = { [weak self] in self.map { $0.onAction?(.menu($0.menuButton)) } }
        zoomButton.onPress = { [weak self] in self?.onAction?(.zoom) }
        closeButton.onPress = { [weak self] in self?.onAction?(.close) }
        menuButton.toolTip = T("Open Beside", "Abrir ao lado")
        splitButton.toolTip = T("New Pane (⌘D)", "Novo painel (⌘D)")
        buttons.spacing = UILooks.pt(DesignTokens.Stroke.glyph)
        let spacer = NSView()
        spacer.setContentHuggingPriority(.init(1), for: .horizontal)
        offer.onPress = { [weak self] in self?.onAction?(.offer) }
        name.fill([glyph, label, detail], gap: UILooks.pt(H.gap))
        slot.setContentHuggingPriority(.required, for: .horizontal)
        for view in [trailing, buttons] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            slot.addSubview(view)
        }
        buttons.alphaValue = 0
        over = [buttons.trailingAnchor.constraint(equalTo: slot.trailingAnchor)]
        beside = [buttons.trailingAnchor.constraint(equalTo: trailing.leadingAnchor, constant: -UILooks.pt(H.gap))]
        let row = NSStackView(views: [name, spacer, offer, slot])
        row.spacing = UILooks.pt(H.gap)
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)
        let snug = slot.widthAnchor.constraint(equalToConstant: 0)
        snug.priority = .defaultLow
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: UILooks.pt(H.padding.left) - PaneHeaderName.inset),
            row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -UILooks.pt(H.padding.right)),
            row.centerYAnchor.constraint(equalTo: topAnchor, constant: Self.height / 2),
            trailing.trailingAnchor.constraint(equalTo: slot.trailingAnchor), trailing.centerYAnchor.constraint(equalTo: slot.centerYAnchor),
            trailing.leadingAnchor.constraint(greaterThanOrEqualTo: slot.leadingAnchor),
            buttons.leadingAnchor.constraint(greaterThanOrEqualTo: slot.leadingAnchor), buttons.centerYAnchor.constraint(equalTo: slot.centerYAnchor),
            slot.heightAnchor.constraint(equalTo: buttons.heightAnchor), snug,
        ])
        laneLine.font = UILooks.font(H.fontSize)
        laneLine.lineBreakMode = .byTruncatingTail
        for view in [laneLine, capTrack, capFill] { addSubview(view) }
        capTrack.wantsLayer = true
        capFill.wantsLayer = true
        refresh()
        fit()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("PaneHeaderView is created in code") }

    /// The lane's line and bar under the first line, across the header.
    override func layout() {
        super.layout()
        let left = UILooks.pt(H.padding.left), width = bounds.width - left - UILooks.pt(H.padding.right)
        let lineHeight = UILooks.pt(DesignTokens.FontSize.meta) * 1.5
        laneLine.frame = CGRect(x: left, y: Self.height - UILooks.pt(Lane.Header.gap), width: max(width, 0), height: lineHeight)
        let barY = laneLine.frame.maxY + UILooks.pt(Lane.Header.gap)
        capTrack.frame = CGRect(x: left, y: barY, width: max(width, 0), height: UILooks.pt(Lane.Cap.height))
        capFill.frame = CGRect(x: left, y: barY, width: max(width, 0) * CGFloat(min(max(info.lane?.cap ?? 0, 0), 1)), height: UILooks.pt(Lane.Cap.height))
    }

    override func setFrameSize(_ size: NSSize) {
        super.setFrameSize(size)
        fit()
    }

    private func fit() { narrow = frame.width > 0 && frame.width < UILooks.pt(340) }

    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
    }

    override func mouseEntered(with event: NSEvent) { hovering = true }
    override func mouseExited(with event: NSEvent) { hovering = false }

    /// The middle button closes the pane, as it closes a tab.
    override func otherMouseUp(with event: NSEvent) {
        if event.buttonNumber == 2 { onAction?(.close) } else { super.otherMouseUp(with: event) }
    }

    private var pressedAt: NSPoint?
    private var dragging = false

    override func mouseDown(with event: NSEvent) {
        pressedAt = event.locationInWindow
        dragging = false
    }

    /// Past 4 pt the press becomes a drag of the pane (PaneLayoutView.dragPane).
    override func mouseDragged(with event: NSEvent) {
        guard let start = pressedAt else { return }
        let point = event.locationInWindow
        if !dragging, hypot(point.x - start.x, point.y - start.y) > 4 {
            dragging = true
            card?.close()
            onAction?(.drag(.began, start))
        }
        if dragging { onAction?(.drag(.moved, point)) }
    }

    /// A click focuses the pane; a double click maximizes it, as a window's
    /// title bar zooms the window; the end of a drag drops the pane.
    override func mouseUp(with event: NSEvent) {
        defer { pressedAt = nil; dragging = false }
        if dragging { return onAction?(.drag(.ended, event.locationInWindow)) ?? () }
        onAction?(event.clickCount == 2 ? .zoom : .focus)
    }

    private func refresh() {
        label.stringValue = (info.dirty ? "● " : "") + info.title
        label.textColor = DesignTokens.Color.textPrimary
        detail.stringValue = info.detail
        detail.textColor = H.meta
        detail.isHidden = info.detail.isEmpty
        trailing.stringValue = info.trailing
        let needs = info.state == .needs && !info.trailing.isEmpty
        trailing.textColor = needs ? DesignTokens.Color.accentAmberText : H.meta
        trailing.isHidden = info.trailing.isEmpty
        let lane = info.lane
        laneLine.isHidden = lane == nil
        capTrack.isHidden = lane == nil
        capFill.isHidden = lane == nil
        if let lane {
            laneLine.attributedStringValue = PaneHeaderView.laneText(lane.status)
            capTrack.layer?.backgroundColor = Lane.Cap.track.cgColor
            capTrack.layer?.cornerRadius = UILooks.pt(Lane.Cap.radius)
            capFill.layer?.cornerRadius = UILooks.pt(Lane.Cap.radius)
            capFill.layer?.backgroundColor = (lane.cap * 100 > Lane.Cap.warnAbovePercent ? Lane.Cap.warn : Lane.Cap.fill).cgColor
            needsLayout = true
        }
        offer.text = info.offer
        offer.isHidden = info.offer.isEmpty
        glyph.state = info.state
        glyph.isHidden = info.state == nil
        for button in [splitButton, menuButton, zoomButton, closeButton] { button.color = H.meta }
        splitButton.isHidden = narrow
        zoomButton.isHidden = narrow && !zoomed || alone && !zoomed
        NSLayoutConstraint.deactivate(staysInSight ? over : beside)
        NSLayoutConstraint.activate(staysInSight ? beside : over)
        zoomButton.icon = zoomed ? .cornersIn : .cornersOut
        zoomButton.toolTip = zoomed ? T("Restore Pane (⇧⌘↩)", "Restaurar painel (⇧⌘↩)") : T("Maximize Pane (⇧⌘↩)", "Maximizar painel (⇧⌘↩)")
        closeButton.toolTip = T("Close Pane (⌘W)", "Fechar painel (⌘W)")
        if card == nil, !info.facts.isEmpty { card = makeCard() }
        name.lights = !info.facts.isEmpty
        if info.facts.isEmpty { card?.close() } else { card?.refresh() }
        fade(animated: false)
    }

    private var staysInSight: Bool { info.state == .needs && !narrow }

    /// The buttons in and the time out, on the same place; "Needs you" stays beside them.
    private func fade(animated: Bool = true) {
        let stays = staysInSight
        guard animated else {
            buttons.alphaValue = hovering ? 1 : 0
            trailing.alphaValue = hovering && !stays ? 0 : 1
            return
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.14
            buttons.animator().alphaValue = hovering ? 1 : 0
            trailing.animator().alphaValue = hovering && !stays ? 0 : 1
        }
    }

    /// What the header left out to be quiet: the model, the account, the cost, and going on elsewhere.
    private func makeCard() -> HoverCard {
        // Later than a status bar's card: the pointer crosses the headers on its way everywhere.
        let made = HoverCard(over: name, below: true, leading: true, delay: 0.45) { [weak self] in
            guard let self else { return NSView() }
            var blocks: [StatusCard.Block] = [.header(self.info.title), .rows(self.info.facts.map {
                var row = StatusCard.Row($0.name)
                row.parts = [($0.value, DesignTokens.Color.textPrimary)]
                return row
            })]
            if self.info.accountSwitch {
                blocks.append(.actions([StatusCard.Action(T("Continue in Another Account…", "Continuar em outra conta…")) { [weak self] in
                    self.map { $0.onAction?(.account($0.name)) }
                }]))
            }
            return StatusCard.build(blocks) { [weak self] in self?.card?.close() }
        }
        made.canOpen = { [weak self] in self?.info.facts.isEmpty == false && self?.dragging == false }
        return made
    }

    /// "Working · US$ 0.42 · +88 −41 in 4 files": the diff's numbers in their colors.
    static func laneText(_ status: String) -> NSAttributedString {
        let text = NSMutableAttributedString(string: status, attributes: [.font: UILooks.font(H.fontSize), .foregroundColor: H.meta])
        let words = status as NSString
        for (pattern, color) in [("\\+[0-9]+", DesignTokens.Color.accentGreenText), ("−[0-9]+", DesignTokens.Color.accentRedText)] {
            for match in (try? NSRegularExpression(pattern: pattern))?.matches(in: status, range: NSRange(location: 0, length: words.length)) ?? [] {
                text.addAttribute(.foregroundColor, value: color, range: match.range)
            }
        }
        return text
    }
}
