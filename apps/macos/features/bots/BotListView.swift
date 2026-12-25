import AppKit
import Icons
import StateGlyph
import UILooks

/// The bot's list on the page. A table, so seven days of lines cost what is in sight.
@MainActor
final class BotListView: NSView, NSTableViewDataSource, NSTableViewDelegate {
    private let open: (BotTarget) -> Void
    private let table = BotTable()
    private(set) var items: [BotListItem] = []

    init(open: @escaping (BotTarget) -> Void) {
        self.open = open
        super.init(frame: .zero)
        let column = NSTableColumn(identifier: .init("line"))
        column.resizingMask = .autoresizingMask
        table.addTableColumn(column)
        table.headerView = nil
        table.style = .plain
        table.backgroundColor = .clear
        table.selectionHighlightStyle = .none
        table.intercellSpacing = .zero
        table.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
        table.dataSource = self
        table.delegate = self
        table.target = self
        table.action = #selector(clicked)
        let scroll = NSScrollView()
        scroll.documentView = table
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.automaticallyAdjustsContentInsets = false
        scroll.contentInsets = NSEdgeInsets(top: 0, left: 0, bottom: UILooks.pt(BotLook.inset), right: 0)
        scroll.frame = bounds
        scroll.autoresizingMask = [.width, .height]
        addSubview(scroll)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("BotListView is created in code") }

    /// A line that only says something new is written in place: the scroll and the rest stay.
    func show(_ new: [BotListItem]) {
        guard new != items else { return }
        let same = new.count == items.count && zip(new, items).allSatisfy { Self.key($0) == Self.key($1) }
        let changed = same ? IndexSet(new.indices.filter { new[$0] != items[$0] }) : []
        items = new
        guard same else { return table.reloadData() }
        for row in changed {
            guard case .row(let line) = new[row] else { continue }
            (table.view(atColumn: 0, row: row, makeIfNecessary: false) as? BotListCell)?.show(line)
        }
    }

    private static func key(_ item: BotListItem) -> String {
        switch item { case .heading(let words): "heading " + words; case .row(let row): row.id }
    }

    @objc private func clicked() { press(table.clickedRow) }
    private func press(_ row: Int) {
        guard items.indices.contains(row), case .row(let line) = items[row], let target = line.target else { return }
        open(target)
    }

    func numberOfRows(in tableView: NSTableView) -> Int { items.count }
    func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat {
        if case .heading = items[row] { return UILooks.rowHeight(BotLook.heading) }
        return UILooks.rowHeight(BotLook.line)
    }
    func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool { false }
    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        switch items[row] {
        case .heading(let words):
            let id = NSUserInterfaceItemIdentifier("heading")
            let cell = tableView.makeView(withIdentifier: id, owner: nil) as? BotHeadingCell ?? BotHeadingCell()
            cell.identifier = id
            cell.label.stringValue = words
            return cell
        case .row(let line):
            let id = NSUserInterfaceItemIdentifier("row")
            let cell = tableView.makeView(withIdentifier: id, owner: nil) as? BotListCell ?? BotListCell()
            cell.identifier = id
            cell.press = { [weak self] in if let target = line.target { self?.open(target) } }
            cell.show(line)
            return cell
        }
    }
}

/// Its presses are the lines'; the window is not dragged by it.
private final class BotTable: NSTableView {
    override var mouseDownCanMoveWindow: Bool { false }
}

@MainActor
private final class BotHeadingCell: NSView {
    let label = LineLook.label(UILooks.monospacedDigits(DesignTokens.FontSize.meta, weight: DesignTokens.FontWeight.semibold))

    init() {
        super.init(frame: .zero)
        label.textColor = LineLook.soft
        addSubview(label)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("BotHeadingCell is created in code") }

    override var isFlipped: Bool { true }
    override func layout() {
        super.layout()
        let side = UILooks.pt(BotLook.inset + DesignTokens.Radius.pane), tall = ceil(label.intrinsicContentSize.height)
        label.frame = NSRect(x: side, y: bounds.height - tall - UILooks.pt(DesignTokens.Radius.chip), width: max(0, bounds.width - side * 2), height: tall)
    }
}

/// A line of the list: its state or the robot, the name, the time at the right, what it says under.
@MainActor
final class BotListCell: NSView {
    var press: () -> Void = {}
    private let face = NSView()
    private let glyph = StateGlyphView(size: DesignTokens.StateGlyph.sizes[1])
    private let icon = NSImageView(image: Icon.robot.fittedImage(size: UILooks.pt(DesignTokens.WorkSidebar.Row.icon)))
    private let name = LineLook.label(BotLook.name)
    private let time = LineLook.label(UILooks.monospacedDigits(DesignTokens.FontSize.meta))
    private let says = LineLook.label(UILooks.monospacedDigits(DesignTokens.FontSize.meta))
    private var opens = false

    init() {
        super.init(frame: .zero)
        face.wantsLayer = true
        face.layer?.cornerRadius = UILooks.pt(DesignTokens.Radius.row)
        addSubview(face)
        [glyph, icon, name, time, says].forEach(face.addSubview)
        time.textColor = LineLook.soft
        says.textColor = LineLook.soft
        icon.contentTintColor = LineLook.soft
        setAccessibilityElement(true)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("BotListCell is created in code") }

    override var isFlipped: Bool { true }

    func show(_ line: BotListItem.Row) {
        glyph.isHidden = line.state == nil
        icon.isHidden = line.state != nil
        glyph.state = line.state
        name.attributedStringValue = BotLook.words(line.name, line.rest)
        time.stringValue = line.time
        says.stringValue = LineLook.oneLine(line.says)
        says.toolTip = line.says
        opens = line.target != nil
        setAccessibilityRole(opens ? .button : .staticText)
        setAccessibilityLabel([line.name, line.rest, line.time, line.says].filter { !$0.isEmpty }.joined(separator: ", "))
        needsLayout = true
    }

    override func layout() {
        super.layout()
        let side = UILooks.pt(BotLook.inset), pad = UILooks.pt(DesignTokens.Radius.pane), mark = UILooks.pt(DesignTokens.StateGlyph.sizes[3])
        face.frame = NSRect(x: side, y: 0, width: min(max(0, bounds.width - side * 2), UILooks.pt(BotLook.column)), height: bounds.height - DesignTokens.Stroke.hairline)
        let high = ceil(name.intrinsicContentSize.height), low = ceil(says.intrinsicContentSize.height), top = (face.bounds.height - high - low) / 2
        // The face is not flipped: its lines are placed from the bottom.
        let first = face.bounds.height - top - high, start = pad + mark + UILooks.pt(DesignTokens.Radius.row)
        for view in [glyph, icon] as [NSView] {
            let size = view.intrinsicContentSize
            view.frame = NSRect(x: pad + (mark - size.width) / 2, y: first + (high - size.height) / 2, width: size.width, height: size.height)
        }
        let wide = LineLook.width(time)
        time.frame = NSRect(x: face.bounds.width - pad - wide, y: first, width: wide, height: high)
        name.frame = NSRect(x: start, y: first, width: max(0, time.frame.minX - start - pad), height: high)
        says.frame = NSRect(x: start, y: first - low, width: max(0, face.bounds.width - pad - start), height: low)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
    }
    override func mouseEntered(with event: NSEvent) { if opens { face.layer?.backgroundColor = LineLook.veil(DesignTokens.Opacity.veilHover).cgColor } }
    override func mouseExited(with event: NSEvent) { face.layer?.backgroundColor = nil }
    override func prepareForReuse() { super.prepareForReuse(); face.layer?.backgroundColor = nil }
    override func accessibilityPerformPress() -> Bool { press(); return opens }
}
