import AppKit
import Menus
import UILooks

/// A box of the board that runs `onPress` on a click.
@MainActor
final class BoardBox: NSView {
    var onPress: (() -> Void)?
    /// The right click's entries, given by the app (each runs a command or the same thing as a click);
    /// cards and rows had none (UX audit, 2026-11-18).
    var rightMenu: (() -> [MenuEntry])?
    override func rightMouseDown(with event: NSEvent) {
        guard let entries = rightMenu?(), !entries.isEmpty else { return super.rightMouseDown(with: event) }
        PopupMenu.show(entries, at: convert(event.locationInWindow, from: nil), in: self)
    }
    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    override func resetCursorRects() { if onPress != nil { addCursorRect(bounds, cursor: .pointingHand) } }
    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) {
        if bounds.contains(convert(event.locationInWindow, from: nil)) { onPress?() }
    }

    func hold(_ content: NSView, padding: NSEdgeInsets) {
        content.translatesAutoresizingMaskIntoConstraints = false
        addSubview(content)
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: leadingAnchor, constant: UILooks.pt(padding.left)),
            content.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -UILooks.pt(padding.right)),
            content.topAnchor.constraint(equalTo: topAnchor, constant: UILooks.pt(padding.top)),
            content.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -UILooks.pt(padding.bottom)),
        ])
    }
}

/// The board's page: the filters' row on top, then the columns in a scroll view, four side by
/// side on a wide window, two on a medium one, one on a narrow one (components.board.minColumn).
/// The columns are always there and always one width, with no card, one or many (the owner,
/// 2026-12-23), so they are placed by hand.
@MainActor
final class BoardPage: NSView {
    /// Esc: leave the board (BoardActions.back).
    var onEscape: () -> Void = {}
    /// It came into sight (its tab, its project), or went.
    var onSight: (Bool) -> Void = { _ in }
    override var acceptsFirstResponder: Bool { true }
    override func cancelOperation(_ sender: Any?) { onEscape() }
    private let bar = BoardWrap()
    private let scroll = NSScrollView()
    private let content = BoardContent()
    let columns = BoardColumns.Column.allCases.map { BoardColumnView($0) }

    override init(frame: NSRect) {
        super.init(frame: frame)
        typealias F = BD.Filters
        bar.gap = UILooks.pt(F.gap)
        bar.padding = F.padding
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.documentView = content
        columns.forEach(content.addSubview)
        for view in [bar, scroll] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            bar.leadingAnchor.constraint(equalTo: leadingAnchor), bar.trailingAnchor.constraint(equalTo: trailingAnchor),
            bar.topAnchor.constraint(equalTo: topAnchor),
            scroll.leadingAnchor.constraint(equalTo: leadingAnchor), scroll.trailingAnchor.constraint(equalTo: trailingAnchor),
            scroll.topAnchor.constraint(equalTo: bar.bottomAnchor), scroll.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("BoardPage is created in code") }

    override var isFlipped: Bool { true }
    var inSight: Bool { window != nil && !isHiddenOrHasHiddenAncestor }
    override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); onSight(inSight) }
    override func viewDidHide() { super.viewDidHide(); onSight(false) }
    override func viewDidUnhide() { super.viewDidUnhide(); onSight(inSight) }

    func setBar(left: [NSView], right: [NSView]) { bar.set(left: left, right: right) }

    override func layout() {
        super.layout()
        arrange()
    }

    /// The columns in rows, each row as tall as its tallest column. The scroll stays where it was.
    func arrange() {
        let pad = BD.padding, gap = UILooks.pt(BD.columnGap), minimum = UILooks.pt(BD.minColumn)
        let left = UILooks.pt(pad.left), width = scroll.contentView.bounds.width - left - UILooks.pt(pad.right)
        guard width > 0 else { return }
        let count = width >= minimum * 4 + gap * 3 ? 4 : width >= minimum * 2 + gap ? 2 : 1
        let each = ((width - gap * CGFloat(count - 1)) / CGFloat(count)).rounded(.down)
        var y = UILooks.pt(pad.top)
        for start in stride(from: 0, to: columns.count, by: count) {
            let row = columns[start..<min(start + count, columns.count)]
            let tall = row.map(\.height).max() ?? 0
            for (index, column) in row.enumerated() {
                column.frame = NSRect(x: left + CGFloat(index) * (each + gap), y: y, width: each, height: tall)
            }
            y += tall + gap * 2
        }
        let size = NSSize(width: scroll.contentView.bounds.width, height: y - gap * 2 + UILooks.pt(pad.bottom))
        guard content.frame.size != size else { return }
        content.setFrameSize(size)
        // Fewer cards than the place scrolled to: back to where there are some.
        let clip = scroll.contentView, kept = clip.constrainBoundsRect(clip.bounds).origin
        if kept != clip.bounds.origin { clip.scroll(to: kept); scroll.reflectScrolledClipView(clip) }
    }
}

/// The scroll view's document, top-down.
final class BoardContent: NSView {
    override var isFlipped: Bool { true }
}

/// The filters' row: the pills from the left and the buttons at the right, on one line when they
/// fit, the buttons on a line of their own and the pills wrapping on a narrow window.
@MainActor
final class BoardWrap: NSView {
    var gap: CGFloat = 0
    var padding = NSEdgeInsetsZero
    private var left: [NSView] = []
    private var right: [NSView] = []
    private var height: CGFloat = 0
    override var isFlipped: Bool { true }
    override var intrinsicContentSize: NSSize { NSSize(width: NSView.noIntrinsicMetric, height: height) }

    func set(left: [NSView], right: [NSView]) {
        subviews.forEach { $0.removeFromSuperview() }
        self.left = left
        self.right = right
        (left + right).forEach { $0.translatesAutoresizingMaskIntoConstraints = true; addSubview($0) }
        needsLayout = true
    }

    override func layout() {
        super.layout()
        let start = UILooks.pt(padding.left), inner = bounds.width - UILooks.pt(padding.left + padding.right)
        guard inner > 0 else { return }
        let line = (left + right).map(\.fittingSize.height).max() ?? 0
        let rightWidth = width(right)
        var y = UILooks.pt(padding.top)
        if width(left) + gap * 2 + rightWidth <= inner {
            _ = flow(right, from: start + inner - rightWidth, y: y, line: line, inner: inner)
        } else {
            // The buttons first, on their own line at the right; wider than the page (320 pt, or a
            // large zoom), they wrap too: Close was cut at the left edge (2026-12-23).
            y = flow(right, from: start + max(inner - rightWidth, 0), y: y, line: line, inner: inner) + line + gap
        }
        let total = flow(left, from: start, y: y, line: line, inner: inner) + line + UILooks.pt(padding.bottom)
        if total != height {
            height = total
            invalidateIntrinsicContentSize()
        }
    }

    private func width(_ views: [NSView]) -> CGFloat {
        views.reduce(0) { $0 + $1.fittingSize.width } + gap * CGFloat(max(views.count - 1, 0))
    }

    /// The views in a line from `from`, going on under it when they do not fit; the last line's y.
    private func flow(_ views: [NSView], from: CGFloat, y: CGFloat, line: CGFloat, inner: CGFloat) -> CGFloat {
        let start = UILooks.pt(padding.left)
        var x = from, y = y
        for view in views {
            let size = view.fittingSize
            if x > start, x + size.width > start + inner + 0.5 { x = start; y += line + gap }
            view.frame = CGRect(x: x, y: y + (line - size.height) / 2, width: min(size.width, inner), height: size.height)
            x += size.width + gap
        }
        return y
    }
}
