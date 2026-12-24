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
    private var cells: (when: NSTextField, what: NSTextField, wait: NSTextField, network: NSTextField, line: NSView)?
    private var lineHeight: CGFloat { ceil(cells?.when.intrinsicContentSize.height ?? 0) }

    override var isFlipped: Bool { true }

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
            addSubview(label)
            return label
        }
        let mark = open.map { $0 ? "▾ " : "▸ " } ?? ""
        let when = label(time, LineLook.soft), what = label(mark + LineLook.oneLine(title), head ? LineLook.soft : DesignTokens.Color.textPrimary, strong ? DesignTokens.FontWeight.semibold : .regular)
        let waited = label(wait, late ? DesignTokens.Color.accentAmberText : LineLook.soft), net = label(network, LineLook.soft)
        what.toolTip = title
        [waited, net].forEach { $0.alignment = .right }
        let line = NSView()
        line.wantsLayer = true
        line.layer?.backgroundColor = DesignTokens.Color.lineSubtle.cgColor
        addSubview(line)
        cells = (when, what, waited, net, line)
        let pad = UILooks.pt(DesignTokens.Radius.tag)
        if open == true {
            let body = NSTextField(wrappingLabelWithString: text)
            body.font = .monospacedSystemFont(ofSize: UILooks.pt(DesignTokens.FontSize.meta), weight: .regular)
            body.textColor = DesignTokens.Color.textBody
            body.isSelectable = true
            body.setContentCompressionResistancePriority(.init(1), for: .horizontal)
            body.translatesAutoresizingMaskIntoConstraints = false
            addSubview(body)
            NSLayoutConstraint.activate([
                body.topAnchor.constraint(equalTo: topAnchor, constant: pad * 2 + lineHeight), body.trailingAnchor.constraint(equalTo: trailingAnchor),
                body.leadingAnchor.constraint(equalTo: leadingAnchor, constant: UILooks.pt(Self.side) + UILooks.pt(R.gap)),
                body.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -UILooks.pt(R.gap)),
            ])
        } else {
            heightAnchor.constraint(equalToConstant: pad * 2 + lineHeight).isActive = true
        }
        guard press != nil else { return }
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel([time, title, open == true ? text : ""].filter { !$0.isEmpty }.joined(separator: ", "))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("BotRowView is created in code") }

    /// By hand: a page has hundreds of these lines, and 15 constraints in each made every layout of it
    /// slow (2026-12-24).
    override func layout() {
        super.layout()
        guard let cells else { return }
        let gap = UILooks.pt(R.gap), pad = UILooks.pt(DesignTokens.Radius.tag), side = UILooks.pt(Self.side), wait = UILooks.pt(Self.wait), height = lineHeight
        let network = bounds.width - side, waited = network - gap - wait
        cells.when.frame = NSRect(x: 0, y: pad, width: side, height: height)
        cells.what.frame = NSRect(x: side + gap, y: pad, width: max(0, waited - gap - side - gap), height: height)
        cells.wait.frame = NSRect(x: waited, y: pad, width: wait, height: height)
        cells.network.frame = NSRect(x: network, y: pad, width: side, height: height)
        cells.line.frame = NSRect(x: 0, y: bounds.height - DesignTokens.Stroke.hairline, width: bounds.width, height: DesignTokens.Stroke.hairline)
    }

    override func mouseDown(with event: NSEvent) { if press == nil { super.mouseDown(with: event) } }
    override func mouseUp(with event: NSEvent) { press?() }
    override func accessibilityPerformPress() -> Bool { press?(); return press != nil }
}
