import AppKit
import Icons
import Strings
import UILooks

/// The preview's pages as tabs over its bar (PreviewDeck), always shown, as a browser's: each
/// page's title, an agent's with its spark and its terminal's name, a dot where an agent acted while
/// the owner looked elsewhere, × to close it (from two pages on), and + for a new page (with the
/// strip only from two pages on, the owner did not see where pages were nor how to open one, 2026-12-03).
@MainActor
final class PreviewPageStrip: NSView {
    typealias P = DesignTokens.Preview.Pages

    struct Item: Equatable {
        var title: String
        var isAgent: Bool
        var isCurrent: Bool
        var hasNews: Bool
    }

    var onSelect: ((Int) -> Void)?
    var onClose: ((Int) -> Void)?
    var onNew: (() -> Void)?
    var height: CGFloat { UILooks.pt(P.height) }
    private let row = NSStackView()
    private var items: [Item] = []

    override init(frame: NSRect) {
        super.init(frame: frame)
        row.orientation = .horizontal
        row.spacing = UILooks.pt(P.gap)
        row.alignment = .centerY
        row.edgeInsets = NSEdgeInsets(top: 0, left: UILooks.pt(P.padding.left), bottom: 0, right: UILooks.pt(P.padding.right))
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: leadingAnchor),
            row.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor),
            row.topAnchor.constraint(equalTo: topAnchor),
            row.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    func show(_ items: [Item]) {
        guard items != self.items else { return }
        self.items = items
        row.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for (index, item) in items.enumerated() {
            row.addArrangedSubview(PreviewPageTab(item, closable: items.count > 1, select: { [weak self] in self?.onSelect?(index) },
                                                  close: { [weak self] in self?.onClose?(index) }))
        }
        let plus = PreviewBar.icon(.plus, T("New Page", "Nova página"))
        plus.target = self
        plus.action = #selector(newPressed)
        row.addArrangedSubview(plus)
    }

    @objc private func newPressed() { onNew?() }
}

/// One page's tab in the strip.
@MainActor
private final class PreviewPageTab: NSView {
    typealias P = DesignTokens.Preview.Pages
    private let select: () -> Void

    init(_ item: PreviewPageStrip.Item, closable: Bool, select: @escaping () -> Void, close: @escaping () -> Void) {
        self.select = select
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = UILooks.pt(P.radius)
        layer?.backgroundColor = item.isCurrent ? P.bgActive.cgColor : nil
        let color = item.isCurrent ? P.colorActive : P.color
        let label = NSTextField(labelWithString: item.title)
        label.font = UILooks.font(P.fontSize)
        label.textColor = color
        label.lineBreakMode = .byTruncatingTail
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        var views: [NSView] = []
        if item.hasNews { views.append(Self.dot()) }
        if item.isAgent { views.append(Self.glyph(.sparkle, color: color)) }
        views.append(label)
        let x = PreviewBar.icon(.x, T("Close Page", "Fechar a página"))
        x.contentTintColor = color
        x.target = self
        x.action = #selector(closePressed)
        closeAction = close
        if closable { views.append(x) }
        let stack = NSStackView(views: views)
        stack.spacing = UILooks.pt(P.gap * 2)
        stack.edgeInsets = NSEdgeInsets(top: 0, left: UILooks.pt(P.tabPadding.left), bottom: 0, right: UILooks.pt(P.tabPadding.right) / 2)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor), stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor), stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            heightAnchor.constraint(equalToConstant: UILooks.pt(P.height - P.gap * 4)),
            widthAnchor.constraint(lessThanOrEqualToConstant: UILooks.pt(P.tabMaxWidth)),
        ])
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    private var closeAction: (() -> Void)?
    @objc private func closePressed() { closeAction?() }

    override func mouseDown(with event: NSEvent) { select() }

    private static func glyph(_ icon: Icon, color: NSColor) -> NSImageView {
        let view = NSImageView(image: icon.image(size: UILooks.pt(P.fontSize)))
        view.contentTintColor = color
        return view
    }

    private static func dot() -> NSView {
        let side = UILooks.pt(DesignTokens.Preview.Url.dot - 1)
        let dot = NSView()
        dot.wantsLayer = true
        dot.layer?.cornerRadius = side / 2
        dot.layer?.backgroundColor = P.dot.cgColor
        dot.widthAnchor.constraint(equalToConstant: side).isActive = true
        dot.heightAnchor.constraint(equalToConstant: side).isActive = true
        return dot
    }
}
