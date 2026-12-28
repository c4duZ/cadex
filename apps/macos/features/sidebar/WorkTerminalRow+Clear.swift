import AppKit
import UILooks

/// A line that can leave the list before its time (docs/spec/sidebar.md; the owner, 2026-12-28): the
/// ✕ under the pointer, or the line pulled to the left with the mouse, two fingers or a side wheel.
extension WorkTerminalRow {
    /// It leaves by the pull too: a line that heads others only by its word, which clears them all.
    var clears: Bool { !place.clear.isEmpty && place.icon == nil }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard super.hitTest(point) != nil else { return nil }
        let inside = convert(point, from: superview)
        return [cross, word].first { !$0.isHidden && $0.convert($0.bounds, to: self).contains(inside) } ?? self
    }

    override func mouseDown(with event: NSEvent) { pressedAt = event.locationInWindow.x }

    override func mouseDragged(with event: NSEvent) {
        guard clears, let pressedAt else { return }
        let far = event.locationInWindow.x - pressedAt
        guard swipe.offset < 0 || far < -WorkSwipe.slack else { return }
        swipe.pull(to: far)
        follow()
    }

    override func mouseUp(with event: NSEvent) {
        let pulled = swipe.offset < 0
        pressedAt = nil
        if pulled { letGo() } else { super.mouseUp(with: event) }
    }

    override func scrollWheel(with event: NSEvent) {
        guard clears else { return super.scrollWheel(with: event) }
        switch wheel.take(event) {
        case .list:
            if let first = wheel.takeFirst(), first !== event { super.scrollWheel(with: first) }
            super.scrollWheel(with: event)
        case .pulled:
            swipe.pull(by: WorkSwipe.travel(event).side)
            follow()
            guard event.phase.isEmpty else { return }
            // A mouse's wheel never says it ended: far enough is enough.
            if swipe.leaves { WorkSwipeWheel.spend(event); letGo() } else { settle(after: WorkSwipe.pause) }
        case .ended: letGo()
        case .nothing: break
        }
    }

    /// Off with it past the reach; back to its place before it.
    private func letGo() {
        settling?.cancel()
        guard swipe.leaves else { return rest(animated: true) }
        slide(to: -bounds.width, share: 1, animated: true)
        onClear?()
        // Still here (it went on running meanwhile): back to its place.
        settle(after: 1)
    }

    private func follow() {
        settling?.cancel()
        slide(to: swipe.offset, share: swipe.share, animated: false)
    }

    private func settle(after wait: TimeInterval) {
        settling?.cancel()
        let work = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.rest(animated: true) } }
        settling = work
        DispatchQueue.main.asyncAfter(deadline: .now() + wait, execute: work)
    }

    func rest(animated: Bool = false) {
        settling?.cancel()
        guard swipe.offset < 0 else { return }
        swipe.rest()
        slide(to: 0, share: 0, animated: animated)
    }

    /// The ✕ is there only under the pointer: this is its way in from VoiceOver.
    override func accessibilityCustomActions() -> [NSAccessibilityCustomAction]? {
        guard !place.clear.isEmpty else { return nil }
        return [NSAccessibilityCustomAction(name: place.clear) { [weak self] in self?.onClear?(); return true }]
    }
}
