import AppKit
import Icons
import UILooks

/// The top of a bot's page: the robot, the way back to the bot ("Alfa ›") on a page of something of
/// its own, the name, what the page has at the right, and the facts under it
/// (docs/design/bots/linha-do-tempo.html).
@MainActor
final class BotHead: NSView {
    /// A fact: quiet words, or strong ones, or amber.
    struct Fact: Equatable {
        enum Tone: Equatable { case quiet, strong, warn }
        var text: String
        var tone: Tone = .quiet
    }

    private let icon = NSImageView(image: Icon.robot.fittedImage(size: UILooks.pt(DesignTokens.FontSize.glyph)))
    private let title = LineLook.label(UILooks.font(DesignTokens.FontSize.sheetTitle, weight: DesignTokens.FontWeight.semibold))
    private let back: BotBack?
    private let facts = NSStackView()
    private(set) var said: [String] = []

    /// `back`: the bot's name and what a click on it does; `trailing`: what stands at the right.
    init(back: (name: String, press: () -> Void)? = nil, trailing: NSView? = nil) {
        self.back = back.map { BotBack($0.name, press: $0.press) }
        super.init(frame: .zero)
        icon.contentTintColor = DesignTokens.Color.textPrimary
        title.textColor = DesignTokens.Color.textPrimary
        icon.setContentHuggingPriority(.required, for: .horizontal)
        let row = NSStackView(views: [icon, self.back, title, trailing].compactMap { $0 })
        row.spacing = UILooks.pt(DesignTokens.Board.Card.gap)
        title.setContentHuggingPriority(.init(1), for: .horizontal)
        title.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        facts.orientation = .vertical
        facts.alignment = .leading
        facts.spacing = UILooks.pt(DesignTokens.Stroke.hairline)
        let column = NSStackView(views: [row, facts])
        column.orientation = .vertical
        column.alignment = .leading
        column.spacing = UILooks.pt(DesignTokens.Project.Head.titleGap)
        column.translatesAutoresizingMaskIntoConstraints = false
        let line = NSView()
        line.wantsLayer = true
        line.layer?.backgroundColor = DesignTokens.Color.lineDefault.cgColor
        line.translatesAutoresizingMaskIntoConstraints = false
        addSubview(column)
        addSubview(line)
        let side = UILooks.pt(DesignTokens.Board.padding.left), pad = UILooks.pt(DesignTokens.Board.Card.padding)
        NSLayoutConstraint.activate([
            column.topAnchor.constraint(equalTo: topAnchor, constant: pad), column.leadingAnchor.constraint(equalTo: leadingAnchor, constant: side),
            column.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -side), column.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -pad),
            row.widthAnchor.constraint(equalTo: column.widthAnchor), facts.widthAnchor.constraint(equalTo: column.widthAnchor),
            line.leadingAnchor.constraint(equalTo: leadingAnchor), line.trailingAnchor.constraint(equalTo: trailingAnchor),
            line.bottomAnchor.constraint(equalTo: bottomAnchor), line.heightAnchor.constraint(equalToConstant: DesignTokens.Stroke.hairline),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("BotHead is created in code") }

    private var shown: (name: String, facts: [[Fact]])?

    func show(name: String, facts lines: [[Fact]]) {
        // Each step of a session calls here: labels made again made the whole page lay out again
        // (280 ms with 30 full rounds, 2026-12-24).
        if let shown, shown.name == name, shown.facts == lines { return }
        shown = (name, lines)
        title.stringValue = LineLook.oneLine(name)
        title.toolTip = name
        facts.arrangedSubviews.forEach { $0.removeFromSuperview() }
        said = lines.map { $0.map(\.text).joined(separator: " · ") }
        for line in lines {
            let label = NSTextField(wrappingLabelWithString: "")
            label.isSelectable = false
            label.attributedStringValue = Self.words(line)
            label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            facts.addArrangedSubview(label)
            label.widthAnchor.constraint(equalTo: facts.widthAnchor).isActive = true
        }
    }

    private static func words(_ facts: [Fact]) -> NSAttributedString {
        let out = NSMutableAttributedString()
        for (index, fact) in facts.enumerated() {
            if index > 0 { out.append(NSAttributedString(string: "  ·  ", attributes: [.font: UILooks.font(DesignTokens.FontSize.meta), .foregroundColor: LineLook.soft])) }
            let color = switch fact.tone { case .quiet: LineLook.soft; case .strong: DesignTokens.Color.textPrimary; case .warn: DesignTokens.Color.accentAmberText }
            let weight = fact.tone == .strong ? DesignTokens.FontWeight.semibold : .regular
            out.append(NSAttributedString(string: LineLook.oneLine(fact.text), attributes: [.font: UILooks.monospacedDigits(DesignTokens.FontSize.meta, weight: weight), .foregroundColor: color]))
        }
        return out
    }
}

/// "Alfa ›": back to the bot's page, where it was.
@MainActor
private final class BotBack: NSView {
    private let press: () -> Void
    private let label = LineLook.label(UILooks.font(DesignTokens.FontSize.sheetTitle, weight: DesignTokens.FontWeight.medium))
    private var hovering = false { didSet { label.textColor = hovering ? DesignTokens.Color.textPrimary : LineLook.soft } }

    init(_ name: String, press: @escaping () -> Void) {
        self.press = press
        super.init(frame: .zero)
        label.stringValue = LineLook.oneLine(name) + "  ›"
        label.textColor = LineLook.soft
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([label.topAnchor.constraint(equalTo: topAnchor), label.bottomAnchor.constraint(equalTo: bottomAnchor),
                                     label.leadingAnchor.constraint(equalTo: leadingAnchor), label.trailingAnchor.constraint(equalTo: trailingAnchor)])
        label.setContentHuggingPriority(.required, for: .horizontal)
        label.setContentCompressionResistancePriority(.required, for: .horizontal)
        toolTip = "Voltar para " + name
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel("Voltar para " + name)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("BotBack is created in code") }

    override func hitTest(_ point: NSPoint) -> NSView? { frame.contains(point) ? self : nil }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeInKeyWindow], owner: self))
    }
    override func mouseEntered(with event: NSEvent) { hovering = true }
    override func mouseExited(with event: NSEvent) { hovering = false }
    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) { if bounds.contains(convert(event.locationInWindow, from: nil)) { press() } }
    override func accessibilityPerformPress() -> Bool { press(); return true }
}
