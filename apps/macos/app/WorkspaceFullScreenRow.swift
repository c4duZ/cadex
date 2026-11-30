import AppKit

/// The top bar in the system's full screen, as Chrome's newer full screen does it (read in Chromium,
/// 2026-11-30; nothing copied), tried by the owner in a prototype that day ("funcionou"): the bar stays
/// in the app's window, AppKit's title window (NSToolbarFullScreenWindow) is made transparent once the
/// transition is over, so only its close, minimize and zoom show, over the bar's start, and the bar
/// follows that title area wherever AppKit slides it with the menu bar. Open, the bar stays in sight
/// (the window's toolbar shown keeps the title area on screen) and the menu bar pushes it down; up
/// with ⌘B, it comes down only with the menu bar. Before, with the bar inside AppKit's title area, a
/// black band, a covered bar and late changes came back one after the other all day.
/// Private AppKit API, each looked up first: the title container's
/// `setTransparencyAllowedInFullScreen:` and `_updateSectionTransparency`, the accessory's
/// `setRevealAmount:` and `separatorView`, and the frame's answers (CadexWindowFrame).
@MainActor
final class FullScreenRow {
    private weak var workspace: WorkspaceView?
    private let accessory = RevealingAccessory()
    private var observers: [NSObjectProtocol] = []
    private var pointerWatch: Any?
    private weak var titleWindow: NSWindow?
    /// The transition is over and the bar follows the title area.
    private(set) var isActive = false
    /// Between the end of the transition and leaving: the title window may come later than it.
    private var transitionDone = false
    /// Up with ⌘B: the bar and the buttons stay out of sight until AppKit has taken the title area
    /// away, which it does only at the next menu-bar cycle (measured 2026-11-30).
    private var emptyUntilHidden = false
    /// The bar lies over the terminals now (it came down, or the menu bar pushed it): it wears its ground.
    private(set) var isOverTerminals = false

    init(workspace: WorkspaceView) {
        self.workspace = workspace
        let view = ClearTitleView(frame: NSRect(x: 0, y: 0, width: 1, height: 0))
        accessory.view = view
        accessory.layoutAttribute = .bottom
        accessory.automaticallyAdjustsSize = false
        accessory.fullScreenMinHeight = 0
        accessory.onReveal = { [weak self] in self?.follow() }
        view.onWindow = { [weak self, weak workspace] in
            guard let self, let window = workspace?.window, self.transitionDone, !self.isActive else { return }
            self.activate(window)
        }
    }

    /// At the start of the transition: no transparency yet (set before the transition's end AppKit
    /// shows an opaque stand-in), no separator line, the row as tall as the bar.
    func willEnter(_ window: NSWindow) {
        transitionDone = false
        Self.setTransparency(window, false)
        window.titlebarSeparatorStyle = .none
        CadexWindowFrame.fullScreenRowHeight = TitleBarView.height
        if !window.titlebarAccessoryViewControllers.contains(accessory) { window.addTitlebarAccessoryViewController(accessory) }
    }

    /// The transition over: from now on, as soon as the accessory is in AppKit's title window (it may
    /// get there later: with the toolbar hidden during the transition it was not there yet, and the
    /// title window stayed dark over the bar, the owner's print, 2026-11-30).
    func didEnter(_ window: NSWindow) {
        transitionDone = true
        activate(window)
    }

    /// The title window see-through, its moves followed, the owner's mode.
    private func activate(_ window: NSWindow) {
        guard !isActive, let titleWindow = accessory.view.window, titleWindow !== window,
              String(describing: type(of: titleWindow)) == "NSToolbarFullScreenWindow" else { return }
        titleWindow.isOpaque = false
        titleWindow.backgroundColor = .clear
        let center = NotificationCenter.default
        for name in [NSWindow.didMoveNotification, NSWindow.didResizeNotification] {
            observers.append(center.addObserver(forName: name, object: titleWindow, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.follow() }
            })
        }
        // With a notch, AppKit slides the container inside the title window instead of moving it.
        if let container = Self.container(of: window) {
            container.postsFrameChangedNotifications = true
            observers.append(center.addObserver(forName: NSView.frameDidChangeNotification, object: container, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.follow() }
            })
        }
        // A click there keys the title window; the keys belong to the app's.
        observers.append(center.addObserver(forName: NSWindow.didBecomeKeyNotification, object: titleWindow, queue: .main) { [weak window] _ in
            MainActor.assumeIsolated { window?.makeKey() }
        })
        Self.setTransparency(window, true)
        self.titleWindow = titleWindow
        watchPointer(window, titleWindow: titleWindow)
        isActive = true
        apply()
    }

    /// The owner's mode, at once: open, the toolbar shown, the buttons kept, the center under the bar;
    /// up, the toolbar hidden, the center at the top, the bar and buttons out of sight till AppKit hides.
    func apply() {
        guard isActive, let workspace, let window = workspace.window else { return }
        let collapsed = workspace.topBarCollapsed
        CadexWindowFrame.alwaysShowButtons = !collapsed
        window.toolbar?.isVisible = !collapsed
        workspace.titleBarHeight.constant = collapsed ? 0 : TitleBarView.height
        workspace.titleBar.isHidden = false
        emptyUntilHidden = collapsed
        workspace.titleBar.alphaValue = collapsed ? 0 : 1
        if collapsed { CadexWindowFrame.setButtons(of: window, alpha: 0) } else { CadexWindowFrame.showButtons(of: window) }
        follow()
    }

    /// The bar where AppKit's title area is: open, never above the top; up, wherever it slides.
    func follow() {
        guard isActive, let workspace, let frame = titleAreaFrame() else { return }
        let collapsed = workspace.topBarCollapsed
        let top = collapsed ? frame.minY : max(0, frame.minY)
        workspace.titleBarTop.constant = top
        if emptyUntilHidden, frame.minY < -1 {
            emptyUntilHidden = false
            workspace.titleBar.alphaValue = 1
        }
        isOverTerminals = collapsed ? top > -TitleBarView.height : top > 0
        workspace.showTopGround()
        if let window = workspace.window { Self.hideOpaqueBackstop(window) }
    }

    /// Leaving, at the start of the transition: the bar back in its place as the window has it.
    func willExit(_ window: NSWindow) {
        guard let workspace else { return }
        isActive = false
        transitionDone = false
        emptyUntilHidden = false
        isOverTerminals = false
        CadexWindowFrame.alwaysShowButtons = false
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        if let pointerWatch { NSEvent.removeMonitor(pointerWatch) }
        pointerWatch = nil
        titleWindow?.ignoresMouseEvents = false
        accessory.removeFromParent()
        window.titlebarSeparatorStyle = .automatic
        let collapsed = workspace.topBarCollapsed
        workspace.titleBar.alphaValue = 1
        workspace.titleBarTop.constant = collapsed ? -TitleBarView.height : 0
        workspace.titleBarHeight.constant = collapsed ? 0 : TitleBarView.height
        workspace.titleBar.isHidden = collapsed
        workspace.showTopGround()
    }

    func didExit(_ window: NSWindow) {
        Self.setTransparency(window, false)
        CadexWindowFrame.showButtons(of: window)
    }

    /// The title window covers the bar (80 pt tall in full screen) and took every click there: the bar's
    /// buttons did nothing (tried with the pointer, 2026-11-30). It lets the mouse through except over
    /// its close, minimize and zoom, where the pointer turns it back on.
    private func watchPointer(_ window: NSWindow, titleWindow: NSWindow) {
        window.acceptsMouseMovedEvents = true
        titleWindow.acceptsMouseMovedEvents = true
        titleWindow.ignoresMouseEvents = true
        pointerWatch = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .mouseEntered, .mouseExited]) { [weak self, weak window, weak titleWindow] event in
            MainActor.assumeIsolated {
                guard let window, let titleWindow, self?.isActive == true else { return }
                let overButtons = Self.buttonsArea(of: window).contains(NSEvent.mouseLocation)
                if titleWindow.ignoresMouseEvents == overButtons { titleWindow.ignoresMouseEvents = !overButtons }
            }
            return event
        }
    }

    /// The close, minimize and zoom on screen, with some room around them.
    private static func buttonsArea(of window: NSWindow) -> NSRect {
        let frames = [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton].compactMap { kind -> NSRect? in
            guard let button = window.standardWindowButton(kind), let host = button.window else { return nil }
            return host.convertToScreen(button.convert(button.bounds, to: nil))
        }
        guard let first = frames.first else { return .zero }
        return frames.dropFirst().reduce(first) { $0.union($1) }.insetBy(dx: -8, dy: -8)
    }

    /// AppKit's title container in the app's content coordinates, top-left origin.
    private func titleAreaFrame() -> NSRect? {
        guard let workspace, let window = workspace.window, let container = Self.container(of: window),
              let titleWindow = container.window, titleWindow !== window else { return nil }
        var frame = titleWindow.convertToScreen(container.convert(container.bounds, to: nil))
        frame = workspace.convert(window.convertFromScreen(frame), from: nil)
        if !workspace.isFlipped { frame.origin.y = workspace.bounds.height - frame.maxY }
        return frame
    }

    /// Behind the title row of a window that is not opaque (Cadex's glass), AppKit's title window
    /// shows a layer of its own, "NSOpaqueBackstop", a solid #1E1E1E as wide as the screen: the dark
    /// band over the bar, found by comparing the title window's layers with an opaque window's in a
    /// prototype (2026-11-30; there it stays hidden). AppKit may show it again: each step hides it.
    static func hideOpaqueBackstop(_ window: NSWindow) {
        guard let titleWindow = window.standardWindowButton(.closeButton)?.window, titleWindow !== window,
              let root = titleWindow.contentView?.superview?.layer else { return }
        func hide(_ layer: CALayer, depth: Int) {
            if layer.name == "NSOpaqueBackstop" { layer.isHidden = true }
            guard depth < 4 else { return }
            layer.sublayers?.forEach { hide($0, depth: depth + 1) }
        }
        hide(root, depth: 0)
    }

    static func container(of window: NSWindow) -> NSView? {
        guard let containerClass = NSClassFromString("NSTitlebarContainerView") else { return nil }
        var view: NSView? = window.standardWindowButton(.closeButton)
        while let current = view, !current.isKind(of: containerClass) { view = current.superview }
        return view
    }

    private static func setTransparency(_ window: NSWindow, _ allowed: Bool) {
        let selector = NSSelectorFromString("setTransparencyAllowedInFullScreen:")
        guard let container = container(of: window), container.responds(to: selector),
              let method = class_getInstanceMethod(type(of: container), selector) else { return }
        typealias SetAllowed = @convention(c) (AnyObject, Selector, Bool) -> Void
        unsafeBitCast(method_getImplementation(method), to: SetAllowed.self)(container, selector, allowed)
        let update = NSSelectorFromString("_updateSectionTransparency")
        for view in container.subviews where view.responds(to: update) { view.perform(update) }
    }
}

/// An empty accessory under the title row: AppKit reports through it each step of the title area
/// coming down or going up (its private `setRevealAmount:`), and it draws no separator line.
final class RevealingAccessory: NSTitlebarAccessoryViewController {
    var onReveal: (@MainActor () -> Void)?
    private let blank = NSView()

    @objc func separatorView() -> NSView { blank }

    @objc func setRevealAmount(_ amount: Double) {
        let selector = NSSelectorFromString("setRevealAmount:")
        if let method = class_getInstanceMethod(NSTitlebarAccessoryViewController.self, selector) {
            typealias Reveal = @convention(c) (AnyObject, Selector, Double) -> Void
            unsafeBitCast(method_getImplementation(method), to: Reveal.self)(self, selector, amount)
        }
        MainActor.assumeIsolated { onReveal?() }
    }
}

/// See-through and never hit: the bar under it, in the app's window, takes the clicks. It tells when
/// AppKit moves it to another window (its title window in full screen).
final class ClearTitleView: NSView {
    var onWindow: (@MainActor () -> Void)?
    override var isOpaque: Bool { false }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        onWindow?()
    }
}
