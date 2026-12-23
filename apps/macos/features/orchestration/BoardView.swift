import AppKit
import Menus
import StateGlyph
import Strings
import Tabs
import UILooks

typealias BD = DesignTokens.Board

/// What the board asks the app to do.
@MainActor
public struct BoardActions {
    public var open: (String) -> Void = { _ in }
    /// A card's right click: the app's menu for that task.
    public var menu: (String) -> [MenuEntry] = { _ in [] }
    public var newRace: () -> Void = {}
    public var newTask: () -> Void = {}
    public var load: (@escaping @MainActor ([BoardCard]) -> Void) -> Void = { _ in }
    /// Esc on the board: back to where the owner was.
    public var back: () -> Void = {}
    public init() {}
}

/// The board in the center (plan 30 B; the Board mockup): the filters' pills (All, each race and
/// run, Automations), New race and New task, and the cards in four columns by state. A page
/// (isPage) of the window, "cadex:board"; the columns go to two, then one, on a narrow window.
@MainActor
public final class BoardDocument: TabDocument {
    public static let identity = "cadex:board"
    private let actions: BoardActions
    private let page = BoardPage()
    private var cards: [BoardCard] = []
    private var filter: String?
    /// What the page shows now, and in which colors.
    private var shown: (cards: [BoardCard], filter: String?, colors: [String: NSColor])?
    public var view: NSView { page }
    public var title: String { T("Board", "Quadro") }
    public var identity: String { Self.identity }
    public var hasUnsavedChanges: Bool { false }
    public var onChange: (() -> Void)?
    public var isPage: Bool { true }

    public init(actions: BoardActions) {
        self.actions = actions
        page.wantsLayer = true
        reload()
    }

    public func focus() {
        reload()
        page.onEscape = actions.back
        page.window?.makeFirstResponder(page)
    }
    public func confirmClose(in window: NSWindow?, then close: @escaping @MainActor () -> Void) { close() }
    public func close() {}

    /// Reads the cards again (the tab shows, a task changed).
    public func reload() {
        actions.load { [weak self] cards in
            MousePress.afterClick {
                guard let self else { return }
                self.cards = cards
                if let filter = self.filter, !cards.contains(where: { $0.filter == filter }) { self.filter = nil }
                self.show()
            }
        }
    }

    /// The tree redraws at each change of any terminal, and the board was built again each time
    /// with the same cards, its spinning rings starting over (2026-12-23): nothing new, nothing
    /// done. A theme changed while the page was out of the window is something new.
    private func show() {
        let colors = DesignTokens.themedColors()
        if let shown, shown.cards == cards, shown.filter == filter, shown.colors == colors { return }
        shown = (cards, filter, colors)
        page.layer?.backgroundColor = DesignTokens.Color.bgWindow.cgColor
        // A title, as every page has: the board had none, and only a lit icon said where you were
        // (UX audit, 2026-11-18). With no task anywhere, it says what goes here.
        let title = NSTextField(labelWithString: T("Board", "Quadro"))
        title.font = UILooks.font(DesignTokens.FontSize.pageTitle, weight: DesignTokens.FontWeight.semibold)
        title.textColor = DesignTokens.Color.textPrimary
        let note = boardLabel(cards.isEmpty
            ? T("Every agent and task of every project, by state. None yet: New task makes one.", "Todo agente e tarefa de todo projeto, pelo estado. Nenhum ainda: Nova tarefa cria uma.")
            : T("Every agent and task of every project, by state", "Todo agente e tarefa de todo projeto, pelo estado"),
            size: DesignTokens.FontSize.meta, color: DesignTokens.Color.textSecondary)
        let height = BD.Actions.height
        // A way out in sight: Esc was the only one, and nothing said so (the owner, 2026-11-20).
        let close = DesignButton.make(T("Close (Esc)", "Fechar (Esc)"), .secondary, height: height) { [weak self] in self?.actions.back() }
        let race = DesignButton.make(T("New race", "Nova corrida"), .secondary, height: height) { [weak self] in self?.actions.newRace() }
        let task = DesignButton.make(T("New task", "Nova tarefa"), .primary, height: height) { [weak self] in self?.actions.newTask() }
        let columns = BoardColumns.sort(cards, filter: filter).map { column, cards in self.column(column, cards) }
        page.show(pills: [title, note] + pills(), buttons: [close, race, task], columns: columns)
    }

    /// All and each filter; nothing when there is no filter: All alone looked like a button and did
    /// nothing (the owner's print, 2026-12-23).
    private func pills() -> [NSView] {
        let filters = BoardColumns.filters(cards)
        guard !filters.isEmpty else { return [] }
        return [pill(T("All", "Tudo"), on: filter == nil) { [weak self] in self?.filter = nil; self?.show() }] + filters.map { item in
            pill("\(item.name)" + (item.name == T("Automations", "Automações") ? "" : " (\(item.count))"), on: filter == item.name) { [weak self] in
                self?.filter = item.name
                self?.show()
            }
        }
    }

    private func pill(_ title: String, on: Bool, run: @escaping @MainActor () -> Void) -> NSView { FramePill.make(title, on: on, run: run) }

    private func column(_ column: BoardColumns.Column, _ cards: [BoardCard]) -> NSView {
        typealias H = BD.Column.Header
        let glyph = boardGlyph(column.state)
        let title = NSTextField(labelWithString: column.title)
        title.font = UILooks.font(DesignTokens.FontSize.body, weight: DesignTokens.FontWeight.semibold)
        title.textColor = DesignTokens.Color.textPrimary
        let count = NSTextField(labelWithString: "\(cards.count)")
        count.font = UILooks.font(DesignTokens.FontSize.body)
        count.textColor = H.count
        let head = NSStackView(views: [glyph, title, count])
        head.spacing = UILooks.pt(H.gap)
        head.edgeInsets = NSEdgeInsets(top: UILooks.pt(H.padding.top), left: UILooks.pt(H.padding.left),
                                       bottom: UILooks.pt(H.padding.bottom), right: UILooks.pt(H.padding.right))
        let views = [head] + cards.map { card in self.card(card, column: column) }
        let stack = NSStackView(views: views)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = UILooks.pt(BD.Column.gap)
        for view in views.dropFirst() { view.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true }
        return stack
    }

    private func card(_ card: BoardCard, column: BoardColumns.Column) -> NSView {
        typealias C = BD.Card
        let box = BoardBox()
        box.wantsLayer = true
        box.layer?.cornerRadius = UILooks.pt(C.radius)
        box.layer?.backgroundColor = (column == .needsYou ? C.tintNeeds : column == .done ? C.tintDone : C.bg).cgColor
        box.layer?.borderColor = C.border.cgColor
        box.layer?.borderWidth = DesignTokens.Stroke.hairline
        let name = boardLabel(card.name, size: DesignTokens.FontSize.body, color: DesignTokens.Color.textPrimary, weight: DesignTokens.FontWeight.semibold)
        name.setContentHuggingPriority(.init(1), for: .horizontal)
        let age = boardLabel(card.age, size: C.Head.Age.fontSize, color: C.Head.Age.color)
        age.setContentCompressionResistancePriority(.required, for: .horizontal)
        let head = NSStackView(views: [boardGlyph(card.state), name, age])
        head.spacing = UILooks.pt(C.Head.gap)
        var views: [NSView] = [head]
        if !card.text.isEmpty {
            views.append(boardText(card.text))
        }
        views.append(meta(card))
        if let group = card.group { views.append(groupChip(group)) }
        let stack = NSStackView(views: views)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = UILooks.pt(C.gap)
        for view in views where view !== views.last || card.group == nil { view.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true }
        box.hold(stack, padding: NSEdgeInsets(top: C.padding, left: C.padding, bottom: C.padding, right: C.padding))
        box.onPress = { [weak self] in self?.actions.open(card.id) }
        box.rightMenu = { [weak self] in self?.actions.menu(card.id) ?? [] }
        box.setAccessibilityElement(true)
        box.setAccessibilityRole(.button)
        box.setAccessibilityLabel(card.name + ", " + card.text)
        return box
    }

    /// "cadex · Claude          +214 −38".
    private func meta(_ card: BoardCard) -> NSView {
        typealias M = BD.Card.Meta
        var views: [NSView] = [boardLabel(card.project, size: M.fontSize, color: M.color)]
        if !card.agent.isEmpty {
            views += [boardLabel("·", size: M.fontSize, color: DesignTokens.Color.textSeparator), boardLabel(card.agent, size: M.fontSize, color: M.color)]
        }
        let spacer = NSView()
        spacer.setContentHuggingPriority(.init(1), for: .horizontal)
        views.append(spacer)
        if let added = card.added, let removed = card.removed {
            views += [boardLabel("+\(added)", size: M.fontSize, color: DesignTokens.Color.accentGreenText),
                      boardLabel("−\(removed)", size: M.fontSize, color: DesignTokens.Color.accentRedText)]
        }
        let row = NSStackView(views: views)
        row.spacing = UILooks.pt(M.gap)
        return row
    }

    private func groupChip(_ text: String) -> NSView {
        typealias G = BD.GroupChip
        let chip = BoardBox()
        chip.wantsLayer = true
        chip.layer?.backgroundColor = G.bg.cgColor
        chip.layer?.cornerRadius = UILooks.pt(G.radius)
        chip.hold(boardLabel(text, size: G.fontSize, color: G.color, weight: G.weight), padding: G.padding)
        return chip
    }
}

@MainActor
func boardLabel(_ text: String, size: CGFloat, color: NSColor, weight: NSFont.Weight = .regular) -> NSTextField {
    let label = NSTextField(labelWithString: text)
    label.font = UILooks.font(size, weight: weight)
    label.textColor = color
    label.lineBreakMode = .byTruncatingTail
    label.maximumNumberOfLines = 1
    label.cell?.wraps = false
    label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    return label
}

/// What a card's agent does or waits for: up to three lines, the last ending in "…" when there is
/// more (it stopped mid sentence, 2026-12-23). The line is the mockup's 1.5 of the font's size with
/// the room split above and below, as CSS does: a multiple of the font's own line made it 22 pt in
/// place of 18, all of the extra above the text.
@MainActor
private func boardText(_ string: String) -> NSTextField {
    typealias X = BD.Card.Text
    let font = UILooks.font(X.fontSize)
    let line = (font.pointSize * X.lineHeight).rounded()
    let style = NSMutableParagraphStyle()
    style.minimumLineHeight = line
    style.maximumLineHeight = line
    let text = NSTextField(wrappingLabelWithString: "")
    text.attributedStringValue = NSAttributedString(string: string, attributes: [
        .font: font, .foregroundColor: X.color, .paragraphStyle: style,
        .baselineOffset: (line - (font.ascender - font.descender)) / 2,
    ])
    text.maximumNumberOfLines = 3
    text.cell?.truncatesLastVisibleLine = true
    text.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    return text
}

@MainActor
func boardGlyph(_ state: GlyphState) -> NSView {
    let side = DesignTokens.Pane.Header.glyph
    let glyph = StateGlyphView(size: side, state: state)
    glyph.widthAnchor.constraint(equalToConstant: UILooks.pt(side)).isActive = true
    glyph.heightAnchor.constraint(equalToConstant: UILooks.pt(side)).isActive = true
    return glyph
}
