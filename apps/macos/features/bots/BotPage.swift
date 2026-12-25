import AppKit
import UILooks

/// A page of the bots': the head and what is under it.
@MainActor
final class BotPage: NSView {
    private let head: BotHead

    init(head: BotHead) {
        self.head = head
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = DesignTokens.Color.bgWindow.cgColor
        head.translatesAutoresizingMaskIntoConstraints = false
        addSubview(head)
        NSLayoutConstraint.activate([head.topAnchor.constraint(equalTo: topAnchor), head.leadingAnchor.constraint(equalTo: leadingAnchor), head.trailingAnchor.constraint(equalTo: trailingAnchor)])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("BotPage is created in code") }

    private(set) var body: NSView?
    func show(_ view: NSView) {
        guard view !== body else { return }
        body?.removeFromSuperview()
        body = view
        view.translatesAutoresizingMaskIntoConstraints = false
        addSubview(view)
        NSLayoutConstraint.activate([view.topAnchor.constraint(equalTo: head.bottomAnchor), view.bottomAnchor.constraint(equalTo: bottomAnchor),
                                     view.leadingAnchor.constraint(equalTo: leadingAnchor), view.trailingAnchor.constraint(equalTo: trailingAnchor)])
    }
}
