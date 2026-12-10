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

    static let window: NSWindow = {
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: fallbackSize), styleMask: [.titled], backing: .buffered, defer: false)
        // Kept for the app's life; never closed, never ordered in.
        window.isReleasedWhenClosed = false
        return window
    }()

    private static var leases: [ObjectIdentifier: BackstageLease] = [:]

    /// Puts `view` in the backstage window when it has none, at the size it
    /// last had in its pane. The returned closure says the request is answered;
    /// `keepFor` later with no other request (or as soon as the pane is on
    /// screen) the page goes back to the pane it came from, at its place and
    /// frame, unless the tab showed it again in the meantime. A hidden tab
    /// keeps its panes in its own layout view, out of the window: taken from
    /// there and only removed on the way back, the page was missing from its
    /// pane, which showed empty until the next relayout (the owner's print,
    /// 2026-11-30: the agent's preview opened behind stayed blank until a new
    /// pane was made).
    ///
    /// Also from a window that is not on screen: minimized, hidden with ⌘H, on another Space,
    /// covered by other windows. WebKit stops drawing a page it knows is not seen, and the agent's
    /// screenshot and clicks must not depend on what the owner does with the window (the owner,
    /// 2026-12-03); the backstage is the one place that is the same every time.
    static func lend(_ view: NSView) -> @MainActor () -> Void {
        let key = ObjectIdentifier(view)
        if let lease = leases[key] {
            if view.superview === window.contentView { return lease.hold() }
            lease.end()
        }
        guard let stage = window.contentView, view.window !== window, !isOnScreen(view.window) else { return {} }
        let lease = BackstageLease(view, stage: stage, size: fallbackSize) { leases[key] = nil }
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

/// One page in the backstage: where it came from, and the requests still holding it there.
@MainActor
private final class BackstageLease {
    private weak var view: NSView?
    private weak var home: NSView?
    private weak var above: NSView?
    private let frame: NSRect
    private let stage: NSView
    private let ended: () -> Void
    private var holders = 0
    private var isEnded = false
    private var watch: Timer?

    init(_ view: NSView, stage: NSView, size fallback: NSSize, ended: @escaping () -> Void) {
        self.view = view
        self.stage = stage
        self.ended = ended
        let home = view.superview
        self.home = home
        above = home.flatMap { pane in pane.subviews.firstIndex(of: view).map { pane.subviews.indices.contains($0 + 1) ? pane.subviews[$0 + 1] : nil } } ?? nil
        frame = view.frame
        let size = frame.size.width > 0 && frame.size.height > 0 ? frame.size : fallback
        PreviewBackstage.window.setContentSize(size)
        view.frame = NSRect(origin: .zero, size: size)
        stage.addSubview(view)
        view.layoutSubtreeIfNeeded()
    }

    /// One more request on the page; the closure lets it go (once).
    func hold() -> @MainActor () -> Void {
        holders += 1
        stopWatching()
        var released = false
        return { [weak self] in
            guard let self, !released else { return }
            released = true
            holders -= 1
            if holders == 0 { waitThenReturn() }
        }
    }

    private func waitThenReturn() {
        guard PreviewBackstage.keepFor > 0, !paneIsSeen else { return end() }
        let until = Date().addingTimeInterval(PreviewBackstage.keepFor)
        watch = Timer.scheduledTimer(withTimeInterval: PreviewBackstage.watchEvery, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.holders == 0 else { return }
                if self.paneIsSeen || Date() >= until { self.end() }
            }
        }
    }

    private var paneIsSeen: Bool { home.map { PreviewBackstage.isOnScreen($0.window) } ?? false }

    private func stopWatching() {
        watch?.invalidate()
        watch = nil
    }

    /// The page back in its pane, unless the tab already took it back.
    func end() {
        guard !isEnded else { return }
        isEnded = true
        stopWatching()
        ended()
        guard let view, view.superview === stage else { return }
        view.removeFromSuperview()
        guard let home else { return }
        if let above, above.superview === home {
            home.addSubview(view, positioned: .below, relativeTo: above)
        } else {
            home.addSubview(view)
        }
        view.frame = frame
        home.needsLayout = true
    }
}
