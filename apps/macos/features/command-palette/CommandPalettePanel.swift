import AppKit
import UILooks
import Icons

/// The palette window: the field with the list's icon, the rows in
/// sections under it and the footer with the keys, at the top of the app
/// window, in the theme's colors (docs/spec/command-palette.md). Made once
/// and reused, so ⌘K shows it in the same frame.
final class CommandPalettePanel: NSPanel, NSTextFieldDelegate, NSTableViewDataSource, NSTableViewDelegate {
    // The approved proposal's measures (scratchpad ux2/index.html, `.pal`, 2026-11-18): 600 wide,
    // the field 52 in 16, rows of 9 + a 13 line + 9 and 2 apart (40; 52 with a second line).
    static var width: CGFloat { UILooks.pt(600) }
    static var rowHeight: CGFloat { UILooks.rowHeight(40) }
    static var twoLineHeight: CGFloat { UILooks.rowHeight(52) }
    static var headerHeight: CGFloat { UILooks.rowHeight(28) }
    static var listMaxHeight: CGFloat { UILooks.pt(420) }
    private static var fieldHeight: CGFloat { UILooks.rowHeight(52) }
    private static var footerHeight: CGFloat { UILooks.rowHeight(36) }
    /// The footer for the list shown (a source can go without, ⌘J).
    var footerShown = true {
        didSet {
            footer.isHidden = !footerShown
            bottomLine.isHidden = !footerShown
            footerSpace?.constant = footerShown ? -Self.footerHeight : 0
        }
    }
    private var footerSpace: NSLayoutConstraint?

    var onQuery: ((String) -> Void)?
    var onChoose: ((Int, PaletteChoice) -> Void)?
    var onDismiss: (() -> Void)?
    var style = PaletteStyle.system { didSet { applyStyle() } }

    private let background = NSView()
    private let fieldIcon = NSImageView()
    private let field = NSTextField()
    private let table = PaletteTable()
    /// The footer's keys shown, rebuilt only when they change (not at every key typed).
    private var shownHints: [PaletteHint]?
    private let scroll = NSScrollView()
    private let emptyLabel = NSTextField(labelWithString: "")
    /// A short note from the source on the right of the field ("Indexando…").
    private let statusLabel = NSTextField(labelWithString: "")
    private let topLine = NSView()
    /// The source's sentence under the field (the account switch: what choosing does).
    private let hintLabel = NSTextField(wrappingLabelWithString: "")
    private var scrollUnderLine: NSLayoutConstraint?
    private var scrollUnderHint: NSLayoutConstraint?
    private var hintHeight: CGFloat { hintLabel.isHidden ? 0 : ceil(hintLabel.intrinsicContentSize.height) + 12 }
    private let bottomLine = NSView()
    private let footer = PaletteFooterView()
    private var items: [PaletteItem] = []
    private var rows: [PaletteRows.Row] = []

    var query: String { field.stringValue }

    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: Self.width, height: 120),
                   styleMask: [.borderless], backing: .buffered, defer: true)
        isFloatingPanel = true
        acceptsMouseMovedEvents = true
        backgroundColor = .clear
        isOpaque = false
        hasShadow = true
        // The arrows move the choice, not Tab: AppKit worked the Tab order out again for every row
        // of every letter, half of the list's drawing time (2026-12-25).
        autorecalculatesKeyViewLoop = false
        buildContent()
        applyStyle()
    }

    override var canBecomeKey: Bool { true }
    /// The pointer's moves, read here: the list's own tracking area never got them (logged on
    /// 2026-11-18: the panel had every move, the table none), so no row lit under the mouse.
    override func sendEvent(_ event: NSEvent) {
        if event.type == .mouseMoved { table.pointerMoved(event) }
        super.sendEvent(event)
    }

    override func resignKey() {
        super.resignKey()
        // Clicking outside closes without running (docs/spec/command-palette.md).
        if isVisible { onDismiss?() }
    }

    /// The list's width: the palette's, or the source's own (⌘J).
    var listWidth: CGFloat = CommandPalettePanel.width

    func show(over parent: NSWindow) {
        let frame = parent.frame
        var own = self.frame
        own.size.width = listWidth
        setFrame(own, display: false)
        setFrameTopLeftPoint(NSPoint(x: frame.midX - listWidth / 2, y: frame.maxY - 56))
        // In already sized to its list (the controller prepares it first), fading in quickly: it
        // appeared at the last list's height and then jumped (the owner, 2026-11-18).
        alphaValue = 0
        // The window may have turned translucent or solid since the last opening.
        Glass.dress(background, style.background)
        makeKeyAndOrderFront(nil)
        // A test instance in the background (CADEX_BACKGROUND, main.swift) is never active: the
        // panel hid itself with the app, and its captures (the strong glass, 2026-11-24) had none.
        if ProcessInfo.processInfo.environment["CADEX_BACKGROUND"] == "1" {
            hidesOnDeactivate = false
            orderFrontRegardless()
        }
        makeFirstResponder(field)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = Self.fadeIn
            animator().alphaValue = 1
        }
    }

    /// The fade in on opening, and the height following the list while typing.
    static let fadeIn: TimeInterval = 0.12
    static let resize: TimeInterval = 0.1

    /// The row under a moving pointer becomes the chosen one, without scrolling the list.
    private func hover(_ row: Int) {
        guard row != table.selectedRow, row < rows.count, case .item = rows[row] else { return }
        table.selectRowIndexes([row], byExtendingSelection: false)
    }

    /// A new source: empty field, its placeholder and icon, and its first list.
    func prepare(placeholder: String, emptyText: String, icon: Icon) {
        field.stringValue = ""
        setLook(placeholder: placeholder, emptyText: emptyText, icon: icon)
        statusLabel.stringValue = ""
        onQuery?("")
    }

    /// The list on screen changed without a new field (a prefix typed).
    /// The empty list's words for the text typed now (the source's idle words when nothing is).
    func setEmptyText(_ text: String) { emptyLabel.stringValue = text }

    /// The source's sentence under the field, or none.
    func setHint(_ text: String?) {
        hintLabel.stringValue = text ?? ""
        hintLabel.isHidden = text == nil
        hintLabel.preferredMaxLayoutWidth = listWidth - 32
        scrollUnderLine?.isActive = text == nil
        scrollUnderHint?.isActive = text != nil
    }

    func setLook(placeholder: String, emptyText: String, icon: Icon) {
        field.placeholderAttributedString = NSAttributedString(string: placeholder, attributes: [
            .font: UILooks.font(16), .foregroundColor: style.secondaryText.withAlphaComponent(0.8),
        ])
        emptyLabel.stringValue = emptyText
        fieldIcon.image = icon.image(size: 16)
    }

    func show(items newItems: [PaletteItem], status: String?, hints: [PaletteHint]) {
        statusLabel.stringValue = status ?? ""
        let heights = rows.map(height(of:))
        items = newItems
        rows = PaletteRows.rows(for: newItems)
        updateRows(from: heights)
        emptyLabel.isHidden = !items.isEmpty
        if hints != shownHints {
            footer.show(hints, style: style)
            shownHints = hints
        }
        if let first = rows.firstIndex(where: { if case .item = $0 { true } else { false } }) {
            table.selectRowIndexes([first], byExtendingSelection: false)
        }
        table.scrollRowToVisible(0)
        resizeToFit()
    }

    /// The new list written over the rows on screen. A reload took every row down and built it again
    /// at each letter, with its Tab order: 20 ms of a stopped app (2026-12-25).
    private func updateRows(from heights: [CGFloat]) {
        guard !heights.isEmpty, !rows.isEmpty else { return table.reloadData() }
        table.noteNumberOfRowsChanged()
        let changed = IndexSet(rows.indices.prefix(heights.count).filter { heights[$0] != height(of: rows[$0]) })
        if !changed.isEmpty {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0
                table.noteHeightOfRows(withIndexesChanged: changed)
            }
        }
        var other = IndexSet()
        table.enumerateAvailableRowViews { rowView, row in
            guard row >= 0, row < self.rows.count else { return }
            switch (self.rows[row], rowView.view(atColumn: 0)) {
            case (.item(let index), let view as PaletteRowView): view.show(self.items[index], style: self.style, selected: self.table.selectedRow == row)
            case (.header(let title), let view as PaletteHeaderView): view.show(title, style: self.style)
            default: other.insert(row)
            }
        }
        if !other.isEmpty { table.reloadData(forRowIndexes: other, columnIndexes: [0]) }
    }

    // MARK: Layout

    private func buildContent() {
        background.wantsLayer = true
        background.layer?.cornerRadius = 14
        background.layer?.cornerCurve = .continuous
        background.layer?.masksToBounds = true
        background.layer?.borderWidth = 1
        contentView = background

        field.font = UILooks.font(16)
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.delegate = self

        table.addTableColumn(NSTableColumn(identifier: .init("item")))
        table.headerView = nil
        table.backgroundColor = .clear
        table.intercellSpacing = .zero
        // The default (inset) style pads the list, which pushed the last row
        // out of the panel sized for its rows.
        table.style = .plain
        table.selectionHighlightStyle = .regular
        table.dataSource = self
        table.delegate = self
        table.target = self
        table.action = #selector(rowClicked)
        table.onHover = { [weak self] row in self?.hover(row) }
        scroll.documentView = table
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay
        scroll.automaticallyAdjustsContentInsets = false
        emptyLabel.isHidden = true
        emptyLabel.font = UILooks.font(13)
        statusLabel.font = UILooks.font(12)
        statusLabel.alignment = .right
        statusLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        for line in [topLine, bottomLine] { line.wantsLayer = true }

        let bottomLineToBottom = bottomLine.bottomAnchor.constraint(equalTo: background.bottomAnchor, constant: -Self.footerHeight)
        footerSpace = bottomLineToBottom
        hintLabel.font = UILooks.font(12)
        hintLabel.isHidden = true
        for view in [fieldIcon, field, statusLabel, topLine, hintLabel, scroll, emptyLabel, bottomLine, footer] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            background.addSubview(view)
        }
        NSLayoutConstraint.activate([
            fieldIcon.leadingAnchor.constraint(equalTo: background.leadingAnchor, constant: 16),
            fieldIcon.centerYAnchor.constraint(equalTo: background.topAnchor, constant: Self.fieldHeight / 2),
            fieldIcon.widthAnchor.constraint(equalToConstant: 16),
            fieldIcon.heightAnchor.constraint(equalToConstant: 16),
            field.leadingAnchor.constraint(equalTo: fieldIcon.trailingAnchor, constant: 10),
            field.centerYAnchor.constraint(equalTo: fieldIcon.centerYAnchor),
            statusLabel.trailingAnchor.constraint(equalTo: background.trailingAnchor, constant: -20),
            statusLabel.centerYAnchor.constraint(equalTo: fieldIcon.centerYAnchor),
            field.trailingAnchor.constraint(equalTo: statusLabel.leadingAnchor, constant: -8),
            topLine.topAnchor.constraint(equalTo: background.topAnchor, constant: Self.fieldHeight),
            topLine.leadingAnchor.constraint(equalTo: background.leadingAnchor),
            topLine.trailingAnchor.constraint(equalTo: background.trailingAnchor),
            topLine.heightAnchor.constraint(equalToConstant: 1),
            hintLabel.topAnchor.constraint(equalTo: topLine.bottomAnchor, constant: 8),
            hintLabel.leadingAnchor.constraint(equalTo: background.leadingAnchor, constant: 16),
            hintLabel.trailingAnchor.constraint(equalTo: background.trailingAnchor, constant: -16),
            scroll.leadingAnchor.constraint(equalTo: background.leadingAnchor, constant: 8),
            scroll.trailingAnchor.constraint(equalTo: background.trailingAnchor, constant: -8),
            scroll.bottomAnchor.constraint(equalTo: bottomLine.topAnchor, constant: -6),
            emptyLabel.topAnchor.constraint(equalTo: topLine.bottomAnchor, constant: 14),
            emptyLabel.leadingAnchor.constraint(equalTo: field.leadingAnchor),
            bottomLine.leadingAnchor.constraint(equalTo: background.leadingAnchor),
            bottomLine.trailingAnchor.constraint(equalTo: background.trailingAnchor),
            bottomLine.heightAnchor.constraint(equalToConstant: 1),
            bottomLineToBottom,
            footer.leadingAnchor.constraint(equalTo: background.leadingAnchor, constant: 20),
            footer.centerYAnchor.constraint(equalTo: background.bottomAnchor, constant: -Self.footerHeight / 2),
        ])
        scrollUnderLine = scroll.topAnchor.constraint(equalTo: topLine.bottomAnchor, constant: 6)
        scrollUnderHint = scroll.topAnchor.constraint(equalTo: hintLabel.bottomAnchor, constant: 4)
        scrollUnderLine?.isActive = true
    }

    private func applyStyle() {
        shownHints = nil
        Glass.dress(background, style.background)
        background.layer?.borderColor = style.border.cgColor
        for line in [topLine, bottomLine] { line.layer?.backgroundColor = style.border.cgColor }
        field.textColor = style.text
        fieldIcon.contentTintColor = style.secondaryText
        statusLabel.textColor = style.secondaryText
        hintLabel.textColor = style.secondaryText.withAlphaComponent(0.85)
        emptyLabel.textColor = style.secondaryText
        appearance = NSAppearance(named: style.background.isDark ? .darkAqua : .aqua)
        table.reloadData()
    }

    private func resizeToFit() {
        let list = rows.isEmpty ? Self.rowHeight : min(rows.reduce(0) { $0 + height(of: $1) }, Self.listMaxHeight)
        let total = Self.fieldHeight + 1 + hintHeight + 6 + list + 6 + (footerShown ? 1 + Self.footerHeight : 0)
        var frame = self.frame
        guard frame.height != total else { return }
        frame.origin.y += frame.height - total
        frame.size.height = total
        // On screen the height follows the list in a short move, not a jump at every key.
        guard isVisible, alphaValue > 0 else { return setFrame(frame, display: true) }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = Self.resize
            context.allowsImplicitAnimation = true
            animator().setFrame(frame, display: true)
        }
    }

    private func height(of row: PaletteRows.Row) -> CGFloat {
        switch row {
        case .header: return Self.headerHeight
        case .item(let index): return items[index].note == nil ? Self.rowHeight : Self.twoLineHeight
        }
    }

    // MARK: Keys in the field

    func controlTextDidChange(_ obj: Notification) {
        onQuery?(field.stringValue)
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.moveDown(_:)): moveSelection(1)
        case #selector(NSResponder.moveUp(_:)): moveSelection(-1)
        case #selector(NSResponder.insertNewline(_:)): chooseSelected(Self.choice(NSApp.currentEvent?.modifierFlags ?? []))
        // ⌥↩ in a text field (docs/spec/command-palette.md: open beside).
        case #selector(NSResponder.insertNewlineIgnoringFieldEditor(_:)): chooseSelected(.option)
        case #selector(NSResponder.cancelOperation(_:)): onDismiss?()
        default: return false
        }
        return true
    }

    /// ⌘↩ never reaches the field: the menus would take it first.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if [36, 76].contains(event.keyCode), event.modifierFlags.contains(.command) {
            chooseSelected(.command)
            return true
        }
        // ⌘1…⌘9: the row that shows that shortcut (⌘J's rows, the mockup).
        if let index = shortcutRow(event) {
            onChoose?(index, .primary)
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    /// The row a ⌘1…⌘9 press picks, when the list shows that shortcut.
    private func shortcutRow(_ event: NSEvent) -> Int? {
        guard event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command, let digit = event.charactersIgnoringModifiers,
              digit.count == 1, "123456789".contains(digit) else { return nil }
        return items.firstIndex { $0.shortcut == "⌘" + digit && $0.unavailableReason == nil }
    }

    /// Chooses the row a ⌘1…⌘9 press names; false when none shows it.
    func chooseByShortcut(_ event: NSEvent) -> Bool {
        guard let index = shortcutRow(event) else { return false }
        onChoose?(index, .primary)
        return true
    }

    private static func choice(_ flags: NSEvent.ModifierFlags) -> PaletteChoice {
        if flags.contains(.command) { return .command }
        if flags.contains(.option) { return .option }
        return .primary
    }

    private func moveSelection(_ step: Int) {
        guard let next = PaletteRows.next(from: table.selectedRow, by: step, in: rows) else { return }
        table.selectRowIndexes([next], byExtendingSelection: false)
        table.scrollRowToVisible(next)
    }

    private func chooseSelected(_ choice: PaletteChoice) {
        let row = table.selectedRow
        guard row >= 0, row < rows.count, case .item(let index) = rows[row],
              items[index].unavailableReason == nil else { return }
        onChoose?(index, choice)
    }

    @objc private func rowClicked() {
        chooseSelected(.primary)
    }

    // MARK: Table

    func numberOfRows(in tableView: NSTableView) -> Int { rows.count }

    func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat { height(of: rows[row]) }

    func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool {
        if case .item = rows[row] { return true }
        return false
    }

    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        // The rows are the ones of the last letter, not new ones each time (2026-12-25).
        let view = tableView.makeView(withIdentifier: PaletteRowBackground.identifier, owner: nil) as? PaletteRowBackground ?? PaletteRowBackground()
        view.identifier = PaletteRowBackground.identifier
        view.fill = style.selection
        return view
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        switch rows[row] {
        case .header(let title):
            let view = tableView.makeView(withIdentifier: PaletteHeaderView.identifier, owner: nil) as? PaletteHeaderView ?? PaletteHeaderView()
            view.identifier = PaletteHeaderView.identifier
            view.show(title, style: style)
            return view
        case .item(let index):
            let view = tableView.makeView(withIdentifier: PaletteRowView.identifier, owner: nil) as? PaletteRowView ?? PaletteRowView()
            view.show(items[index], style: style, selected: tableView.selectedRow == row)
            return view
        }
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        let selected = table.selectedRow
        table.enumerateAvailableRowViews { rowView, row in
            (rowView.view(atColumn: 0) as? PaletteRowView)?.setSelected(row == selected)
        }
    }
}

private extension NSColor {
    /// Whether text on this fill should be light.
    var isDark: Bool {
        guard let rgb = usingColorSpace(.sRGB) else { return true }
        return 0.299 * rgb.redComponent + 0.587 * rgb.greenComponent + 0.114 * rgb.blueComponent < 0.5
    }
}
