import AppKit
import Terminal
import Themes
import UILooks

/// The panes' ground over the glass, from the wallpapers of the screens (GlassGround): the veil the
/// window takes and the color the terminal's text is measured against. macOS tells nobody when the
/// wallpaper changes, so it is read again when Cadex comes forward, the Space or the screens change;
/// and with another app's window behind Cadex's (its place needs no permission, its colors would) the
/// glass takes it for the worst: over a white page the text was at 2.1 (the owner, 2026-12-26).
@MainActor
final class PaneGround {
    static let shared = PaneGround()
    private var asked: (terminal: Theme.Terminal, opacity: Double)?
    /// Each wallpaper's colors, read once per file and date.
    private var read: [String: [GlassGround.RGB]] = [:]

    private init() {
        let again: @Sendable (Notification) -> Void = { _ in MainActor.assumeIsolated { PaneGround.shared.refresh() } }
        NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main, using: again)
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main, using: again)
        for name in [NSWindow.didEndLiveResizeNotification, NSWindow.didMoveNotification, NSWindow.didChangeOcclusionStateNotification,
                     NSWindow.didEnterFullScreenNotification, NSWindow.didExitFullScreenNotification] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { _ in MainActor.assumeIsolated { PaneGround.shared.soon() } }
        }
        for name in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didActivateApplicationNotification,
                     NSWorkspace.didHideApplicationNotification, NSWorkspace.didUnhideApplicationNotification,
                     NSWorkspace.didTerminateApplicationNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { PaneGround.shared.soon() }
            }
        }
    }

    /// The color behind the text for these looks, the panes' veil set with it; nil with a solid window.
    /// Over the owner's own picture, which has its own opacity, the panes keep the ground they had.
    func color(_ terminal: Theme.Terminal, _ looks: WindowBackdrop.Looks, picture: Bool) -> UInt32? {
        guard looks.translucent, !picture else {
            asked = nil
            Glass.set(veil: 0, pane: 0.45)
            return nil
        }
        asked = (terminal, looks.opacity)
        return measure()
    }

    /// Once the windows settled: a move sends dozens of these, and an app that comes forward has its
    /// window in place a moment later.
    private var waiting: DispatchWorkItem?
    private func soon() {
        guard asked != nil else { return }
        waiting?.cancel()
        let work = DispatchWorkItem { MainActor.assumeIsolated { PaneGround.shared.refresh() } }
        waiting = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: work)
    }

    /// Whether another app's window lies behind one of Cadex's, for more than a sliver of it.
    private func overWindow() -> Bool {
        let workspaces = NSApp.windows.filter { $0.contentView is WorkspaceView && $0.isVisible && $0.windowNumber > 0 }
        return workspaces.contains { window in
            guard !window.styleMask.contains(.fullScreen),
                  let below = CGWindowListCopyWindowInfo([.optionOnScreenBelowWindow, .excludeDesktopElements],
                                                         CGWindowID(window.windowNumber)) as? [[String: Any]],
                  let mine = (CGWindowListCopyWindowInfo([.optionIncludingWindow], CGWindowID(window.windowNumber)) as? [[String: Any]])?
                      .first.flatMap(Self.frame) else { return false }
            return below.contains { info in
                guard info[kCGWindowLayer as String] as? Int == 0, info[kCGWindowOwnerPID as String] as? Int32 != getpid(),
                      info[kCGWindowAlpha as String] as? Double ?? 1 > 0.1, let frame = Self.frame(info) else { return false }
                let shared = frame.intersection(mine)
                return !shared.isNull && shared.width * shared.height > mine.width * mine.height * 0.03
            }
        }
    }

    private static func frame(_ info: [String: Any]) -> CGRect? {
        (info[kCGWindowBounds as String] as? NSDictionary).flatMap { CGRect(dictionaryRepresentation: $0) }
    }

    private func refresh() {
        guard asked != nil, var colors = TerminalAppearance.current else { return }
        colors.glass = measure()
        guard colors != TerminalAppearance.current else { return }
        TerminalAppearance.current = colors
        for window in NSApp.windows { (window.contentView as? WorkspaceView)?.tintGlass() }
    }

    private func measure() -> UInt32? {
        guard let asked else { return nil }
        var next: [String: [GlassGround.RGB]] = [:]
        for url in Set(NSScreen.screens.compactMap { NSWorkspace.shared.desktopImageURL(for: $0) }) {
            let date = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
            let key = "\(url.path) \(date?.timeIntervalSince1970 ?? 0)"
            next[key] = read[key] ?? GlassGround.colors(of: url)
        }
        read = next
        let unread = next.isEmpty || next.values.contains { $0.isEmpty }
        let over = overWindow()
        let ground = GlassGround.over(over ? GlassGround.window : unread ? [] : next.values.flatMap { $0 }, ground: GlassGround.rgb(asked.terminal.background.value),
                                      text: GlassGround.rgb(asked.terminal.foreground.value), tint: Double(Glass.tint(for: asked.opacity)),
                                      most: over ? GlassGround.mostOverWindow : GlassGround.most)
        Glass.set(veil: CGFloat(ground.veil))
        return ground.rgb
    }
}

extension WorkspaceView {
    /// The window's one tint, and the same under what lies over the center.
    func tintGlass() {
        let color = ThemeStore.shared.current.interface.chrome.color(alpha: Glass.tint ?? 1).cgColor
        for view in [glass, overlayTint, topTint] { view.layer?.backgroundColor = color }
    }
}
