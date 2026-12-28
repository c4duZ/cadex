import AppKit
import Icons
import StateGlyph
import UILooks

/// A small button inside a project's line, there only under the pointer (its page, the fold, a new
/// terminal): an icon in a square that lights by itself (components.workSidebar.row.action).
@MainActor
final class WorkAct: WorkPressView {
    typealias A = DesignTokens.WorkSidebar.Row.Action
    private let glyph = NSImageView()
    private let size: CGFloat
    private var icon: Icon?

    init(_ icon: Icon, size: CGFloat, _ words: String) {
        self.size = size
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = UILooks.pt(A.radius)
        glyph.translatesAutoresizingMaskIntoConstraints = false
        addSubview(glyph)
        translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: UILooks.pt(A.size)), heightAnchor.constraint(equalToConstant: UILooks.pt(A.size)),
            glyph.centerXAnchor.constraint(equalTo: centerXAnchor), glyph.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        isHidden = true
        show(icon, words)
        paint()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("WorkAct is created in code") }

    func show(_ icon: Icon, _ words: String) {
        guard icon != self.icon || words != toolTip ?? "" else { return }
        if icon != self.icon { glyph.image = icon.fittedImage(size: UILooks.pt(size)) }
        self.icon = icon
        toolTip = words
        speak(words)
    }

    override func paint() {
        layer?.backgroundColor = hovering ? WorkLook.veil(WorkLook.V.selected).cgColor : nil
        glyph.contentTintColor = hovering ? DesignTokens.Color.textPrimary : WorkLook.soft
    }
}

/// A word that acts, at the end of a line that heads others: there only under the pointer ("Clear").
@MainActor
final class WorkWordAct: WorkPressView {
    private let label = WorkLook.lineLabel(UILooks.font(DesignTokens.WorkSidebar.Terminal.says))

    init() {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        label.setContentCompressionResistancePriority(.required, for: .horizontal)
        label.setContentHuggingPriority(.required, for: .horizontal)
        NSLayoutConstraint.activate([label.leadingAnchor.constraint(equalTo: leadingAnchor), label.trailingAnchor.constraint(equalTo: trailingAnchor),
                                     label.topAnchor.constraint(equalTo: topAnchor), label.bottomAnchor.constraint(equalTo: bottomAnchor)])
        isHidden = true
        label.isHidden = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("WorkWordAct is created in code") }

    override var title: String { label.stringValue }
    func show(_ words: String) {
        guard words != label.stringValue else { return }
        label.stringValue = words
        label.isHidden = words.isEmpty
        speak(words)
    }

    override func paint() { label.textColor = hovering ? DesignTokens.Color.textPrimary : WorkLook.soft }
}

/// A folded project at a glance (components.workSidebar.beads): a knot per terminal, in the rows'
/// order; past the most that fit, the ones that matter most.
@MainActor
final class WorkBeads: NSView {
    typealias B = DesignTokens.WorkSidebar.Beads
    private(set) var states: [GlyphState?] = []

    func show(_ next: [GlyphState?]) {
        guard next != states else { return }
        states = next
        // The same knots take the new states, so a ring that spins keeps spinning.
        if subviews.count == next.count, zip(subviews, next).allSatisfy({ ($0 is StateGlyphView) == ($1 != nil) }) {
            for (view, state) in zip(subviews, next) { (view as? StateGlyphView)?.state = state }
            return
        }
        subviews = next.map { state in
            if let state { return StateGlyphView(size: B.size, state: state) }
            let dot = NSView()
            dot.wantsLayer = true
            dot.layer?.cornerRadius = UILooks.pt(B.dot) / 2
            return dot
        }
        paint()
        invalidateIntrinsicContentSize()
        needsLayout = true
    }

    override var intrinsicContentSize: NSSize {
        let count = CGFloat(states.count)
        return NSSize(width: UILooks.pt(max(0, count * B.size + (count - 1) * B.gap)), height: UILooks.pt(B.size))
    }

    /// Placed by their centers: a glyph's view is wider than the glyph (its halo), and between views
    /// the gap came out twice the design's.
    override func layout() {
        super.layout()
        for (index, view) in subviews.enumerated() {
            let size = view is StateGlyphView ? view.intrinsicContentSize : NSSize(width: UILooks.pt(B.dot), height: UILooks.pt(B.dot))
            let middle = UILooks.pt(CGFloat(index) * (B.size + B.gap) + B.size / 2)
            view.frame = NSRect(origin: NSPoint(x: middle - size.width / 2, y: bounds.midY - size.height / 2), size: size)
        }
    }

    func paint() {
        for view in subviews where !(view is StateGlyphView) { view.layer?.backgroundColor = WorkLook.soft.cgColor }
    }

    /// At most `most`, the urgent ones kept, in the order they are in.
    static func fitting(_ states: [GlyphState?]) -> [GlyphState?] {
        guard states.count > Int(B.most) else { return states }
        let order: [GlyphState?] = [.needs, .failed, .working, .done, .review, .idle, nil]
        let picked = states.indices.sorted { (order.firstIndex(of: states[$0]) ?? 0, $0) < (order.firstIndex(of: states[$1]) ?? 0, $1) }.prefix(Int(B.most))
        return picked.sorted().map { states[$0] }
    }
}

/// An icon in the avatar's square (New Project…, Open Folder…), so the line's name starts where the
/// projects' names start.
@MainActor
final class WorkIconSlot: NSView {
    private let glyph: NSImageView
    var tint: NSColor? { didSet { glyph.contentTintColor = tint } }

    init(_ icon: Icon) {
        glyph = NSImageView(image: icon.fittedImage(size: UILooks.pt(DesignTokens.WorkSidebar.Row.icon)))
        super.init(frame: .zero)
        glyph.translatesAutoresizingMaskIntoConstraints = false
        addSubview(glyph)
        translatesAutoresizingMaskIntoConstraints = false
        let side = UILooks.pt(DesignTokens.WorkSidebar.Avatar.size)
        NSLayoutConstraint.activate([widthAnchor.constraint(equalToConstant: side), heightAnchor.constraint(equalToConstant: side),
                                     glyph.centerXAnchor.constraint(equalTo: centerXAnchor), glyph.centerYAnchor.constraint(equalTo: centerYAnchor)])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("WorkIconSlot is created in code") }
}
