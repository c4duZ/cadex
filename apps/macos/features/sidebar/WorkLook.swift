import AppKit
import Menus
import UILooks

/// The colors of the Work list (docs/design/sidebar/7-cada-linha-conta.html, option B): selection,
/// hover and thread are the text's own color laid thin over the ground, so they hold in a light theme
/// and in a translucent window, where a solid selection stayed a black block (the owner, 2026-12-23).
@MainActor
enum WorkLook {
    typealias V = DesignTokens.WorkSidebar.Veil

    static func veil(_ amount: CGFloat) -> NSColor { DesignTokens.Color.textPrimary.withAlphaComponent(amount) }

    /// The quiet text. Over glass it goes most of the way to the primary: the secondary gray vanished
    /// over a light wallpaper, and only the tertiary was lifted there (measured 2026-12-23).
    static var soft: NSColor {
        let quiet = DesignTokens.Color.textSecondary
        guard DesignTokens.WorkSidebar.bg.alphaComponent < 1 else { return quiet }
        return quiet.usingColorSpace(.sRGB)?.blended(withFraction: V.soft, of: DesignTokens.Color.textPrimary) ?? quiet
    }

    /// A text on one line: every break, tab and control character is one space. What an agent reports
    /// may come in several lines, and a row never wraps (the owner, 2026-12-23: "não pode quebrar de
    /// jeito nenhum").
    static func oneLine(_ text: String) -> String {
        text.split { $0.isWhitespace || $0.unicodeScalars.allSatisfy { $0.properties.generalCategory == .control } }.joined(separator: " ")
    }

    /// A label that is one line whatever it is given: it ends in "…" and gives way to the row's width,
    /// at a height of its own font's that no character changes.
    static func lineLabel(_ font: NSFont) -> NSTextField {
        let label = NSTextField(labelWithString: "Ag")
        label.usesSingleLineMode = true
        label.maximumNumberOfLines = 1
        label.lineBreakMode = .byTruncatingTail
        label.cell?.wraps = false
        label.cell?.truncatesLastVisibleLine = true
        label.font = font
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
        trackingAreas.forEach(removeTrackingArea)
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
