import AppKit
import Menus
import StateGlyph
import Strings
import Tabs
import UILooks

/// What the board asks the app to do.
@MainActor
public struct BoardActions {
    public var open: (String) -> Void = { _ in }
    /// The owner's click on a card: the app answers by the paths there already are, and says whether the
    /// agent still asked this very request. False: nothing was sent.
    public var answer: (BoardAsk, BoardReply) -> Bool = { _, _ in false }
    /// A card's right click: the app's menu for it.
    public var menu: (String) -> [MenuEntry] = { _ in [] }
    public var newRace: () -> Void = {}
    public var newTask: () -> Void = {}
    public var load: (@escaping @MainActor ([BoardCard]) -> Void) -> Void = { _ in }
    /// Esc on the board: back to where the owner was.
    public var back: () -> Void = {}
    public init() {}
}

/// The board in the center (plan 30 B; the Board mockup, option B of 2026-12-23): the filters' pills
/// (All, each race and run, Automations), New race and New task, and the cards in four columns by
/// state. A page (isPage) of the window, "cadex:board". Each card keeps its view while its agent is
/// there, and out of sight the board reads and draws nothing.
@MainActor
public final class BoardDocument: TabDocument {
    public static let identity = "cadex:board"
    private let actions: BoardActions
    private let page = BoardPage()
    let reader = BoardReader()
    private var cards: [BoardCard] = []
    private var filter: String?
    private var kept: [String: BoardCardView] = [:]
    /// What the page shows now, and in which colors.
    private var shown: (cards: [BoardCard], filter: String?, colors: [String: NSColor])?
    /// What the row on top was made from: made again only when it changes.
    private var bar: [String]?
    /// Something changed while it was out of sight.
    private var stale = true
    private var themeWatch: NSObjectProtocol?
    public var view: NSView { page }
    public var title: String { T("Board", "Quadro") }
    public var identity: String { Self.identity }
    public var hasUnsavedChanges: Bool { false }
    public var onChange: (() -> Void)?
    public var isPage: Bool { true }

    public init(actions: BoardActions) {
        self.actions = actions
        page.wantsLayer = true
        page.onSight = { [weak self] seen in
            guard let self else { return }
            if !seen { self.reader.close() } else if self.stale { self.reload() }
        }
        // The glass' own colors are no token's, so `repaint` does not find them; after it, so it does
        // not swap what was just painted.
        themeWatch = NotificationCenter.default.addObserver(forName: DesignTokens.didChange, object: nil, queue: .main) { [weak self] _ in
            DispatchQueue.main.async { self?.reload() }
        }
    }

    public func focus() {
        reload()
        page.onEscape = actions.back
        page.window?.makeFirstResponder(page)
    }
    public func confirmClose(in window: NSWindow?, then close: @escaping @MainActor () -> Void) { close() }
    public func close() {
        reader.close()
        if let themeWatch { NotificationCenter.default.removeObserver(themeWatch) }
        themeWatch = nil
    }

    /// Reads the cards again (the tab shows, a task changed). Out of sight, only notes that it must.
    public func reload() {
        guard page.inSight else { return stale = true }
        stale = false
        actions.load { [weak self] cards in
            MousePress.afterClick {
                guard let self else { return }
                self.cards = cards
                if let filter = self.filter, !cards.contains(where: { $0.filter == filter }) { self.filter = nil }
                self.show()
            }
        }
    }

    /// The tree redraws at each change of any terminal: only what changed is drawn again (2026-12-23).
    /// A theme changed while the page was out of the window is something new.
    private func show() {
        let colors = DesignTokens.themedColors()
        if let shown, shown.cards == cards, shown.filter == filter, shown.colors == colors { return }
        let repaint = shown.map { $0.colors != colors } ?? true
        shown = (cards, filter, colors)
        if repaint {
            page.layer?.backgroundColor = BoardLook.page.cgColor
            page.columns.forEach { $0.paint() }
            kept.values.forEach { $0.paint() }
            bar = nil
        }
        drawBar()
        var used: [String: BoardCardView] = [:]
        let sorted = BoardColumns.sort(cards, filter: filter)
        for (view, (_, cards)) in zip(page.columns, sorted) {
            view.show(cards.compactMap { card in
                // The same id twice would fight for one view.
                guard used[card.id] == nil else { return nil }
                let made = cardView(card)
                used[card.id] = made
                return made
            }, says: !self.cards.isEmpty)
        }
        kept = used
        reader.follow(cards)
        page.arrange()
    }

    private func cardView(_ card: BoardCard) -> BoardCardView {
        if let view = kept[card.id] { view.update(card); return view }
        let view = BoardCardView(card), id = card.id
        view.onOpen = { [weak self] in self?.actions.open(id) }
        view.rightMenu = { [weak self] in self?.actions.menu(id) ?? [] }
        view.onAnswer = { [weak self] ask, reply in self?.answer(id, ask, reply) }
        view.onRead = { [weak self, weak view] in
            guard let self, let view else { return }
            self.reader.read(view.card, under: view) { [weak self] ask, reply in self?.answer(id, ask, reply) }
        }
        return view
    }

    private func answer(_ id: String, _ ask: BoardAsk, _ reply: BoardReply) {
        if actions.answer(ask, reply) { kept[id]?.markSent(ask) } else { NSSound.beep() }
        reload()
    }

    /// The row on top: the title, what the page is (or, with a race or a run, the filters: All alone
    /// looked like a button and did nothing, the owner's print, 2026-12-23) and the buttons.
    private func drawBar() {
        let filters = BoardColumns.filters(cards)
        let made = [filter ?? "", cards.isEmpty ? "none" : "some"] + filters.map { "\($0.name) \($0.count)" }
        guard made != bar else { return }
        bar = made
        // A title, as every page has: the board had none, and only a lit icon said where you were
        // (UX audit, 2026-11-18). With no task anywhere, it says what goes here.
        let title = NSTextField(labelWithString: T("Board", "Quadro"))
        title.font = UILooks.font(DesignTokens.FontSize.pageTitle, weight: DesignTokens.FontWeight.semibold)
        title.textColor = DesignTokens.Color.textPrimary
        let note = boardLabel(cards.isEmpty
            ? T("Every agent and task of every project, by state. None yet: New task makes one.", "Todo agente e tarefa de todo projeto, pelo estado. Nenhum ainda: Nova tarefa cria uma.")
            : T("Every agent and task of every project, by state", "Todo agente e tarefa de todo projeto, pelo estado"),
            size: DesignTokens.FontSize.meta, color: LineLook.soft)
        let height = BD.Actions.height
        // A way out in sight: Esc was the only one, and nothing said so (the owner, 2026-11-20).
        let close = DesignButton.make(T("Close (Esc)", "Fechar (Esc)"), .secondary, height: height) { [weak self] in self?.actions.back() }
        let race = DesignButton.make(T("New race", "Nova corrida"), .secondary, height: height) { [weak self] in self?.actions.newRace() }
        let task = DesignButton.make(T("New task", "Nova tarefa"), .primary, height: height) { [weak self] in self?.actions.newTask() }
        page.setBar(left: [title] + (filters.isEmpty ? [note] : pills(filters)), right: [close, race, task])
    }

    private func pills(_ filters: [(name: String, count: Int)]) -> [NSView] {
        [pill(T("All", "Tudo"), on: filter == nil) { [weak self] in self?.filter = nil; self?.show() }] + filters.map { item in
            pill("\(item.name)" + (item.name == T("Automations", "Automações") ? "" : " (\(item.count))"), on: filter == item.name) { [weak self] in
                self?.filter = item.name
                self?.show()
            }
        }
    }

    private func pill(_ title: String, on: Bool, run: @escaping @MainActor () -> Void) -> NSView { FramePill.make(title, on: on, run: run) }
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

@MainActor
func boardGlyph(_ state: GlyphState) -> NSView {
    let side = DesignTokens.Pane.Header.glyph
    let glyph = StateGlyphView(size: side, state: state)
    glyph.widthAnchor.constraint(equalToConstant: UILooks.pt(side)).isActive = true
    glyph.heightAnchor.constraint(equalToConstant: UILooks.pt(side)).isActive = true
    return glyph
}
