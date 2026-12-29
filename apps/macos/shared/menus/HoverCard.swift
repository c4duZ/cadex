import AppKit
import UILooks

/// A card over a status bar item while the pointer is on it: the usage of
/// every account, the SSH hosts, the ports (the owner liked the usage one,
/// 2026-10-21, and asked the same care for the others). It comes in softly
/// 0.18 s after the pointer arrives (rising 4 pt as it fades in, 0.15 s),
/// stays while the pointer is on the item, on the card or on the strip
/// between them, and goes the moment the pointer is on none of them (0.1 s
/// fade). While open it looks at the pointer 30 times a second; closed, it
/// costs nothing. Its first version waited on "pointer left" notices and
/// chained delays: it popped in and hung about a second on the way out
/// (owner, 2026-10-21). In the menus' colors, never taking the keyboard.
@MainActor
public final class HoverCard: NSObject {
    /// The item, or for one opening the "…" that holds the item (a narrow window).
    private weak var view: NSView?
    private weak var item: NSView?
    private let content: () -> NSView
    private(set) var panel: HoverCardPanel?
    private var pending: DispatchWorkItem?
    private var watch: Timer?

    /// Shows `content()`, rebuilt each time it opens, over `view`.
    /// Under the item instead of over it (an item of the title bar: the account, 2026-11-18).
    private let below: Bool
    /// From the view's left edge instead of centered on it (a pane's name, 2026-12-26).
    private let leading: Bool
    /// At the view's right (a line of the sidebar): over or under it, the card covered the next lines.
    private let beside: Bool
    /// Its content goes to the edge, with no line around it (a picture of a page): the menus' inset and
    /// line made a second frame around the picture's own (the owner, 2026-12-28).
    private let flush: Bool
    private let delay: TimeInterval
    /// Asked before opening: a view that has a card only at times.
    public var canOpen: () -> Bool = { true }

    public init(over view: NSView, below: Bool = false, leading: Bool = false, beside: Bool = false, flush: Bool = false, delay: TimeInterval = 0.18, content: @escaping () -> NSView) {
        self.view = view
        item = view
        self.below = below
        self.leading = leading
        self.beside = beside
        self.flush = flush
        self.delay = delay
        self.content = content
        super.init()
        Self.cards.setObject(self, forKey: view)
        view.addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
        HoverTip.yieldToCard(on: view)
        view.toolTip = nil
    }

    var isOpen: Bool { watch != nil }

    /// The card over a view, and the open one's picture: the captures of every card (CADEX_PERF_CARDS).
    private static let cards = NSMapTable<NSView, HoverCard>.weakToWeakObjects()
    public static func over(_ view: NSView) -> HoverCard? { cards.object(forKey: view) }
    public func picture() -> NSBitmapImageRep? {
        guard isOpen, let content = panel?.contentView, let shot = content.bitmapImageRepForCachingDisplay(in: content.bounds) else { return nil }
        content.cacheDisplay(in: content.bounds, to: shot)
        return shot
    }

    /// Told when the card opens (true) and closes (false): what it shows
    /// may be read only while it is open (the tailnet's machines, plan 23).
    public var onOpenChange: ((Bool) -> Void)?

    /// The card's content changed while it shows (a new reading): the new content in place, no
    /// animation, no new window. Not under a pressed button: the row went away between the press
    /// and the release, and the click with it.
    public func refresh() {
        guard isOpen, let panel else { return }
        guard NSEvent.pressedMouseButtons == 0 else { return stale = true }
        stale = false
        panel.place(content(), at: view, below: below, leading: leading, beside: beside)
    }
    private var stale = false

    /// Now, no wait, still by the pointer's rule.
    public func openNow() {
        pending?.cancel()
        open()
    }

    /// Open until a click elsewhere or Esc: a click on the item (the owner, 2026-12-25), the
    /// keyboard or ⌘K (agents.show-accounts), with the pointer elsewhere.
    public func openPinned() {
        pending?.cancel()
        open()
        guard isOpen, !pinned else { return }
        pinned = true
        pinMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .keyDown]) { [weak self] event in
            guard let self else { return event }
            if event.type == .keyDown {
                guard event.keyCode == 53 else { return event }
                self.close()
                return nil
            }
            if event.window === self.panel || self.holds(event) { return event }
            self.close()
            return event
        }
        away = NotificationCenter.default.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.close() }
        }
    }

    /// The click on the item: pins the card, or closes it when already pinned.
    public func click() { pinned ? close() : openPinned() }

    /// Pinned over another view: the "…" of a narrow bar, whose items are in no window.
    public func openPinned(over other: NSView) {
        close()
        view = other
        openPinned()
        if !isOpen { view = item }
    }

    /// The press is on the item itself: its click decides (`click`), not the outside's rule.
    private func holds(_ event: NSEvent) -> Bool {
        guard let view, event.window === view.window else { return false }
        return view.bounds.contains(view.convert(event.locationInWindow, from: nil))
    }

    private(set) var pinned = false
    private var pinMonitor: Any?
    private var away: NSObjectProtocol?

    public func close() {
        pinned = false
        stale = false
        if let pinMonitor { NSEvent.removeMonitor(pinMonitor) }
        pinMonitor = nil
        if let away { NotificationCenter.default.removeObserver(away) }
        away = nil
        pending?.cancel()
        let wasOpen = isOpen
        watch?.invalidate()
        watch = nil
        panel?.dismiss()
        view = item
        if wasOpen { onOpenChange?(false) }
    }

    // The tracking area calls its owner by the Objective-C names; Swift's
    // own would be mouseEnteredWithEvent:, which nothing calls: the card
    // never opened (the owner's test, 2026-10-21).
    @objc(mouseEntered:) public func mouseEntered(with event: NSEvent) {
        guard !isOpen else { return }
        pending?.cancel()
        let work = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.open() } }
        pending = work
        // Passing over the bar on the way elsewhere does not open it.
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    @objc(mouseExited:) public func mouseExited(with event: NSEvent) {
        // Not open yet: the pointer only passed. Open: the watch decides.
        if !isOpen { pending?.cancel() }
    }

    private func open() {
        guard let view, view.window?.isVisible == true, !PopupMenu.isOpen, !isOpen, canOpen() else { return }
        let panel = self.panel ?? HoverCardPanel(flush: flush)
        self.panel = panel
        panel.place(content(), at: view, below: below, leading: leading, beside: beside)
        panel.present()
        let timer = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self, weak panel] timer in
            // The item went away with its card open (an agent's page closed under the pointer) and took
            // this object along: nobody was left to close the panel, which stayed on the screen (the
            // owner, 2026-12-28).
            guard self == nil else { return MainActor.assumeIsolated { self?.look() } }
            timer.invalidate()
            MainActor.assumeIsolated { panel?.dismiss() }
        }
        RunLoop.main.add(timer, forMode: .common)
        watch = timer
        onOpenChange?(true)
    }

    /// The pointer on the item, the card or the strip between: stay.
    private func look() {
        guard let view, let window = view.window, window.isVisible, let panel else { return close() }
        if stale { refresh() }
        guard !pinned else { return }
        let pointer = NSEvent.mouseLocation
        let item = window.convertToScreen(view.convert(view.bounds, to: nil)).insetBy(dx: -2, dy: -2)
        let card = panel.frame.insetBy(dx: -2, dy: -2)
        if beside {
            let bridge = NSRect(x: item.maxX - 2, y: item.minY, width: max(card.minX - item.maxX, 0) + 4, height: item.height)
            if !(item.contains(pointer) || card.contains(pointer) || bridge.contains(pointer)) { close() }
            return
        }
        let low = below ? card.maxY - 2 : item.maxY - 2
        let bridge = NSRect(x: min(item.minX, card.minX), y: low, width: max(item.maxX, card.maxX) - min(item.minX, card.minX),
                            height: max(below ? item.minY - card.maxY : card.minY - item.maxY, 0) + 4)
        if !(item.contains(pointer) || card.contains(pointer) || bridge.contains(pointer)) { close() }
    }
}

/// The card's window: the app's menu with other content (the same corner, inset, border and glass;
/// the owner, 2026-12-25: "os popups não tão padronizados com o resto do sistema"). No arrow: no
/// menu of the app has one.
@MainActor
final class HoverCardPanel: NSPanel {
    private let box = NSView()
    private let holder = NSView()
    /// From the item to the card: the pointer crosses it with the card open (HoverCard.look).
    private static var gap: CGFloat { UILooks.pt(8) }

    init(flush: Bool = false) {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        level = .popUpMenu
        isReleasedWhenClosed = false
        collectionBehavior = [.fullScreenAuxiliary, .moveToActiveSpace, .transient]
        box.wantsLayer = true
        box.layer?.cornerRadius = MenuLayout.radius
        box.layer?.cornerCurve = .continuous
        box.layer?.masksToBounds = true
        box.layer?.borderWidth = flush ? 0 : 1
        holder.translatesAutoresizingMaskIntoConstraints = false
        box.addSubview(holder)
        let pad = flush ? 0 : MenuLayout.padding
        NSLayoutConstraint.activate([
            holder.topAnchor.constraint(equalTo: box.topAnchor, constant: pad),
            holder.bottomAnchor.constraint(equalTo: box.bottomAnchor, constant: -pad),
            holder.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: pad),
            holder.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: -pad),
        ])
        contentView = box
    }

    override var canBecomeKey: Bool { false }

    /// The content, sized, over `view` and centered on it (under it with `below`), kept on screen.
    func place(_ content: NSView, at view: NSView?, below: Bool, leading: Bool = false, beside: Bool = false) {
        guard let view, let window = view.window else { return }
        let style = MenuStyle.current
        box.layer?.borderColor = style.border.cgColor
        Glass.dress(box, style.background)
        holder.subviews.forEach { $0.removeFromSuperview() }
        content.translatesAutoresizingMaskIntoConstraints = false
        holder.addSubview(content)
        NSLayoutConstraint.activate([
            content.topAnchor.constraint(equalTo: holder.topAnchor), content.bottomAnchor.constraint(equalTo: holder.bottomAnchor),
            content.leadingAnchor.constraint(equalTo: holder.leadingAnchor), content.trailingAnchor.constraint(equalTo: holder.trailingAnchor),
        ])
        box.layoutSubtreeIfNeeded()
        let size = box.fittingSize
        let rect = window.convertToScreen(view.convert(view.bounds, to: nil))
        var origin = NSPoint(x: leading ? rect.minX : rect.midX - size.width / 2, y: below ? rect.minY - Self.gap - size.height : rect.maxY + Self.gap)
        if beside { origin = NSPoint(x: rect.maxX + Self.gap, y: rect.maxY - size.height) }
        if let screen = window.screen?.visibleFrame {
            origin.x = min(max(origin.x, screen.minX + 6), screen.maxX - size.width - 6)
            origin.y = min(max(origin.y, screen.minY + 6), screen.maxY - size.height - 6)
        }
        target = NSRect(origin: origin, size: size)
        if isVisible {
            setFrame(target, display: true)
            // A row came or went: the shadow follows the new shape.
            invalidateShadow()
        }
    }

    private var target = NSRect.zero

    /// In softly: from 4 pt lower and clear to its place, 0.15 s.
    func present() {
        alphaValue = 0
        setFrame(target.offsetBy(dx: 0, dy: -4), display: false)
        orderFront(nil)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.15
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            animator().alphaValue = 1
            animator().setFrame(target, display: true)
        }
    }

    /// Out in 0.1 s.
    func dismiss() {
        guard isVisible else { return }
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.1
            animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                // Opened again meanwhile: stay.
                guard let self, self.alphaValue == 0 else { return }
                self.orderOut(nil)
            }
        })
    }
}
