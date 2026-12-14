import AppKit
import Menus

/// The Cadex symbol in the macOS menu bar, by the clock (docs/spec/power.md):
/// white (the bar's full color) while keep-awake is on, gray while off, seen even with
/// Cadex behind other apps, as Amphetamine's (owner, 2026-10-20). A click
/// does what the coffee in the status bar does; a right click opens the coffee's menu (the other
/// ways, the screen and the lid on battery; the owner, 2026-12-14: "sempre foi ele").
@MainActor
final class MenuBarItem: NSObject {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let onClick: () -> Void
    private let menu: () -> [MenuEntry]

    init(onClick: @escaping () -> Void, menu: @escaping () -> [MenuEntry]) {
        self.onClick = onClick
        self.menu = menu
        super.init()
        item.button?.target = self
        item.button?.action = #selector(clicked)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
    }

    func show(on: Bool, tip: String) {
        item.button?.image = CadexMark.image(on: on)
        item.button?.toolTip = tip
        item.button?.setAccessibilityLabel(tip)
    }

    @objc private func clicked() {
        let event = NSApp.currentEvent
        let right = event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true
        guard right, let button = item.button else { return onClick() }
        PopupMenu.show(menu(), below: button)
    }
}
