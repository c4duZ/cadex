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
    /// The title window's own (moves, the container's frame, key) and the system's (Spaces, wake,
    /// screens): the first go each time AppKit gives the row another title window.
    private var titleObservers: [NSObjectProtocol] = []
    private var systemObservers: [(NotificationCenter, NSObjectProtocol)] = []
    private var pointerWatch: Any?
    private var healTimer: Timer?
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
        // Every move of the accessory to a window, not only the first: AppKit may give the full screen
        // another title window later, opaque again over the bar (heal).
        view.onWindow = { [weak self, weak workspace] in
            guard let self, let window = workspace?.window, self.transitionDone else { return }
            self.activate(window)
        }
    }

    /// At the start of the transition: no transparency yet (set before the transition's end AppKit
    /// shows an opaque stand-in), no separator line, the row as tall as the bar.
    func willEnter(_ window: NSWindow) {
        transitionDone = false
        FullScreenTitle.setTransparency(window, false)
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

    /// The title window see-through, its moves followed, the owner's mode; with the row already
    /// active, a title window AppKit swapped in is taken over the same way.
    private func activate(_ window: NSWindow) {
        guard let found = accessory.view.window, found !== window,
              String(describing: type(of: found)) == "NSToolbarFullScreenWindow" else { return }
        if found !== titleWindow {
            if titleWindow != nil { NSLog("FullScreenRow: o macOS trocou a janela de título; a nova fica transparente") }
            bind(found, of: window)
        }
        guard !isActive else { return heal() }
        watchPointer(window)
        watchSystem(window)
        isActive = true
        apply()
    }

    /// `found` see-through and followed: its moves, the container sliding inside it, a click keying it.
    private func bind(_ found: NSWindow, of window: NSWindow) {
        titleObservers.forEach(NotificationCenter.default.removeObserver)
        titleObservers = []
        found.isOpaque = false
        found.backgroundColor = .clear
        let center = NotificationCenter.default
        for name in [NSWindow.didMoveNotification, NSWindow.didResizeNotification] {
            titleObservers.append(center.addObserver(forName: name, object: found, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.follow() }
            })
        }
        // With a notch, AppKit slides the container inside the title window instead of moving it.
        if let container = FullScreenTitle.container(of: window) {
            container.postsFrameChangedNotifications = true
            titleObservers.append(center.addObserver(forName: NSView.frameDidChangeNotification, object: container, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.follow() }
            })
        }
        // A click there keys the title window; the keys belong to the app's.
        titleObservers.append(center.addObserver(forName: NSWindow.didBecomeKeyNotification, object: found, queue: .main) { [weak window] _ in
            MainActor.assumeIsolated { window?.makeKey() }
        })
        FullScreenTitle.setTransparency(window, true)
        found.ignoresMouseEvents = true
        titleWindow = found
        if isActive { follow() }
    }

    /// The dark band came back over the bar many times after the transition (the owner's prints,
    /// 2026-12-06 and 12-07, on 3.1.15 and 3.1.16): set once at entering, the title window's
    /// see-through and the hidden backstop did not survive AppKit redoing its title window (a Space,
    /// the Mac waking, another screen). Checked again at each of those, each move of the title area
    /// and every 2 s; each fix goes to the log ("FullScreenRow:"), to tell which one it was.
    func heal() {
        guard isActive, let window = workspace?.window else { return }
        if let found = accessory.view.window, found !== window, found !== titleWindow,
           String(describing: type(of: found)) == "NSToolbarFullScreenWindow" {
            NSLog("FullScreenRow: o macOS trocou a janela de título; a nova fica transparente")
            return bind(found, of: window)
        }
        if let titleWindow, titleWindow.isOpaque || titleWindow.backgroundColor != .clear {
            NSLog("FullScreenRow: a janela de título ficou opaca de novo")
            titleWindow.isOpaque = false
            titleWindow.backgroundColor = .clear
            FullScreenTitle.setTransparency(window, true)
        }
        // AppKit shows it again at every frame of the menu bar's slide: hidden each time, no log
        // (see-through for good, it no longer shows; FullScreenTitle.hideOpaqueBackstop).
        if FullScreenTitle.hideOpaqueBackstop(window) { FullScreenTitle.setTransparency(window, true) }
    }

    /// Where AppKit redoes the title window: a heal one turn later, when it is done.
    private func watchSystem(_ window: NSWindow) {
        let later: @Sendable (Notification) -> Void = { [weak self] _ in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.heal() } }
        }
        let shared = NSWorkspace.shared.notificationCenter, center = NotificationCenter.default
        for name in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification] {
            systemObservers.append((shared, shared.addObserver(forName: name, object: nil, queue: .main, using: later)))
        }
        systemObservers.append((center, center.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main, using: later)))
        systemObservers.append((center, center.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main, using: later)))
        for name in [NSWindow.didChangeScreenNotification, NSWindow.didBecomeKeyNotification, NSWindow.didChangeOcclusionStateNotification] {
            systemObservers.append((center, center.addObserver(forName: name, object: window, queue: .main, using: later)))
        }
        // What no notice tells: a check of three properties and a few layers.
        healTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.heal() }
        }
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
        // The toolbar shown or hidden makes AppKit redo the title row.
        DispatchQueue.main.async { [weak self] in self?.heal() }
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
        heal()
    }

    /// Leaving, at the start of the transition: the bar back in its place as the window has it.
    func willExit(_ window: NSWindow) {
        guard let workspace else { return }
        isActive = false
        transitionDone = false
        emptyUntilHidden = false
        isOverTerminals = false
        CadexWindowFrame.alwaysShowButtons = false
        titleObservers.forEach(NotificationCenter.default.removeObserver)
        titleObservers = []
        systemObservers.forEach { $0.0.removeObserver($0.1) }
        systemObservers = []
        healTimer?.invalidate()
        healTimer = nil
        if let pointerWatch { NSEvent.removeMonitor(pointerWatch) }
        pointerWatch = nil
        titleWindow?.ignoresMouseEvents = false
        titleWindow = nil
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
        FullScreenTitle.setTransparency(window, false)
        CadexWindowFrame.showButtons(of: window)
    }

    /// The title window covers the bar (80 pt tall in full screen) and took every click there: the bar's
    /// buttons did nothing (tried with the pointer, 2026-11-30). It lets the mouse through except over
    /// its close, minimize and zoom, where the pointer turns it back on. The title window of the
    /// moment, which AppKit may swap (heal).
    private func watchPointer(_ window: NSWindow) {
        window.acceptsMouseMovedEvents = true
        pointerWatch = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .mouseEntered, .mouseExited]) { [weak self, weak window] event in
            MainActor.assumeIsolated {
                guard let self, let window, let titleWindow = self.titleWindow, self.isActive else { return }
                titleWindow.acceptsMouseMovedEvents = true
                let overButtons = FullScreenTitle.buttonsArea(of: window).contains(NSEvent.mouseLocation)
                if titleWindow.ignoresMouseEvents == overButtons { titleWindow.ignoresMouseEvents = !overButtons }
            }
            return event
        }
    }

    /// AppKit's title container in the app's content coordinates, top-left origin.
    private func titleAreaFrame() -> NSRect? {
        guard let workspace, let window = workspace.window, let container = FullScreenTitle.container(of: window),
              let titleWindow = container.window, titleWindow !== window else { return nil }
        var frame = titleWindow.convertToScreen(container.convert(container.bounds, to: nil))
        frame = workspace.convert(window.convertFromScreen(frame), from: nil)
        if !workspace.isFlipped { frame.origin.y = workspace.bounds.height - frame.maxY }
        return frame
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
