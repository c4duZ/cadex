import AppKit

/// A line pulled to the left until it lets go (docs/spec/sidebar.md): by the mouse, by two fingers or
/// by a mouse's side wheel (the owner, 2026-12-28). Only the numbers: the line moves itself.
struct WorkSwipe: Equatable {
    /// Let go past this, the line leaves; before it, it comes back.
    static let reach: CGFloat = 64
    /// A press that moves less than this is still a click.
    static let slack: CGFloat = 4
    /// A wheel with no gesture of its own (a mouse's) ended when nothing came for this long.
    static let pause: TimeInterval = 0.35
    /// A notch of a wheel that counts in lines, in points.
    static let notch: CGFloat = 16

    private(set) var offset: CGFloat = 0
    var leaves: Bool { offset <= -Self.reach }
    /// 0 at rest, 1 where letting go takes it away.
    var share: CGFloat { min(1, -offset / Self.reach) }

    /// Never to the right of its place.
    mutating func pull(by distance: CGFloat) { offset = min(0, offset + distance) }
    mutating func pull(to distance: CGFloat) { offset = min(0, distance) }
    mutating func rest() { offset = 0 }

    /// How far the fingers or the wheel went, left negative, whichever way the Mac is set to scroll.
    static func travel(_ event: NSEvent) -> (side: CGFloat, up: CGFloat) {
        let unit = event.hasPreciseScrollingDeltas ? 1 : notch
        let side = event.scrollingDeltaX * unit
        return (event.isDirectionInvertedFromDevice ? side : -side, event.scrollingDeltaY * unit)
    }
}

/// Follows one line's wheel events: which way the gesture goes, and what of it is the list's.
@MainActor
final class WorkSwipeWheel {
    enum Answer: Equatable { case list, pulled, ended, nothing }

    private enum Way { case side, up }
    private var way: Way?
    /// The gesture's first event, kept until its way is known: given to the list, the scroll view
    /// takes the rest of the gesture for itself.
    private(set) var first: NSEvent?
    /// After a line left, the same turn of the wheel goes on over the one that took its place.
    private static var spent: TimeInterval = -1

    static func spend(_ event: NSEvent) { spent = event.timestamp }

    func take(_ event: NSEvent) -> Answer {
        let (side, up) = WorkSwipe.travel(event)
        guard event.phase.isEmpty else { return gesture(event, side: side, up: up) }
        // What the fingers left going: the list's, unless they pulled a line.
        guard event.momentumPhase.isEmpty else { return way == .side ? .nothing : .list }
        guard abs(side) > abs(up) else { return .list }
        if Self.spent >= 0, event.timestamp - Self.spent < WorkSwipe.pause {
            Self.spent = event.timestamp
            return .nothing
        }
        return .pulled
    }

    /// The held first event, once: for the list, before the one that showed the way.
    func takeFirst() -> NSEvent? {
        defer { first = nil }
        return first
    }

    private func gesture(_ event: NSEvent, side: CGFloat, up: CGFloat) -> Answer {
        if event.phase.contains(.began) || event.phase.contains(.mayBegin) { (way, first) = (nil, nil) }
        if way == nil, side != 0 || up != 0 { way = abs(side) > abs(up) ? .side : .up }
        let over = event.phase.contains(.ended) || event.phase.contains(.cancelled)
        switch way {
        case .up: return .list
        case .side:
            first = nil
            return over ? .ended : .pulled
        case nil:
            if over { return .list }
            first = first ?? event
            return .nothing
        }
    }
}
