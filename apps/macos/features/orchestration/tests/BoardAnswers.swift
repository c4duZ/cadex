import AppKit
import Checks
import StateGlyph
@testable import UILooks
@testable import Orchestration

// Answering an agent from its card (docs/adr/0023-answer-agent-permissions.md,
// docs/adr/0036-owner-words-reach-the-agent.md): only what is in sight, only the request that was read.

private let short = "npm install && npm run build"
private let long = "npm install && " + String(repeating: "npm run build -- --mode production && ", count: 5) + "rm -rf dist"

let boardAnswerTests: [(name: String, body: Checks.Body)] = [
    ("answers: Allow only with the whole command in sight, at every width, and again when the width changes", { @MainActor in
        let board = BoardFixture([boardFake("run", .needs, ask: boardRun("a", short))])
        var allowed = 0, read = 0
        for width in Array(stride(from: 260 as CGFloat, through: 1900, by: 23)) + [900, 1900, 1000] {
            board.resize(width: width)
            guard let says = board.view("run")?.says else { return Checks.expect(false, "no card") }
            // What AppKit itself would show whole on a tip: empty when nothing is cut.
            let cut = says.cell?.expansionFrame(withFrame: says.bounds, in: says).isEmpty == false
            Checks.expect(board.titles("run") == (cut ? ["Read all", "Deny"] : ["Allow", "Deny"]), "\(width): cut \(cut), \(board.titles("run"))")
            if cut { read += 1 } else { allowed += 1 }
        }
        Checks.expect(allowed > 5 && read > 5, "both seen: \(allowed) whole, \(read) cut")
    }),
    ("answers: a command of several lines, or with what does not show, is read whole first, however short", { @MainActor in
        for command in ["ls\nrm -rf x", "ls  x", "echo a\tb", "echo \u{202E}abc", "echo a\u{200B}b", "ls\r\nrm x", "ls\u{2028}rm x"] {
            let board = BoardFixture([boardFake("run", .needs, ask: boardRun("a", command))], width: 2400)
            Checks.expect(board.titles("run") == ["Read all", "Deny"], "\(command.debugDescription): \(board.titles("run"))")
        }
        let board = BoardFixture([boardFake("run", .needs, ask: boardRun("a", "ls -la\n"))], width: 2400)
        Checks.expect(board.titles("run") == ["Allow", "Deny"], "a break at the end hides nothing")
        Checks.expect(BoardWords.visible("a\u{202E}b\nc") == "a⟨U+202E⟩b\nc")
    }),
    ("answers: Allow and Deny carry the request of the card", { @MainActor in
        let ask = boardRun("a", short), board = BoardFixture([boardFake("run", .needs, ask: ask)])
        board.button("run", "Allow")?.clicked()
        Checks.expect(board.answers.count == 1 && board.answers[0] == (ask, .allow), "\(board.answers)")
        Checks.expect(board.opened.isEmpty, "the button does not open the terminal")
        board.settle()
        Checks.expect(board.titles("run").isEmpty, "nothing more to press: \(board.titles("run"))")
        Checks.expect(views(NSTextField.self, in: board.page).contains { $0.stringValue == "Answer sent" && !$0.isHidden })
        // The same command again is another request: it asks again.
        board.cards[0].ask = boardRun("b", short)
        board.reload()
        Checks.expect(board.titles("run") == ["Allow", "Deny"], "\(board.titles("run"))")
        board.button("run", "Deny")?.clicked()
        Checks.expect(board.answers.last.map { $0 == (boardRun("b", short), .deny) } == true)
    }),
    ("answers: sent, the agent's old report is no new request; another one is", { @MainActor in
        let board = BoardFixture([boardFake("run", .needs, ask: boardRun("a", "ls")), boardFake("ask", .needs, ask: BoardAsk(id: "q", kind: .question, body: "Which?", options: ["Old", "New"], message: "1"))])
        @MainActor func foot(_ id: String) -> [String] { views(NSTextField.self, in: board.view(id)!).filter { !$0.isHiddenOrHasHiddenAncestor }.map(\.stringValue) }
        board.button("run", "Allow")?.clicked()
        board.cards[0].ask = boardRun("report:1", "ls", can: false)
        board.reload()
        Checks.expect(foot("run").contains("Answer sent"), "its own report: \(foot("run"))")
        board.cards[0].ask = boardRun("report:1", "rm x", can: false)
        board.reload()
        Checks.expect(foot("run").contains("Answer in the terminal"), "another: \(foot("run"))")
        board.button("ask", "New")?.clicked()
        board.cards[1].ask = BoardAsk(id: "q", kind: .question, body: "And now?", options: ["Yes", "No"], message: "2")
        board.reload()
        Checks.expect(board.titles("ask") == ["Yes", "No"], "the next question: \(board.titles("ask"))")
    }),
    ("answers: another request in the card's place is never allowed by the old button", { @MainActor in
        let first = boardRun("a", "ls"), second = boardRun("b", "rm -rf x"), board = BoardFixture([boardFake("run", .needs, ask: first)])
        let old = board.button("run", "Allow")
        board.cards[0].ask = second
        board.reload()
        old?.clicked()
        Checks.expect(old != nil && !board.answers.contains { $0.ask == second }, "\(board.answers)")
        // The words change before the card is laid out again: the old button is still there.
        board.view("run")?.update(boardFake("run", .needs, ask: boardRun("c", "rm -rf y")))
        board.button("run", "Allow")?.clicked()
        Checks.expect(board.answers.isEmpty, "\(board.answers)")
    }),
    ("answers: gone when it was answered (in the terminal), it is not taken for sent", { @MainActor in
        let board = BoardFixture([boardFake("run", .needs, ask: boardRun("a", "ls"))])
        board.takes = false
        board.button("run", "Allow")?.clicked()
        board.settle()
        Checks.expect(board.view("run")?.sent == nil)
    }),
    ("answers: Read all shows every line and answers that request; it closes when the card's is another", { @MainActor in
        let ask = boardRun("a", "make check\nrm -rf \u{202E}x"), board = BoardFixture([boardFake("run", .needs, ask: ask), boardFake("other", .working)])
        board.button("run", "Read all")?.clicked()
        let reader = board.document.reader
        Checks.expect(reader.content?.words.stringValue == "Wants to run\nmake check\nrm -rf ⟨U+202E⟩x", "\(reader.content?.words.stringValue ?? "nil")")
        Checks.expect(reader.content?.buttons.map(\.title) == ["Allow", "Deny"])
        Checks.expect(board.answers.isEmpty, "reading answers nothing")
        board.cards[1].text = "another card changed"
        board.reload()
        Checks.expect(reader.content != nil, "it stays while the request is the same")
        let allow = reader.content?.buttons[0] as? DesignButtonView
        board.cards[0].ask = boardRun("b", "rm -rf y")
        board.reload()
        Checks.expect(reader.content == nil && reader.open == nil, "closed")
        allow?.clicked()
        Checks.expect(board.answers.count == 1 && board.answers[0] == (ask, .allow), "only ever the one it showed: \(board.answers)")
        board.button("run", "Read all")?.clicked()
        board.cards[0].ask = nil
        board.cards[0].state = .working
        board.reload()
        Checks.expect(reader.content == nil, "answered in the terminal: closed")
    }),
    ("answers: Read all closes with the board out of sight", { @MainActor in
        let board = BoardFixture([boardFake("run", .needs, ask: boardRun("a", long))])
        board.button("run", "Read all")?.clicked()
        Checks.expect(board.document.reader.content != nil)
        board.page.isHidden = true
        Checks.expect(board.document.reader.content == nil)
    }),
    ("answers: a long request scrolls, with the buttons after its last line", { @MainActor in
        let view = BoardReadView(boardRun("a", (1...80).map { "line \($0)" }.joined(separator: "\n"))) { _ in }
        view.translatesAutoresizingMaskIntoConstraints = false
        view.layoutSubtreeIfNeeded()
        let size = view.fittingSize
        Checks.expect(size.height == 420 && size.width == 330, "\(size)")
        view.frame = NSRect(origin: .zero, size: size)
        view.layoutSubtreeIfNeeded()
        let words = view.words.convert(view.words.bounds, to: view), allow = view.buttons[0].convert(view.buttons[0].bounds, to: view)
        Checks.expect(!view.bounds.intersects(allow), "Allow is past the text: \(allow), the text \(words)")
    }),
    ("answers: a question's options on the card when they fit, else one by one after the question", { @MainActor in
        let few = BoardAsk(id: "q", kind: .question, body: "Which one?", options: ["Old", "New"], message: "answer: Which one? (Old · New)")
        let many = BoardAsk(id: "q2", kind: .question, body: "Which one?", options: ["The first option, with a long label that takes more than one line of the panel to say", "The second", "The third"], message: "m")
        let board = BoardFixture([boardFake("few", .needs, ask: few), boardFake("many", .needs, ask: many), boardFake("none", .needs, ask: BoardAsk(id: "n", kind: .question, body: "Free?", message: "m"))])
        Checks.expect(board.titles("few") == ["Old", "New"] && board.titles("many") == ["See the 3 options"] && board.titles("none") == [])
        board.button("few", "New")?.clicked()
        Checks.expect(board.answers.last.map { $0 == (few, .option(1)) } == true)
        board.button("many", "See the 3 options")?.clicked()
        let content = board.document.reader.content
        Checks.expect(content?.buttons.map(\.title) == many.options)
        (content?.buttons[2] as? DesignButtonView)?.clicked()
        Checks.expect(board.answers.last.map { $0 == (many, .option(2)) } == true)
    }),
    ("answers: only what a hook waits for has Allow", { @MainActor in
        let board = BoardFixture([boardFake("run", .needs, ask: boardRun("report:1", short, can: false)), boardFake("busy", .working, ask: boardRun("a", short))])
        Checks.expect(board.titles("run").isEmpty && board.titles("busy").isEmpty)
        Checks.expect(views(NSTextField.self, in: board.page).contains { $0.stringValue == "Answer in the terminal" && !$0.isHidden })
    }),
    ("clicks: the card opens its terminal, a button only answers", { @MainActor in
        let board = BoardFixture([boardFake("run", .needs, ask: boardRun("a", "ls"))])
        guard let card = board.view("run"), let allow = board.button("run", "Allow") else { return Checks.expect(false, "no card") }
        let middle = allow.convert(NSPoint(x: allow.bounds.midX, y: allow.bounds.midY), to: board.page)
        Checks.expect(board.page.hitTest(board.page.convert(middle, to: board.page.superview)) === allow, "the button takes its click")
        let name = card.convert(NSPoint(x: 80, y: 20), to: board.page)
        Checks.expect(board.page.hitTest(board.page.convert(name, to: board.page.superview)) === card, "the rest is the card's")
        let at = card.convert(NSPoint(x: 80, y: 20), to: nil)
        card.mouseUp(with: pointer(.leftMouseUp, at))
        Checks.expect(board.opened.isEmpty, "a release whose press was elsewhere opens nothing")
        card.mouseDown(with: pointer(.leftMouseDown, at)); card.mouseUp(with: pointer(.leftMouseUp, at))
        Checks.expect(board.opened == ["run"], "\(board.opened)")
    }),
    ("clicks: every answer leaves the second of a double click alone, on the card and in Read all", { @MainActor in
        // Asked, not pressed: AppKit's tracking of a real press ends the test program's main loop, which
        // then leaves with 0 at the next await, whatever failed (2026-12-23).
        let board = BoardFixture([boardFake("run", .needs, ask: boardRun("a", "ls")), boardFake("cut", .needs, ask: boardRun("b", long))])
        board.button("cut", "Read all")?.clicked()
        let all = (board.view("run")?.buttons ?? []) + (board.view("cut")?.buttons ?? []) + (board.document.reader.content?.buttons ?? [])
        Checks.expect(all.count == 6, "\(all.count)")
        Checks.expect(all.allSatisfy { ($0 as? DesignButtonView).map { $0.takes(clicks: 1) && !$0.takes(clicks: 2) } == true })
    }),
    ("clicks: a change between the press and the release waits, so the click is the card's it began on", { @MainActor in
        let real = MousePress.isDown
        defer { MousePress.isDown = real }
        let ask = boardRun("a", "ls"), board = BoardFixture([boardFake("run", .needs, ask: ask, minutes: 9), boardFake("next", .needs, ask: boardRun("b", "rm x"), minutes: 2)])
        let allow = board.button("run", "Allow"), place = board.card("run")
        MousePress.isDown = { true }
        board.cards.removeFirst()
        board.reload()
        Checks.expect(board.button("run", "Allow") === allow && allow?.window != nil && board.card("run") == place, "the pressed button stays in its place")
        allow?.clicked()
        Checks.expect(board.answers.count == 1 && board.answers[0] == (ask, .allow))
        MousePress.isDown = { false }
        for _ in 0..<20 where board.view("run") != nil { try? await Task.sleep(for: .milliseconds(20)) }
        board.settle()
        Checks.expect(board.view("run") == nil && board.card("next") == place, "then it is drawn")
    }),
]
