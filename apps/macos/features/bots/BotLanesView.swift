import AppKit
import StateGlyph
import Strings
import UILooks

/// A round's sessions side by side in time, one lane per place the robot has (docs/design/bots/
/// index.html): the free places dashed, and hatched the time this Mac slept. A bar opens its session.
@MainActor
final class BotLanesView: NSView {
    static let laneHeight = DesignTokens.Board.Filters.Pill.height, ticksHeight = DesignTokens.Board.Filters.Pill.height
    private let start: Date
    private var end: Date
    private let lanes: Int
    private let sleeps: [DateInterval]
    private var now: Date
    /// `to` nil: it still runs, and its bar grows.
    private var bars: [(bar: BotBar, lane: Int, from: Date, to: Date?)] = []

    override var isFlipped: Bool { true }

    init(_ round: BotRound, limit: Int?, sleeps: [DateInterval], now: Date, open: @escaping (String) -> Void) {
        let taken = round.lanes
        self.now = now
        start = round.sessions.map(\.started).min() ?? round.start
        end = max(round.sessions.map { $0.ended ?? ($0.isRunning(now) ? now : $0.lastStepAt) }.max() ?? now, start.addingTimeInterval(60))
        lanes = max(taken.count, limit ?? 0)
        self.sleeps = sleeps
        super.init(frame: .zero)
        for (index, lane) in taken.enumerated() {
            for session in lane {
                let bar = BotBar(session, now: now) { open(session.id) }
                addSubview(bar)
                bars.append((bar, index, session.started, session.ended ?? (session.isRunning(now) ? nil : session.lastStepAt)))
            }
        }
        translatesAutoresizingMaskIntoConstraints = false
        heightAnchor.constraint(equalToConstant: UILooks.pt(Self.ticksHeight + Self.laneHeight * CGFloat(lanes))).isActive = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("BotLanesView is created in code") }

    /// A bar that runs is drawn longer this often, not at each step.
    static let growsEvery: TimeInterval = 30
    /// The bars that run reach `now`, with nothing made again.
    func grow(_ now: Date) {
        guard now.timeIntervalSince(self.now) >= Self.growsEvery, bars.contains(where: { $0.to == nil }) else { return }
        self.now = now
        end = max(end, now)
        needsLayout = true
        needsDisplay = true
    }

    private func x(_ date: Date) -> CGFloat {
        min(max(date.timeIntervalSince(start) / end.timeIntervalSince(start), 0), 1) * bounds.width
    }

    private func laneTop(_ lane: Int) -> CGFloat { UILooks.pt(Self.ticksHeight + Self.laneHeight * CGFloat(lane)) }

    override func layout() {
        super.layout()
        let gap = UILooks.pt(DesignTokens.Radius.line), height = UILooks.pt(Self.laneHeight) - gap * 2
        for (bar, lane, from, to) in bars {
            // A short session keeps room for its sign, and stays inside.
            let width = max(x(to ?? now) - x(from), height)
            bar.frame = NSRect(x: min(x(from), max(0, bounds.width - width)), y: laneTop(lane) + gap, width: width, height: height)
        }
    }

    /// The time between the marks: at most six of them, however long the round (an event's date is
    /// another machine's: one from the year 1 would draw millions).
    static func step(_ seconds: TimeInterval) -> TimeInterval {
        [1, 2, 5, 10, 15, 30, 60].map { $0 * 60 }.first { seconds / $0 <= 6 } ?? (seconds / 6 / 3600).rounded(.up) * 3600
    }

    override func draw(_ dirtyRect: NSRect) {
        let hair = DesignTokens.Stroke.hairline
        for sleep in sleeps {
            guard sleep.end > start, sleep.start < end else { continue }
            hatch(NSRect(x: x(sleep.start), y: laneTop(0), width: x(sleep.end) - x(sleep.start), height: bounds.height - laneTop(0)))
        }
        let words: [NSAttributedString.Key: Any] = [.font: UILooks.monospacedDigits(DesignTokens.FontSize.caption), .foregroundColor: LineLook.soft]
        let step = Self.step(end.timeIntervalSince(start))
        var tick = Date(timeIntervalSinceReferenceDate: (start.timeIntervalSinceReferenceDate / step).rounded(.up) * step)
        while tick <= end {
            DesignTokens.Color.lineDefault.setFill()
            NSRect(x: x(tick), y: 0, width: hair, height: bounds.height).fill()
            let text = NSAttributedString(string: BotWords.time(tick, now: now), attributes: words)
            let left = x(tick) + UILooks.pt(DesignTokens.Radius.chip)
            if left + text.size().width <= bounds.width { text.draw(at: NSPoint(x: left, y: 0)) }
            tick += step
        }
        let used = Set(bars.map(\.lane))
        for lane in 0..<lanes where !used.contains(lane) {
            let path = NSBezierPath(), y = laneTop(lane) + UILooks.pt(Self.laneHeight) / 2
            path.move(to: NSPoint(x: 0, y: y))
            path.line(to: NSPoint(x: bounds.width, y: y))
            path.lineWidth = hair
            path.setLineDash([UILooks.pt(DesignTokens.Radius.line), UILooks.pt(DesignTokens.Radius.line)], count: 2, phase: 0)
            DesignTokens.Color.lineControl.setStroke()
            path.stroke()
        }
    }

    private func hatch(_ rect: NSRect) {
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        rect.clip()
        let path = NSBezierPath(), gap = UILooks.pt(DesignTokens.Radius.row)
        for left in stride(from: rect.minX - rect.height, to: rect.maxX, by: gap) {
            path.move(to: NSPoint(x: left, y: rect.maxY))
            path.line(to: NSPoint(x: left + rect.height, y: rect.minY))
        }
        path.lineWidth = UILooks.pt(DesignTokens.Radius.line)
        LineLook.veil(DesignTokens.Opacity.veil).setStroke()
        path.stroke()
    }

    /// For tests.
    var frames: [NSRect] { layoutSubtreeIfNeeded(); return bars.map(\.bar.frame) }
}

/// One session in its lane.
@MainActor
final class BotBar: NSView {
    private let press: () -> Void
    private var hovering = false { didSet { paint() } }

    init(_ session: BotSession, now: Date, press: @escaping () -> Void) {
        self.press = press
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = UILooks.pt(DesignTokens.Radius.tag)
        layer?.masksToBounds = true
        let glyph = StateGlyphView(size: DesignTokens.StateGlyph.sizes[1], state: BotWords.glyph(session, now: now))
        let name = LineLook.label(UILooks.font(DesignTokens.FontSize.meta, weight: DesignTokens.FontWeight.medium))
        name.stringValue = session.name
        name.textColor = DesignTokens.Color.textPrimary
        name.setContentCompressionResistancePriority(.init(1), for: .horizontal)
        for view in [glyph, name] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
            view.centerYAnchor.constraint(equalTo: centerYAnchor).isActive = true
        }
        let gap = UILooks.pt(DesignTokens.Radius.chip)
        let trail = name.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -gap)
        trail.priority = .defaultHigh
        NSLayoutConstraint.activate([glyph.leadingAnchor.constraint(equalTo: leadingAnchor, constant: gap), name.leadingAnchor.constraint(equalTo: glyph.trailingAnchor, constant: gap), trail])
        toolTip = session.name
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(session.name + ", " + BotWords.state(session, now: now))
        paint()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("BotBar is created in code") }

    private func paint() { layer?.backgroundColor = LineLook.veil(hovering ? DesignTokens.Opacity.veilPress : DesignTokens.Opacity.veil).cgColor }

    override func hitTest(_ point: NSPoint) -> NSView? { frame.contains(point) ? self : nil }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeInKeyWindow], owner: self))
    }
    override func mouseEntered(with event: NSEvent) { hovering = true }
    override func mouseExited(with event: NSEvent) { hovering = false }
    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) { if bounds.contains(convert(event.locationInWindow, from: nil)) { press() } }
    override func accessibilityPerformPress() -> Bool { press(); return true }
}
