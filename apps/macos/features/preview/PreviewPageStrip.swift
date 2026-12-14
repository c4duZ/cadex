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
    private var tabs: [PreviewPageTab] = []
    private var plus: NSButton?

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
        tabs = items.enumerated().map { index, item in
            PreviewPageTab(item, closable: items.count > 1, select: { [weak self] in self?.onSelect?(index) },
                           close: { [weak self] in self?.onClose?(index) })
        }
        tabs.forEach(row.addArrangedSubview)
        let plus = PreviewBar.icon(.plus, T("New Page", "Nova página"))
        plus.target = self
        plus.action = #selector(newPressed)
        row.addArrangedSubview(plus)
        self.plus = plus
        fitTabs()
    }

    override func layout() {
        fitTabs()
        super.layout()
    }

    /// One width for every tab, as a browser's: the most when there is room, all shrinking
    /// together down to the least (each tab took its title's width, the owner, 2026-12-14).
    private func fitTabs() {
        guard !tabs.isEmpty else { return }
        let plusWidth = plus?.fittingSize.width ?? 0
        let gaps = row.spacing * CGFloat(tabs.count) + row.edgeInsets.left + row.edgeInsets.right
        let room = (bounds.width - plusWidth - gaps) / CGFloat(tabs.count)
        let width = max(UILooks.pt(P.tabMinWidth), min(UILooks.pt(P.tabMaxWidth), room.rounded(.down)))
        for tab in tabs where tab.width.constant != width { tab.width.constant = width }
    }

    @objc private func newPressed() { onNew?() }
}

/// One page's tab in the strip.
@MainActor
private final class PreviewPageTab: NSView {
    typealias P = DesignTokens.Preview.Pages
    private let select: () -> Void
    /// Set by the strip: every tab the same (PreviewPageStrip.fitTabs).
    lazy var width = widthAnchor.constraint(equalToConstant: UILooks.pt(P.tabMaxWidth))
    private let closable: Bool

    init(_ item: PreviewPageStrip.Item, closable: Bool, select: @escaping () -> Void, close: @escaping () -> Void) {
        self.select = select
        self.closable = closable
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
        stack.alignment = .centerY
        stack.edgeInsets = NSEdgeInsets(top: 0, left: UILooks.pt(P.tabPadding.left), bottom: 0, right: UILooks.pt(P.tabPadding.right) / 2)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        // The × at the end, the title taking the room left: the tab is the strip's width, not the title's.
        label.setContentHuggingPriority(.defaultLow, for: .horizontal)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor), stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            // Centered on the tab, not stretched over it: stretched, the text sat at the top.
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
            heightAnchor.constraint(equalToConstant: UILooks.pt(P.height - P.gap * 4)),
            width,
        ])
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    private var closeAction: (() -> Void)?
    @objc private func closePressed() { closeAction?() }

    override func mouseDown(with event: NSEvent) { select() }

    /// The middle button closes the tab, as in a browser and in the app's tab bar (the owner,
    /// 2026-12-14: "mouse3 does not close the tab"); the last page stays, as with its ×.
    override func otherMouseUp(with event: NSEvent) {
        guard event.buttonNumber == 2, closable, bounds.contains(convert(event.locationInWindow, from: nil)) else {
            return super.otherMouseUp(with: event)
        }
        closeAction?()
    }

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
