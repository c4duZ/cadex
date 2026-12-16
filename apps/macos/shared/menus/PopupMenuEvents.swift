import AppKit

/// The open menu's keys and clicks, read by local monitors because the menu never takes the
/// keyboard (PopupMenuPanel): the arrows, Return and Esc; a click outside closes it, one on the
/// button that opened it closes it and stops there (the owner, 2026-12-15: the second click
/// reopened it); the pointer lights the row under it; and after a press that opened the menu,
/// releasing over a row chooses it.
extension PopupMenuPanel {
    func listen() {
        // The handlers say whether the event goes on (NSEvent is not Sendable across assumeIsolated).
        let keys = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            nonisolated(unsafe) let seen = event
            return MainActor.assumeIsolated { self?.key(seen) ?? true } ? event : nil
        }
        let mouse = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown, .leftMouseUp,
                                                               .leftMouseDragged, .mouseMoved]) { [weak self] event in
            nonisolated(unsafe) let seen = event
            return MainActor.assumeIsolated { self?.mouse(seen) ?? true } ? event : nil
        }
        monitors = [keys, mouse].compactMap { $0 }
        appAway = NotificationCenter.default.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.close(running: nil) }
        }
    }

    func stopListening() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        if let appAway { NotificationCenter.default.removeObserver(appAway) }
        appAway = nil
    }

    /// ↓ ↑ Return Esc work the menu; a shortcut with ⌘ closes it and goes on; any other key stays
    /// here (it would have typed into the terminal under the menu).
    private func key(_ event: NSEvent) -> Bool {
        switch event.keyCode {
        case 125: list.move(by: 1)                      // ↓
        case 126: list.move(by: -1)                     // ↑
        case 36, 76: list.chooseSelected()              // Return, keypad Enter
        case 53: close(running: nil)                    // Esc
        default:
            guard event.modifierFlags.contains(.command) else { return false }
            close(running: nil)
            return true
        }
        return false
    }

    private func mouse(_ event: NSEvent) -> Bool {
        if event.window === self { return true }
        let point = NSEvent.mouseLocation
        let inside = frame.contains(point)
        switch event.type {
        case .mouseMoved, .leftMouseDragged:
            list.pointer(atScreen: point, inside: inside)
            return true
        case .leftMouseUp:
            // A press opened it and the button was released over a row: that row (press, drag, release).
            guard openedByPress, inside else { return true }
            list.pointer(atScreen: point, inside: true)
            list.chooseSelected()
            return false
        default:
            if inside { return true }
            let onOpener = openerView.flatMap { view -> Bool? in
                guard let window = view.window, window === event.window else { return false }
                return view.bounds.contains(view.convert(event.locationInWindow, from: nil))
            } ?? false
            close(running: nil)
            return !onOpener
        }
    }

    /// Hides the menu, then runs the chosen action. A chosen row blinks once and the menu fades, as
    /// the system's do (0.1 s and 0.15 s; at once with Reduce Motion).
    func close(running action: (@MainActor () -> Void)?) {
        guard !closed else { return }
        closed = true
        stopListening()
        let finish: @MainActor () -> Void = { [weak self] in
            action?()
            self?.onClose?()
        }
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            orderOut(nil)
            return finish()
        }
        let fade: @MainActor () -> Void = { [weak self] in
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = 0.15
                self?.animator().alphaValue = 0
            }, completionHandler: { MainActor.assumeIsolated { self?.orderOut(nil) } })
            finish()
        }
        if action != nil { list.blink(then: fade) } else { fade() }
    }
}
