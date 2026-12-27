import AppKit

/// ⌘Q held for a second quits; a tap only says so, as in Chrome (the owner, 2026-12-27: a slip closed
/// Cadex with the agents working). Only the keyboard: the menu, ⌘K and an update quit at once.
@MainActor
public final class HoldToQuit {
    public static let commandID = "app.quit"
    /// general.holdToQuit, set by the app.
    public static var isOn = true

    /// What it shows; tests watch it without a window.
    struct Notice {
        var show: @MainActor (_ keys: String, _ seconds: TimeInterval) -> Void
        var hide: @MainActor () -> Void
    }

    private struct Press {
        let keyCode: UInt16
        let modifiers: NSEvent.ModifierFlags
        let timer: Timer
        let run: @MainActor () -> Void
    }

    static let keys: NSEvent.ModifierFlags = [.command, .shift, .option, .control]
    private let seconds: TimeInterval
    private let notice: Notice
    /// The keyboard now: a release that reached no one must not end in quitting.
    private let modifiersNow: @MainActor () -> NSEvent.ModifierFlags
    private var press: Press?
    private var monitor: Any?
    private var resigned: NSObjectProtocol?

    public convenience init() {
        let panel = HoldToQuitPanel()
        self.init(seconds: 1, notice: Notice(show: { panel.show(keys: $0, seconds: $1) }, hide: { panel.letGo() }),
                  modifiersNow: { NSEvent.modifierFlags })
    }

    init(seconds: TimeInterval, notice: Notice, modifiersNow: @escaping @MainActor () -> NSEvent.ModifierFlags) {
        self.seconds = seconds
        self.notice = notice
        self.modifiersNow = modifiersNow
    }

    var isHolding: Bool { press != nil }

    /// The shortcut went down. `run` quits, once it was held to the end.
    func begin(_ event: NSEvent, keys: String, run: @escaping @MainActor () -> Void) {
        // The key repeating: the same press, or one that already ended (a question is open).
        guard !event.isARepeat, press == nil else { return }
        // A Timer, not a dispatch block: quitting runs a loop of its own for the "unsaved" question,
        // and the main queue would stay stuck behind the block that started it.
        let timer = Timer(timeInterval: seconds, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.finish() }
        }
        press = Press(keyCode: event.keyCode, modifiers: event.modifierFlags.intersection(Self.keys), timer: timer, run: run)
        RunLoop.main.add(timer, forMode: .common)
        watch()
        notice.show(keys, seconds)
    }

    /// A key or a modifier came up: letting go of any part of the shortcut gives up.
    func released(_ event: NSEvent) {
        guard let press else { return }
        let keyUp = event.type == .keyUp && event.keyCode == press.keyCode
        let modifierUp = event.type == .flagsChanged && !event.modifierFlags.isSuperset(of: press.modifiers)
        if keyUp || modifierUp { cancel() }
    }

    func cancel() {
        end()
        notice.hide()
    }

    private func finish() {
        guard let press else { return }
        let held = modifiersNow().isSuperset(of: press.modifiers)
        cancel()
        if held { press.run() }
    }

    private func end() {
        press?.timer.invalidate()
        press = nil
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        if let resigned { NotificationCenter.default.removeObserver(resigned) }
        resigned = nil
    }

    /// Only while holding. A local monitor sees the key up with ⌘ down, which AppKit sends to no view.
    private func watch() {
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyUp, .flagsChanged]) { [weak self] event in
            nonisolated(unsafe) let up = event
            MainActor.assumeIsolated { self?.released(up) }
            return event
        }
        // Another app in front gets the key up instead.
        resigned = NotificationCenter.default.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.cancel() }
        }
    }
}
