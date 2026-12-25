import AppKit
import UILooks

/// The bot's timeline as the page shows it: the seven days over the stretches of work, which open at
/// the newest and stay where the owner left them.
@MainActor
final class BotStripPage: NSView {
    private(set) lazy var days = BotDaysView { [weak self] in self?.go(toDay: $0) }
    let strip = BotStripView()
    let scroll = BotStripScroll()
    private var listed: [BotStrip.Day] = []
    /// Shown once with a size: from there on the place is the owner's.
    private var placed = false

    init(open: @escaping (BotTarget) -> Void) {
        super.init(frame: .zero)
        strip.open = open
        scroll.documentView = strip
        scroll.drawsBackground = false
        scroll.hasHorizontalScroller = true
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.contentView.postsBoundsChangedNotifications = true
        scroll.translatesAutoresizingMaskIntoConstraints = false
        let line = NSView()
        line.wantsLayer = true
        line.layer?.backgroundColor = DesignTokens.Color.lineDefault.cgColor
        line.translatesAutoresizingMaskIntoConstraints = false
        [days, line, scroll].forEach(addSubview)
        NSLayoutConstraint.activate([
            days.topAnchor.constraint(equalTo: topAnchor), days.leadingAnchor.constraint(equalTo: leadingAnchor), days.trailingAnchor.constraint(equalTo: trailingAnchor),
            line.topAnchor.constraint(equalTo: days.bottomAnchor), line.leadingAnchor.constraint(equalTo: leadingAnchor), line.trailingAnchor.constraint(equalTo: trailingAnchor),
            line.heightAnchor.constraint(equalToConstant: DesignTokens.Stroke.hairline),
            scroll.topAnchor.constraint(equalTo: line.bottomAnchor), scroll.leadingAnchor.constraint(equalTo: leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: trailingAnchor), scroll.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
        NotificationCenter.default.addObserver(self, selector: #selector(moved), name: NSView.boundsDidChangeNotification, object: scroll.contentView)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("BotStripPage is created in code") }

    private var offset: CGFloat { scroll.contentView.bounds.minX }
    private var atEnd: Bool { offset >= strip.frame.width - scroll.contentView.bounds.width - 1 }

    func show(_ new: BotStrip, now: Date) {
        listed = new.days(now)
        days.show(listed)
        guard new != strip.strip else { return light() }
        // Older days leave the file and running bars grow: the stretch in sight keeps its place.
        let end = atEnd, anchor = strip.strip?.blocks.last { $0.x <= offset }.map { (from: $0.from, by: offset - $0.x) }
        strip.strip = new
        fit()
        if placed { if end { go(to: strip.frame.width) } else if let anchor, let block = new.blocks.first(where: { $0.from == anchor.from }) { go(to: block.x + anchor.by) } }
        light()
    }

    override func layout() {
        super.layout()
        let end = !placed || atEnd
        fit()
        guard scroll.contentView.bounds.width > 0, strip.strip?.blocks.isEmpty == false else { return }
        if end { go(to: strip.frame.width) }
        placed = true
        light()
    }

    private func fit() {
        let clip = scroll.contentView.bounds.size
        let size = NSSize(width: max(clip.width, strip.strip?.width ?? 0), height: max(clip.height, strip.tall))
        if strip.frame.size != size { strip.setFrameSize(size) }
    }

    private func go(to x: CGFloat) {
        let clip = scroll.contentView
        clip.scroll(to: NSPoint(x: min(max(0, x), max(0, strip.frame.width - clip.bounds.width)), y: clip.bounds.minY))
        scroll.reflectScrolledClipView(clip)
    }

    func go(toDay index: Int) {
        guard listed.indices.contains(index), let first = listed[index].blocks.first, let block = strip.strip?.blocks[first] else { return }
        go(to: block.x - BotLook.strip.side)
        light()
    }

    @objc private func moved() {
        // The titles follow the place, and the marks between stretches stay in the middle.
        strip.needsDisplay = true
        light()
    }

    private func light() {
        guard let blocks = strip.strip?.blocks else { return }
        let left = offset, right = left + scroll.contentView.bounds.width, some = UILooks.pt(BotLook.days)
        days.light(Set(listed.indices.filter { day in
            listed[day].blocks.contains { blocks[$0].x + min(blocks[$0].width, some * 2) > left && blocks[$0].x < right - some }
        }))
    }
}

/// The wheel moves it sideways, unless there are rows out of sight below.
@MainActor
final class BotStripScroll: NSScrollView {
    override func scrollWheel(with event: NSEvent) {
        let down = event.scrollingDeltaY, tall = (documentView?.frame.height ?? 0) > contentView.bounds.height + 1
        guard !tall, abs(down) > abs(event.scrollingDeltaX) else { return super.scrollWheel(with: event) }
        let by = event.hasPreciseScrollingDeltas ? down : down * UILooks.pt(BotLook.wheel)
        let next = contentView.constrainBoundsRect(contentView.bounds.offsetBy(dx: -by, dy: 0))
        contentView.scroll(to: next.origin)
        reflectScrolledClipView(contentView)
    }
}
