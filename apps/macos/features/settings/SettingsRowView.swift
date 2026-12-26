import AppKit
import Customize
import Icons
import Strings
import UILooks

/// One option on the screen (components.settingsWindow.row): the name with a dot when the owner
/// changed it, the short line under it, and at the right the control, with the arrow back to the
/// usual value under the pointer. The rows of a group sit one on the other: the first and the last
/// round the box's corners, so a long list needs no box around it (the search's results, LazyRows).
@MainActor
final class SettingsRowView: NSView {
    private typealias R = DesignTokens.SettingsWindow.Row
    private typealias G = DesignTokens.SettingsWindow.Group
    let item: SettingsItem
    private var first: Bool
    private var last: Bool
    private let divider = NSView()
    private var shown: AnyHashable
    private let name: NSTextField
    private let line: NSTextField
    private let dot = NSView()
    private let reset: NSButton
    private let trailing = NSStackView()
    private var control: NSView?
    private var hovered = false { didSet { mark() } }

    static func height(_ item: SettingsItem) -> CGFloat { UILooks.pt(item.detail() == nil ? R.height : R.tall) }

    init(_ item: SettingsItem, first: Bool, last: Bool) {
        self.item = item
        (self.first, self.last) = (first, last)
        shown = item.value()
        name = FrameField.text(item.title, color: SettingsColors.text)
        line = FrameField.text(item.detail() ?? "", size: R.Detail.fontSize, color: R.Detail.color)
        reset = NSButton(image: Icon.arrowCounterClockwise.image(size: UILooks.pt(R.reset)), target: nil, action: nil)
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        divide()
        lay()
        fill()
        toolTip = item.help
        heightAnchor.constraint(equalToConstant: Self.height(item)).isActive = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("SettingsRowView is created in code") }

    override var isFlipped: Bool { true }

    /// The box's piece this row is: round where the group starts and ends. Drawn past the edges that
    /// meet another row, and cut there (a layer's masked corners came out round in the captures).
    override func draw(_ dirtyRect: NSRect) {
        let radius = UILooks.pt(G.radius)
        var piece = bounds
        if !first { piece.origin.y -= radius; piece.size.height += radius }
        if !last { piece.size.height += radius }
        G.bg.setFill()
        NSBezierPath(roundedRect: piece, xRadius: radius, yRadius: radius).fill()
    }

    private func divide() {
        wantsLayer = true
        clipsToBounds = true
        divider.isHidden = first
        divider.wantsLayer = true
        divider.layer?.backgroundColor = G.divider.cgColor
        divider.translatesAutoresizingMaskIntoConstraints = false
        addSubview(divider)
        NSLayoutConstraint.activate([
            divider.topAnchor.constraint(equalTo: topAnchor), divider.heightAnchor.constraint(equalToConstant: DesignTokens.Stroke.hairline),
            divider.leadingAnchor.constraint(equalTo: leadingAnchor, constant: UILooks.pt(R.padding.left)),
            divider.trailingAnchor.constraint(equalTo: trailingAnchor),
        ])
    }

    private func lay() {
        let side = UILooks.pt(R.Dot.size)
        dot.wantsLayer = true
        dot.layer?.backgroundColor = R.Dot.color.cgColor
        dot.layer?.cornerRadius = side / 2
        dot.toolTip = T("Changed by you", "Mudado por você")
        dot.widthAnchor.constraint(equalToConstant: side).isActive = true
        dot.heightAnchor.constraint(equalToConstant: side).isActive = true
        let title = NSStackView(views: [name, dot])
        title.spacing = UILooks.pt(R.Dot.gap)
        let words = FrameField.column(item.detail() == nil ? [title] : [title, line], gap: R.textGap)
        words.setHuggingPriority(.defaultLow, for: .horizontal)
        words.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        if item.press == nil { line.toolTip = item.help ?? line.stringValue }

        reset.isBordered = false
        reset.contentTintColor = R.Detail.color
        reset.toolTip = T("Back to the usual value", "Voltar ao padrão")
        reset.setAccessibilityLabel(reset.toolTip)
        reset.target = ActionBox.keep(reset) { [item] in item.reset?() }
        reset.action = #selector(ActionBox.fire)
        trailing.spacing = UILooks.pt(R.controlGap)
        trailing.addArrangedSubview(reset)
        trailing.setHuggingPriority(.required, for: .horizontal)

        var left: [NSView] = [words]
        if let picture = item.picture {
            let image = NSImageView(image: picture)
            image.contentTintColor = SettingsColors.text
            image.setContentHuggingPriority(.required, for: .horizontal)
            left.insert(image, at: 0)
        }
        let start = NSStackView(views: left)
        start.spacing = UILooks.pt(R.gap)
        for view in [start, trailing] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
            view.centerYAnchor.constraint(equalTo: centerYAnchor).isActive = true
        }
        start.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        NSLayoutConstraint.activate([
            start.leadingAnchor.constraint(equalTo: leadingAnchor, constant: UILooks.pt(R.padding.left)),
            start.trailingAnchor.constraint(equalTo: trailing.leadingAnchor, constant: -UILooks.pt(R.gap)),
            trailing.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -UILooks.pt(R.padding.right)),
        ])
        if item.press != nil {
            setAccessibilityElement(true)
            setAccessibilityRole(.link)
            setAccessibilityLabel(item.title)
        }
    }

    /// Where it is in its group now (the search keeps a row from one letter to the next).
    func place(first: Bool, last: Bool) {
        guard first != self.first || last != self.last else { return }
        (self.first, self.last) = (first, last)
        divider.isHidden = first
        needsDisplay = true
    }

    /// The control for the value of now.
    private func fill() {
        control?.removeFromSuperview()
        control = item.control()
        if item.press != nil {
            let arrow = NSImageView(image: (item.opensOutside ? Icon.arrowSquareOut : .caretRight).image(size: UILooks.pt(R.reset)))
            arrow.contentTintColor = R.Detail.color
            control = arrow
        }
        guard let control else { return mark() }
        name(control)
        control.setContentHuggingPriority(.required, for: .horizontal)
        control.setContentCompressionResistancePriority(.required, for: .horizontal)
        trailing.addArrangedSubview(control)
        mark()
    }

    /// The controls say the row's name to VoiceOver.
    private func name(_ view: NSView) {
        if view is ThemeSwitch || view is NSPopUpButton || view is NSSlider || view is NSTextField { view.setAccessibilityLabel(item.title) }
        view.subviews.forEach(name)
    }

    /// The settings changed: the line, the mark, and the control when it was not this row's own.
    func refresh() {
        line.stringValue = item.detail() ?? ""
        let now = item.value()
        guard now != shown else { return }
        shown = now
        SettingsItem.saving ? mark() : fill()
    }

    private func mark() {
        let changed = item.changed?() ?? false
        dot.isHidden = !changed
        reset.isHidden = !changed || item.reset == nil || !hovered
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
    }
    override func mouseEntered(with event: NSEvent) { hovered = true }
    override func mouseExited(with event: NSEvent) { hovered = false }

    override func resetCursorRects() { if item.press != nil { addCursorRect(bounds, cursor: .pointingHand) } }
    override func hitTest(_ point: NSPoint) -> NSView? {
        let hit = super.hitTest(point)
        return item.press != nil && hit != nil ? self : hit
    }
    override func mouseDown(with event: NSEvent) { if item.press == nil { super.mouseDown(with: event) } }
    override func mouseUp(with event: NSEvent) {
        guard let press = item.press else { return super.mouseUp(with: event) }
        if bounds.contains(convert(event.locationInWindow, from: nil)) { press() }
    }
    override func accessibilityPerformPress() -> Bool {
        item.press?()
        return item.press != nil
    }
}
