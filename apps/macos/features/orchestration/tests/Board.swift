import AppKit
import Checks
import StateGlyph
@testable import UILooks
@testable import Orchestration

// The board's layout (docs/spec/orchestration.md, "O quadro"), off screen with fake cards: the
// owner's print of 2026-12-23 had a card as tall as the longest column and the headers out of line.

/// A board of `cards` in a window never shown, laid out; `cards` can be changed and read again.
@MainActor
final class BoardFixture {
    var cards: [BoardCard]
    let window: NSWindow
    private(set) var document: BoardDocument!
    /// How many times the board asked for its cards.
    private(set) var loads = 0
    /// What the owner's clicks did: the answers, with the request each carried, and the cards opened.
    private(set) var answers: [(ask: BoardAsk, reply: BoardReply)] = []
    private(set) var opened: [String] = []
    /// Whether the app still found the request open.
    var takes = true

    init(_ cards: [BoardCard], width: CGFloat = 1600, height: CGFloat = 1005, dark: Bool = true) {
        self.cards = cards
        // The button of the mouse in use on this Mac is not the tests' (three failed with it down, 2026-12-23).
        MousePress.isDown = { false }
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: width, height: height), styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        var actions = BoardActions()
        actions.load = { [unowned self] show in self.loads += 1; show(self.cards) }
        actions.answer = { [unowned self] ask, reply in answers.append((ask, reply)); return takes }
        actions.open = { [unowned self] id in opened.append(id) }
        document = BoardDocument(actions: actions)
        // Never on the owner's screen.
        document.reader.present = { _, _, _ in }
        window.contentView = document.view
        settle()
    }

    var page: NSView { document.view }
    var scroll: NSScrollView { views(NSScrollView.self, in: page)[0] }
    func settle() { for _ in 0..<3 { page.layoutSubtreeIfNeeded() } }
    func reload() { document.reload(); settle() }
    func resize(width: CGFloat) { window.setContentSize(NSSize(width: width, height: page.frame.height)); settle() }

    /// Where a view is on the page, from its top left.
    func place(_ view: NSView) -> NSRect { view.convert(view.bounds, to: page) }
    func label(_ text: String) -> NSRect? { views(NSTextField.self, in: page).first { $0.stringValue == text }.map(place) }
    var headers: [NSRect] { BoardColumns.Column.allCases.compactMap { label($0.title) } }
    func card(_ id: String) -> NSRect? { box(id).map(place) }
    func view(_ id: String) -> BoardCardView? { views(BoardCardView.self, in: page).first { $0.card.id == id } }
    func titles(_ id: String) -> [String] { view(id)?.buttons.map(\.title) ?? [] }
    func button(_ id: String, _ title: String) -> DesignButtonView? { view(id)?.buttons.first { $0.title == title } as? DesignButtonView }
    func box(_ id: String) -> NSView? { views(NSView.self, in: page).first { $0.accessibilityLabel()?.hasPrefix(id + ", ") == true } }
}

private func fake(_ name: String, _ state: GlyphState, text: String = "", group: String? = nil, filter: String? = nil, added: Int? = nil) -> BoardCard {
    BoardCard(id: name, state: state, name: name, age: "1m", text: text, project: "project", agent: "Claude",
              added: added, removed: added, group: group, filter: filter)
}

/// The print's case: nothing in two columns, one card in Working, two in Done.
private let printed = [fake("working one", .working), fake("done one", .done), fake("done two", .done)]
private let long = "A text long enough to take more than the three lines a card gives it, "
private let full = [
    fake("needs one", .needs, text: String(repeating: long, count: 5), added: 12),
    fake(String(repeating: "a very long title ", count: 8), .working, text: "One line", group: "Race: " + String(repeating: "long ", count: 20), filter: "Race: x", added: 214),
    fake("working two", .working, text: "One line", group: "Race: x #2", filter: "Race: x"),
    fake("review one", .review, text: long, group: "Run: y", filter: "Run: y", added: 64),
    fake("failed one", .failed, text: "One line"), fake("done one", .done, group: "Automation: z", filter: "Automations"), fake("done two", .done),
]
private func many(_ count: Int) -> [BoardCard] { (0..<count).map { fake("done \($0)", .done, text: "One line") } + [fake("working one", .working)] }

@MainActor
private func same(_ values: [CGFloat]) -> Bool { (values.max() ?? 0) - (values.min() ?? 0) < 0.5 }

let boardLayoutTests: [(name: String, body: Checks.Body)] = [
    ("board: the columns' headers are on one line, whatever each column holds", { @MainActor in
        for (name, cards) in [("printed", printed), ("full", full), ("empty", [])] {
            let board = BoardFixture(cards)
            Checks.expect(board.headers.count == 4)
            Checks.expect(same(board.headers.map(\.minY)), "\(name): \(board.headers.map(\.minY))")
            saveAutomationsSnapshot(board.page, "board-\(name)")
        }
    }),
    ("board: the first cards of the columns start on one line", { @MainActor in
        let board = BoardFixture(printed)
        let boxes = ["working one", "done one", "done two"].compactMap(board.card)
        Checks.expect(same(boxes.map(\.height)), "heights \(boxes.map(\.height))")
        Checks.expect(same(boxes.prefix(2).map(\.minY)), "tops \(boxes.prefix(2).map(\.minY))")
    }),
    ("board: a long title, group or text stays inside its card", { @MainActor in
        for width in [1600, 700, 320] as [CGFloat] {
            let board = BoardFixture(full, width: width)
            saveAutomationsSnapshot(board.page, "board-full-\(Int(width))")
            for box in views(BoardCardView.self, in: board.page) {
                Checks.expect(board.place(box).maxX <= width - 15.5, "\(width): a card ends at \(board.place(box).maxX)")
                for text in views(NSTextField.self, in: box) where !text.isHiddenOrHasHiddenAncestor {
                    let frame = text.convert(text.bounds, to: box)
                    Checks.expect(box.bounds.insetBy(dx: -0.5, dy: -0.5).contains(frame), "\(width): '\(text.stringValue.prefix(20))' \(frame) out of \(box.bounds)")
                }
            }
        }
    }),
    ("board: the title, the filters and the buttons stay on the page, and none lies over another", { @MainActor in
        for width in [1600, 700, 320, 240] as [CGFloat] {
            for cards in [full, []] {
                let board = BoardFixture(cards, width: width)
                let frames = views(BoardWrap.self, in: board.page)[0].subviews.map(board.place)
                Checks.expect(frames.allSatisfy { $0.minX >= 15.5 && $0.maxX <= width - 15.5 }, "\(width): \(frames)")
                for (index, frame) in frames.enumerated() {
                    Checks.expect(!frames.dropFirst(index + 1).contains { $0.insetBy(dx: 0.5, dy: 0.5).intersects(frame) }, "\(width): over another, \(frame)")
                }
                Checks.expect(board.place(board.scroll).minY >= frames.map(\.maxY).max() ?? 0, "\(width): the bar over the columns")
            }
        }
    }),
    ("board: a theme changed while the page is away colors it when it is back", { @MainActor in
        defer { DesignTokens.applyTheme(chrome: nil, text: nil) }
        let board = BoardFixture(full, dark: false)
        DesignTokens.applyTheme(chrome: DesignTokens.rgb(0xFFFFFF), text: DesignTokens.rgb(0x1F2328))
        board.reload()
        Checks.expect(board.page.layer?.backgroundColor == DesignTokens.Color.bgWindow.cgColor, "the page's ground")
        Checks.expect(board.box("working two")?.layer?.backgroundColor == BoardLook.card.cgColor, "a card's")
        saveAutomationsSnapshot(board.page, "board-full-light")
    }),
    ("board: two columns, then one, on a narrow window, back to four on a wide one", { @MainActor in
        let board = BoardFixture(printed, width: 700)
        @MainActor func lines() -> Int { Set(board.headers.map { ($0.minY / 4).rounded() }).count }
        Checks.expect(lines() == 2, "700: \(board.headers)")
        board.resize(width: 400)
        Checks.expect(lines() == 4, "400: \(board.headers)")
        board.resize(width: 1600)
        Checks.expect(lines() == 1, "1600: \(board.headers)")
    }),
    ("board: a change of state keeps the place scrolled to", { @MainActor in
        let board = BoardFixture(many(40))
        let clip = board.scroll.contentView
        clip.scroll(to: NSPoint(x: 0, y: 900))
        board.scroll.reflectScrolledClipView(clip)
        Checks.expect(clip.bounds.minY == 900, "it scrolls: \(clip.bounds.minY)")
        board.cards[40].state = .review
        board.reload()
        Checks.expect(abs(clip.bounds.minY - 900) < 1, "after a change: \(clip.bounds.minY)")
        board.cards.removeSubrange(5..<40)
        board.reload()
        Checks.expect(clip.bounds.minY == 0, "shorter than the page, it ends at the top: \(clip.bounds.minY)")
    }),
    ("board: the same cards read again leave the views alone", { @MainActor in
        let board = BoardFixture(printed)
        let before = board.box("working one")
        board.reload()
        Checks.expect(before != nil && board.box("working one") === before, "the card was made again")
    }),
    ("board: All shows only beside another filter", { @MainActor in
        Checks.expect(BoardFixture(printed).label("All") == nil, "alone, it filters nothing")
        let board = BoardFixture(full)
        Checks.expect(board.label("All") != nil && board.label("Race: x (2)") != nil && board.label("Automations") != nil)
    }),
]
