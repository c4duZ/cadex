import AppKit

/// The top bar stays in sight: ⌘B and a web preview opening close only the sidebar (the owner,
/// 2026-12-03: "desisti. vamos voltar a manter a topbar visivel sempre?"). From 2026-11-22 to
/// 3.1.15 it went up with the sidebar; in the system's full screen that never worked well (ADR 0040).
/// `collapseTopBar` stays for a bar that someone brings back up; nothing calls it with true now.
extension WorkspaceView {
    /// The owner's ⌘B, or the saved state at launch: only the sidebar.
    func setSidebarByOwner(visible: Bool, launching: Bool = false) {
        setInspector(visible: visible, launching: launching)
    }

    /// The top bar up (no room above the center, the bar hidden above the window) or back. Kept as
    /// a wish before the view has a window: the window's parts follow when it gets one
    /// (`applyTopBarToWindow`). Up, the pointer at the top edge brings it down (`WorkspaceTopReveal.swift`).
    func collapseTopBar(_ collapsed: Bool, animated: Bool) {
        guard collapsed != topBarCollapsed else { return }
        topBarCollapsed = collapsed
        resetTopReveal()
        applyTopBarToWindow()
        if fullScreenRow.isActive { return fullScreenRow.apply() }
        if !collapsed { titleBar.isHidden = false }
        let room = collapsed ? 0 : TitleBarView.height
        let top = collapsed ? -TitleBarView.height : 0
        guard animated else {
            titleBarHeight.constant = room
            titleBarTop.constant = top
            titleBar.isHidden = collapsed
            return
        }
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.2
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            titleBarHeight.animator().constant = room
            titleBarTop.animator().constant = top
        }, completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.topBarCollapsed == collapsed, !self.topRevealed else { return }
                self.titleBar.isHidden = collapsed
            }
        })
    }

    /// The window's buttons and toolbar as the bar is: shown with it, gone with it up, back while it
    /// comes down over the terminals (`WorkspaceTopReveal.swift`); in Cadex's full screen as in the
    /// window (2026-11-30). In the system's full screen the buttons stay for the strip that comes
    /// down with the menu bar, and the toolbar stays off (WindowSession).
    func applyTopBarToWindow() {
        guard let window else { return }
        let systemFull = window.styleMask.contains(.fullScreen)
        for kind in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            window.standardWindowButton(kind)?.isHidden = topBarCollapsed && !systemFull && !topRevealed
        }
        if !systemFull { window.toolbar?.isVisible = !topBarCollapsed }
    }
}
