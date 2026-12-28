import AppKit
import Checks
import Icons
@testable import Sidebar
import StateGlyph
@testable import UILooks

// A line taken off the list before its time (the owner, 2026-12-28): the ✕ under the pointer, or the
// line pulled to the left with the mouse, two fingers or a mouse's side wheel.

private let ended = WorkPlace(id: "s2", name: "APP-21 · qa-pr", state: .done, says: "Finished 2m ago", clear: "Take off")
private let places = [WorkPlace(id: "bot:R", name: "Alfa", icon: .robot, note: "1 of 4", clear: "Clear"),
                      WorkPlace(id: "s1", name: "APP-18 · loop-akt", state: .working, says: "Bash: make"), ended]

@MainActor private func list() -> (view: WorkSidebarView, row: (String) -> WorkTerminalRow, cleared: () -> [String], picked: () -> [String]) {
    let view = sidebar(open(places))
    final class Said { var cleared: [String] = [], picked: [String] = [] }
    let said = Said()
    view.onClearPlace = { said.cleared.append($0) }
    view.onPickPlace = { said.picked.append($0) }
    return (view, { id in view.rows.compactMap { $0 as? WorkTerminalRow }.first { $0.place.id == id }! }, { said.cleared }, { said.picked })
}

@MainActor private func mouse(_ type: NSEvent.EventType, _ row: NSView, _ x: CGFloat) -> NSEvent {
    let at = row.convert(NSPoint(x: row.bounds.midX + x, y: row.bounds.midY), to: nil)
    return NSEvent.mouseEvent(with: type, location: at, modifierFlags: [], timestamp: 0, windowNumber: row.window!.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
}

@MainActor private func drag(_ row: WorkTerminalRow, _ far: CGFloat) {
    row.mouseDown(with: mouse(.leftMouseDown, row, 0))
    row.mouseDragged(with: mouse(.leftMouseDragged, row, far / 2))
    row.mouseDragged(with: mouse(.leftMouseDragged, row, far))
    row.mouseUp(with: mouse(.leftMouseUp, row, far))
}

/// Left is positive here, as the device says it. `phase`: 1 began, 2 changed, 4 ended; 0, a mouse's wheel.
private func turn(_ left: Int32, up: Int32 = 0, phase: Int64 = 0, at seconds: Double) -> NSEvent {
    let event = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: up, wheel2: left, wheel3: 0)!
    event.setIntegerValueField(.scrollWheelEventScrollPhase, value: phase)
    event.timestamp = CGEventTimestamp(seconds * 1e9)
    return NSEvent(cgEvent: event)!
}

@MainActor
let clearChecks: [(name: String, body: Checks.Body)] = [
    ("the ✕ is there under the pointer, only on a line that ended; its click clears and opens nothing", {
        let (view, row, cleared, picked) = list()
        for id in ["s1", "s2", "bot:R"] { row(id).mouseEntered(with: pointer()) }
        view.layoutSubtreeIfNeeded()
        expect(row("s1").cross.isHidden && !row("s2").cross.isHidden && row("bot:R").cross.isHidden && !row("bot:R").word.isHidden)
        expect(field(view, "1 of 4") == nil && row("bot:R").word.title == "Clear", "the word takes the note's place")
        expect(row("s2").cross.toolTip == "Take off" && row("s2").accessibilityCustomActions()?.first?.name == "Take off")
        let cross = row("s2").cross, middle = cross.convert(NSPoint(x: cross.bounds.midX, y: cross.bounds.midY), to: row("s2").superview)
        expect(row("s2").hitTest(middle) === cross)
        cross.onPress?()
        row("bot:R").word.onPress?()
        expect(cleared() == ["s2", "bot:R"] && picked().isEmpty, "\(cleared()) \(picked())")
        let name = field(view, ended.name)!
        expect(name.convert(name.bounds, to: row("s2")).maxX <= cross.convert(cross.bounds, to: row("s2")).minX, "the name ran under the ✕")
        row("bot:R").mouseExited(with: pointer())
        expect(field(view, "1 of 4") != nil && row("bot:R").word.isHidden)
    }),
    ("pulled to the left with the mouse it leaves; a little, or to the right, it comes back; a click still opens", {
        let (_, row, cleared, picked) = list()
        drag(row("s2"), -30)
        drag(row("s2"), 90)
        expect(cleared().isEmpty && row("s2").swipe.offset == 0, "\(cleared())")
        drag(row("s1"), -120)
        expect(cleared().isEmpty, "one that runs does not leave")
        let before = picked().count
        drag(row("s2"), -2)
        expect(picked().count == before + 1 && picked().last == "s2", "\(picked())")
        drag(row("s2"), -90)
        expect(cleared() == ["s2"] && picked().count == before + 1, "\(cleared()) \(picked())")
    }),
    ("two fingers to the left: it leaves when they lift; up and down is the list's", {
        let (_, row, cleared, _) = list()
        for (left, up, phase) in [(4, 1, 1), (50, 2, 2), (30, 0, 2)] as [(Int32, Int32, Int64)] { row("s2").scrollWheel(with: turn(left, up: up, phase: phase, at: 10)) }
        expect(row("s2").swipe.leaves && cleared().isEmpty, "\(row("s2").swipe.offset)")
        row("s2").scrollWheel(with: turn(0, phase: 4, at: 10.1))
        expect(cleared() == ["s2"], "\(cleared())")
        let (_, other, none, _) = list()
        for (left, up, phase) in [(1, 6, 1), (80, 9, 2), (0, 0, 4)] as [(Int32, Int32, Int64)] { other("s2").scrollWheel(with: turn(left, up: up, phase: phase, at: 20)) }
        expect(none().isEmpty && other("s2").swipe.offset == 0, "a scroll that began up and down")
    }),
    ("a mouse's side wheel: it leaves once far enough, and the same turn takes no other line", {
        let (_, row, cleared, _) = list()
        row("s2").scrollWheel(with: turn(-90, at: 30))
        expect(row("s2").swipe.offset == 0 && cleared().isEmpty, "to the right, nothing")
        row("s2").scrollWheel(with: turn(40, at: 30.1))
        expect(cleared().isEmpty && row("s2").swipe.offset == -40, "\(row("s2").swipe.offset)")
        row("s2").scrollWheel(with: turn(40, at: 30.2))
        expect(cleared() == ["s2"], "\(cleared())")
        let (_, next, after, _) = list()
        for step in 1...4 { next("s2").scrollWheel(with: turn(40, at: 30.2 + Double(step) * 0.1)) }
        expect(after().isEmpty, "the same turn")
        for step in 0...1 { next("s2").scrollWheel(with: turn(40, at: 32 + Double(step) * 0.1)) }
        expect(after() == ["s2"], "a new turn")
    }),
    ("the picture of a finished line under the pointer (CADEX_SNAPSHOT_DIR)", {
        guard let dir = ProcessInfo.processInfo.environment["CADEX_SNAPSHOT_DIR"] else { return }
        picture("sidebar-clear", dir, height: 260) { view in
            view.show(open(places + [WorkPlace(id: "s3", name: "APP-30 · iss-audit", state: .failed, says: "Failed 1m ago", clear: "Take off")]), place: nil)
            let rows = view.rows.compactMap { $0 as? WorkTerminalRow }
            rows.filter { $0.place.id != "s3" }.forEach { $0.mouseEntered(with: pointer()) }
            if let last = rows.last { last.swipe.pull(to: -40); last.slide(to: -40, share: last.swipe.share, animated: false) }
        }
    }),
]
