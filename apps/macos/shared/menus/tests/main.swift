import AppKit
import Checks
@testable import Menus

// Tests of the shared popup menus. Run with `make macos-test` (see
// shared/checks/Checks.swift for why this is an executable).

@MainActor
func item(_ title: String, enabled: Bool = true, shortcut: String? = nil) -> MenuEntry {
    MenuEntry(title, shortcut: shortcut, isEnabled: enabled) {}
}

let exitCode = await Checks.run([
    ("separators never come first, last or twice", {
        let tidy = MenuEntry.tidy([.separator, item("a"), .separator, .separator, item("b"), .separator])
        expect(tidy.map(\.isSeparator) == [false, true, false], "\(tidy.map(\.title))")
        expect(MenuEntry.tidy([.separator, .separator]).isEmpty)
    }),
    ("the arrows skip separators and disabled items, wrapping", {
        let entries = [item("a"), .separator, item("b", enabled: false), item("c")]
        expect(MenuLayout.next(from: nil, by: 1, in: entries) == 0)
        expect(MenuLayout.next(from: 0, by: 1, in: entries) == 3)
        expect(MenuLayout.next(from: 3, by: 1, in: entries) == 0)
        expect(MenuLayout.next(from: nil, by: -1, in: entries) == 3)
        expect(MenuLayout.next(from: nil, by: 1, in: [.separator, item("x", enabled: false)]) == nil)
    }),
    ("rows stack under the padding; the menu fits its widest line", {
        let entries = [item("Abrir"), .separator, item("Um título bem mais comprido que o mínimo do menu", shortcut: "⇧⌘D")]
        let frames = MenuLayout.frames(entries, width: 300)
        // The proposal's measures (2026-11-18): 6 pt around, rows of 32, the separator 11.
        expect(frames.map(\.minY) == [6, 38, 49] && frames[2].height == 32, "\(frames)")
        expect(MenuLayout.totalHeight(entries) == 87)
        expect(MenuLayout.width([item("a")]) == MenuLayout.minWidth)
        expect(MenuLayout.width(entries) > MenuLayout.minWidth)
    }),
    ("the chosen row: a check at the right end, room for it, and VoiceOver says it; the others as before", {
        var chosen = item("bkdg")
        chosen.isChosen = true
        let long = "a project with a name far longer than the narrowest menu can hold"
        var wide = item(long)
        wide.isChosen = true
        expect(MenuLayout.width([wide]) > MenuLayout.width([item(long)]), "room for the check")
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 300), styleMask: [.borderless], backing: .buffered, defer: true)
        let entries = [MenuEntry.caption("Projects"), chosen, item("Portfolio"), .separator, item("off", enabled: false)]
        let list = PopupMenuPanel(entries: entries, parent: window).list
        let said = (list.accessibilityChildren() ?? []).compactMap { $0 as? NSAccessibilityElement }
        expect(said.map { $0.accessibilityLabel() ?? "" } == ["Projects", "bkdg, selected", "Portfolio", "off"],
               "\(said.map { $0.accessibilityLabel() ?? "" })")
        expect(said.last?.isAccessibilityEnabled() == false)
        var ran: [String] = []
        list.onChoose = { ran.append($0.title) }
        expect(said.count == 4 && said[2].accessibilityPerformPress() && !said[0].accessibilityPerformPress() && !said[3].accessibilityPerformPress())
        expect(ran == ["Portfolio"], "\(ran)")
        // Drawn: ink at the right end of the chosen row only.
        let plain = PopupMenuPanel(entries: [item("a"), chosen], parent: window).list
        let bitmap = plain.bitmapImageRepForCachingDisplay(in: plain.bounds)!
        plain.cacheDisplay(in: plain.bounds, to: bitmap)
        let scale = CGFloat(bitmap.pixelsWide) / plain.bounds.width
        let inks = MenuLayout.frames([item("a"), chosen], width: plain.bounds.width).map { row -> Int in
            let box = NSRect(x: row.maxX - 30, y: row.minY + 4, width: 26, height: row.height - 8)
            var colors = Set<String>()
            for x in Int(box.minX * scale)..<Int(box.maxX * scale) {
                for y in Int(box.minY * scale)..<Int(box.maxY * scale) { colors.insert("\(String(describing: bitmap.colorAt(x: x, y: y)))") }
            }
            return colors.count
        }
        expect(inks[0] == 1 && inks[1] > 1, "\(inks)")
    }),
    ("a hover tip goes centered under its button, above it at the bottom of the screen", {
        let screen = NSRect(x: 0, y: 0, width: 1000, height: 800)
        let size = NSSize(width: 100, height: 22)
        expect(HoverTip.origin(for: size, under: NSRect(x: 450, y: 500, width: 20, height: 20), screen: screen) == NSPoint(x: 410, y: 472))
        expect(HoverTip.origin(for: size, under: NSRect(x: 450, y: 10, width: 20, height: 20), screen: screen).y == 36)
        expect(HoverTip.origin(for: size, under: NSRect(x: 990, y: 500, width: 10, height: 20), screen: screen).x == 896)
        expect(HoverTip.delay == 0.2)
    }),
    ("shortcuts are written and split into keys as in the palette", {
        expect(MenuEntry.shortcutLabel(key: "d", modifiers: [.command, .shift]) == "⇧⌘D")
        expect(MenuLayout.keys(of: "⇧⌘D") == ["⇧", "⌘", "D"] && MenuLayout.keys(of: "F2") == ["F2"])
    }),
    ("a tip of one line stays 22 high; a longer one wraps at 360 and grows", {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 300), styleMask: [.borderless], backing: .buffered, defer: false)
        let panel = HoverTipPanel()
        panel.show("Files (⇧⌘E)", under: NSRect(x: 100, y: 400, width: 30, height: 30), in: window)
        expect(panel.frame.height == 22, "\(panel.frame)")
        panel.show("a subject far too long to fit in a single line of a narrow sidebar, and more\nmain, origin/main\nAna <a@x>\n1 January 1970\nabc1234567",
                   under: NSRect(x: 100, y: 400, width: 30, height: 30), in: window)
        expect(panel.frame.width <= HoverTipPanel.maxWidth + 16 && panel.frame.height > 80, "\(panel.frame)")
        if let dir = ProcessInfo.processInfo.environment["CADEX_SNAPSHOT_DIR"], let view = panel.contentView,
           let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
            view.cacheDisplay(in: view.bounds, to: bitmap)
            try? bitmap.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: dir + "/hover-tip.png"))
        }
        panel.orderOut(nil)
    }),
    ("a view with a hover card shows the card only: its tip, set before or after, is only its help", {
        let item = NSView(frame: NSRect(x: 0, y: 0, width: 80, height: 20))
        HoverTip.attach("Memory used by Cadex", to: item)
        let tips = { item.trackingAreas.filter { $0.owner is HoverTipTracker }.count }
        expect(tips() == 1)
        let card = HoverCard(over: item) { NSView() }
        expect(tips() == 0 && item.accessibilityHelp() == "Memory used by Cadex", "\(tips())")
        HoverTip.attach("Memory used by Cadex", to: item)
        expect(tips() == 0 && item.toolTip == nil && item.accessibilityHelp() == "Memory used by Cadex")
        _ = card
    }),
    ("a hover card opens by the names the system calls, draws as a popover, and goes when the pointer is away", {
        // Far from the pointer, so the card's watch sees it away.
        let window = NSWindow(contentRect: NSRect(x: 12000, y: 12000, width: 300, height: 60), styleMask: [.borderless], backing: .buffered, defer: false)
        window.orderFront(nil)
        defer { window.orderOut(nil) }
        let item = NSView(frame: NSRect(x: 100, y: 10, width: 80, height: 20))
        window.contentView?.addSubview(item)
        let card = HoverCard(over: item) {
            let label = NSTextField(labelWithString: "vps-bkdg   up 20 ms")
            label.textColor = .white
            return label
        }
        expect(card.responds(to: Selector(("mouseEntered:"))) && card.responds(to: Selector(("mouseExited:"))),
               "the tracking area calls mouseEntered: and mouseExited:")
        card.openNow()
        expect(card.isOpen && card.panel?.isVisible == true, "it opened")
        if let dir = ProcessInfo.processInfo.environment["CADEX_SNAPSHOT_DIR"], let view = card.panel?.contentView,
           let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
            view.cacheDisplay(in: view.bounds, to: bitmap)
            try? bitmap.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: dir + "/hover-card.png"))
        }
        try? await Task.sleep(nanoseconds: 300_000_000)
        expect(!card.isOpen, "the pointer is on neither the item nor the card: it went at once")
        let event = NSEvent.enterExitEvent(with: .mouseEntered, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber,
                                           context: nil, eventNumber: 0, trackingNumber: 0, userData: nil)!
        _ = card.perform(Selector(("mouseEntered:")), with: event)
        _ = card.perform(Selector(("mouseExited:")), with: event)
        try? await Task.sleep(nanoseconds: 300_000_000)
        expect(!card.isOpen, "passing over the item without stopping does not open it")
    }),
    ("a card whose item goes away while it is open closes with it (a page closed under the pointer, 2026-12-28)", {
        let window = NSWindow(contentRect: NSRect(x: 12000, y: 12000, width: 300, height: 60), styleMask: [.borderless], backing: .buffered, defer: false)
        window.orderFront(nil)
        defer { window.orderOut(nil) }
        var panel: HoverCardPanel?
        autoreleasepool {
            let item = NSView(frame: NSRect(x: 100, y: 10, width: 80, height: 20))
            window.contentView?.addSubview(item)
            var card: HoverCard? = HoverCard(over: item, beside: true, flush: true) { NSView(frame: NSRect(x: 0, y: 0, width: 40, height: 40)) }
            card?.openPinned()  // the pointer's rule alone would close it
            panel = card?.panel
            expect(panel?.isVisible == true && panel?.contentView?.layer?.borderWidth == 0, "open, no line around it")
            item.removeFromSuperview()
            card = nil
        }
        try? await Task.sleep(nanoseconds: 600_000_000)
        expect(panel?.isVisible == false, "nobody was left to close it")
    }),
])
exit(exitCode)
