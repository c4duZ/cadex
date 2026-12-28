import Checks
import AppKit
import Customize
import Icons
import Menus
import Foundation
@testable import StatusBar
import UILooks

// Tests of the status-bar feature. Run with `make macos-test` (see
// shared/checks/Checks.swift for why this is an executable).

let exitCode = await Checks.run([
    ("a clickable item lights up under the pointer, with room around it; a plain one does not", {
        let branch = StatusLabel(icon: .gitBranch)
        let plain = StatusLabel(icon: nil)
        branch.onClick = {}
        let highlight = branch.trackingAreas.compactMap { $0.owner as? HoverHighlight }.first
        expect(highlight != nil && plain.trackingAreas.allSatisfy { !($0.owner is HoverHighlight) })
        highlight?.mouseEntered(NSEvent())
        expect(branch.layer?.backgroundColor != nil && branch.layer?.cornerRadius == 5)
        highlight?.mouseExited(NSEvent())
        expect(branch.layer?.backgroundColor == nil)
    }),
    ("an item's colors are the theme's now, not the ones it was made with (2026-12-26: RAM vanished on the light theme)", {
        defer { DesignTokens.applyTheme(chrome: nil, text: nil) }
        DesignTokens.applyTheme(chrome: nil, text: nil)
        let label = StatusLabel(icon: nil)
        let words = { label.subviews.flatMap { [$0] + $0.subviews }.compactMap { $0 as? NSTextField }.first?.textColor }
        let night = words()
        DesignTokens.applyTheme(chrome: .white, text: .black)
        label.tint = nil
        expect(words() == DesignTokens.StatusBar.color && words() != night, "\(String(describing: words()))")
    }),
    ("an item that grows makes the next one slide to its place, not jump", {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 30), styleMask: [.borderless], backing: .buffered, defer: false)
        let stack = SlidingStack()
        stack.frame = NSRect(x: 0, y: 0, width: 600, height: 30)
        window.contentView?.addSubview(stack)
        let first = StatusLabel(icon: nil), second = StatusLabel(icon: nil)
        first.text = "main"
        second.text = "bhband"
        stack.addArrangedSubview(first)
        stack.addArrangedSubview(second)
        // The room left goes to a spacer, as on the bar: without it the stack sometimes stretched
        // the first label to the whole width and the second never moved (flaky, 2026-11-17).
        let spacer = NSView()
        spacer.setContentHuggingPriority(.init(1), for: .horizontal)
        stack.addArrangedSubview(spacer)
        stack.layoutSubtreeIfNeeded()
        let before = second.frame.minX
        first.text = "feature/a-very-long-branch-name"
        stack.layoutSubtreeIfNeeded()
        expect(second.frame.minX > before, "\(before) → \(second.frame.minX)")
        expect(second.layer?.animation(forKey: "slide") != nil, "it slides from where it was")
        first.maxTextWidth = 60
        stack.layoutSubtreeIfNeeded()
        expect(first.frame.width < 90, "a long text is capped: \(first.frame.width)")
    }),
    ("the saved sides keep their order and drop unknown and repeated ids", {
        let placed = StatusBarLayout.placed(left: ["folder", "nope"], right: ["ram", "folder", "cpu"], known: ["folder", "environment", "ram", "cpu"])
        expect(placed.left == ["folder"] && placed.right == ["ram", "cpu"] && placed.problems.count == 2, "\(placed)")
    }),
    ("showing an item puts it at the end of its usual side; hiding takes it from either", {
        let shown = StatusBarLayout.toggled(left: ["folder"], right: ["environment"], "ram", side: .right)
        expect(shown.left == ["folder"] && shown.right == ["environment", "ram"])
        let hidden = StatusBarLayout.toggled(left: ["folder", "ram"], right: [], "ram", side: .right)
        expect(hidden.left == ["folder"] && hidden.right.isEmpty)
    }),
    ("nothing open keeps only the given items; a narrow window keeps one left and two right, the rest in the \"…\"", {
        let left = ["project", "agents"], right = ["drawer", "memory", "usage", "keepAwake", "environment"]
        let none = StatusBarLayout.shown(left: left, right: right, only: ["drawer", "usage", "keepAwake", "environment"], compact: false)
        expect(none.left.isEmpty && none.right == ["drawer", "usage", "keepAwake", "environment"] && none.folded.isEmpty, "\(none)")
        let narrow = StatusBarLayout.shown(left: left, right: right, only: nil, compact: true)
        expect(narrow.left == ["project"] && narrow.right == ["drawer", "memory"], "\(narrow)")
        expect(narrow.folded == ["agents", "usage", "keepAwake", "environment"], "\(narrow.folded)")
        let bar = StatusBarView()
        bar.compact = true
        expect(bar.folded.isEmpty, "the bar alone has one item: nothing folds")
    }),
    ("with nothing set the bar is the project, the agents and the account left; this Mac, the machines, the phone and the update right", {
        expect(StatusBarLayout.defaultLeft == ["project", "agents", "browser", "usage"])
        expect(StatusBarLayout.defaultRight == ["mac", "machines", "phone", "update"])
        let bar = StatusBarView()
        expect(bar.left.isEmpty && bar.right.isEmpty, "the bar alone has no item: \(bar.left) \(bar.right)")
    }),
    ("Customize lists Left and Right with the hidden ones under their side, and gives the sides back", {
        let bar = StatusBarView()
        bar.add([StatusItem(id: "project", title: "Project", side: .left, view: NSView()), StatusItem(id: "keepAwake", title: "Keep awake", side: .right, view: NSView()),
                 MacItem.make(MacCard())])
        bar.setLayout(left: ["project"], right: ["mac"])
        let entries = StatusBarLayout.entries(left: bar.left, right: bar.right, catalog: bar.catalogItems)
        let sections = CustomizeLayout.sections(entries).map { $0.map(\.id) }
        expect(sections == [["project"], ["mac", "keepAwake"]], "\(sections)")
        let back = StatusBarLayout.sides(from: entries)
        expect(back.left == ["project"] && back.right == ["mac"], "\(back)")
    }),
    ("nothing hidden weighs: no stats timer for a hidden item or a bar off screen", {
        let bar = StatusBarView()
        bar.add([MacItem.make(MacCard())])
        bar.setLayout(left: [], right: [])
        expect(!SystemStats.shared.isRunning, "a hidden This Mac reads nothing")
        bar.setLayout(left: [], right: ["mac"])
        expect(!SystemStats.shared.isRunning, "shown, but in no window on screen: still nothing")
        expect(bar.catalogItems.first { $0.id == "mac" }?.isVisible == false)
    }),
    ("memory is tight only when it is almost gone, not on the system's first warning", {
        let gb: UInt64 = 1_073_741_824
        var reading = SystemStats.Reading(ramUsed: 12 * gb, ramTotal: 16 * gb, cpu: 10, own: 0)
        reading.pressure = 2
        expect(!reading.isTight, "12 of 16 GB")
        reading.ramUsed = 15 * gb
        expect(reading.isTight)
        reading.ramUsed = 12 * gb
        reading.pressure = 4
        expect(reading.isTight, "critical is critical")
        let chrome = AppUsage(name: "Browser", memory: 6 * gb, cpu: 1)
        expect(MacCard.sentence(tight: true, heaviest: chrome, agents: 0).contains("Browser alone uses 6.0 GB"))
        expect(MacCard.sentence(tight: false, heaviest: chrome, agents: 3).contains("3 more agents"))
        expect(MacCard.roomForAgents(free: 3 * gb, each: 0) == 5 && MacCard.roomForAgents(free: 3 * gb, each: gb) == 2)
    }),
    ("a forgotten server: its terminal gone, and more than a day running", {
        let now = Date(), old = now.addingTimeInterval(-2 * 86_400)
        expect(ForgottenServer.isForgotten(pid: 20, session: 10, leaderAlive: false, since: old, now: now))
        expect(!ForgottenServer.isForgotten(pid: 20, session: 10, leaderAlive: true, since: old, now: now), "its terminal is open")
        expect(!ForgottenServer.isForgotten(pid: 20, session: 10, leaderAlive: false, since: now.addingTimeInterval(-3600), now: now), "from today")
        expect(!ForgottenServer.isForgotten(pid: 20, session: 20, leaderAlive: false, since: old, now: now), "a service of the system")
    }),
    ("the ports a process group listens on, read from the kernel", {
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        defer { close(fd) }
        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        address.sin_port = 0
        _ = withUnsafePointer(to: &address) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) } }
        listen(fd, 1)
        var bound = sockaddr_in()
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        _ = withUnsafeMutablePointer(to: &bound) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { getsockname(fd, $0, &length) } }
        let port = UInt16(bigEndian: bound.sin_port)
        let ports = ListeningPorts.ports(inGroups: [getpgrp()])
        expect(ports.contains(port), "\(port) in \(ports)")
        expect(ListeningPorts.ports(inGroups: [0, -1]).isEmpty)
    }),
    ("a closing window stops every item's reading", {
        let bar = StatusBarView()
        var seen: [Bool] = []
        let item = StatusItem(id: "probe", title: "Probe", view: NSView())
        item.onVisible = { seen.append($0) }
        bar.add([item])
        bar.setLayout(left: [], right: ["probe"])
        item.setVisible(true)
        bar.stopReading()
        expect(seen == [true, false] && !item.isVisible, "\(seen)")
    }),
    ("the stats run while something watches and stop with the last one", {
        var readings: [SystemStats.Reading] = []
        let token = SystemStats.shared.watch { readings.append($0) }
        expect(SystemStats.shared.isRunning && readings.count == 1)
        let first = readings.first
        expect((first?.ramTotal ?? 0) > 0 && (first?.ramUsed ?? 0) > 0 && (first?.own ?? 0) > 0, "\(String(describing: first))")
        expect(first?.cpu == nil, "no interval yet on the first reading")
        SystemStats.shared.stop(token)
        expect(!SystemStats.shared.isRunning)
        expect(SystemStats.memoryText(12 * 1_073_741_824 + 429_496_730, of: 16 * 1_073_741_824) == "12.4 / 16 GB")
        expect(SystemStats.sizeText(61 * 1_048_576) == "61 MB" && SystemStats.sizeText(1_288_490_189) == "1.2 GB")
    }),
    ("a picture of a full bar, with CADEX_SNAPSHOT_DIR", {
        guard let dir = ProcessInfo.processInfo.environment["CADEX_SNAPSHOT_DIR"] else { return }
        let bar = StatusBarView(frame: NSRect(x: 0, y: 0, width: 900, height: StatusBarView.height))
        @MainActor func label(_ id: String, _ icon: Icon, _ text: String, tint: NSColor? = nil) -> StatusItem {
            let view = StatusLabel(icon: icon)
            view.text = text
            view.tint = tint.map { color in { color } }
            return StatusItem(id: id, title: id, icon: icon, view: view)
        }
        bar.add([label("branch", .gitBranch, "main ↑2"), label("terminals", .terminalWindow, "4"),
                 label("ram", .memory, "12.4 / 16 GB"), label("cpu", .cpu, "18%"), label("cadexMemory", .appWindow, "61 MB", tint: nil)])
        bar.setLayout(left: ["folder", "branch"], right: ["terminals", "ram", "cpu", "cadexMemory", "environment"])
        let window = NSWindow(contentRect: bar.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: .darkAqua)
        let root = NSView(frame: bar.frame)
        root.wantsLayer = true
        root.layer?.backgroundColor = NSColor(white: 0.08, alpha: 1).cgColor
        root.addSubview(bar)
        window.contentView = root
        root.layoutSubtreeIfNeeded()
        if let bitmap = root.bitmapImageRepForCachingDisplay(in: root.bounds) {
            root.cacheDisplay(in: root.bounds, to: bitmap)
            try? bitmap.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: dir + "/status-bar.png"))
        }
    }),
    ("the This Mac card reads this user's processes and draws", {
        let first = ProcessTable.shared.sample()
        expect(first.contains { $0.pid == getpid() }, "this test's own process is readable")
        expect(ProcessTable.displayName(path: "/Users/x/.local/share/claude/versions/2.1.327") == "claude")
        expect(ProcessTable.displayName(path: "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome") == "Google Chrome")
        let card = MacCard()
        card.opened(true)
        defer { card.opened(false) }
        let view = card.build(SystemStats.Reading(ramUsed: 12 * 1_073_741_824, ramTotal: 16 * 1_073_741_824, cpu: 32, own: 61 * 1_048_576)) {}
        view.layoutSubtreeIfNeeded()
        expect(view.fittingSize.height > 100, "\(view.fittingSize)")
        // The terminals are one line until Cadex's is clicked, and closed again at the next opening.
        card.terminals = { (0..<4).map { .init(shell: getpid(), name: "alfa \($0)", isAgent: false) {} } }
        card.opened(true)
        @MainActor func height() -> CGFloat { let v = card.build(nil) {}; v.layoutSubtreeIfNeeded(); return v.fittingSize.height }
        let closed = height()
        card.toggleTerminals()
        expect(height() > closed + 60, "open, the terminals are listed")
        card.opened(true)
        expect(!card.showsTerminals && height() == closed)
    }),
])
exit(exitCode)
