import AppKit
import Icons
import UILooks

/// The window of one open menu. It never takes the keyboard from the window under it, as a system
/// menu does not: taking it dimmed the title, hollowed the terminal's cursor and told Claude Code
/// the focus left, at each menu (the owner, 2026-12-15: "o clique está duro"). The keys (arrows,
/// Return, Esc) and the clicks outside come through local monitors (PopupMenuEvents.swift): a click
/// outside closes it, and one on the button that opened it only closes it (it used to reopen).
final class PopupMenuPanel: NSPanel {
    var onClose: (@MainActor () -> Void)?
    let list: PopupMenuList
    weak var opener: NSWindow?
    /// The button it opened under: a click on it closes the menu and does nothing else.
    weak var openerView: NSView?
    /// Opened by a press (PopupMenu.pressed): releasing over a row chooses it, as a system menu does.
    var openedByPress = false
    var monitors: [Any] = []
    /// Cadex going to the back closes the menu, as a system menu does.
    var appAway: NSObjectProtocol?
    var closed = false

    init(entries: [MenuEntry], parent: NSWindow) {
        let size = NSSize(width: MenuLayout.width(entries), height: MenuLayout.totalHeight(entries))
        list = PopupMenuList(entries: entries, style: MenuStyle.current)
        opener = parent
        super.init(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: true)
        isFloatingPanel = true
        acceptsMouseMovedEvents = true
        level = .popUpMenu
        backgroundColor = .clear
        isOpaque = false
        hasShadow = true
        isReleasedWhenClosed = false
        // Over the app in full screen, in its Space, like the settings
        // window (2026-10-20).
        collectionBehavior = [.fullScreenAuxiliary, .moveToActiveSpace, .transient, .ignoresCycle]
        list.frame = NSRect(origin: .zero, size: size)
        list.autoresizingMask = [.width, .height]
        list.onChoose = { [weak self] entry in self?.close(running: entry.action) }
        // The list draws its rows itself, so the glass goes in a box under it (Glass, the
        // translucent window); the box clips to the list's corners.
        let box = NSView(frame: list.frame)
        box.wantsLayer = true
        box.layer?.cornerRadius = MenuLayout.radius
        box.layer?.cornerCurve = .continuous
        box.layer?.masksToBounds = true
        box.addSubview(list)
        Glass.dress(box, MenuStyle.current.background)
        if Glass.opacity != nil { list.layer?.backgroundColor = NSColor.clear.cgColor }
        contentView = box
    }

    override var canBecomeKey: Bool { false }

    /// The pointer's moves, read here: the list's tracking area, in this floating panel, missed
    /// them, and no row lit under the mouse (the palette's same fault, logged 2026-11-18).
    override func sendEvent(_ event: NSEvent) {
        if event.type == .mouseMoved { list.pointerMoved(event) }
        super.sendEvent(event)
    }

    /// Top-left at `point` (screen), or bottom-left when `upward`; flipped
    /// when there is no room that way, and inside the screen sideways.
    func show(at point: NSPoint, upward: Bool) {
        let screen = (opener?.screen ?? NSScreen.main)?.visibleFrame ?? .infinite
        var origin = NSPoint(x: point.x, y: upward ? point.y : point.y - frame.height)
        if upward, origin.y + frame.height > screen.maxY { origin.y = max(point.y - frame.height, screen.minY) }
        if !upward, origin.y < screen.minY { origin.y = min(point.y, screen.maxY - frame.height) }
        origin.x = min(max(origin.x, screen.minX), screen.maxX - frame.width)
        setFrameOrigin(origin)
        orderFront(nil)
        listen()
    }
}

/// The rows, drawn in one view: icon, title, keys, the selection as a
/// rounded fill in the theme's color.
final class PopupMenuList: NSView {
    var onChoose: ((MenuEntry) -> Void)?
    private let entries: [MenuEntry]
    private let style: MenuStyle
    private var selected: Int?

    init(entries: [MenuEntry], style: MenuStyle) {
        self.entries = entries
        self.style = style
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = MenuLayout.radius
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        layer?.borderWidth = 1
        layer?.borderColor = style.border.cgColor
        layer?.backgroundColor = style.background.cgColor
        describeRows(entries)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("PopupMenuList is created in code") }

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self))
    }

    override func mouseMoved(with event: NSEvent) { select(at: event) }
    func pointerMoved(_ event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if bounds.contains(point) { select(at: event) } else { setSelected(nil) }
    }
    override func mouseExited(with event: NSEvent) { setSelected(nil) }
    override func mouseDown(with event: NSEvent) { select(at: event) }

    override func mouseUp(with event: NSEvent) {
        select(at: event)
        chooseSelected()
    }

    override func rightMouseUp(with event: NSEvent) { mouseUp(with: event) }

    /// The pointer at a screen point, read by the panel's monitor (the menu is not the key window,
    /// so its own moves do not come here).
    func pointer(atScreen point: NSPoint, inside: Bool) {
        guard inside, let window else { return setSelected(nil) }
        let local = convert(window.convertPoint(fromScreen: point), from: nil)
        let index = MenuLayout.frames(entries, width: bounds.width).firstIndex { $0.contains(local) }
        setSelected(index.flatMap { entries[$0].isSeparator || entries[$0].isCaption || !entries[$0].isEnabled ? nil : $0 })
    }

    /// The chosen row off and on again, then `done`.
    func blink(then done: @escaping @MainActor () -> Void) {
        let row = selected
        setSelected(nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
            MainActor.assumeIsolated {
                self?.setSelected(row)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { MainActor.assumeIsolated { done() } }
            }
        }
    }

    func move(by step: Int) {
        setSelected(MenuLayout.next(from: selected, by: step, in: entries))
    }

    func chooseSelected() {
        guard let selected else { return }
        onChoose?(entries[selected])
    }

    /// A row pressed by VoiceOver; false on a caption or a disabled one.
    func choose(_ index: Int) -> Bool {
        guard entries[index].isEnabled, let onChoose else { return false }
        setSelected(index)
        onChoose(entries[index])
        return true
    }

    func screenFrame(of index: Int) -> NSRect? {
        window?.convertToScreen(convert(MenuLayout.frames(entries, width: bounds.width)[index], to: nil))
    }

    private func select(at event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        let frames = MenuLayout.frames(entries, width: bounds.width)
        let index = frames.firstIndex { $0.contains(point) }
        setSelected(index.flatMap { entries[$0].isSeparator || entries[$0].isCaption || !entries[$0].isEnabled ? nil : $0 })
    }

    private func setSelected(_ index: Int?) {
        guard index != selected else { return }
        selected = index
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        for (i, frame) in MenuLayout.frames(entries, width: bounds.width).enumerated() {
            let entry = entries[i]
            if entry.isSeparator {
                style.border.setFill()
                NSRect(x: frame.minX + MenuLayout.padding, y: frame.midY, width: frame.width - 2 * MenuLayout.padding, height: 1).fill()
                continue
            }
            if entry.isCaption {
                let caption = NSAttributedString(string: entry.title.uppercased(), attributes: [
                    .font: MenuLayout.captionFont, .foregroundColor: style.secondaryText.withAlphaComponent(0.8), .kern: 0.6,
                ])
                caption.draw(at: NSPoint(x: frame.minX + MenuLayout.inset, y: frame.maxY - caption.size().height - UILooks.pt(2)))
                continue
            }
            if i == selected {
                style.selection.setFill()
                NSBezierPath(roundedRect: frame, xRadius: MenuLayout.rowRadius, yRadius: MenuLayout.rowRadius).fill()
            }
            drawItem(entry, in: frame, selected: i == selected)
        }
    }

    private func drawItem(_ entry: MenuEntry, in frame: NSRect, selected: Bool) {
        let color = entry.isEnabled ? style.text : style.secondaryText.withAlphaComponent(0.5)
        var x = frame.minX + MenuLayout.inset
        let side = UILooks.pt(16)
        let glyph = NSRect(x: x, y: frame.midY - side / 2, width: side, height: side)
        if let image = entry.image {
            let grow = ((entry.imageSide ?? side) - side) / 2
            let glyph = glyph.insetBy(dx: -grow, dy: -grow)
            (image.isTemplate ? image.menuTinted(entry.imageTint ?? style.secondaryText) : image).draw(in: glyph)
            x += UILooks.pt(28)
        } else if let icon = entry.icon {
            let tint = !entry.isEnabled ? color : selected ? style.text : style.secondaryText
            icon.image(size: side).menuTinted(tint).draw(in: glyph)
            x += UILooks.pt(28)
        }
        let title = NSAttributedString(string: entry.title, attributes: [.font: MenuLayout.font, .foregroundColor: color])
        title.draw(at: NSPoint(x: x, y: frame.midY - title.size().height / 2))
        var right = frame.maxX - MenuLayout.inset
        if entry.isChosen {
            let check = MenuLayout.checkSide
            Icon.check.image(size: check).menuTinted(style.text)
                .draw(in: NSRect(x: right - check, y: frame.midY - check / 2, width: check, height: check))
            right -= check + MenuLayout.checkGap
        }
        if entry.opensList {
            let caret = Icon.caretRight.image(size: UILooks.pt(12)).menuTinted(style.secondaryText)
            caret.draw(in: NSRect(x: right - UILooks.pt(12), y: frame.midY - UILooks.pt(6), width: UILooks.pt(12), height: UILooks.pt(12)))
            right -= UILooks.pt(20)
        }
        if let shortcut = entry.shortcut, entry.isEnabled {
            right = drawKey(shortcut, right: right, midY: frame.midY) - UILooks.pt(8)
        }
        if let detail = entry.detail {
            let text = NSAttributedString(string: detail, attributes: [.font: MenuLayout.detailFont, .foregroundColor: style.secondaryText])
            text.draw(at: NSPoint(x: right - text.size().width, y: frame.midY - text.size().height / 2))
        }
    }

    /// The shortcut in one thin key, as the proposal's `kbd`: a line, no fill, dim letters.
    private func drawKey(_ label: String, right: CGFloat, midY: CGFloat) -> CGFloat {
        let width = MenuLayout.keycapsWidth(label)
        let height = UILooks.pt(18)
        let cap = NSRect(x: right - width, y: midY - height / 2, width: width, height: height)
        let path = NSBezierPath(roundedRect: cap.insetBy(dx: 0.5, dy: 0.5), xRadius: UILooks.pt(5), yRadius: UILooks.pt(5))
        style.border.setStroke()
        path.stroke()
        let text = NSAttributedString(string: label, attributes: [.font: MenuLayout.keyFont, .foregroundColor: style.secondaryText])
        let size = text.size()
        text.draw(at: NSPoint(x: cap.midX - size.width / 2, y: cap.midY - size.height / 2))
        return cap.minX
    }
}

extension NSImage {
    /// A template image filled with `color` (Phosphor glyphs are templates,
    /// and drawing one by hand does not tint it).
    func menuTinted(_ color: NSColor) -> NSImage {
        NSImage(size: size, flipped: false) { rect in
            self.draw(in: rect)
            color.set()
            rect.fill(using: .sourceAtop)
            return true
        }
    }
}
