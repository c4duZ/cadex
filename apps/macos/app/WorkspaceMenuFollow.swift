import AppKit

/// Cadex's full screen (CadexWindow): when the pointer brings the menu bar down over the window,
/// the whole window comes down under it, so the top bar, its buttons and the terminals sit right
/// under the menu bar as in Chrome's full screen, and goes back up when the menu bar leaves; up
/// with ⌘B, the bar comes down with it. The terminals keep their size (moved, not resized: a
/// Claude told a new size redraws its screen); the window's foot is under the screen's edge
/// meanwhile. Whether the menu bar shows is AppKit's own answer (NSMenu.menuBarVisible, checked on
/// 2026-11-30 to follow the hidden menu bar), asked a few times a second only while the pointer is
/// near the top or the menu bar shows (the owner, 2026-11-30, after the system's full screen
/// could not give this).
extension WorkspaceView {
    /// How near the top the pointer starts the watch.
    static let menuBarWatchReach: CGFloat = 120 // token-exempt: a pointer's reach, not a drawn size
    static let menuBarWatchInterval: TimeInterval = 0.05

    var inOwnFullScreen: Bool { (window as? CadexWindow)?.isInOwnFullScreen == true }

    /// A pointer move in the window: near the top in Cadex's full screen, the watch starts.
    func watchMenuBar() {
        guard inOwnFullScreen else { return stopMenuBarFollow() }
        guard menuBarWatch == nil, pointerFromTop() <= Self.menuBarWatchReach || menuBarShown else { return }
        let timer = Timer(timeInterval: Self.menuBarWatchInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.followMenuBar() }
        }
        RunLoop.main.add(timer, forMode: .common)
        menuBarWatch = timer
    }

    private func pointerFromTop() -> CGFloat {
        guard let screen = window?.screen else { return .greatestFiniteMagnitude }
        return screen.frame.maxY - NSEvent.mouseLocation.y
    }

    private func followMenuBar() {
        guard let window, inOwnFullScreen, let screen = window.screen else { return stopMenuBarFollow() }
        let shown = NSMenu.menuBarVisible()
        if shown != menuBarShown {
            menuBarShown = shown
            var frame = screen.frame
            frame.origin.y -= shown ? NSApp.mainMenu?.menuBarHeight ?? 0 : 0
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.2
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                window.animator().setFrame(frame, display: true)
            }
            // Up with ⌘B, the bar comes with the menu bar; it goes as it does in the window, when
            // the pointer leaves it (`topBarPointer`), so a pointer moving onto it can use it.
            if shown, topBarCollapsed { revealTopBar(true) }
        }
        if !shown, pointerFromTop() > Self.menuBarWatchReach {
            menuBarWatch?.invalidate()
            menuBarWatch = nil
        }
    }

    /// Leaving Cadex's full screen (or never in it): no watch, nothing moved.
    func stopMenuBarFollow() {
        menuBarWatch?.invalidate()
        menuBarWatch = nil
        menuBarShown = false
    }
}
