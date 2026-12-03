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

    static let window: NSWindow = {
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: fallbackSize), styleMask: [.titled], backing: .buffered, defer: false)
        // Kept for the app's life; never closed, never ordered in.
        window.isReleasedWhenClosed = false
        return window
    }()

    /// Puts `view` in the backstage window when it has none, at the size it
    /// last had in its pane. The returned closure gives it back to the pane it
    /// came from, at its place and frame, unless the tab showed it again in the
    /// meantime. A hidden tab keeps its panes in its own layout view, out of
    /// the window: taken from there and only removed on the way back, the page
    /// was missing from its pane, which showed empty until the next relayout
    /// (the owner's print, 2026-11-30: the agent's preview opened behind stayed
    /// blank until a new pane was made).
    ///
    /// Also from a window that is not on screen: minimized, hidden with ⌘H, on another Space,
    /// covered by other windows. WebKit stops drawing a page it knows is not seen, and the agent's
    /// screenshot and clicks must not depend on what the owner does with the window (the owner,
    /// 2026-12-03); the backstage is the one place that is the same every time.
    static func lend(_ view: NSView) -> @MainActor () -> Void {
        guard let stage = window.contentView, view.window !== window, !isOnScreen(view.window) else { return {} }
        let home = view.superview
        let above = home.flatMap { pane in pane.subviews.firstIndex(of: view).map { pane.subviews.indices.contains($0 + 1) ? pane.subviews[$0 + 1] : nil } } ?? nil
        let frame = view.frame
        let size = frame.size.width > 0 && frame.size.height > 0 ? frame.size : fallbackSize
        window.setContentSize(size)
        view.frame = NSRect(origin: .zero, size: size)
        stage.addSubview(view)
        view.layoutSubtreeIfNeeded()
        return { [weak view, weak home, weak above] in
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

    /// A window the owner can see: ordered in, not minimized, and not wholly covered nor on
    /// another Space (the system's occlusion state).
    static func isOnScreen(_ window: NSWindow?) -> Bool {
        guard let window else { return false }
        return window.isVisible && !window.isMiniaturized && window.occlusionState.contains(.visible)
    }
}
