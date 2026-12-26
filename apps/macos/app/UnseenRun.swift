import AppKit
import ObjectiveC

/// CADEX_UNSEEN=1 (`make perf`): the test app draws as on screen and the owner sees nothing. Every run
/// opened some 25 windows over their work (the owner, 2026-12-26). Off every screen
/// (CADEX_MINIMIZED) macOS draws nothing and the terminal would weigh nothing; at 0.4 % of opacity
/// it is all drawn and presented (303 of 307 frames, 2026-12-26; at 0, none is presented) and no
/// eye finds it. No click lands on it, no Dock icon, and it follows to every Space, so a run no
/// longer changes with the owner in full screen.
@MainActor
enum UnseenRun {
    static let isOn = ProcessInfo.processInfo.environment["CADEX_UNSEEN"] == "1"
    nonisolated static let alpha: CGFloat = 0.004

    /// Before any window: the cards and panels fade themselves in to 1 and open from many places, so
    /// NSWindow itself holds each one down.
    static func start() {
        guard isOn else { return }
        swap(#selector(setter: NSWindow.alphaValue), #selector(NSWindow.unseenSetAlpha(_:)))
        swap(#selector(NSWindow.orderFront(_:)), #selector(NSWindow.unseenOrderFront(_:)))
        swap(#selector(NSWindow.orderFrontRegardless), #selector(NSWindow.unseenOrderFrontRegardless))
        swap(#selector(NSWindow.makeKeyAndOrderFront(_:)), #selector(NSWindow.unseenMakeKeyAndOrderFront(_:)))
        swap(#selector(NSWindow.order(_:relativeTo:)), #selector(NSWindow.unseenOrder(_:relativeTo:)))
    }

    private static func swap(_ old: Selector, _ new: Selector) {
        guard let a = class_getInstanceMethod(NSWindow.self, old), let b = class_getInstanceMethod(NSWindow.self, new) else { return }
        method_exchangeImplementations(a, b)
    }

    static func show(_ window: NSWindow) {
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        window.orderFrontRegardless()
    }
}

/// Exchanged with AppKit's, so each one's call to its own name runs the original.
private extension NSWindow {
    func holdUnseen() {
        ignoresMouseEvents = true
        unseenSetAlpha(min(alphaValue, UnseenRun.alpha))
    }

    @objc func unseenSetAlpha(_ value: CGFloat) { unseenSetAlpha(min(value, UnseenRun.alpha)) }
    @objc func unseenOrderFront(_ sender: Any?) { holdUnseen(); unseenOrderFront(sender) }
    @objc func unseenOrderFrontRegardless() { holdUnseen(); unseenOrderFrontRegardless() }
    @objc func unseenMakeKeyAndOrderFront(_ sender: Any?) { holdUnseen(); unseenMakeKeyAndOrderFront(sender) }
    @objc func unseenOrder(_ place: NSWindow.OrderingMode, relativeTo other: Int) {
        if place != .out { holdUnseen() }
        unseenOrder(place, relativeTo: other)
    }
}
