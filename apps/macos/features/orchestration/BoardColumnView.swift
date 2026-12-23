import AppKit
import StateGlyph
import Strings
import UILooks

/// A column of the board: the state, how many, and its cards; with none, a sentence in their place.
@MainActor
final class BoardColumnView: NSView {
    typealias H = BD.ColumnHead
    let column: BoardColumns.Column
    private(set) var cards: [BoardCardView] = []
    private let glyph: StateGlyphView
    private let title: NSTextField
    private let count: NSTextField
    private let none: NSTextField

    init(_ column: BoardColumns.Column) {
        self.column = column
        glyph = StateGlyphView(size: DesignTokens.Pane.Header.glyph, state: column.state)
        title = LineLook.label(UILooks.font(DesignTokens.FontSize.body, weight: DesignTokens.FontWeight.semibold))
        count = LineLook.label(UILooks.font(DesignTokens.FontSize.body))
        none = LineLook.label(UILooks.font(H.empty))
        super.init(frame: .zero)
        title.stringValue = column.title
        none.stringValue = column.none
        [glyph, title, count, none].forEach(addSubview)
        paint()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("BoardColumnView is created in code") }

    override var isFlipped: Bool { true }

    /// `says`: whether an empty column says so (not on a board with no agent at all, whose head does).
    func show(_ next: [BoardCardView], says: Bool) {
        if count.stringValue != "\(next.count)" { count.stringValue = "\(next.count)" }
        none.isHidden = !next.isEmpty || !says
        guard next.map(ObjectIdentifier.init) != cards.map(ObjectIdentifier.init) else { return }
        for card in cards where !next.contains(where: { $0 === card }) && card.superview === self { card.removeFromSuperview() }
        for card in next where card.superview !== self { addSubview(card) }
        cards = next
        needsLayout = true
    }

    func paint() {
        title.textColor = DesignTokens.Color.textPrimary
        for label in [count, none] { label.textColor = LineLook.soft }
        glyph.needsLayout = true
    }

    private var head: CGFloat { UILooks.rowHeight(H.height) }
    private var gap: CGFloat { UILooks.rowHeight(BD.Column.gap) }

    var height: CGFloat { head + gap + (cards.isEmpty ? BoardLook.saysRoom : CGFloat(cards.count) * (BoardLook.height + gap) - gap) }

    override func layout() {
        super.layout()
        let side = UILooks.pt(H.side), between = UILooks.pt(BD.Column.Header.gap), inset = UILooks.labelInset
        let mark = UILooks.pt(DesignTokens.Pane.Header.glyph), halo = glyph.intrinsicContentSize.width
        glyph.frame = NSRect(x: side + (mark - halo) / 2, y: (head - halo) / 2, width: halo, height: halo)
        func put(_ label: NSTextField, x: CGFloat, y: CGFloat, room: CGFloat) -> CGFloat {
            let height = label.intrinsicContentSize.height, width = min(LineLook.width(label), bounds.width - x + inset)
            label.frame = NSRect(x: x - inset, y: y + ((room - height) / 2).rounded(), width: width, height: height)
            return x + width - inset * 2
        }
        let end = put(title, x: side + mark + between, y: 0, room: head)
        _ = put(count, x: end + between, y: 0, room: head)
        _ = put(none, x: side, y: head + gap, room: BoardLook.saysRoom)
        for (index, card) in cards.enumerated() {
            card.frame = NSRect(x: 0, y: head + gap + CGFloat(index) * (BoardLook.height + gap), width: bounds.width, height: BoardLook.height)
        }
    }
}
