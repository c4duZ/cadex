import AppKit
import Strings
import UILooks

/// A line of a round's table: the hour, what happened (a click shows its text), the wait until it was
/// sent and the network. The columns are fixed, so the lines of one table stand under each other.
@MainActor
final class BotRowView: NSView {
    typealias R = DesignTokens.Project.Row
    /// The delay's columns.
    static let wait = DesignTokens.Project.Stat.minWidth, side = DesignTokens.Project.Stat.minWidth / 2
    private let press: (() -> Void)?

    /// `open`: its text shows; nil: it has none. `asleep`: the wait was this Mac's.
    init(time: String, title: String, text: String, open: Bool?, strong: Bool, wait: String, network: String, late: Bool, head: Bool = false,
         press: (() -> Void)? = nil) {
        self.press = press
        super.init(frame: .zero)
        let size = head ? DesignTokens.FontSize.small : DesignTokens.FontSize.meta
        func label(_ words: String, _ color: NSColor, _ weight: NSFont.Weight = .regular) -> NSTextField {
            let label = LineLook.label(UILooks.monospacedDigits(size, weight: weight))
            label.stringValue = words
            label.textColor = color
            label.translatesAutoresizingMaskIntoConstraints = false
            addSubview(label)
            return label
        }
        let mark = open.map { $0 ? "▾ " : "▸ " } ?? ""
        let when = label(time, LineLook.soft), what = label(mark + LineLook.oneLine(title), head ? LineLook.soft : DesignTokens.Color.textPrimary, strong ? DesignTokens.FontWeight.semibold : .regular)
        let waited = label(wait, late ? DesignTokens.Color.accentAmberText : LineLook.soft), net = label(network, LineLook.soft)
        what.setContentCompressionResistancePriority(.init(1), for: .horizontal)
        what.toolTip = title
        [waited, net].forEach { $0.alignment = .right }
        let line = NSView()
        line.wantsLayer = true
        line.layer?.backgroundColor = DesignTokens.Color.lineSubtle.cgColor
        line.translatesAutoresizingMaskIntoConstraints = false
        addSubview(line)
        let gap = UILooks.pt(R.gap), pad = UILooks.pt(DesignTokens.Radius.tag)
        var rules = [
            when.topAnchor.constraint(equalTo: topAnchor, constant: pad), when.leadingAnchor.constraint(equalTo: leadingAnchor),
            when.widthAnchor.constraint(equalToConstant: UILooks.pt(Self.side)),
            what.leadingAnchor.constraint(equalTo: when.trailingAnchor, constant: gap), what.trailingAnchor.constraint(equalTo: waited.leadingAnchor, constant: -gap),
            waited.widthAnchor.constraint(equalToConstant: UILooks.pt(Self.wait)), waited.trailingAnchor.constraint(equalTo: net.leadingAnchor, constant: -gap),
            net.widthAnchor.constraint(equalToConstant: UILooks.pt(Self.side)), net.trailingAnchor.constraint(equalTo: trailingAnchor),
            line.leadingAnchor.constraint(equalTo: leadingAnchor), line.trailingAnchor.constraint(equalTo: trailingAnchor),
            line.bottomAnchor.constraint(equalTo: bottomAnchor), line.heightAnchor.constraint(equalToConstant: DesignTokens.Stroke.hairline),
        ]
        rules += [what, waited, net].map { $0.firstBaselineAnchor.constraint(equalTo: when.firstBaselineAnchor) }
        if open == true {
            let body = NSTextField(wrappingLabelWithString: text)
            body.font = .monospacedSystemFont(ofSize: UILooks.pt(DesignTokens.FontSize.meta), weight: .regular)
            body.textColor = DesignTokens.Color.textBody
            body.isSelectable = true
            body.setContentCompressionResistancePriority(.init(1), for: .horizontal)
            body.translatesAutoresizingMaskIntoConstraints = false
            addSubview(body)
            rules += [body.topAnchor.constraint(equalTo: when.bottomAnchor, constant: pad), body.leadingAnchor.constraint(equalTo: what.leadingAnchor),
                      body.trailingAnchor.constraint(equalTo: trailingAnchor), body.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -gap)]
        } else {
            rules.append(when.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -pad))
        }
        NSLayoutConstraint.activate(rules)
        guard press != nil else { return }
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel([time, title, open == true ? text : ""].filter { !$0.isEmpty }.joined(separator: ", "))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("BotRowView is created in code") }

    override func mouseDown(with event: NSEvent) { if press == nil { super.mouseDown(with: event) } }
    override func mouseUp(with event: NSEvent) { press?() }
    override func accessibilityPerformPress() -> Bool { press?(); return press != nil }
}
