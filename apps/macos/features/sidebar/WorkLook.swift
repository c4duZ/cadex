import AppKit
import Menus
import UILooks

/// The colors of the Work list (docs/design/sidebar/7-cada-linha-conta.html, option B): selection,
/// hover and thread are the text's own color laid thin over the ground, so they hold in a light theme
/// and in a translucent window, where a solid selection stayed a black block (the owner, 2026-12-23).
/// What the board's cards use too is in shared/looks (LineLook).
@MainActor
enum WorkLook {
    typealias V = DesignTokens.WorkSidebar.Veil

    static func veil(_ amount: CGFloat) -> NSColor { LineLook.veil(amount) }
    static var soft: NSColor { LineLook.soft }
    static func oneLine(_ text: String) -> String { LineLook.oneLine(text) }

    /// A label that is one line whatever it is given: it ends in "…" and gives way to the row's width,
    /// at a height of its own font's that no character changes.
    static func lineLabel(_ font: NSFont) -> NSTextField {
        let label = LineLook.label(font)
        label.stringValue = "Ag"
        label.heightAnchor.constraint(equalToConstant: ceil(label.intrinsicContentSize.height)).isActive = true
        label.setContentCompressionResistancePriority(.init(1), for: .horizontal)
        label.setContentHuggingPriority(.init(1), for: .horizontal)
        label.translatesAutoresizingMaskIntoConstraints = false
        label.stringValue = ""
        return label
    }
}

/// A line of the sidebar that takes the click whole: the pointer's highlight, the press, the right
/// click and VoiceOver's press. Each one draws itself in `paint`.
@MainActor
class WorkPressView: NSView {
    var onPress: (() -> Void)?
    var rightMenu: (() -> [MenuEntry])?
    /// The line's name, for the tests and the edge.
    var title: String { "" }
    private(set) var hovering = false { didSet { if hovering != oldValue { paint() } } }

    /// The colors now: on the pointer, on new content and when the theme changes.
    func paint() {}

    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { !isHidden && frame.contains(point) ? self : nil }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        // Only this line's: a card over it (HoverCard) keeps its own.
        trackingAreas.filter { $0.owner === self }.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeInKeyWindow], owner: self))
        // A line that moved away from the pointer (another came in above it) gets no exit event.
        if hovering, let window, window.isKeyWindow, !bounds.contains(convert(window.mouseLocationOutsideOfEventStream, from: nil)) { hovering = false }
    }
    override func mouseEntered(with event: NSEvent) { hovering = true }
    override func mouseExited(with event: NSEvent) { hovering = false }
    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) {
        guard bounds.contains(convert(event.locationInWindow, from: nil)) else { return }
        onPress?()
    }
    override func rightMouseDown(with event: NSEvent) {
        guard let entries = rightMenu?(), !entries.isEmpty else { return super.rightMouseDown(with: event) }
        PopupMenu.show(entries, at: convert(event.locationInWindow, from: nil), in: self)
    }
    override func accessibilityPerformPress() -> Bool {
        onPress?()
        return onPress != nil
    }

    /// One thing for VoiceOver, with all it says: the parts inside are not stops of their own.
    func speak(_ words: String) {
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(words)
        setAccessibilityChildren([])
    }
}

extension NSView {
    /// Every line under this view painted again (the theme changed).
    @MainActor
    func repaintWorkLines() {
        (self as? WorkPressView)?.paint()
        subviews.forEach { $0.repaintWorkLines() }
    }
}
