import AppKit
import UILooks
import Themes

/// The themes page's grid of cards, two per row, for hundreds of themes:
/// only the rows on screen have card views, reused as the page scrolls
/// (plan 15: a page with every card built at once would weigh on the app).
@MainActor
final class ThemeGrid: NSView {
    static let rowHeight: CGFloat = 62, gap: CGFloat = 10
    var families: [ThemeFamily] = [] { didSet { reloadCards() } }
    var selected: Set<String> = [] { didSet { visible.values.forEach { $0.selected = selected.contains($0.family.id) } } }
    private let onPick: (ThemeFamily) -> Void
    private var visible: [Int: ThemeCard] = [:]
    private var spare: [ThemeCard] = []

    init(onPick: @escaping (ThemeFamily) -> Void) {
        self.onPick = onPick
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("ThemeGrid is created in code") }

    override var isFlipped: Bool { true }

    override var intrinsicContentSize: NSSize {
        let rows = CGFloat((families.count + 1) / 2)
        return NSSize(width: NSView.noIntrinsicMetric, height: max(rows * (Self.rowHeight + Self.gap) - Self.gap, 0))
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        NotificationCenter.default.removeObserver(self)
        guard let clip = enclosingScrollView?.contentView else { return }
        clip.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(scrolled), name: NSView.boundsDidChangeNotification, object: clip)
    }

    override func layout() {
        super.layout()
        placeCards()
    }

    @objc private func scrolled() {
        placeCards()
    }

    private func reloadCards() {
        visible.values.forEach { $0.removeFromSuperview(); spare.append($0) }
        visible = [:]
        invalidateIntrinsicContentSize()
        needsLayout = true
    }

    /// Cards for the rows in view and one row around them; the rest go back
    /// to the spare pile.
    private func placeCards() {
        let width = (bounds.width - Self.gap) / 2
        let shown = visibleRect.insetBy(dx: 0, dy: -(Self.rowHeight + Self.gap))
        let step = Self.rowHeight + Self.gap
        let first = max(Int(shown.minY / step), 0) * 2
        let last = min(Int(shown.maxY / step) * 2 + 1, families.count - 1)
        let wanted = first <= last ? Set(first...last) : []
        for (index, card) in visible where !wanted.contains(index) {
            card.removeFromSuperview()
            spare.append(card)
            visible[index] = nil
        }
        for index in wanted.sorted() {
            let card = visible[index] ?? takeCard()
            if visible[index] == nil || card.family.id != families[index].id {
                card.show(families[index], selected: selected.contains(families[index].id))
            }
            visible[index] = card
            card.frame = NSRect(x: CGFloat(index % 2) * (width + Self.gap), y: CGFloat(index / 2) * step,
                                width: width, height: Self.rowHeight)
        }
    }

    private func takeCard() -> ThemeCard {
        let card = spare.popLast() ?? ThemeCard { [weak self] family in self?.onPick(family) }
        if card.superview == nil { addSubview(card) }
        return card
    }
}

/// One theme in the grid: its window in miniature, the name and the
/// description; outlined when it is the one in use.
final class ThemeCard: NSView {
    private(set) var family: ThemeFamily = .cadexNight
    var selected = false { didSet { updateBorder() } }
    private let onPick: (ThemeFamily) -> Void
    private let miniature = ThemeMiniature()
    private let name = NSTextField(labelWithString: "")
    private let line = NSTextField(labelWithString: "")

    init(onPick: @escaping (ThemeFamily) -> Void) {
        self.onPick = onPick
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 8
        name.font = .systemFont(ofSize: 13, weight: .semibold)
        line.font = .systemFont(ofSize: 11)
        line.lineBreakMode = .byTruncatingTail
        name.lineBreakMode = .byTruncatingTail
        let texts = NSStackView(views: [name, line])
        texts.orientation = .vertical
        texts.alignment = .leading
        texts.spacing = 2
        let row = NSStackView(views: [miniature, texts])
        row.spacing = 12
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            row.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -10),
            row.centerYAnchor.constraint(equalTo: centerYAnchor),
            miniature.widthAnchor.constraint(equalToConstant: 76),
            miniature.heightAnchor.constraint(equalToConstant: 46),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("ThemeCard is created in code") }

    func show(_ family: ThemeFamily, selected: Bool) {
        self.family = family
        name.stringValue = family.name
        line.stringValue = family.description
        name.textColor = SettingsColors.text
        line.textColor = SettingsColors.secondaryText
        miniature.themes = [family.dark, family.light].compactMap { $0 }
        self.selected = selected
        toolTip = family.description
    }

    override func mouseDown(with event: NSEvent) {
        onPick(family)
    }

    private func updateBorder() {
        // The chosen theme as New Task's chosen option (components.newTask.option.selected).
        typealias Option = DesignTokens.NewTask.Option
        layer?.borderColor = (selected ? Option.Selected.border : SettingsColors.border).cgColor
        layer?.backgroundColor = (selected ? Option.Selected.bg : SettingsColors.box).cgColor
        layer?.borderWidth = DesignTokens.Stroke.hairline
    }
}

/// A theme in miniature, in the colors that fill its window: the sidebar's ground with its chosen row,
/// the terminal's ground, the text, the quiet text and the accent. It was four bars, two of them the
/// terminal's green and red, which are green and red in nearly every theme: the cards looked alike
/// (the owner, 2026-12-26: "elas são padronizadas"). Both versions: the dark on the left, the light right.
final class ThemeMiniature: NSView {
    var themes: [Theme] = [] { didSet { needsDisplay = true } }

    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        guard !themes.isEmpty else { return }
        NSGraphicsContext.saveGraphicsState()
        let frame = NSBezierPath(roundedRect: bounds, xRadius: 6, yRadius: 6)
        frame.addClip()
        for (i, theme) in themes.enumerated() {
            NSGraphicsContext.saveGraphicsState()
            // Each version draws the whole window, and shows its half.
            let part = bounds.width / CGFloat(themes.count)
            NSRect(x: CGFloat(i) * part, y: 0, width: part, height: bounds.height).clip()
            draw(theme, in: themes.count == 1 ? bounds : NSRect(x: CGFloat(i) * part, y: 0, width: part, height: bounds.height))
            NSGraphicsContext.restoreGraphicsState()
        }
        NSGraphicsContext.restoreGraphicsState()
        // A theme as dark (or as light) as the card keeps an edge.
        SettingsColors.border.setStroke()
        let edge = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 5.5, yRadius: 5.5)
        edge.lineWidth = 1
        edge.stroke()
    }

    private func draw(_ theme: Theme, in area: NSRect) {
        let look = theme.interface, shell = theme.terminal
        func fill(_ color: RGB, _ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, round: CGFloat = 1.5) {
            color.nsColor.setFill()
            NSBezierPath(roundedRect: NSRect(x: area.minX + x, y: area.minY + y, width: width, height: height), xRadius: round, yRadius: round).fill()
        }
        let side = (area.width * 0.34).rounded()
        fill(shell.background, 0, 0, area.width, area.height, round: 0)
        fill(look.panel, 0, 0, side, area.height, round: 0)
        // The sidebar: the chosen row, with the accent's mark, and two quiet ones.
        fill(look.tabActive, 3, 7, side - 6, 9, round: 2)
        fill(look.accent, 5, 10, 3, 3)
        if side > 20 { fill(look.text, 10, 10, side - 16, 3) }
        // Half a card has a narrow one: its lines keep a width to be read as lines.
        for y in [21, 29] as [CGFloat] { fill(look.secondaryText, 5, y, max(side - 12, 5), 3) }
        // The terminal: the prompt in the accent, the text, a quiet line, the cursor.
        let x = side + 6, room = area.width - side - 12
        fill(look.accent, x, 10, room * 0.25, 3)
        fill(shell.foreground, x + room * 0.25 + 3, 10, room * 0.6, 3)
        fill(shell.foreground, x, 18, room * 0.75, 3)
        fill(look.secondaryText, x, 26, room * 0.5, 3)
        fill(shell.cursor, x, 33, 3, 6, round: 0.5)
    }
}
