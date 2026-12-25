import AppKit
import UILooks

/// The name of an icon button, shown under it 0.2 s after the pointer
/// arrives, in the menus' colors. The system tooltip took about a second
/// and looked apart from the app (owner, 2026-10-20). One tip at a time;
/// it goes when the pointer leaves, on a click, a key or a scroll.
@MainActor
public enum HoverTip {
    static let delay: TimeInterval = 0.2

    /// Shows `text` over `view` on hover; nil removes it. Replaces the
    /// view's system tooltip, so the two never show together.
    public static func attach(_ text: String?, to view: NSView) {
        view.toolTip = nil
        view.setAccessibilityHelp(text)
        if let old = objc_getAssociatedObject(view, &trackerKey) as? HoverTipTracker {
            view.removeTrackingArea(old.area)
        }
        // A view with a hover card shows the card only: the tip over it made two popovers (the
        // memory item of the status bar, the owner 2026-11-20). The words stay as its help.
        let carded = objc_getAssociatedObject(view, &cardedKey) != nil
        let tracker = carded ? nil : text.flatMap { $0.isEmpty ? nil : HoverTipTracker(text: $0, view: view) }
        // The view keeps its tracker alive, and frees it with itself.
        objc_setAssociatedObject(view, &trackerKey, tracker, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        if let tracker { view.addTrackingArea(tracker.area) }
    }

    /// The view has a HoverCard: its tip from now on is only its accessibility help.
    public static func yieldToCard(on view: NSView) {
        objc_setAssociatedObject(view, &cardedKey, true, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        attach(view.accessibilityHelp(), to: view)
    }

    nonisolated(unsafe) private static var trackerKey: UInt8 = 0
    nonisolated(unsafe) private static var cardedKey: UInt8 = 0
    private static var pending: DispatchWorkItem?
    private static var panel: HoverTipPanel?
    private static var monitor: Any?

    /// For a view that draws several targets itself (the tab strip): the
    /// tip of the part under the pointer, `rect` in the view's coordinates;
    /// nil when the pointer is over none. Called on every move: the same
    /// part again changes nothing.
    public static func hover(_ text: String?, over rect: NSRect, in view: NSView) {
        guard let text, !text.isEmpty else { return hide() }
        if let target, target.text == text, target.rect == rect, target.view === view { return }
        schedule(text, over: rect, in: view)
    }

    /// What the pointer is over now, shown or about to be.
    private static var target: (text: String, rect: NSRect, view: NSView?)?

    static func pointerEntered(_ tracker: HoverTipTracker) {
        guard let view = tracker.view else { return }
        schedule(tracker.text, over: view.bounds, in: view)
    }

    static func pointerExited() {
        hide()
    }

    private static func schedule(_ text: String, over rect: NSRect, in view: NSView) {
        hide()
        target = (text, rect, view)
        let work = DispatchWorkItem { [weak view] in
            MainActor.assumeIsolated { if let view { show(text, over: rect, in: view) } }
        }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private static func show(_ text: String, over rect: NSRect, in view: NSView) {
        guard let window = view.window, window.isVisible, !PopupMenu.isOpen else { return }
        let panel = self.panel ?? HoverTipPanel()
        self.panel = panel
        panel.show(text, under: window.convertToScreen(view.convert(rect, to: nil)), in: window)
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .keyDown, .scrollWheel]) { event in
            MainActor.assumeIsolated { hide() }
            return event
        }
    }

    public static func hide() {
        target = nil
        pending?.cancel()
        pending = nil
        panel?.orderOut(nil)
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }

    /// Where the tip goes: centered under the view, above it when there is
    /// no room below, inside the screen sideways (screen coordinates).
    static func origin(for size: NSSize, under anchor: NSRect, screen: NSRect) -> NSPoint {
        var x = anchor.midX - size.width / 2
        var y = anchor.minY - 6 - size.height
        if y < screen.minY { y = anchor.maxY + 6 }
        x = min(max(x, screen.minX + 4), screen.maxX - size.width - 4)
        return NSPoint(x: x, y: y)
    }
}

/// Watches the pointer over one view (a tracking area needs an owner that
/// answers mouseEntered and mouseExited).
@MainActor
final class HoverTipTracker: NSResponder {
    let text: String
    weak var view: NSView?
    private(set) var area: NSTrackingArea!

    init(text: String, view: NSView) {
        self.text = text
        self.view = view
        super.init()
        area = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("HoverTipTracker is created in code") }

    override func mouseEntered(with event: NSEvent) { HoverTip.pointerEntered(self) }
    override func mouseExited(with event: NSEvent) { HoverTip.pointerExited() }
}

/// The tip's window: a small rounded label that never takes the mouse or
/// the keyboard.
final class HoverTipPanel: NSPanel {
    /// Wider texts wrap: a commit's whole subject and details in the
    /// sidebar's history (2026-10-21).
    static let maxWidth: CGFloat = 360
    private let label = NSTextField(wrappingLabelWithString: "")

    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        isFloatingPanel = true
        level = .popUpMenu
        backgroundColor = .clear
        isOpaque = false
        hasShadow = true
        ignoresMouseEvents = true
        isReleasedWhenClosed = false
        collectionBehavior = [.fullScreenAuxiliary, .moveToActiveSpace, .transient, .ignoresCycle]
        let box = NSView()
        box.wantsLayer = true
        box.layer?.cornerRadius = 6
        box.layer?.cornerCurve = .continuous
        box.layer?.borderWidth = 1
        box.layer?.masksToBounds = true
        label.font = UILooks.font(11)
        label.preferredMaxLayoutWidth = Self.maxWidth
        label.translatesAutoresizingMaskIntoConstraints = false
        box.addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: 8),
            label.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: -8),
            label.centerYAnchor.constraint(equalTo: box.centerYAnchor),
        ])
        contentView = box
    }

    override var canBecomeKey: Bool { false }

    /// `anchor` in screen coordinates.
    func show(_ text: String, under anchor: NSRect, in window: NSWindow) {
        let style = MenuStyle.current
        label.stringValue = text
        label.textColor = style.text
        if let box = contentView { Glass.dress(box, style.background) }
        contentView?.layer?.borderColor = style.border.cgColor
        // One line as before (22 high); more lines grow down, 4 points of
        // room above and below.
        let oneLine = ceil(label.cell?.cellSize(forBounds: NSRect(x: 0, y: 0, width: CGFloat.greatestFiniteMagnitude, height: 100)).width ?? 0)
        let fitted = label.cell?.cellSize(forBounds: NSRect(x: 0, y: 0, width: min(oneLine, Self.maxWidth), height: .greatestFiniteMagnitude)) ?? .zero
        let size = NSSize(width: min(oneLine, Self.maxWidth) + 16, height: max(22, ceil(fitted.height) + 8))
        let screen = (window.screen ?? NSScreen.main)?.visibleFrame ?? .infinite
        setFrame(NSRect(origin: HoverTip.origin(for: size, under: anchor, screen: screen), size: size), display: true)
        orderFront(nil)
    }
}
