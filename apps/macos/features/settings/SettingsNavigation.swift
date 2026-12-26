import AppKit
import Icons
import Strings
import UILooks

/// The settings window's column on the left (components.settingsWindow.nav): the search on top, the
/// sections in their groups, About alone at the bottom.
@MainActor
final class SettingsNavigation: NSView, NSSearchFieldDelegate {
    private typealias N = DesignTokens.SettingsWindow.Nav
    var onPick: ((SettingsSection) -> Void)?
    /// The words typed, at each key (empty: the search ended).
    var onSearch: ((String) -> Void)?
    private let search = NSSearchField()
    private var rows: [SettingsSection: SettingsNavRow] = [:]

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.backgroundColor = DesignTokens.Inspector.bg.cgColor
        let field = searchBox()
        var views: [NSView] = []
        for group in SettingsSection.groups {
            let label = FrameField.text(group.title, size: N.Label.fontSize, color: N.Label.color, weight: N.Label.weight)
            let box = FrameBox()
            box.hold(label, padding: N.Label.padding)
            views.append(box)
            views += group.sections.map(row)
        }
        let list = FrameField.column(views, gap: N.gap)
        // A short window scrolls its sections.
        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        let document = FlippedView()
        document.translatesAutoresizingMaskIntoConstraints = false
        document.addSubview(list)
        scroll.documentView = document
        let about = row(.about)
        for view in [field, scroll, about] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
            view.leadingAnchor.constraint(equalTo: leadingAnchor, constant: UILooks.pt(N.padding.left)).isActive = true
            view.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -UILooks.pt(N.padding.right)).isActive = true
        }
        views.forEach { $0.widthAnchor.constraint(equalTo: list.widthAnchor).isActive = true }
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: UILooks.pt(N.width)),
            // Below the window's buttons, in the title bar's band (components.titleBar).
            field.topAnchor.constraint(equalTo: topAnchor, constant: UILooks.pt(DesignTokens.TitleBar.height)),
            scroll.topAnchor.constraint(equalTo: field.bottomAnchor, constant: UILooks.pt(N.Search.after)),
            scroll.bottomAnchor.constraint(equalTo: about.topAnchor, constant: -UILooks.pt(N.Search.after)),
            about.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -UILooks.pt(N.padding.bottom)),
            document.widthAnchor.constraint(equalTo: scroll.contentView.widthAnchor),
            list.topAnchor.constraint(equalTo: document.topAnchor), list.bottomAnchor.constraint(equalTo: document.bottomAnchor),
            list.leadingAnchor.constraint(equalTo: document.leadingAnchor), list.trailingAnchor.constraint(equalTo: document.trailingAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("SettingsNavigation is created in code") }

    override var isFlipped: Bool { true }

    private func row(_ section: SettingsSection) -> SettingsNavRow {
        let row = SettingsNavRow(section)
        row.onPress = { [weak self] in self?.pick(section) }
        rows[section] = row
        return row
    }

    /// The field without its bezel, its magnifier the app's.
    private func searchBox() -> NSView {
        search.placeholderAttributedString = NSAttributedString(string: T("Search", "Buscar"), attributes: [
            .font: UILooks.font(DesignTokens.FontSize.body), .foregroundColor: DesignTokens.Color.textTertiary,
        ])
        search.delegate = self
        search.sendsSearchStringImmediately = true
        search.target = self
        search.action = #selector(searched)
        search.isBezeled = false
        search.isBordered = false
        search.drawsBackground = false
        search.focusRingType = .none
        (search.cell as? NSSearchFieldCell)?.searchButtonCell = nil
        search.font = UILooks.font(DesignTokens.FontSize.body)
        search.textColor = DesignTokens.Color.textPrimary
        search.setAccessibilityLabel(T("Search settings", "Buscar configurações"))
        let icon = NSImageView(image: Icon.magnifyingGlass.image(size: UILooks.pt(N.Search.icon)))
        icon.contentTintColor = DesignTokens.Color.textSecondary
        icon.setContentHuggingPriority(.required, for: .horizontal)
        let line = NSStackView(views: [icon, search])
        line.spacing = UILooks.pt(N.Search.gap)
        let box = FrameBox()
        box.box(bg: N.Search.bg, border: nil, radius: N.Search.radius)
        box.hold(line, padding: N.Search.padding)
        return box
    }

    /// The open section's row is the chosen one; none while a search shows its results.
    func show(_ section: SettingsSection?) {
        for (key, row) in rows { row.chosen = key == section }
    }

    /// Empties the search (a section was picked).
    func clearSearch() { search.stringValue = "" }

    private func pick(_ section: SettingsSection) {
        clearSearch()
        onPick?(section)
    }

    @objc private func searched() { onSearch?(search.stringValue) }

    func focusSearch() { window?.makeFirstResponder(search) }
}

/// A section in the list: its icon and its name, a click opens it.
@MainActor
final class SettingsNavRow: FrameBox {
    private typealias R = DesignTokens.SettingsWindow.Nav.Row
    var onPress: (() -> Void)?
    var chosen = false { didSet { paint() } }
    private var hovered = false { didSet { paint() } }

    init(_ section: SettingsSection) {
        super.init(frame: .zero)
        let icon = NSImageView(image: section.icon.image(size: UILooks.pt(R.icon)))
        icon.contentTintColor = DesignTokens.Color.textSecondary
        icon.setContentHuggingPriority(.required, for: .horizontal)
        let name = FrameField.text(section.title, color: DesignTokens.Color.textPrimary)
        let row = NSStackView(views: [icon, name])
        row.spacing = UILooks.pt(R.gap)
        hold(row, padding: R.padding)
        heightAnchor.constraint(equalToConstant: UILooks.pt(R.height)).isActive = true
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(section.title)
        paint()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("SettingsNavRow is created in code") }

    private func paint() { box(bg: chosen ? R.chosen : hovered ? R.hover : nil, border: nil, radius: R.radius) }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
    }
    override func mouseEntered(with event: NSEvent) { hovered = true }
    override func mouseExited(with event: NSEvent) { hovered = false }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .pointingHand) }
    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) {
        if bounds.contains(convert(event.locationInWindow, from: nil)) { onPress?() }
    }
    override func accessibilityPerformPress() -> Bool {
        onPress?()
        return true
    }
}
