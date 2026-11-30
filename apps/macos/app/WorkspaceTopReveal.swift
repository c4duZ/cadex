import AppKit
import UILooks

/// The top bar comes down when the pointer reaches the window's top edge while it is up with the
/// sidebar, as the menu bar does in full screen (the owner, 2026-11-30): over the terminals, which
/// keep their size (a Claude told a new size redraws its screen), with the window's buttons, and it
/// goes up again a moment after the pointer leaves it. Not while one of its menus is open: the hide
/// waits in the run loop's default mode, which a menu's tracking holds back.
extension WorkspaceView {
    /// How close to the top edge the pointer brings the bar down: past the window's resize edge,
    /// whose 2 pt or so give the content no move (posted moves, 2026-11-30: one at 1.4 pt never
    /// came, one at 7 did), so a 4 pt zone was almost never reached outside full screen.
    static let revealZone: CGFloat = 8 // token-exempt: a pointer's reach, not a drawn size
    /// Room under the bar before it goes, so a pointer just past its edge keeps it.
    static let revealSlack: CGFloat = 8 // token-exempt: a pointer's reach, not a drawn size
    /// How long the pointer is away before the bar goes up.
    static let revealHideDelay: TimeInterval = 0.4

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        updateTopTracking()
    }

    override func mouseMoved(with event: NSEvent) {
        super.mouseMoved(with: event)
        topBarPointer(event.locationInWindow)
        watchMenuBar()
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        topBarPointer(event.locationInWindow)
    }

    /// The pointer is followed only while the bar is up: no events cost anything otherwise.
    func updateTopTracking() {
        if let topTracking { removeTrackingArea(topTracking) }
        topTracking = nil
        // Up with ⌘B, or in Cadex's full screen, where the pointer at the top brings the menu bar (WorkspaceMenuFollow).
        guard topBarCollapsed || inOwnFullScreen else { return }
        let area = NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                  owner: self, userInfo: nil)
        addTrackingArea(area)
        topTracking = area
    }

    func topBarPointer(_ inWindow: NSPoint) {
        // In the system's full screen the bar follows AppKit's title area instead (WorkspaceFullScreenRow).
        guard topBarCollapsed, window?.styleMask.contains(.fullScreen) != true else { return }
        let point = convert(inWindow, from: nil)
        let fromTop = isFlipped ? point.y : bounds.height - point.y
        let inside = point.x >= bounds.minX && point.x <= bounds.maxX
        guard topRevealed else {
            if inside, fromTop <= Self.revealZone { revealTopBar(true) }
            return
        }
        if inside, fromTop <= titleBarTop.constant + TitleBarView.height + Self.revealSlack {
            topHideTimer?.invalidate()
            topHideTimer = nil
        } else if topHideTimer == nil {
            let timer = Timer(timeInterval: Self.revealHideDelay, repeats: false) { [weak self] _ in
                MainActor.assumeIsolated { self?.revealTopBar(false) }
            }
            RunLoop.main.add(timer, forMode: .default)
            topHideTimer = timer
        }
    }

    /// The bar down over the terminals, or back up above the window.
    func revealTopBar(_ show: Bool) {
        topHideTimer?.invalidate()
        topHideTimer = nil
        guard show != topRevealed, topBarCollapsed else { return }
        topRevealed = show
        if show {
            titleBar.isHidden = false
            showTopGround()
        } else {
            applyTopBarToWindow()
        }
        let target = show ? 0 : -TitleBarView.height
        let done: @MainActor () -> Void = { [weak self] in
            // ⌘B in the meantime put the bar back in place: nothing of the reveal is left to do.
            guard let self, self.topRevealed == show, self.topBarCollapsed else { return }
            if show { self.applyTopBarToWindow() } else { self.titleBar.isHidden = true; self.showTopGround() }
        }
        guard window?.isVisible == true, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            titleBarTop.constant = target
            return done()
        }
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.25
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            titleBarTop.animator().constant = target
        }, completionHandler: { MainActor.assumeIsolated { done() } })
    }

    /// The bar's own frost and tint while it lies over the center in a translucent window.
    func showTopGround() {
        let over = (topRevealed && topBarCollapsed) || fullScreenRow.isOverTerminals
        let hidden = !(over && isTranslucent)
        topFrost.isHidden = hidden || Glass.strong
        topTint.isHidden = hidden
    }

    /// Back in place or up for good: nothing of a reveal stays.
    func resetTopReveal() {
        topHideTimer?.invalidate()
        topHideTimer = nil
        topRevealed = false
        showTopGround()
        updateTopTracking()
    }

    /// The bar in this view: its place, and the grounds it lays over the terminals when it comes down.
    func pinTitleBar() {
        if titleBar.superview !== self { addSubview(titleBar, positioned: .above, relativeTo: nil) }
        titleBar.translatesAutoresizingMaskIntoConstraints = false
        titleBarTop = titleBar.topAnchor.constraint(equalTo: topAnchor, constant: topBarCollapsed ? -TitleBarView.height : 0)
        NSLayoutConstraint.activate([
            titleBarTop,
            titleBar.leadingAnchor.constraint(equalTo: leadingAnchor),
            titleBar.trailingAnchor.constraint(equalTo: trailingAnchor),
            titleBar.heightAnchor.constraint(equalToConstant: TitleBarView.height),
        ] + [topFrost, topTint].flatMap { ground in [
            ground.topAnchor.constraint(equalTo: titleBar.topAnchor),
            ground.bottomAnchor.constraint(equalTo: titleBar.bottomAnchor),
            ground.leadingAnchor.constraint(equalTo: titleBar.leadingAnchor),
            ground.trailingAnchor.constraint(equalTo: titleBar.trailingAnchor),
        ] })
    }
}
