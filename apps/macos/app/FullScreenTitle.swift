import AppKit

/// AppKit's title window in the system's full screen, reached through private API, each piece looked
/// up first (`WorkspaceFullScreenRow.swift`): the title container, its transparency, the dark
/// backstop behind it and where the close, minimize and zoom are.
@MainActor
enum FullScreenTitle {
    /// The close, minimize and zoom on screen, with some room around them.
    static func buttonsArea(of window: NSWindow) -> NSRect {
        let frames = [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton].compactMap { kind -> NSRect? in
            guard let button = window.standardWindowButton(kind), let host = button.window else { return nil }
            return host.convertToScreen(button.convert(button.bounds, to: nil))
        }
        guard let first = frames.first else { return .zero }
        return frames.dropFirst().reduce(first) { $0.union($1) }.insetBy(dx: -8, dy: -8)
    }

    /// Behind the title row of a window that is not opaque (Cadex's glass), AppKit's title window
    /// shows a layer of its own, "NSOpaqueBackstop", a dark picture as wide as the screen: the band
    /// over the bar, found by comparing the title window's layers with an opaque window's in a
    /// prototype (2026-11-30). AppKit shows it and draws it again at every frame of the menu bar's
    /// slide (77 times, 8 ms apart, in one test), faster than any fix after the fact: hidden, or its
    /// color and picture cleared, a frame still came out black (the owner, 2026-12-14, in test
    /// instances); hidden or see-through by opacity, the window's three buttons stayed away too (the
    /// owner, 3.2.0). An empty mask is a property AppKit does not set: the layer stays shown and
    /// opaque as AppKit wants, and draws nothing; set once, it held through 752 checks (the owner:
    /// "resolveu"). True when it found one without the mask.
    @discardableResult
    static func hideOpaqueBackstop(_ window: NSWindow) -> Bool {
        guard let titleWindow = window.standardWindowButton(.closeButton)?.window, titleWindow !== window,
              let root = titleWindow.contentView?.superview?.layer else { return false }
        var found = false
        func mask(_ layer: CALayer, depth: Int) {
            if layer.name == "NSOpaqueBackstop" {
                // Undoes 3.2.0's hiding, in a title window that kept it.
                if layer.opacity == 0 { layer.opacity = 1 }
                if layer.isHidden { layer.isHidden = false }
                if layer.mask?.name != emptyMask {
                    let empty = CALayer()
                    empty.name = emptyMask
                    layer.mask = empty
                    found = true
                }
            }
            guard depth < 4 else { return }
            layer.sublayers?.forEach { mask($0, depth: depth + 1) }
        }
        mask(root, depth: 0)
        return found
    }

    /// The name of the mask that lets nothing of the backstop through.
    private static let emptyMask = "CadexEmptyMask"

    static func container(of window: NSWindow) -> NSView? {
        guard let containerClass = NSClassFromString("NSTitlebarContainerView") else { return nil }
        var view: NSView? = window.standardWindowButton(.closeButton)
        while let current = view, !current.isKind(of: containerClass) { view = current.superview }
        return view
    }

    static func setTransparency(_ window: NSWindow, _ allowed: Bool) {
        let selector = NSSelectorFromString("setTransparencyAllowedInFullScreen:")
        guard let container = container(of: window), container.responds(to: selector),
              let method = class_getInstanceMethod(type(of: container), selector) else { return }
        typealias SetAllowed = @convention(c) (AnyObject, Selector, Bool) -> Void
        unsafeBitCast(method_getImplementation(method), to: SetAllowed.self)(container, selector, allowed)
        let update = NSSelectorFromString("_updateSectionTransparency")
        for view in container.subviews where view.responds(to: update) { view.perform(update) }
    }
}
