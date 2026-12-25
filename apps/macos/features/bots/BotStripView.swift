import AppKit
import UILooks

/// The timeline's drawing: one view as wide as the work, that draws only what is in sight. A bar
/// opens what it is; dragging the ground moves it.
@MainActor
final class BotStripView: NSView {
    var strip: BotStrip? { didSet { if strip != oldValue { changed() } } }
    var open: (BotTarget) -> Void = { _ in }
    private var over: String? { didSet { if over != oldValue { needsDisplay = true } } }
    /// Where the press began, in the window, and what was scrolled then.
    private var press: (from: NSPoint, at: NSPoint, moved: Bool)?
    /// A press that moved less than this is a click.
    static let still: CGFloat = 4

    override var isFlipped: Bool { true }

    /// The height its rows take.
    var tall: CGFloat { UILooks.pt(BotLook.bars + BotLook.row * CGFloat(strip?.rows ?? 0) + BotLook.foot) }

    private func changed() {
        needsDisplay = true
        setAccessibilityElement(false)
        setAccessibilityChildren(strip?.blocks.flatMap { block in block.bars.map { bar in
            let element = BotBarElement()
            element.setAccessibilityRole(.button)
            element.setAccessibilityParent(self)
            element.setAccessibilityLabel([bar.activity.name, bar.activity.rest, hours(bar.activity)].filter { !$0.isEmpty }.joined(separator: ", "))
            element.setAccessibilityFrameInParentSpace(frame(of: bar, in: block))
            element.press = { [weak self] in if let target = bar.activity.target { self?.open(target) } }
            return element
        } } ?? [])
    }

    private func hours(_ one: BotActivity) -> String {
        guard let end = one.end else { return BotWords.clock(one.start) + " até agora" }
        return BotWords.clock(one.start) == BotWords.clock(end) ? BotWords.clock(end) : BotWords.clock(one.start) + " às " + BotWords.clock(end)
    }

    /// The bar and its words.
    func frame(of bar: BotStrip.Bar, in block: BotStrip.Block) -> NSRect {
        NSRect(x: block.x + bar.x, y: UILooks.pt(BotLook.bars + BotLook.row * CGFloat(bar.row)), width: max(bar.width, bar.label), height: UILooks.pt(BotLook.bar + BotLook.words + DesignTokens.Radius.line))
    }

    private func bar(at point: NSPoint) -> BotStrip.Bar? {
        guard let block = strip?.blocks.first(where: { $0.x <= point.x && point.x <= $0.x + $0.width }) else { return nil }
        return block.bars.first { frame(of: $0, in: block).contains(point) }
    }

    // MARK: Drawing

    override func draw(_ dirtyRect: NSRect) {
        guard let strip else { return }
        for gap in strip.gaps where dirtyRect.intersects(NSRect(x: gap.x, y: 0, width: BotLook.strip.gap, height: bounds.height)) { draw(gap) }
        for block in strip.blocks where dirtyRect.intersects(NSRect(x: block.x, y: 0, width: block.width, height: bounds.height)) { draw(block, in: dirtyRect) }
    }

    private func draw(_ gap: BotStrip.Gap) {
        let middle = gap.x + BotLook.strip.gap / 2, edge = UILooks.pt(BotLook.title), line = NSBezierPath()
        let text = NSAttributedString(string: gap.words, attributes: [.font: UILooks.monospacedDigits(DesignTokens.FontSize.small), .foregroundColor: LineLook.soft])
        let size = text.size(), long = size.width + UILooks.pt(BotLook.chipSide) * 2, wide = UILooks.pt(BotLook.chipTall)
        let seen = visibleRect.height > 0 ? visibleRect : bounds
        // The line stops at the words: over glass there is no ground to hide it under them.
        for (from, to) in [(edge, seen.midY - long / 2), (seen.midY + long / 2, bounds.height - edge)] where to > from {
            line.move(to: NSPoint(x: middle, y: from))
            line.line(to: NSPoint(x: middle, y: to))
        }
        line.lineWidth = DesignTokens.Stroke.hairline
        let dash = UILooks.pt(DesignTokens.Radius.line)
        line.setLineDash([dash, dash], count: 2, phase: 0)
        LineLook.veil(DesignTokens.Opacity.thread).setStroke()
        line.stroke()
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        // Read from the bottom up, as the spine of a book.
        let turn = NSAffineTransform()
        turn.translateX(by: middle, yBy: seen.midY)
        turn.rotate(byDegrees: -90)
        turn.concat()
        let chip = NSRect(x: -long / 2, y: -wide / 2, width: long, height: wide), radius = UILooks.pt(DesignTokens.Radius.tag)
        LineLook.veil(DesignTokens.Opacity.veilTrack).setFill()
        NSBezierPath(roundedRect: chip, xRadius: radius, yRadius: radius).fill()
        text.draw(at: NSPoint(x: -size.width / 2, y: -size.height / 2))
    }

    private func draw(_ block: BotStrip.Block, in dirty: NSRect) {
        let hair = DesignTokens.Stroke.hairline, radius = UILooks.pt(DesignTokens.Radius.tag), hours = UILooks.pt(BotLook.hours), top = UILooks.pt(BotLook.bands)
        for band in block.bands {
            LineLook.veil(DesignTokens.Opacity.veilHover).setFill()
            NSBezierPath(roundedRect: NSRect(x: block.x + band.x, y: top, width: band.width, height: bounds.height - top + radius), xRadius: radius, yRadius: radius).fill()
        }
        let small: [NSAttributedString.Key: Any] = [.font: UILooks.monospacedDigits(DesignTokens.FontSize.caption), .foregroundColor: LineLook.soft]
        for tick in block.ticks {
            let x = block.x + tick.x
            guard x > dirty.minX - UILooks.pt(BotLook.row), x < dirty.maxX else { continue }
            LineLook.veil(DesignTokens.Opacity.veil).setFill()
            NSRect(x: x, y: hours, width: hair, height: bounds.height - hours).fill()
            (BotWords.clock(tick.at) as NSString).draw(at: NSPoint(x: x + UILooks.pt(DesignTokens.Radius.chip), y: hours), withAttributes: small)
        }
        // The title goes along while its stretch is in sight, so a long one always says its day.
        let title = BotLook.title(block.title), most = block.x + block.width - title.size().width - UILooks.pt(DesignTokens.Radius.row)
        title.draw(at: NSPoint(x: min(max(block.x, visibleRect.minX + UILooks.pt(BotLook.title)), max(block.x, most)), y: UILooks.pt(BotLook.title)))
        for bar in block.bars where frame(of: bar, in: block).intersects(dirty) { draw(bar, in: block) }
        if let now = block.now {
            DesignTokens.Color.stateWorking.setFill()
            NSRect(x: block.x + now, y: hours, width: hair, height: bounds.height - hours).fill()
        }
    }

    private func draw(_ bar: BotStrip.Bar, in block: BotStrip.Block) {
        let whole = frame(of: bar, in: block), rect = NSRect(x: whole.minX, y: whole.minY, width: bar.width, height: UILooks.pt(BotLook.bar))
        let radius = min(UILooks.pt(DesignTokens.Radius.line), rect.width / 2), shape = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
        let color = BotLook.color(bar.activity.kind), hot = over == bar.activity.id
        if bar.activity.kind == .wait {
            hatch(rect, color)
            DesignTokens.Color.textPrimary.setFill()
            NSRect(x: rect.maxX - UILooks.pt(DesignTokens.Radius.hair), y: rect.minY, width: UILooks.pt(DesignTokens.Radius.hair), height: rect.height).fill()
        } else {
            (hot ? color.blended(withFraction: DesignTokens.Opacity.thread, of: DesignTokens.Color.textPrimary) ?? color : color).setFill()
            shape.fill()
        }
        let words = BotLook.words(bar.activity.name, bar.activity.rest)
        words.draw(at: NSPoint(x: whole.minX, y: rect.maxY + DesignTokens.Stroke.hairline))
    }

    private func hatch(_ rect: NSRect, _ color: NSColor) {
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        rect.clip()
        let path = NSBezierPath()
        for left in stride(from: rect.minX - rect.height, to: rect.maxX, by: UILooks.pt(DesignTokens.Radius.tag)) {
            path.move(to: NSPoint(x: left, y: rect.maxY))
            path.line(to: NSPoint(x: left + rect.height, y: rect.minY))
        }
        path.lineWidth = UILooks.pt(DesignTokens.Radius.hair)
        color.setStroke()
        path.stroke()
    }

    // MARK: The pointer

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
    }
    override func mouseMoved(with event: NSEvent) {
        let bar = bar(at: convert(event.locationInWindow, from: nil))
        over = bar?.activity.id
        let tip = bar.map { hours($0.activity) }
        if toolTip != tip { toolTip = tip }
        (bar?.activity.target == nil ? NSCursor.arrow : .pointingHand).set()
    }
    override func mouseExited(with event: NSEvent) { over = nil; NSCursor.arrow.set() }

    override var mouseDownCanMoveWindow: Bool { false }
    override func mouseDown(with event: NSEvent) { press = (event.locationInWindow, visibleRect.origin, false) }
    override func mouseDragged(with event: NSEvent) {
        guard var press, let clip = superview as? NSClipView else { return }
        let by = NSPoint(x: event.locationInWindow.x - press.from.x, y: event.locationInWindow.y - press.from.y)
        if abs(by.x) + abs(by.y) > Self.still { press.moved = true }
        self.press = press
        guard press.moved else { return }
        clip.scroll(to: clip.constrainBoundsRect(NSRect(origin: NSPoint(x: press.at.x - by.x, y: press.at.y + by.y), size: clip.bounds.size)).origin)
        enclosingScrollView?.reflectScrolledClipView(clip)
    }
    override func mouseUp(with event: NSEvent) {
        defer { press = nil }
        guard press?.moved == false, let target = bar(at: convert(event.locationInWindow, from: nil))?.activity.target else { return }
        open(target)
    }
}

/// A bar for VoiceOver: the drawing has no view of its own for each.
private final class BotBarElement: NSAccessibilityElement {
    var press: @MainActor @Sendable () -> Void = {}
    override func accessibilityPerformPress() -> Bool {
        let press = self.press
        MainActor.assumeIsolated { press() }
        return true
    }
}
