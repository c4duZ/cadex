import AppKit
import Checks
@testable import Sidebar
import StateGlyph

@MainActor
let speedChecks: [(name: String, body: Checks.Body)] = [
    ("the list in place: one terminal's state changes, 12 projects open with 5 terminals each", {
        let view = WorkSidebarView { _ in }
        view.frame = NSRect(x: 0, y: 0, width: 248, height: 800)
        let window = NSWindow(contentRect: view.frame, styleMask: [.borderless], backing: .buffered, defer: true)
        window.contentView = view
        func model(_ n: Int) -> [WorkProject] {
            (0..<12).map { p in WorkProject(id: "/p\(p)", name: "project \(p)", terminals: 5, expanded: true, places: (0..<5).map { t in
                WorkPlace(id: "t\(p)-\(t)", name: "Conversation \(p) \(t)", state: p == 3 && t == 2 ? (n % 2 == 0 ? .working : .done) : .idle,
                          says: p == 3 && t == 2 ? "Step \(n)" : "Idle for 4m") }) }
        }
        view.show(model(1), place: "t0-0"); view.layoutSubtreeIfNeeded(); view.displayIfNeeded()
        let clock = ContinuousClock()
        let spent = clock.measure { for n in 0..<200 { view.show(model(n), place: "t0-0"); view.layoutSubtreeIfNeeded(); view.displayIfNeeded() } }
        // Built again at each change, as it was, the same took 97 to 217 ms (debug, 2026-12-23).
        print("SPEED after: \(spent / 200) per change")
        expect(spent / 200 < .milliseconds(10), "\(spent / 200) per change")
    }),
]
