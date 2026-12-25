import AppKit
import Icons
import UILooks

/// A part of a card that lights under the pointer and takes a click, as a menu's row. A card is
/// drawn again at each reading, so a new row asks where the pointer is when it comes in: without
/// it the light went off every 2 s under a still pointer.
@MainActor
class CardPress: NSView {
    var onClick: (() -> Void)?
    /// Its own light, or the row's around it.
    var fill: NSColor { MenuStyle.current.selection }
    private(set) var lit = false { didSet { layer?.backgroundColor = lit ? fill.cgColor : nil } }

    init(radius: CGFloat) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = radius
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("CardPress is created in code") }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        guard onClick != nil else { return }
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
        guard let window, window.isVisible else { return }
        lit = bounds.contains(convert(window.mouseLocationOutsideOfEventStream, from: nil))
    }

    override func mouseEntered(with event: NSEvent) { lit = onClick != nil }
    override func mouseExited(with event: NSEvent) { lit = false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) {
        if bounds.contains(convert(event.locationInWindow, from: nil)) { onClick?() }
    }

    func say(_ words: String) {
        setAccessibilityElement(true)
        setAccessibilityRole(onClick == nil ? .staticText : .button)
        setAccessibilityLabel(words)
    }

    override func accessibilityPerformPress() -> Bool {
        guard let onClick else { return false }
        onClick()
        return true
    }
}

/// One row: the icon or the state's dot, the name, a quiet detail, the number (or two), and the
/// buttons that act on it alone. Clear text leads somewhere; dimmed text only informs.
@MainActor
final class CardRowView: CardPress {
    static var secondWidth: CGFloat { UILooks.pt(44) }
    private static var lead: CGFloat { UILooks.pt(28) }

    init(_ row: StatusCard.Row, close: @escaping () -> Void) {
        typealias C = DesignTokens.Color
        super.init(radius: MenuLayout.rowRadius)
        if let action = row.action { onClick = { if !row.stays { close() }; action() } }
        let title = CardParts.label(row.title, MenuLayout.font, row.action == nil ? C.textSecondary : C.textPrimary)
        title.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        var views: [NSView] = []
        if let mark = Self.mark(row) { views.append(mark) }
        views.append(title)
        if let detail = row.detail {
            let said = CardParts.label(detail, CardParts.small, C.textMuted)
            said.setContentCompressionResistancePriority(.defaultLow - 1, for: .horizontal)
            views.append(said)
        }
        let spring = NSView()
        spring.setContentHuggingPriority(.init(1), for: .horizontal)
        views.append(spring)
        let numbers = row.parts.isEmpty ? row.value.map { [($0, row.warn ? C.accentAmberText : C.textSecondary)] } ?? [] : row.parts
        for (text, color) in numbers {
            let value = CardParts.label(text, CardParts.digits, color)
            value.setContentCompressionResistancePriority(.required, for: .horizontal)
            views.append(value)
        }
        if let second = row.second {
            let value = CardParts.label(second, CardParts.digits, C.textSecondary)
            value.alignment = .right
            value.widthAnchor.constraint(equalToConstant: Self.secondWidth).isActive = true
            views.append(value)
        }
        if row.checked {
            let check = NSImageView(image: Icon.check.image(size: MenuLayout.checkSide))
            check.contentTintColor = C.textPrimary
            views.append(check)
        }
        views += row.buttons.map { CardIconButton($0, close: close) }
        let stack = NSStackView(views: views)
        stack.spacing = UILooks.pt(8)
        if row.second != nil, views.count > 1 { stack.setCustomSpacing(0, after: views[views.count - 2 - row.buttons.count]) }
        if let first = views.first, Self.mark(row) != nil { stack.setCustomSpacing(0, after: first) }
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: MenuLayout.itemHeight),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: MenuLayout.inset),
            // A button's own room ends where the text's would.
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -(row.buttons.isEmpty ? MenuLayout.inset : UILooks.pt(4))),
        ])
        say([row.title, row.detail, row.parts.isEmpty ? row.value : row.parts.map(\.0).joined(separator: " "), row.second].compactMap { $0 }.joined(separator: ", "))
        // The buttons are reached by VoiceOver too.
        if !row.buttons.isEmpty { setAccessibilityElement(false) }
    }

    private static func mark(_ row: StatusCard.Row) -> NSView? {
        guard row.icon != nil || row.dot != nil else { return nil }
        let box = NSView()
        box.widthAnchor.constraint(equalToConstant: lead).isActive = true
        let side = UILooks.pt(row.dot == nil ? 14 : 7)
        box.heightAnchor.constraint(equalToConstant: side).isActive = true
        let mark: NSView
        if let dot = row.dot {
            mark = NSView()
            mark.wantsLayer = true
            mark.layer?.backgroundColor = dot.cgColor
            mark.layer?.cornerRadius = side / 2
        } else {
            let image = NSImageView(image: row.icon?.image(size: side) ?? NSImage())
            image.contentTintColor = DesignTokens.Color.textSecondary
            mark = image
        }
        mark.translatesAutoresizingMaskIntoConstraints = false
        box.addSubview(mark)
        NSLayoutConstraint.activate([
            mark.widthAnchor.constraint(equalToConstant: side), mark.heightAnchor.constraint(equalToConstant: side),
            mark.centerYAnchor.constraint(equalTo: box.centerYAnchor),
            mark.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: row.dot == nil ? 0 : UILooks.pt(3)),
        ])
        return box
    }
}

/// The small icon at a row's end: it lights by itself, stronger than the row.
@MainActor
final class CardIconButton: CardPress {
    override var fill: NSColor { DesignTokens.Color.textPrimary.withAlphaComponent(0.14) }

    init(_ button: StatusCard.RowButton, close: @escaping () -> Void) {
        super.init(radius: UILooks.pt(6))
        onClick = { if !button.stays { close() }; button.run() }
        let image = NSImageView(image: button.icon.image(size: UILooks.pt(13)))
        image.contentTintColor = DesignTokens.Color.textSecondary
        image.translatesAutoresizingMaskIntoConstraints = false
        addSubview(image)
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: UILooks.pt(24)), heightAnchor.constraint(equalToConstant: UILooks.pt(24)),
            image.centerXAnchor.constraint(equalTo: centerXAnchor), image.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        say(button.tip)
        toolTip = button.tip
    }
}

/// An account: its name and number, its bars, one line under them, lit and clicked as a whole.
@MainActor
final class CardMeterView: CardPress {
    init(_ row: StatusCard.Row, bar: Double?, color: NSColor, caption: String?, warn: Bool, second: (Double, NSColor)?,
         close: @escaping () -> Void) {
        typealias C = DesignTokens.Color
        super.init(radius: MenuLayout.rowRadius)
        if let action = row.action { onClick = { if !row.stays { close() }; action() } }
        let title = CardParts.label(row.title, UILooks.font(DesignTokens.FontSize.body, weight: .semibold), C.textPrimary)
        title.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        var top: [NSView] = [title]
        if let detail = row.detail { top.append(CardParts.label(detail, CardParts.small, C.textMuted)) }
        top.append(NSView())
        if let value = row.value {
            let number = CardParts.label(value, CardParts.digits, row.warn ? C.accentAmberText : C.textSecondary)
            number.setContentCompressionResistancePriority(.required, for: .horizontal)
            top.append(number)
        }
        let line = NSStackView(views: top)
        line.spacing = UILooks.pt(6)
        var views: [NSView] = [line]
        if let bar { views.append(CardBar(parts: [(bar, color)])) }
        if let second { views.append(CardBar(parts: [second], height: 3)) }
        if let caption {
            let said = CardParts.label(caption, CardParts.small, warn ? C.accentAmberText : C.textMuted)
            said.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            views.append(said)
        }
        let stack = NSStackView(views: views)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = UILooks.pt(5)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: MenuLayout.inset),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -MenuLayout.inset),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: UILooks.pt(7)),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -UILooks.pt(7)),
        ])
        views.forEach { $0.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true }
        say([row.title, row.detail, row.value, caption].compactMap { $0 }.joined(separator: ", "))
    }
}
