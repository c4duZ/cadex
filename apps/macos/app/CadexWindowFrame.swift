import AppKit
import ObjectiveC

/// The window's frame view: AppKit's own, subclassed with the answers the system's full screen needs
/// for the top bar to look like Chrome's there (WorkspaceFullScreenRow): the title row as tall as the
/// bar, the close, minimize and zoom centered in it and, with the bar open, kept in sight. Read in
/// Chromium and Electron on 2026-11-30 (nothing copied) and measured in a prototype the owner tried
/// that day. Every answer is to an AppKit private method, looked up first: a macOS without one keeps
/// AppKit's own behavior there.
/// - `_usesCustomDrawing` no, on the frame and on the window: AppKit answers yes for any frame class
///   but its own and then changes how the buttons behave (Chrome and Electron answer no).
/// - `_shouldFlipTrafficLightsForRTL`: AppKit's compares the frame's class with its own.
/// - In full screen only: `_titlebarHeight` (the bar's), `_shouldCenterTrafficLights`, and after
///   `setButtonRevealAmount:` the buttons back in sight while `alwaysShowButtons`.
@MainActor
enum CadexWindowFrame {
    /// The title row's height in the system's full screen (the top bar's); 0 leaves AppKit's.
    static var fullScreenRowHeight: CGFloat = 0
    /// The bar open in full screen: the buttons stay in sight, where macOS shows them only while the
    /// menu bar is down (the owner, 2026-11-30: "deveriam aparecer sempre e só descerem").
    static var alwaysShowButtons = false

    static func frameClass(for base: AnyClass) -> AnyClass {
        if let made = made[ObjectIdentifier(base)] { return made }
        guard let subclass = objc_allocateClassPair(base, "CadexFrame_" + NSStringFromClass(base), 0) else { return base }
        for selector in ["_usesCustomDrawing", "usesCustomDrawing"] {
            answer(selector, in: subclass, base: base) { _, _ in false }
        }
        answer("_shouldFlipTrafficLightsForRTL", in: subclass, base: base) { view, _ in
            (view as? NSView)?.window?.windowTitlebarLayoutDirection == .rightToLeft
        }
        answer("_shouldCenterTrafficLights", in: subclass, base: base) { view, appKit in inFullScreen(view) || appKit(view) }
        addHeight(to: subclass, base: base)
        addButtonReveal(to: subclass, base: base)
        objc_registerClassPair(subclass)
        made[ObjectIdentifier(base)] = subclass
        return subclass
    }

    private static var made: [ObjectIdentifier: AnyClass] = [:]

    static func inFullScreen(_ frameView: AnyObject) -> Bool {
        (frameView as? NSView)?.window?.styleMask.contains(.fullScreen) == true
    }

    private static func answer(_ name: String, in subclass: AnyClass, base: AnyClass,
                               _ body: @escaping @MainActor (AnyObject, (AnyObject) -> Bool) -> Bool) {
        let selector = NSSelectorFromString(name)
        guard let original = class_getInstanceMethod(base, selector) else { return }
        typealias Question = @convention(c) (AnyObject, Selector) -> Bool
        let appKit = unsafeBitCast(method_getImplementation(original), to: Question.self)
        let block: @convention(block) (AnyObject) -> Bool = { view in
            MainActor.assumeIsolated { body(view) { appKit($0, selector) } }
        }
        class_addMethod(subclass, selector, imp_implementationWithBlock(block), method_getTypeEncoding(original))
    }

    private static func addHeight(to subclass: AnyClass, base: AnyClass) {
        let selector = NSSelectorFromString("_titlebarHeight")
        guard let original = class_getInstanceMethod(base, selector) else { return }
        typealias Height = @convention(c) (AnyObject, Selector) -> CGFloat
        let appKit = unsafeBitCast(method_getImplementation(original), to: Height.self)
        let block: @convention(block) (AnyObject) -> CGFloat = { view in
            MainActor.assumeIsolated { inFullScreen(view) && fullScreenRowHeight > 0 ? fullScreenRowHeight : appKit(view, selector) }
        }
        class_addMethod(subclass, selector, imp_implementationWithBlock(block), method_getTypeEncoding(original))
    }

    /// AppKit's own reveal first (it lays the buttons out), then, the bar open, the buttons in sight.
    private static func addButtonReveal(to subclass: AnyClass, base: AnyClass) {
        let selector = NSSelectorFromString("setButtonRevealAmount:")
        guard let original = class_getInstanceMethod(base, selector) else { return }
        typealias Reveal = @convention(c) (AnyObject, Selector, CGFloat) -> Void
        let appKit = unsafeBitCast(method_getImplementation(original), to: Reveal.self)
        let block: @convention(block) (AnyObject, CGFloat) -> Void = { view, amount in
            appKit(view, selector, amount)
            MainActor.assumeIsolated {
                guard amount != 1, alwaysShowButtons, inFullScreen(view), let window = (view as? NSView)?.window else { return }
                showButtons(of: window)
            }
        }
        class_addMethod(subclass, selector, imp_implementationWithBlock(block), method_getTypeEncoding(original))
    }

    /// Close, minimize and zoom fully shown: their opacity and, on macOS 27, each button's own reveal,
    /// without which AppKit does not draw a button whose opacity is full (Chromium's notes).
    static func showButtons(of window: NSWindow) { setButtons(of: window, alpha: 1) }

    static func setButtons(of window: NSWindow, alpha: CGFloat) {
        let reveal = NSSelectorFromString("setRevealAmount:")
        for kind in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            guard let button = window.standardWindowButton(kind) else { continue }
            button.alphaValue = alpha
            guard alpha > 0, button.responds(to: reveal), let method = class_getInstanceMethod(type(of: button), reveal) else { continue }
            typealias SetReveal = @convention(c) (AnyObject, Selector, CGFloat) -> Void
            unsafeBitCast(method_getImplementation(method), to: SetReveal.self)(button, reveal, 1)
        }
    }
}

extension CadexWindow {
    /// AppKit asks the window class which frame view to make (a private class method).
    @objc(frameViewClassForStyleMask:)
    class func cadexFrameViewClass(forStyleMask mask: UInt) -> AnyClass {
        let selector = NSSelectorFromString("frameViewClassForStyleMask:")
        guard let method = class_getClassMethod(NSWindow.self, selector) else { return NSView.self }
        typealias FrameClass = @convention(c) (AnyClass, Selector, UInt) -> AnyClass
        let appKit = unsafeBitCast(method_getImplementation(method), to: FrameClass.self)
        let base = appKit(NSWindow.self, selector, mask)
        return MainActor.assumeIsolated { CadexWindowFrame.frameClass(for: base) }
    }

    /// The frame is AppKit's own drawing, not a custom one (see CadexWindowFrame).
    @objc(_usesCustomDrawing)
    func cadexUsesCustomDrawing() -> Bool { false }
}
