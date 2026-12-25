import AppKit
import StateGlyph
import UILooks

/// The seven days over the timeline: how much each had, and the ones in sight lit. A click goes to
/// the day's first stretch.
@MainActor
final class BotDaysView: NSView {
    private let days = (0..<7).map { _ in BotDayView() }

    init(press: @escaping (Int) -> Void) {
        super.init(frame: .zero)
        for (index, day) in days.enumerated() {
            day.press = { press(index) }
            addSubview(day)
        }
        translatesAutoresizingMaskIntoConstraints = false
        heightAnchor.constraint(equalToConstant: UILooks.rowHeight(BotLook.days)).isActive = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("BotDaysView is created in code") }

    override var isFlipped: Bool { true }

    func show(_ list: [BotStrip.Day]) { zip(days, list).forEach { $0.show($1) } }
    func light(_ seen: Set<Int>) { for (index, day) in days.enumerated() { day.lit = seen.contains(index) } }
    /// For tests.
    var lit: [Int] { days.indices.filter { days[$0].lit } }

    override func layout() {
        super.layout()
        let side = UILooks.pt(BotLook.daysSide), gap = UILooks.pt(DesignTokens.Radius.chip), width = (bounds.width - side * 2 - gap * 6) / 7
        for (index, day) in days.enumerated() {
            day.frame = NSRect(x: side + CGFloat(index) * (width + gap), y: gap, width: max(0, width), height: bounds.height - gap * 2)
        }
    }
}

@MainActor
private final class BotDayView: NSView {
    var press: () -> Void = {}
    var lit = false { didSet { if lit != oldValue { paint() } } }
    private var hovering = false { didSet { paint() } }
    private let title = LineLook.label(UILooks.monospacedDigits(DesignTokens.FontSize.meta, weight: DesignTokens.FontWeight.semibold))
    private let count = LineLook.label(UILooks.monospacedDigits(DesignTokens.FontSize.small))
    private let mark = StateGlyphView(size: DesignTokens.StateGlyph.sizes[0])
    private var day: BotStrip.Day?

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = UILooks.pt(DesignTokens.Radius.row)
        [title, count, mark].forEach(addSubview)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("BotDayView is created in code") }

    override var isFlipped: Bool { true }
    private var isEmpty: Bool { day?.blocks.isEmpty ?? true }

    func show(_ day: BotStrip.Day) {
        guard day != self.day else { return }
        self.day = day
        title.stringValue = day.title
        count.stringValue = day.sessions == 1 ? "1 sessão" : "\(day.sessions) sessões"
        mark.state = day.mark.map { switch $0 { case .working: .working; case .failed: .failed; default: .needs } }
        mark.isHidden = day.mark == nil
        setAccessibilityLabel(day.title + ", " + count.stringValue)
        needsLayout = true
        paint()
    }

    private func paint() {
        layer?.backgroundColor = lit ? LineLook.veil(DesignTokens.Opacity.veil).cgColor : hovering && !isEmpty ? LineLook.veil(DesignTokens.Opacity.veilHover).cgColor : nil
        title.textColor = isEmpty ? LineLook.soft : DesignTokens.Color.textPrimary
        count.textColor = LineLook.soft
        alphaValue = isEmpty ? DesignTokens.Opacity.rest : 1
    }

    override func layout() {
        super.layout()
        let side = UILooks.pt(DesignTokens.Radius.row), high = ceil(title.intrinsicContentSize.height), low = ceil(count.intrinsicContentSize.height)
        let top = (bounds.height - high - low) / 2, dot = mark.intrinsicContentSize
        title.frame = NSRect(x: side, y: top, width: max(0, bounds.width - side * 2), height: high)
        let indent = mark.isHidden ? 0 : dot.width + UILooks.pt(DesignTokens.Radius.hair)
        mark.frame = NSRect(x: side, y: top + high + (low - dot.height) / 2, width: dot.width, height: dot.height)
        count.frame = NSRect(x: side + indent, y: top + high, width: max(0, bounds.width - side * 2 - indent), height: low)
    }

    override func hitTest(_ point: NSPoint) -> NSView? { frame.contains(point) ? self : nil }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeInKeyWindow], owner: self))
    }
    override func mouseEntered(with event: NSEvent) { hovering = true }
    override func mouseExited(with event: NSEvent) { hovering = false }
    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) { if !isEmpty, bounds.contains(convert(event.locationInWindow, from: nil)) { press() } }
    override func accessibilityPerformPress() -> Bool { press(); return true }
}
