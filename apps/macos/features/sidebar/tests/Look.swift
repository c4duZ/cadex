import AppKit
import Checks
import Icons
import Menus
@testable import Sidebar
import StateGlyph
import Strings
@testable import UILooks

// The rest of the approved look (docs/design/sidebar/7-cada-linha-conta.html, option B; the owner,
// 2026-12-23): the project's line, the head with the Board, the colors, what a line says.

@MainActor
private func press(_ view: NSView) { (view as? WorkPressView)?.onPress?() }

private func weight(_ label: NSTextField?) -> NSFont.Weight? {
    ((label?.font?.fontDescriptor.object(forKey: .traits) as? [NSFontDescriptor.TraitKey: Any])?[.weight] as? CGFloat).map { NSFont.Weight(rawValue: $0) }
}

@MainActor
let lookChecks: [(name: String, body: Checks.Body)] = [
    ("the foot is gone; the Board is a button beside Projects, lit while its page shows, and stays with nothing open", {
        var ran: [String] = []
        let view = WorkSidebarView { ran.append($0) }
        view.show(open([WorkPlace(id: "a", name: "zsh")]), place: nil)
        let words = view.descendants.compactMap { ($0 as? NSTextField)?.stringValue }
        expect(["Automations", "Machines", "Memory"].allSatisfy { !words.contains($0) }, "\(words)")
        expect(view.head.said == "Projects" && !view.head.isHidden)
        press(view.head.board)
        expect(ran == ["view.board"], "\(ran)")
        view.boardOpen = true
        expect(view.head.board.layer?.backgroundColor == WorkLook.veil(WorkLook.V.selected).cgColor)
        view.setMode(.files)
        expect(view.head.isHidden, "only over the list")
        view.setMode(.work)
        view.showRecents([], openShortcut: "")
        expect(view.head.said == "Recent" && !view.head.isHidden && !view.head.board.isHidden)
    }),
    ("a project's line is 34 pt, nothing at its right; folded, a knot per terminal, 6 at most, the urgent ones; an old request still shows", {
        let places = [GlyphState.idle, nil, .working].enumerated().map { WorkPlace(id: "t\($0)", name: "t\($0)", state: $1) }
        let view = sidebar(open(places))
        @MainActor func knots() -> [GlyphState?] { view.projectLine("/bkdg")?.face.beads ?? [] }
        expect(view.projectLine("/bkdg")?.frame.height == 34 && knots().isEmpty)
        var folded = open(places)[0]
        folded.expanded = false
        view.show([folded], place: nil)
        expect(knots() == [.idle, nil, .working] && view.lineTitles == ["bkdg", "New Project…"], "\(knots())")
        folded.waiting = 1
        expect(folded.beads.last == .some(.needs), "a request whose terminal is not known")
        expect(WorkBeads.fitting([.idle, .idle, .done, nil, .idle, .working, .idle, .needs]) == [.idle, .idle, .done, .idle, .working, .needs],
               "\(WorkBeads.fitting([.idle, .idle, .done, nil, .idle, .working, .idle, .needs]))")
    }),
    ("a project without a terminal: its name quiet, no \"nothing open\", a + under the pointer that opens one", {
        var picked: [String] = []
        let view = sidebar([WorkProject(id: "/a", name: "cadex", terminals: 1, places: [WorkPlace(id: "t", name: "zsh")]), WorkProject(id: "/b", name: "Bea")])
        view.onPickProject = { picked.append($0) }
        let words = view.descendants.compactMap { ($0 as? NSTextField)?.stringValue }
        expect(!words.contains("nothing open"), "\(words)")
        expect(field(view, "Bea")?.textColor == WorkLook.soft && field(view, "cadex")?.textColor == DesignTokens.Color.textPrimary)
        expect(view.projectLine("/b")?.accessibilityLabel() == "Bea, nothing open", "VoiceOver has no quiet color")
        let acts = { (id: String) in (view.projectLine(id)?.descendants ?? []).compactMap { $0 as? WorkAct }.filter { !$0.isHidden } }
        expect(acts("/a").isEmpty && acts("/b").isEmpty, "only under the pointer")
        view.projectLine("/b")?.mouseEntered(with: pointer())
        expect(acts("/b").count == 1)
        acts("/b").first.map(press)
        expect(picked == ["/b"], "\(picked)")
    }),
    ("the fold and the project's page: under the pointer, each takes its own click, the rest of the line goes to the project", {
        var said: [String] = []
        let view = WorkSidebarView { _ in }
        view.onOpenProjectPage = { said.append("page " + $0) }
        view.onToggle = { said.append("fold " + $0) }
        view.onPickProject = { said.append("go " + $0) }
        view.frame = NSRect(x: 0, y: 0, width: 248, height: 300)
        view.show(open([WorkPlace(id: "t", name: "zsh")]), place: nil)
        let row = view.projectLine("/bkdg")!
        row.mouseEntered(with: pointer())
        view.layoutSubtreeIfNeeded()
        let acts = row.descendants.compactMap { $0 as? WorkAct }.filter { !$0.isHidden }
        for act in acts {
            let middle = act.convert(NSPoint(x: act.bounds.midX, y: act.bounds.midY), to: row.superview)
            expect(row.hitTest(middle) === act, "the button takes the click")
            press(act)
        }
        expect(row.hitTest(row.convert(NSPoint(x: 60, y: 10), to: row.superview)) === row)
        press(row)
        expect(said == ["page /bkdg", "fold /bkdg", "go /bkdg"], "\(said)")
        expect(row.accessibilityCustomActions()?.map(\.name) == ["Fold", "Project page"])
    }),
    ("finished and not seen: the name in bold; the one you are in on a veil; what it asks as strong as the name", {
        let view = sidebar(open([WorkPlace(id: "a", name: "New", state: .done, says: "Finished 4m ago", unseen: true),
                                 WorkPlace(id: "b", name: "Seen", state: .done, says: "Finished 9m ago"),
                                 WorkPlace(id: "c", name: "Asks", state: .needs, says: "Wants to run touch x")]), place: "b")
        expect(weight(field(view, "New")) == .semibold && weight(field(view, "Seen")) == .medium && weight(field(view, "Asks")) == .regular)
        expect(view.litTitle == "Seen")
        expect(field(view, "Wants to run touch x")?.textColor == DesignTokens.Color.textPrimary)
        expect(field(view, "Finished 4m ago")?.textColor == WorkLook.soft)
        expect(view.rows[1].accessibilityLabel() == "New, done, not seen yet, Finished 4m ago", "\(String(describing: view.rows[1].accessibilityLabel()))")
    }),
    ("an avatar's letters read on any color, 4.5:1 at least: dark on a light one, light on a dark one", {
        for tint in [[0.60, 0.72, 0.96], [0.95, 0.80, 0.45], [0.55, 0.85, 0.65], [0.90, 0.45, 0.42], [0.12, 0.20, 0.55], [0.45, 0.10, 0.12]] {
            let fill = NSColor(srgbRed: tint[0], green: tint[1], blue: tint[2], alpha: 1)
            let view = sidebar([WorkProject(id: "/a", name: "cadex", tint: tint, terminals: 1)])
            let ink = field(view, "CA")?.textColor ?? .clear
            expect(DesignTokens.contrast(ink, fill) >= 4.5, "\(tint): \(DesignTokens.contrast(ink, fill))")
        }
    }),
    ("a line says the agent's own words, what it asks, or since when it is done; a shell nothing", {
        func say(_ state: GlyphState?, _ message: String = "", ask: String = "", age: String = "4m") -> String {
            WorkSays.text(state, message: message, ask: ask, age: age)
        }
        defer { Strings.language = .en }
        expect(say(.working, "Reading App.swift") == "Reading App.swift")
        // An agent always has its second line: the list jumped 16 pt as its words came and went.
        expect(say(.working) == "Working" && say(.working, " \n") == "Working" && say(.needs) == "Needs you" && say(.idle, age: "") == "Idle", "only its state, never a made-up sentence")
        expect(say(.needs, ask: "wants to run touch x") == "Wants to run touch x")
        expect(say(.done) == "Finished 4m ago" && say(.done, age: "") == "Finished just now" && say(.failed) == "Failed 4m ago")
        expect(say(.idle) == "Idle for 4m" && say(nil, "x").isEmpty)
        Strings.language = .pt
        expect(say(.done) == "Terminou há 4m" && say(.idle) == "Parado há 4m")
    }),
    ("a closed sidebar, or one on Files, draws nothing; shown again, it has the newest", {
        let view = sidebar(open([WorkPlace(id: "a", name: "Chat", state: .working, says: "One")]))
        view.setFiles(NSView())
        let row = view.rows[1] as? WorkTerminalRow, before = row?.changes
        @MainActor func say(_ words: String) { view.show(open([WorkPlace(id: "a", name: "Chat", state: .working, says: words)]), place: nil) }
        view.isHidden = true
        say("Two")
        expect(row?.changes == before, "closed")
        view.isHidden = false
        expect(row?.place.says == "Two" && view.rows[1] === row, "\(String(describing: row?.place.says))")
        view.setMode(.files)
        say("Three")
        expect(row?.place.says == "Two", "on Files")
        view.setMode(.work)
        expect(row?.place.says == "Three")
    }),
    ("the order, a project that comes in and one that goes: the other lines keep their views", {
        let a = WorkProject(id: "/a", name: "a", terminals: 1, expanded: true, places: [WorkPlace(id: "1", name: "one")])
        let b = WorkProject(id: "/b", name: "b"), c = WorkProject(id: "/c", name: "c")
        let view = sidebar([a, b])
        let kept = view.rows
        view.show([c, b, a], place: nil)
        expect(view.lineTitles == ["c", "b", "a", "one", "New Project…"], "\(view.lineTitles)")
        expect(view.rows[2] === kept[0] && view.rows[3] === kept[1] && view.rows[1] === kept[2])
        view.show([a], place: nil)
        expect(view.lineTitles == ["a", "one", "New Project…"] && view.rows[1] === kept[1], "\(view.lineTitles)")
    }),
    ("a theme and a translucent window: the veils, the thread and the quiet text follow", {
        defer { DesignTokens.applyTheme(chrome: nil, text: nil) }
        let view = sidebar(open([WorkPlace(id: "a", name: "Chat", state: .done, says: "Finished 4m ago")]), place: "a")
        let before = DesignTokens.themedColors()
        let ink = NSColor(srgbRed: 0.1, green: 0.1, blue: 0.12, alpha: 1)
        DesignTokens.applyTheme(chrome: NSColor(srgbRed: 0.96, green: 0.96, blue: 0.97, alpha: 1), text: ink, glass: true)
        DesignTokens.repaint(view, from: before)
        try? await Task.sleep(for: .milliseconds(50))
        let veil = WorkLook.veil(WorkLook.V.selected).cgColor
        expect(DesignTokens.avatar(nil).fill.alphaComponent < 1, "a project without a color keeps its square over glass")
        expect(view.rows[1].descendants.contains { $0.layer?.backgroundColor == veil }, "the selection is still the old theme's")
        expect(field(view, "Finished 4m ago")?.textColor == WorkLook.soft && field(view, "Chat")?.textColor == DesignTokens.Color.textPrimary)
        expect(DesignTokens.contrast(WorkLook.soft, .white) >= 4.5, "over glass, on white: \(DesignTokens.contrast(WorkLook.soft, .white))")
    }),
    ("dragged, a project goes where it is let go, two of the same name apart; an image drop and the right click stay on its line", {
        var moved: [[String]] = []
        let view = sidebar([WorkProject(id: "/a", name: "app"), WorkProject(id: "/b", name: "app"), WorkProject(id: "/c", name: "c")])
        view.onMove = { moved.append([$0] + $1) }
        view.menuFor = { [MenuEntry($0) {}] }
        let row = view.projectLine("/a")!, end = view.projectLine("/c")!.convert(NSPoint(x: 20, y: 2), to: nil)
        @MainActor func mouse(_ type: NSEvent.EventType, _ at: NSPoint) -> NSEvent {
            NSEvent.mouseEvent(with: type, location: at, modifierFlags: [], timestamp: 0, windowNumber: view.window!.windowNumber, context: nil,
                               eventNumber: 0, clickCount: 1, pressure: 1)!
        }
        row.mouseDown(with: mouse(.leftMouseDown, row.convert(NSPoint(x: 20, y: 10), to: nil)))
        row.mouseDragged(with: mouse(.leftMouseDragged, end))
        row.mouseUp(with: mouse(.leftMouseUp, end))
        expect(moved == [["/a", "/b", "/c", "/a"]] || moved == [["/a", "/b", "/a", "/c"]], "\(moved)")
        expect(row.rightMenu?().map(\.title) == ["/a"] && row.registeredDraggedTypes.contains(.fileURL))
    }),
]
