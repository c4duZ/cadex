import AppKit
import Icons
import UILooks

/// The state, the name and where the pane is, as one place: lit under the pointer, since it opens
/// the card. A press goes on to the header, which drags and focuses.
@MainActor
final class PaneHeaderName: NSView {
    static var inset: CGFloat { UILooks.pt(8) }
    /// Has a card to open.
    var lights = false { didSet { paint() } }
    private var hovering = false { didSet { paint() } }

    func fill(_ views: [NSView], gap: CGFloat) {
        wantsLayer = true
        layer?.cornerRadius = UILooks.pt(6)
        let row = NSStackView(views: views)
        row.spacing = gap
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Self.inset), row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Self.inset),
            row.centerYAnchor.constraint(equalTo: centerYAnchor), heightAnchor.constraint(equalToConstant: UILooks.pt(24)),
        ])
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
    }

    override func mouseEntered(with event: NSEvent) { hovering = true }
    override func mouseExited(with event: NSEvent) { hovering = false }
    private func paint() { layer?.backgroundColor = hovering && lights ? DesignTokens.Color.textPrimary.withAlphaComponent(0.08).cgColor : nil }
}

/// The header's buttons: out of sight they take no click (a faded view still would).
@MainActor
final class PaneHeaderButtons: NSStackView {
    override func hitTest(_ point: NSPoint) -> NSView? { alphaValue == 0 ? nil : super.hitTest(point) }
}

/// A small icon button of the header: a soft fill under the pointer.
@MainActor
final class PaneHeaderButton: NSView {
    var icon: Icon { didSet { if icon != oldValue { refresh() } } }
    var color: NSColor = .secondaryLabelColor { didSet { refresh() } }
    var onPress: (() -> Void)?
    private let image = NSImageView()
    private var hovering = false { didSet { layer?.backgroundColor = hovering ? NSColor.labelColor.withAlphaComponent(0.1).cgColor : nil } }

    init(icon: Icon) {
        self.icon = icon
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = UILooks.pt(6)
        image.translatesAutoresizingMaskIntoConstraints = false
        addSubview(image)
        let side = UILooks.pt(24)
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: side), heightAnchor.constraint(equalToConstant: side),
            image.centerXAnchor.constraint(equalTo: centerXAnchor), image.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        refresh()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("PaneHeaderButton is created in code") }

    private func refresh() {
        image.image = icon.fittedImage(size: UILooks.pt(15))
        image.contentTintColor = color
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
    }

    override func mouseEntered(with event: NSEvent) { hovering = true }
    override func mouseExited(with event: NSEvent) { hovering = false }
    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) {
        if alphaValue > 0, bounds.contains(convert(event.locationInWindow, from: nil)) { onPress?() }
    }
}

/// "Open :5173 in preview" (components.pane.header.offer): a blue chip that runs `onPress`.
@MainActor
final class PaneHeaderOffer: NSView {
    typealias O = DesignTokens.Pane.Header.Offer
    var onPress: (() -> Void)?
    private let label = NSTextField(labelWithString: "")

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = O.bg.cgColor
        layer?.cornerRadius = UILooks.pt(O.radius)
        label.font = UILooks.font(O.fontSize, weight: O.weight)
        label.textColor = O.color
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: UILooks.pt(O.padding.left)),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -UILooks.pt(O.padding.right)),
            label.topAnchor.constraint(equalTo: topAnchor, constant: UILooks.pt(O.padding.top)),
            label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -UILooks.pt(O.padding.bottom)),
        ])
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("PaneHeaderOffer is created in code") }

    var text: String {
        get { label.stringValue }
        set {
            label.textColor = O.color
            label.stringValue = newValue
            setAccessibilityLabel(newValue)
        }
    }

    override var mouseDownCanMoveWindow: Bool { false }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .pointingHand) }
    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) {
        if bounds.contains(convert(event.locationInWindow, from: nil)) { onPress?() }
    }
}
