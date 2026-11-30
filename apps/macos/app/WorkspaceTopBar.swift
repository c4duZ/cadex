import AppKit

/// The top bar goes up with the sidebar (the owner, 2026-11-22: "quando eu sumo com a barra lateral,
/// a top bar sobe também, dando foco total aos terminais"). The owner's closing does it (⌘B,
/// or inspector.visible saved off), and so does a web preview opening (2026-11-24); a sidebar that
/// closes for a narrow window leaves the bar, and any way of opening the sidebar brings the bar back
/// (`setInspector`). With the bar go the window's buttons and the empty toolbar that gives the title
/// bar its height, so nothing of the frame stays over the terminals; the pointer at the top edge
/// brings the bar down over them for a moment (2026-11-30), and ⌘B brings everything back.
extension WorkspaceView {
    /// The owner's ⌘B, or the saved state at launch: the sidebar, and the top bar with it.
    func setSidebarByOwner(visible: Bool, launching: Bool = false) {
        let animated = !launching && window?.isVisible == true && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        setInspector(visible: visible, launching: launching)
        if !visible { collapseTopBar(true, animated: animated) }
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
