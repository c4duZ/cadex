import AppKit

/// A window that never goes on screen, lent to the agent's page while its
/// tab is not the one shown. The tabs keep only the shown tab in the view
/// hierarchy, so a hidden preview had no window and every browser_* call
/// came back "the preview tab is not on screen": the agent lost the browser
/// whenever the owner switched tabs, and its next goto pulled the owner back
/// (the owner, 2026-11-26). Clicks and keys reach a web view in a window that
/// was never shown (the agent's tests run that way since 2026-11-15).
@MainActor
enum PreviewBackstage {
    /// Used when the page was never laid out in a pane.
    static let fallbackSize = NSSize(width: 1280, height: 800)

    /// How long a lent page stays in the backstage after the last request answered, waiting for
    /// the agent's next one. Moving the web view between windows on every request (window, layer
    /// tree and constraints rebuilt twice) cost the app 7 to 12 % CPU against 2.6 % for the same
    /// 100 snapshots and 100 clicks with the window on screen: `make perf`'s browser_agent_cpu
    /// went high or low by where the test window landed, on the Space the owner looked at or not
    /// (2026-12-09). The page goes back sooner when its pane is seen (`watchEvery`). 0: at once.
    static var keepFor: TimeInterval = 3
    /// How often a page waiting in the backstage checks whether its pane came on screen (the
    /// owner showed the tab or the window): a pane that shows stays empty at most this long.
    static let watchEvery: TimeInterval = 0.2

    /// A window that is never shown, one per lent page. One window shared by every page put two
    /// agents' pages in it together: each lease set the window's size, so the second agent's
    /// request resized the first agent's page (autoresizing) and both fought for the window's
    /// one keyboard (the owner, 2026-12-14: "not working well with more than one agent").
    static func makeWindow(_ size: NSSize) -> NSWindow {
        let window = BackstageWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled], backing: .buffered, defer: false)
        // Never ordered in; its lease closes it, and the lease holds the only reference.
        window.isReleasedWhenClosed = false
        return window
    }

    /// Whether `window` is a backstage one (tests and checks).
    static func isBackstage(_ window: NSWindow?) -> Bool { window is BackstageWindow }

    private static var leases: [ObjectIdentifier: BackstageLease] = [:]

    /// Puts `view` in a backstage window of its own when its window is not on screen, at the size
    /// it last had in its pane. The returned closure says the request is answered; `keepFor` later
    /// with no other request (or as soon as the pane is on screen) the page goes back. Where it
    /// goes is asked then (`home`), not remembered: a deck's page lent while shown and no longer
    /// the deck's page shown came back over the page the owner had chosen (2026-12-14). Without
    /// `home`, the view it came from, at its place. A hidden tab keeps its panes in its own layout
    /// view, out of the window: taken from there and only removed on the way back, the page was
    /// missing from its pane, which showed empty until the next relayout (the owner's print,
    /// 2026-11-30: the agent's preview opened behind stayed blank until a new pane was made).
    ///
    /// Also from a window that is not on screen: minimized, hidden with ⌘H, on another Space,
    /// covered by other windows. WebKit stops drawing a page it knows is not seen, and the agent's
    /// screenshot and clicks must not depend on what the owner does with the window (the owner,
    /// 2026-12-03); the backstage is the one place that is the same every time.
    static func lend(_ view: NSView, home: (@MainActor () -> NSView?)? = nil) -> @MainActor () -> Void {
        let key = ObjectIdentifier(view)
        if let lease = leases[key] {
            if lease.holds(view) { return lease.hold() }
            lease.end()
        }
        guard !isBackstage(view.window), !isOnScreen(view.window) else { return {} }
        let lease = BackstageLease(view, size: fallbackSize, home: home) { leases[key] = nil }
        leases[key] = lease
        return lease.hold()
    }

    /// A window the owner can see: ordered in, not minimized, and not wholly covered nor on
    /// another Space (the system's occlusion state).
    static func isOnScreen(_ window: NSWindow?) -> Bool {
        guard let window else { return false }
        return window.isVisible && !window.isMiniaturized && window.occlusionState.contains(.visible)
    }
}

/// The class tells a backstage window from the owner's.
private final class BackstageWindow: NSWindow {}

/// One page in the backstage: where it came from, and the requests still holding it there.
@MainActor
private final class BackstageLease {
    private weak var view: NSView?
    private weak var home: NSView?
    private weak var above: NSView?
    private let frame: NSRect
    private let window: NSWindow
    private let stage: NSView
    private let askHome: (@MainActor () -> NSView?)?
    private let ended: () -> Void
    private var holders = 0
    /// When the last request answered, while none holds the page.
    private var idleSince: Date?
    private var isEnded = false
    private var watch: Timer?

    init(_ view: NSView, size fallback: NSSize, home askHome: (@MainActor () -> NSView?)?, ended: @escaping () -> Void) {
        self.view = view
        self.askHome = askHome
        self.ended = ended
        let home = view.superview
        self.home = home
        above = home.flatMap { pane in pane.subviews.firstIndex(of: view).map { pane.subviews.indices.contains($0 + 1) ? pane.subviews[$0 + 1] : nil } } ?? nil
        frame = view.frame
        let size = frame.size.width > 0 && frame.size.height > 0 ? frame.size : fallback
        window = PreviewBackstage.makeWindow(size)
        stage = window.contentView ?? NSView()
        view.frame = NSRect(origin: .zero, size: size)
        stage.addSubview(view)
        view.layoutSubtreeIfNeeded()
    }

    /// Whether `view` is still in this lease's window (the deck may have taken it back).
    func holds(_ view: NSView) -> Bool { view.superview === stage }

    /// One more request on the page; the closure lets it go (once).
    func hold() -> @MainActor () -> Void {
        holders += 1
        idleSince = nil
        watchPane()
        var released = false
        return { [weak self] in
            guard let self, !released else { return }
            released = true
            holders -= 1
            guard holders == 0 else { return }
            if PreviewBackstage.keepFor <= 0 || paneIsSeen { return end() }
            idleSince = Date()
        }
    }

    /// Every `watchEvery`, during the requests too: the page goes back as soon as its pane is seen,
    /// and the request goes on in the owner's window. Watched only between requests, a pane shown
    /// in the middle of one stayed empty until the agent's last request answered, up to the 30 s
    /// of a wait or a goto (the owner, 2026-12-14: the preview black on coming back to its tab).
    private func watchPane() {
        guard watch == nil, !isEnded else { return }
        watch = Timer.scheduledTimer(withTimeInterval: PreviewBackstage.watchEvery, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                if self.paneIsSeen { return self.end() }
                if let idle = self.idleSince, Date().timeIntervalSince(idle) >= PreviewBackstage.keepFor { self.end() }
            }
        }
    }

    /// Where the page goes back: the deck's answer, or the view it came from.
    private var destination: NSView? {
        if let askHome { return askHome() }
        return home
    }

    private var paneIsSeen: Bool { destination.map { PreviewBackstage.isOnScreen($0.window) } ?? false }

    private func stopWatching() {
        watch?.invalidate()
        watch = nil
    }

    /// The page back in its pane, unless the tab already took it back; the window closed. A request
    /// still running goes on in the owner's window, where the page is on screen.
    func end() {
        guard !isEnded else { return }
        isEnded = true
        stopWatching()
        ended()
        defer { window.close() }
        guard let view, view.superview === stage else { return }
        view.removeFromSuperview()
        guard let home = destination else { return }
        if let above, above.superview === home {
            home.addSubview(view, positioned: .below, relativeTo: above)
        } else {
            home.addSubview(view)
        }
        // A deck's holder lays its page to its bounds (PreviewDeck.PageHolder); a pane's frame
        // comes from the tabs' next layout. The frame from before is only a start.
        // Never at 0 × 0: a pane not laid out yet gave its empty bounds, and the page stayed without
        // a frame until a layout came (AppKit's width == 0 conflicts in the owner's log, 2026-12-14).
        let back = askHome == nil ? frame : home.bounds
        if back.width > 0, back.height > 0 { view.frame = back }
        home.needsLayout = true
    }
}
