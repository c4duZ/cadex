import AppKit

/// A long list in a settings page that makes only the rows on screen, and a screenful past each edge.
/// Whole, the Shortcuts page's 377 rows were one Auto Layout system of 85 MB, besides their views
/// (measured 2026-12-25). Every row has its kind's height, so where each one goes is known unbuilt.
@MainActor
final class LazyRows: NSView {
    /// A row: its height, the room above it, and how to make its view.
    struct Row {
        var height: CGFloat
        var above: CGFloat
        var make: @MainActor () -> NSView
        /// The view went out of reach.
        var gone: @MainActor () -> Void = {}
    }

    private let rows: [Row]
    private let tops: [CGFloat]
    private var shown: [Int: NSView] = [:]

    init(_ rows: [Row]) {
        self.rows = rows
        var y: CGFloat = 0
        var tops: [CGFloat] = []
        for (i, row) in rows.enumerated() {
            y += i == 0 ? 0 : row.above
            tops.append(y)
            y += row.height
        }
        self.tops = tops
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        heightAnchor.constraint(equalToConstant: y).isActive = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("LazyRows is created in code") }

    override var isFlipped: Bool { true }
    /// How many rows have a view now.
    var made: Int { shown.count }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        NotificationCenter.default.removeObserver(self)
        guard window != nil, let clip = enclosingScrollView?.contentView else { return }
        clip.postsBoundsChangedNotifications = true
        clip.postsFrameChangedNotifications = true
        for name in [NSView.boundsDidChangeNotification, NSView.frameDidChangeNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(moved), name: name, object: clip)
        }
        fill()
    }

    @objc private func moved() { fill() }

    override func layout() {
        super.layout()
        fill()
    }

    private func fill() {
        guard let clip = enclosingScrollView?.contentView, bounds.width > 0 else { return }
        let seen = convert(clip.bounds, from: clip)
        let reach = seen.insetBy(dx: 0, dy: -seen.height)
        for (i, view) in shown where !touches(i, reach) {
            view.removeFromSuperview()
            shown[i] = nil
            rows[i].gone()
        }
        for i in rows.indices where touches(i, reach) {
            let frame = NSRect(x: 0, y: tops[i], width: bounds.width, height: rows[i].height)
            if let view = shown[i] {
                if view.frame != frame { view.frame = frame }
                continue
            }
            let view = rows[i].make()
            view.translatesAutoresizingMaskIntoConstraints = true
            view.frame = frame
            addSubview(view)
            shown[i] = view
        }
    }

    private func touches(_ i: Int, _ area: NSRect) -> Bool {
        tops[i] < area.maxY && tops[i] + rows[i].height > area.minY
    }
}
