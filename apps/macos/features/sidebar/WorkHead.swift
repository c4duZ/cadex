import AppKit
import Icons
import Strings
import UILooks

/// Over the Work list (components.workSidebar.head): what the list is ("Projects", "Recent") and, at
/// the right, the Board, which left the sidebar's foot with it (the owner, 2026-12-23).
@MainActor
final class WorkHead: NSView {
    typealias H = DesignTokens.WorkSidebar.Head
    let board = WorkHeadButton(.kanban, T("Board", "Quadro"))
    private let label = NSTextField(labelWithString: "")

    init() {
        super.init(frame: .zero)
        label.font = UILooks.font(H.fontSize, weight: H.weight)
        for view in [label, board] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        let middle = -UILooks.pt(H.padding.bottom) / 2
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: UILooks.rowHeight(H.height)),
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: UILooks.pt(H.padding.left)),
            label.centerYAnchor.constraint(equalTo: centerYAnchor, constant: middle),
            board.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -UILooks.pt(H.padding.right)),
            board.centerYAnchor.constraint(equalTo: label.centerYAnchor),
            label.trailingAnchor.constraint(lessThanOrEqualTo: board.leadingAnchor),
        ])
        paint()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("WorkHead is created in code") }

    func say(_ words: String) { if label.stringValue != words { label.stringValue = words } }
    var said: String { label.stringValue }

    func paint() {
        label.textColor = WorkLook.soft
        board.paint()
    }
}

/// A word with its icon that runs a command, lit while its page is open.
@MainActor
final class WorkHeadButton: WorkPressView {
    typealias B = DesignTokens.WorkSidebar.Head.Button
    private let glyph: NSImageView
    private let label: NSTextField
    var lit = false {
        didSet {
            guard lit != oldValue else { return }
            setAccessibilityValue(lit ? T("open", "aberto") : nil)
            paint()
        }
    }

    override var title: String { label.stringValue }

    init(_ icon: Icon, _ words: String) {
        glyph = NSImageView(image: icon.fittedImage(size: UILooks.pt(B.icon)))
        label = NSTextField(labelWithString: words)
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = UILooks.pt(B.radius)
        label.font = UILooks.font(DesignTokens.WorkSidebar.Head.fontSize, weight: DesignTokens.WorkSidebar.Head.weight)
        let stack = NSStackView(views: [glyph, label])
        stack.spacing = UILooks.pt(B.gap)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: UILooks.rowHeight(B.height)),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: UILooks.pt(B.padding.left)),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -UILooks.pt(B.padding.right)),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        speak(words)
        paint()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("WorkHeadButton is created in code") }

    override func paint() {
        layer?.backgroundColor = lit ? WorkLook.veil(WorkLook.V.selected).cgColor : hovering ? WorkLook.veil(WorkLook.V.hover).cgColor : nil
        let color = lit || hovering ? DesignTokens.Color.textPrimary : WorkLook.soft
        label.textColor = color
        glyph.contentTintColor = color
    }
}
