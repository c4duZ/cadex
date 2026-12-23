import AppKit
import Checks
@testable import Sidebar
import StateGlyph
import Strings
import UILooks

// The approved look of the Work list (docs/design/sidebar/7-cada-linha-conta.html, option B): what
// the rows say and how much room they take. The owner's one rule for it: "a segunda linha não pode
// quebrar de jeito nenhum" (2026-12-23).

/// Texts an agent could report: too long, with line breaks, one word with no place to break.
private let long = String(repeating: "reading the settings of the session ", count: 9).prefix(300).description
private let broken = "Editing App.swift\nthen running\r\n\tthe tests\u{2028}and more\n\n"
private let word = String(repeating: "abcdefghij", count: 30)

@MainActor
func looks(_ zoom: CGFloat = 1, compact: Bool = false, font: CGFloat = 13) {
    UILooks.configure(zoom: zoom, compact: compact, fontFamily: "", fontSize: font)
}

@MainActor
func sidebar(_ projects: [WorkProject], place: String? = nil, width: CGFloat = 248, height: CGFloat = 600) -> WorkSidebarView {
    let view = WorkSidebarView { _ in }
    view.frame = NSRect(x: 0, y: 0, width: width, height: height)
    let window = NSWindow(contentRect: view.frame, styleMask: [.borderless], backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    window.contentView = view
    view.show(projects, place: place)
    view.layoutSubtreeIfNeeded()
    return view
}

func open(_ places: [WorkPlace]) -> [WorkProject] {
    [WorkProject(id: "/bkdg", name: "bkdg", terminals: places.count, expanded: true, places: places)]
}

@MainActor
func field(_ view: NSView, _ text: String) -> NSTextField? {
    view.descendants.compactMap { $0 as? NSTextField }.first { $0.stringValue == text && !$0.isHiddenOrHasHiddenAncestor }
}

/// The line of the list a view stands in.
@MainActor
func line(_ view: WorkSidebarView, of label: NSView?) -> WorkPressView? {
    var at = label
    while let up = at?.superview, up !== view.list { at = up }
    return at as? WorkPressView
}

@MainActor
func pointer() -> NSEvent {
    NSEvent.enterExitEvent(with: .mouseEntered, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil, eventNumber: 0,
                           trackingNumber: 0, userData: nil)!
}

/// How tall the label's text wants to be in the width it has: more than one line's, it wrapped.
@MainActor
func textHeight(_ label: NSTextField) -> CGFloat {
    label.cell?.cellSize(forBounds: NSRect(x: 0, y: 0, width: label.bounds.width, height: 10_000)).height ?? 0
}

@MainActor
private func oneLine(_ raw: String, state: GlyphState, width: CGFloat, _ where_: String) {
    let said = raw.split { $0.isWhitespace }.joined(separator: " ")
    let calm = sidebar(open([WorkPlace(id: "a", name: "Name", state: state, says: "Short")]), width: width)
    let view = sidebar(open([WorkPlace(id: "a", name: raw, state: state, says: raw)]), width: width)
    let fields = view.descendants.compactMap { $0 as? NSTextField }.filter { $0.stringValue == said }
    expect(fields.count == 2, "\(where_): the name and the second line, breaks turned into spaces: \(fields.count) of 2")
    guard let short = field(calm, "Short"), let name = field(calm, "Name") else { return expect(false, "\(where_): no second line") }
    for label in fields {
        expect(textHeight(label) <= max(textHeight(short), textHeight(name)), "\(where_): it wrapped: \(textHeight(label))")
        expect(label.lineBreakMode == .byTruncatingTail, "\(where_): what does not fit ends in …")
        let row = line(view, of: label)
        expect(row?.frame.height == line(calm, of: short)?.frame.height, "\(where_): the line's height changed with the text: \(String(describing: row?.frame.height))")
        expect(row.map { $0.bounds.contains(label.convert(label.bounds, to: $0)) } == true, "\(where_): it left the line: \(label.frame)")
        expect(row?.toolTip?.contains(said) == true, "\(where_): the whole text in the tip")
        expect(row?.accessibilityLabel()?.contains(said) == true, "\(where_): VoiceOver reads it")
    }
    expect(view.list.frame.width <= width, "\(where_): the text pushed the list wider")
}

@MainActor
let lineChecks: [(name: String, body: Checks.Body)] = [
    ("the second line and the name are ONE line: any width, state, language and zoom; 300 characters, line breaks, one long word", {
        defer { looks(); Strings.language = .en }
        for (zoom, compact, font) in [(0.8, false, 13), (1, false, 13), (1, true, 13), (1.5, false, 13), (1, true, 20)] as [(CGFloat, Bool, CGFloat)] {
            looks(zoom, compact: compact, font: font)
            for language in [Language.en, .pt] {
                Strings.language = language
                for width in [240, 248, 400, 640] as [CGFloat] {
                    for state in [GlyphState.working, .needs, .done, .failed, .idle] {
                        for text in [long, broken, word] { oneLine(text, state: state, width: width, "zoom \(zoom) compact \(compact) font \(font) \(language) \(width) \(state)") }
                    }
                }
            }
        }
    }),
    ("a terminal without an agent, or with nothing to say, is one line; with something to say, two", {
        let view = sidebar(open([WorkPlace(id: "a", name: "zsh"), WorkPlace(id: "b", name: "Quiet", state: .working),
                                 WorkPlace(id: "c", name: "Busy", state: .working, says: "Reading App.swift")]))
        let heights = ["zsh", "Quiet", "Busy"].map { line(view, of: field(view, $0))?.frame.height ?? 0 }
        expect(heights == [28, 28, 44], "\(heights)")
        let blank = line(view, of: field(view, "Quiet"))?.descendants.compactMap { $0 as? NSTextField }.filter { !$0.isHidden && $0.stringValue.isEmpty }
        expect(blank?.isEmpty == true, "no empty second line")
    }),
    ("a message that changes keeps the same line, the scroll and the pointer's highlight; an equal one touches nothing", {
        func model(_ says: String) -> [WorkProject] {
            open((0..<30).map { WorkPlace(id: "t\($0)", name: "Conversation \($0)", state: .working, says: $0 == 20 ? says : "Steady") })
        }
        let view = sidebar(model("First"), height: 300)
        view.scroll.contentView.scroll(to: NSPoint(x: 0, y: 200))
        let row = line(view, of: field(view, "First")) as? WorkTerminalRow
        let steady = line(view, of: field(view, "Conversation 3")) as? WorkTerminalRow
        row?.mouseEntered(with: pointer())
        let before = steady?.changes
        view.show(model("Second"), place: nil)
        view.layoutSubtreeIfNeeded()
        expect(row != nil && line(view, of: field(view, "Second")) === row, "the line was built again")
        expect(line(view, of: field(view, "Conversation 3")) === steady, "the others too")
        expect(row?.hovering == true && row?.descendants.contains { $0.layer?.backgroundColor == WorkLook.veil(WorkLook.V.hover).cgColor } == true, "the pointer's highlight went out")
        expect(before != nil && steady?.changes == before, "a line with the same text wrote or painted again")
        expect(view.scroll.contentView.bounds.minY == 200, "the scroll moved: \(view.scroll.contentView.bounds.minY)")
    }),
]
