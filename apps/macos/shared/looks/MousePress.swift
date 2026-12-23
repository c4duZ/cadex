import AppKit

/// What redraws a page waits for the mouse button to come up. A press on a page makes it read itself
/// again (`TabDocument.focus`), and so does a change of the history: the answer came between the
/// press and the release, the pressed button was gone from the page, and the click did nothing. On a
/// small project, whose reading takes less than a finger, every click was lost (the owner, 2026-12-23).
@MainActor
public enum MousePress {
    /// Whether a button is down. The event too: it is released on the desk before the app gets the
    /// release. Settable for the tests.
    static var isDown: () -> Bool = {
        NSEvent.pressedMouseButtons != 0 || [.leftMouseDown, .leftMouseDragged].contains(NSApp?.currentEvent?.type)
    }
    /// The release found, the click it ends still has to run.
    static let settle = 0.05

    /// Runs `body` now, or right after the click in course.
    public static func afterClick(_ body: @escaping @MainActor () -> Void) {
        guard isDown() else { return body() }
        wait(body)
    }

    private static func wait(_ body: @escaping @MainActor () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + settle) { isDown() ? wait(body) : body() }
    }
}
