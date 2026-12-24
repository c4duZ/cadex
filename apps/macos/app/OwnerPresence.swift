import AppKit
import Terminal

/// Whether the owner is at the Mac and which terminal they look at, one rule for every notice
/// (docs/spec/agents.md, Notificações; the owner, 2026-12-15): the Mac never tells about the terminal
/// they look at, and the phone tells at once only when they are away. Read when a notice is decided,
/// not when the agent started: the looking state then was stale.
@MainActor
enum OwnerPresence {
    /// The screen asleep or locked: nobody sees the Mac, whatever is in front (with Cadex in front
    /// and the screen locked, the Mac counted as looked at and only the phone heard, 2026-12-15).
    private(set) static var screenAsleep = false
    private(set) static var locked = false
    /// No key, click or move for this long: away from the Mac.
    static let awayAfter: TimeInterval = 120
    private static var started = false

    static func start() {
        guard !started else { return }
        started = true
        let work = NSWorkspace.shared.notificationCenter
        work.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { screenAsleep = true }
        }
        work.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { screenAsleep = false }
        }
        let shared = DistributedNotificationCenter.default()
        shared.addObserver(forName: Notification.Name("com.apple.screenIsLocked"), object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { locked = true }
        }
        shared.addObserver(forName: Notification.Name("com.apple.screenIsUnlocked"), object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { locked = false }
        }
    }

    /// Seconds since the last key, click or move, anywhere on the Mac.
    static var idle: TimeInterval {
        guard let any = CGEventType(rawValue: UInt32.max) else { return 0 }
        return CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: any)
    }

    /// Away: the screen asleep or locked, or nothing touched for `awayAfter`.
    static var away: Bool { screenAsleep || locked || idle >= awayAfter }
}

extension AppDelegate {
    /// The owner looks at `terminal`: Cadex in front, the screen awake and unlocked, its window
    /// shown on this Space (key, or main under a panel such as ⌘K), and it is the terminal with the
    /// focus there. Another terminal, the pane beside it included, is not looked at.
    func ownerLooks(at terminal: TerminalView) -> Bool {
        guard NSApp.isActive, !OwnerPresence.screenAsleep, !OwnerPresence.locked, let window = terminal.window,
              window.isVisible, !window.isMiniaturized, window.occlusionState.contains(.visible),
              window.isKeyWindow || window.isMainWindow else { return false }
        let session = sessions.first { $0.window === window }
        if session?.drawerHasFocus == true { return session?.drawer?.tabs.activeTerminal === terminal }
        return session?.tabs?.activeTerminal === terminal
    }
}
