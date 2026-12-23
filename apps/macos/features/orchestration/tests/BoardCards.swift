import AppKit
import Checks
import StateGlyph
import Strings
@testable import UILooks
@testable import Orchestration

// The board's cards (docs/spec/orchestration.md, "O quadro"; the owner chose option B, 2026-12-23).

func boardFake(_ name: String, _ state: GlyphState, _ text: String = "", ask: BoardAsk? = nil, unseen: Bool = false, minutes: Double? = nil) -> BoardCard {
    BoardCard(id: name, state: state, name: name, age: "1m", since: minutes.map { Date(timeIntervalSince1970: 1_800_000_000 - $0 * 60) },
              text: text, ask: ask, unseen: unseen, project: "project", agent: "Claude")
}

func boardRun(_ id: String, _ command: String, can: Bool = true) -> BoardAsk {
    BoardAsk(id: id, kind: .permission, lead: "Wants to run", body: command, message: "approve Bash: " + command, canAnswer: can)
}

@MainActor
private func labels(_ view: NSView?) -> [NSTextField] { view.map { views(NSTextField.self, in: $0).filter { !$0.isHiddenOrHasHiddenAncestor && !$0.stringValue.isEmpty } } ?? [] }

let boardCardTests: [(name: String, body: Checks.Body)] = [
    ("cards: 92 pt with no words, a few, many, and words with line breaks", { @MainActor in
        let words = ["", "Short", String(repeating: "Many words that do not fit. ", count: 12), "One\nTwo\n\nThree\tand four\nFive"]
        for width in [1600, 700, 320] as [CGFloat] {
            let board = BoardFixture(words.enumerated().map { boardFake("card \($0.offset)", $0.offset == 1 ? .needs : .working, $0.element) }, width: width)
            let heights = words.indices.map { board.card("card \($0)")?.height ?? 0 }
            Checks.expect(heights.allSatisfy { $0 == 92 }, "\(width): \(heights)")
        }
    }),
    ("cards: 92 pt asking, answered, with numbers or none, and what they say is one line", { @MainActor in
        var numbers = boardFake("numbers", .working, "One\nTwo")
        (numbers.context, numbers.files, numbers.added, numbers.removed) = (91, 11, 1204, 388)
        let question = BoardAsk(id: "q", kind: .question, body: "Which\none?", options: ["Old", "New"], message: "m")
        let board = BoardFixture([boardFake("run", .needs, ask: boardRun("a", "make\ncheck")), boardFake("ask", .needs, ask: question), boardFake("login", .needs),
                                  numbers, boardFake("quiet", .idle), boardFake("failed", .failed)])
        for card in views(BoardCardView.self, in: board.page) {
            Checks.expect(card.frame.height == 92, "\(card.card.id): \(card.frame.height)")
            for label in labels(card) { Checks.expect(!label.stringValue.contains("\n") && label.frame.height < 20, "\(card.card.id): '\(label.stringValue)' \(label.frame.height)") }
        }
    }),
    ("cards: the zoom, the compact density and a bigger font set the height, never the words", { @MainActor in
        defer { UILooks.configure(zoom: 1, compact: false, fontFamily: "", fontSize: 13) }
        for (zoom, compact, font) in [(1.25, false, 13), (1, true, 13), (0.8, true, 9), (1, false, 24), (1.5, true, 20)] as [(CGFloat, Bool, CGFloat)] {
            UILooks.configure(zoom: zoom, compact: compact, fontFamily: "", fontSize: font)
            let board = BoardFixture([boardFake("a", .working), boardFake("b", .working, "One\nTwo\nThree"), boardFake("c", .needs, ask: boardRun("r", "ls"))], width: 2400)
            let heights = ["a", "b", "c"].map { board.card($0)?.height ?? 0 }
            Checks.expect(Set(heights).count == 1, "\(zoom) \(compact) \(font): \(heights)")
            if zoom == 1.25 { Checks.expect(abs(heights[0] - 115) <= 2, "92 at 1.25: \(heights[0])") }
            for card in views(BoardCardView.self, in: board.page) {
                for part in labels(card) as [NSView] + card.buttons {
                    let frame = part.convert(part.bounds, to: card)
                    Checks.expect(card.bounds.insetBy(dx: -0.5, dy: -0.5).contains(frame), "\(zoom) \(compact) \(font): \(frame) out of \(card.bounds)")
                }
            }
        }
    }),
    ("cards: bold only for what finished unseen; without the agent's words, its state", { @MainActor in
        let board = BoardFixture([boardFake("seen", .done, "Ready"), boardFake("news", .done, unseen: true), boardFake("busy", .working)])
        @MainActor func name(_ id: String) -> NSFont? { labels(board.view(id)).first { $0.stringValue == id }?.font }
        Checks.expect(name("news") == UILooks.font(13, weight: .bold), "unseen: \(String(describing: name("news")))")
        Checks.expect(name("seen") == UILooks.font(13, weight: .medium), "seen: \(String(describing: name("seen")))")
        Checks.expect(board.view("news")?.says.stringValue == "Finished" && board.view("busy")?.says.stringValue == "Working")
        Checks.expect(board.view("news")?.accessibilityLabel()?.contains("not seen yet") == true)
    }),
    ("cards: the whole text is in the tip and in VoiceOver's words", { @MainActor in
        let command = "npm install && " + String(repeating: "npm run build -- --mode production && ", count: 5) + "rm -rf dist"
        let board = BoardFixture([boardFake("run", .needs, ask: boardRun("a", command))])
        Checks.expect(board.view("run")?.toolTip?.contains(command) == true)
        Checks.expect(board.view("run")?.accessibilityLabel()?.contains(command) == true)
    }),
    ("cards: what the agent does not say is not there, no \"+0 −0\"; what does not fit goes whole", { @MainActor in
        var none = boardFake("none", .working), zero = boardFake("zero", .working), all = boardFake("all", .working)
        none.plain = "Model"
        (zero.context, zero.added, zero.removed) = (12, 0, 0)
        (all.context, all.files, all.added, all.removed) = (91, 11, 120_400, 38_800)
        let board = BoardFixture([none, zero, all, boardFake("bare", .failed)], width: 1600)
        Checks.expect(labels(board.view("bare")).contains { $0.stringValue == "No numbers from this agent" }, "an empty foot says why")
        Checks.expect(labels(board.view("none")).map(\.stringValue).suffix(1) == ["Model"], "\(labels(board.view("none")).map(\.stringValue))")
        Checks.expect(!labels(board.view("zero")).contains { $0.stringValue.hasPrefix("+") || $0.stringValue == "0" }, "\(labels(board.view("zero")).map(\.stringValue))")
        Checks.expect(Set(labels(board.view("all")).map(\.stringValue)).isSuperset(of: ["91%", "11", "+120400", "−38800"]))
        for width in stride(from: 260 as CGFloat, through: 1000, by: 37) {
            board.resize(width: width)
            let shown = labels(board.view("all")).filter { "91% 11 +120400 −38800".contains($0.stringValue) }.map(board.place)
            for (index, frame) in shown.enumerated() {
                Checks.expect(!shown.dropFirst(index + 1).contains { $0.insetBy(dx: 2, dy: 0).intersects(frame.insetBy(dx: 2, dy: 0)) }, "\(width): one over another \(shown)")
            }
        }
    }),
    ("cards: a change in one leaves the others' views where they are, untouched, and the place scrolled to", { @MainActor in
        let board = BoardFixture([boardFake("one", .working, "a"), boardFake("two", .working, "b"), boardFake("three", .done)] + (0..<30).map { boardFake("more \($0)", .working) })
        board.scroll.contentView.scroll(to: NSPoint(x: 0, y: 500))
        let ids = ["one", "two", "three"], before = ids.map(board.view), written = before.map { $0?.changes ?? 0 }
        before[1]?.mouseEntered(with: pointer(.mouseMoved))
        let lit = before[1]?.layer?.borderColor
        board.cards[0].text = "something else"
        board.reload()
        Checks.expect(zip(before, ids.map(board.view)).allSatisfy { $0 != nil && $0 === $1 }, "made again")
        Checks.expect(ids.map { board.view($0)?.changes ?? 0 } == [written[0] + 1, written[1], written[2]], "written: \(ids.map { board.view($0)?.changes ?? 0 })")
        board.cards[0].state = .done
        board.reload()
        Checks.expect(before[0] === board.view("one") && board.view("one")?.superview === board.view("three")?.superview, "it goes to its column with its view")
        Checks.expect(board.view("two")?.layer?.borderColor == lit && lit == BoardLook.C.hoverBorder.cgColor, "the pointer's highlight stays")
        Checks.expect(board.scroll.contentView.bounds.minY == 500, "scrolled: \(board.scroll.contentView.bounds.minY)")
    }),
    ("board: out of sight, it reads nothing; back in sight, it is up to date", { @MainActor in
        let board = BoardFixture([boardFake("one", .working)])
        let before = board.loads
        board.page.isHidden = true
        board.cards[0].state = .done
        board.reload(); board.reload()
        Checks.expect(board.loads == before, "read \(board.loads - before) times while hidden")
        board.page.isHidden = false
        board.settle()
        Checks.expect(board.loads == before + 1, "read once when back: \(board.loads - before)")
        Checks.expect(board.view("one")?.card.state == .done)
    }),
    ("columns: one width with none, one or many cards; an empty one says so, but not on a board with no agent", { @MainActor in
        for width in [1600, 1052, 700, 400] as [CGFloat] {
            let all = [[], [boardFake("one", .working)], (0..<30).map { boardFake("done \($0)", .done) } + [boardFake("one", .needs)]].map { cards -> [CGFloat] in
                let board = BoardFixture(cards, width: width)
                let says = labels(board.page).map(\.stringValue).filter { text in BoardColumns.Column.allCases.contains { $0.none == text } }
                Checks.expect(says.count == (cards.isEmpty ? 0 : 4 - Set(cards.map(\.state)).count), "\(width), \(cards.count) cards: \(says)")
                return views(BoardColumnView.self, in: board.page).map(\.frame.width)
            }
            Checks.expect(Set(all.flatMap { $0 }).count == 1, "\(width): \(all)")
        }
    }),
    ("columns: the name, the count and the empty one's sentence are whole at every width", { @MainActor in
        defer { Strings.language = .en }
        for language in [Language.en, .pt] {
            Strings.language = language
            for width in [1600, 960, 520, 300] as [CGFloat] {
                let board = BoardFixture([boardFake("one", .working)], width: width)
                for column in views(BoardColumnView.self, in: board.page) {
                    for label in labels(column) where !label.isDescendant(of: board.view("one")!) {
                        Checks.expect(label.cell?.expansionFrame(withFrame: label.bounds, in: label).isEmpty == true, "\(width): '\(label.stringValue)' is cut")
                    }
                }
            }
        }
    }),
    ("columns: who waits longest on top; done, the unseen first, then the newest; the others as they came", { @MainActor in
        let cards = [boardFake("n1", .needs, minutes: 3), boardFake("n2", .failed, minutes: 9), boardFake("w1", .working, minutes: 1), boardFake("w2", .working, minutes: 50),
                     boardFake("d1", .done, minutes: 40), boardFake("d2", .done, minutes: 5), boardFake("d3", .done, unseen: true, minutes: 90)]
        Checks.expect(BoardColumns.sort(cards, filter: nil).map { $0.1.map(\.id) } == [["n2", "n1"], ["w1", "w2"], [], ["d3", "d2", "d1"]])
    }),
    ("cards: the same ground in every state, and every text at 4.5:1 or more in the dark, the light and both glasses", { @MainActor in
        defer { DesignTokens.applyTheme(chrome: nil, text: nil) }
        let day = (DesignTokens.rgb(0xEFF1F3), DesignTokens.rgb(0x1D1F23))
        for (name, chrome, text, glass) in [("night", nil, nil, false), ("day", day.0, day.1, false), ("night glass", nil, nil, true), ("day glass", day.0, day.1, true)] as [(String, NSColor?, NSColor?, Bool)] {
            DesignTokens.applyTheme(chrome: chrome, text: text, glass: glass)
            var numbers = boardFake("numbers", .working, "Words")
            (numbers.context, numbers.files, numbers.added, numbers.removed) = (46, 3, 88, 41)
            let board = BoardFixture([boardFake("run", .needs, ask: boardRun("a", "ls")), numbers, boardFake("done", .done), boardFake("review", .review)])
            for (title, fill) in [("Allow", DesignTokens.Button.Primary.bg), ("Deny", DesignTokens.Button.Secondary.bg)] {
                let ink = board.button("run", title)?.attributedTitle.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor
                Checks.expect(ink.map { DesignTokens.contrast($0, fill) >= 4.5 } == true, "\(name): \(title)")
            }
            Checks.expect(Set(views(BoardCardView.self, in: board.page).compactMap { $0.layer?.backgroundColor }).count == 1, "\(name): one ground")
            Checks.expect(board.view("run")?.layer?.backgroundColor?.alpha == (glass ? 0.7 : 1) && board.page.layer?.backgroundColor?.alpha == (glass ? 0.55 : 1), "\(name): the glass")
            for label in labels(board.page) where (views(BoardWrap.self, in: board.page) + views(NSButton.self, in: board.page)).allSatisfy({ !label.isDescendant(of: $0) }) {
                let text = label.attributedStringValue
                text.enumerateAttribute(.foregroundColor, in: NSRange(location: 0, length: text.length)) { color, _, _ in
                    let ratio = DesignTokens.contrast(color as? NSColor ?? .clear, BoardLook.solidCard)
                    Checks.expect(ratio >= 4.5, "\(name): '\(label.stringValue)' \(ratio)")
                }
            }
        }
    }),
    ("board: one of 18 agents changes: how long an update takes", { @MainActor in
        let board = BoardFixture((0..<18).map { boardFake("agent \($0)", [.working, .done, .review, .needs][$0 % 4], "Words \($0)", ask: $0 % 4 == 3 ? boardRun("r\($0)", "make check") : nil) })
        let clock = ContinuousClock()
        let spent = clock.measure { for n in 0..<200 { board.cards[4].text = "Step \(n)"; board.document.reload(); board.page.layoutSubtreeIfNeeded(); board.page.displayIfNeeded() } }
        print("SPEED board, 18 cards, one changed: \(spent / 200)")
        let same = clock.measure { for _ in 0..<200 { board.document.reload(); board.page.layoutSubtreeIfNeeded() } }
        print("SPEED board, 18 cards, none changed: \(same / 200)")
        Checks.expect(spent / 200 < .milliseconds(10), "\(spent / 200)")
    }),
]

@MainActor
func pointer(_ type: NSEvent.EventType, _ at: NSPoint = .zero, clicks: Int = 1) -> NSEvent {
    NSEvent.mouseEvent(with: type, location: at, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil, eventNumber: 0, clickCount: clicks, pressure: 1)!
}
