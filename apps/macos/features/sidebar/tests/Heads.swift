import AppKit
import Checks
import Icons
@testable import Sidebar
import StateGlyph
import Strings
@testable import UILooks

// A line that heads others in a project (a bot over its sessions, plan 45): the sidebar draws an icon
// and a note, and knows no bot; and the word that the list is in sight, for what is read only then.

private func bots(_ name: String = "Alfa", note: String = "2 of 4") -> [WorkPlace] {
    [WorkPlace(id: "t", name: "Gallery on the phone", state: .done, says: "Finished 9m ago"),
     WorkPlace(id: "bot:R", name: name, icon: .robot, note: note, tip: "account Acme"),
     WorkPlace(id: "s1", name: "APP-18 · loop-akt", state: .working, says: "Bash: make check-pr"),
     WorkPlace(id: "s2", name: "APP-18 · PR #35 · qa-pr", state: .needs, says: "On the phone, does the focus hold for video too?"),
     WorkPlace(id: "s3", name: "APP-21 · iss-audit", state: .failed, says: "Failed 1m ago")]
}

@MainActor
let headChecks: [(name: String, body: Checks.Body)] = [
    ("a line that heads others: its icon in the knot's place, the note whole at the right, one line, a click of its own", {
        for width in [240, 248, 400] as [CGFloat] {
            for name in ["Alfa", String(repeating: "long name ", count: 30)] {
                let view = sidebar(open(bots(name)), width: width)
                guard let note = field(view, "2 of 4"), let row = line(view, of: note) as? WorkTerminalRow else { return expect(false, "no note") }
                expect(row.frame.height == 28 && note.bounds.width >= note.attributedStringValue.size().width, "\(width): \(row.frame.height) \(note.frame)")
                let label = field(view, WorkLook.oneLine(name))
                expect(label.map { $0.convert($0.bounds, to: row).maxX <= note.convert(note.bounds, to: row).minX } == true, "\(width): the name ran over the note")
                expect(row.toolTip?.contains("Acme") == true && row.accessibilityLabel()?.contains("2 of 4") == true)
                expect(!row.descendants.contains { $0 is StateGlyphView && !$0.isHidden }, "no state of its own")
            }
        }
        let view = sidebar(open(bots()))
        var picked: [String] = []
        view.onPickPlace = { picked.append($0) }
        view.press("Alfa")
        view.press("APP-18 · loop-akt")
        expect(picked == ["bot:R", "s1"], "\(picked)")
    }),
    ("folded, the head is no bead; a project with only such lines does not step back", {
        let project = WorkProject(id: "/p", name: "Portfolio", terminals: 0, expanded: true, places: Array(bots().dropFirst()))
        expect(project.beads == [.working, .needs, .failed], "\(project.beads)")
        let row = sidebar([project]).projectLine("/p")
        expect(row?.descendants.first { $0 is WorkAvatar }?.alphaValue == 1)
    }),
    ("the note changes in place", {
        let view = sidebar(open(bots()))
        let row = line(view, of: field(view, "2 of 4"))
        view.show(open(bots(note: "")), place: nil)
        view.layoutSubtreeIfNeeded()
        expect(row != nil && line(view, of: field(view, "Alfa")) === row && field(view, "2 of 4") == nil)
    }),
    ("the app is told when the list comes into sight and when it leaves: Files, hidden, out of the window", {
        let view = sidebar(open(bots()))
        var told: [Bool] = []
        view.onSeen = { told.append($0) }
        view.setMode(.files)
        view.setMode(.work)
        view.isHidden = true
        view.isHidden = false
        view.superview?.isHidden = true
        view.superview?.isHidden = false
        view.show(open(bots(note: "1 of 4")), place: nil)
        view.window?.contentView = NSView()
        expect(told == [true, false, true, false, true, false, true, false], "\(told)")
    }),
    ("the picture of a project with a bot (CADEX_SNAPSHOT_DIR)", {
        guard let dir = ProcessInfo.processInfo.environment["CADEX_SNAPSHOT_DIR"] else { return }
        defer { DesignTokens.applyTheme(chrome: nil, text: nil) }
        let project = WorkProject(id: "/p", name: "Portfolio", tint: [0.6, 0.72, 0.96], terminals: 1, expanded: true, places: bots())
        let other = WorkProject(id: "/q", name: "bkdg", tint: [0.93, 0.78, 0.47], expanded: true, places: [WorkPlace(id: "bot:P", name: "Beta", icon: .robot, note: "1 of 4"),
                                                                                                    WorkPlace(id: "s9", name: "WEB-212 · iss-audit", state: .working, says: "Read: src/captura/fila.ts")])
        picture("sidebar-bots", dir, height: 420) { $0.show([project, other], place: "s1") }
        DesignTokens.applyTheme(chrome: NSColor(srgbRed: 0.94, green: 0.945, blue: 0.955, alpha: 1), text: NSColor(srgbRed: 0.11, green: 0.12, blue: 0.14, alpha: 1))
        picture("sidebar-bots-light", dir, height: 420) { $0.show([project, other], place: "bot:P") }
    }),
]
