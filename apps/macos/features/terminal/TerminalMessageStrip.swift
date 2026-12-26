import AppKit
import CCadex
import Menus
import Strings
import UILooks

/// The owner's message that the part of the conversation on the screen answers.
struct OwnerMessage: Equatable {
    /// Its first row in the history, how many rows it takes and how many messages came after it.
    var row: Int, rows: Int, later: Int
    var text: String

    var title: String { "❯ " + (text.split(separator: "\n", omittingEmptySubsequences: true).first.map(String.init) ?? "") }

    /// "+10 lines · 3rd last".
    var place: String {
        let from: String = switch later {
        case 0: T("last", "última")
        case 1: T("2nd last", "penúltima")
        case 2: T("3rd last", "antepenúltima")
        default: T("\(later) after it", "\(later) depois dela")
        }
        guard rows > 1 else { return from }
        let more = rows - 1
        return (more == 1 ? T("+1 line", "+1 linha") : T("+\(more) lines", "+\(more) linhas")) + " · " + from
    }
}

/// Held at the top of a Claude pane while its history scrolls: the owner's message that the rows
/// under it answer, once it left the screen (the owner, 2026-12-26: "travar em cima"). It takes the
/// pane's top padding and one row, which is not drawn under it. The click goes to the message. The
/// same look as the messages in the conversation, the last one too (the owner's choice).
final class TerminalMessageStrip: NSView {
    private let title = LineLook.label(.systemFont(ofSize: 13))
    private let place = LineLook.label(UILooks.font(DesignTokens.FontSize.caption))
    private let act: () -> Void
    private(set) var message: OwnerMessage?
    private var hovering = false { didSet { restyle() } }
    /// Room left over the strip, of the terminal's top padding.
    static let top: CGFloat = 2

    init(act: @escaping () -> Void) {
        self.act = act
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = DesignTokens.Radius.row
        addSubview(title)
        addSubview(place)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("TerminalMessageStrip is created in code") }

    func show(_ new: OwnerMessage, font: NSFont) {
        if title.font != font { title.font = font; needsLayout = true }
        restyle()
        guard new != message else { return }
        message = new
        title.stringValue = new.title
        place.stringValue = new.place
        setAccessibilityLabel(new.title + ", " + new.place)
        // What the one line cuts, on hover.
        HoverTip.attach(new.text.count > 600 ? new.text.prefix(600) + "…" : new.text, to: self)
        needsLayout = true
    }

    private func restyle() {
        let colors = TerminalAppearance.current
        let strong = NSColor(terminal: colors.map { ClaudeDress.Palette($0).strong } ?? 0xFFFFFF)
        title.textColor = strong
        place.textColor = strong.withAlphaComponent(0.8)
        let veil = hovering ? DesignTokens.Opacity.veil + DesignTokens.Opacity.veilHover : CGFloat(GlassText.message)
        layer?.backgroundColor = NSColor(terminal: colors?.foreground ?? 0xFFFFFF).withAlphaComponent(veil).cgColor
    }

    override func layout() {
        super.layout()
        let size = place.fittingSize, gap = UILooks.pt(DesignTokens.Tab.gap)
        // A narrow pane keeps the words, not where the message is.
        place.isHidden = size.width > bounds.width / 3
        let end = place.isHidden ? bounds.width : bounds.width - size.width - gap
        place.frame = NSRect(x: end, y: ((bounds.height - size.height) / 2).rounded(), width: size.width, height: size.height)
        let height = title.fittingSize.height
        // The label's own inset out, so "❯" stands on the terminal's first column.
        title.frame = NSRect(x: -UILooks.labelInset, y: ((bounds.height - height) / 2).rounded(), width: max(end - gap, 0), height: height)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        // Only its own: the tip has one too.
        trackingAreas.filter { $0.owner === self }.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
    }

    override func mouseEntered(with event: NSEvent) { hovering = true }
    override func mouseExited(with event: NSEvent) { hovering = false }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .pointingHand) }
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { !isHidden && frame.contains(point) ? self : nil }
    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) {
        if bounds.contains(convert(event.locationInWindow, from: nil)) { act() }
    }
    override func accessibilityPerformPress() -> Bool { act(); return true }
}

extension NSColor {
    /// 0xRRGGBB, as the terminal's colors come.
    fileprivate convenience init(terminal rgb: UInt32) {
        self.init(srgbRed: CGFloat(rgb >> 16 & 255) / 255, green: CGFloat(rgb >> 8 & 255) / 255, blue: CGFloat(rgb & 255) / 255, alpha: 1)
    }
}

extension ClaudeDress.Plan {
    /// Nothing drawn on the pane's first row: the strip is over it.
    mutating func clearFirstRow(cols: Int) {
        for r in shift.indices where r + shift[r].dy == 0 {
            for i in (r * cols)..<((r + 1) * cols) {
                hidden[i] = true
                cells[i].flags &= ~UInt16(CADEX_CELL_SELECTED | CADEX_CELL_MATCH | CADEX_CELL_MATCH_CURRENT)
            }
        }
        for i in shapes.indices where shapes[i].top <= 0 { shapes[i].top = 1 }
        shapes.removeAll { $0.bottom < $0.top }
    }
}

extension TerminalSession {
    /// The owner's message that the history's row `top` answers (cadex_terminal_message_above).
    func ownerMessage(above top: Int) -> OwnerMessage? {
        guard let handle, top > 0 else { return nil }
        let grounds = Array(Background.user)
        var found = cadex_terminal_message()
        var bytes: UnsafeMutablePointer<UInt8>?
        var length = 0
        guard cadex_terminal_message_above(handle, UInt32(clamping: top), grounds, grounds.count, &found, &bytes, &length) == CADEX_OK,
              found.rows > 0 else { return nil }
        defer { cadex_free(bytes) }
        let text = bytes.map { String(decoding: UnsafeBufferPointer(start: $0, count: length), as: UTF8.self) } ?? ""
        return OwnerMessage(row: Int(found.row), rows: Int(found.rows), later: Int(found.later), text: text)
    }
}

extension TerminalView {
    /// Asked by the renderer as it draws a Claude pane: the history row on the pane's first line while
    /// it scrolls, nil at the bottom, where nothing is held (the owner, 2026-12-26). Whether the strip
    /// takes that line.
    func holdMessage(over top: Int?) -> Bool {
        heldMessage = top.flatMap { top in session?.ownerMessage(above: top).map { (top: top, message: $0) } }
        return heldMessage != nil
    }

    /// The strip for the message the last frame held, or none.
    func placeMessageStrip() {
        guard let held = heldMessage, let renderer else {
            messageStrip?.removeFromSuperview()
            messageStrip = nil
            return
        }
        let strip = messageStrip as? TerminalMessageStrip ?? TerminalMessageStrip { [weak self] in self?.goToHeldMessage() }
        if strip.superview !== self { addSubview(strip, positioned: .above, relativeTo: canvas) }
        messageStrip = strip
        let scale = renderer.metrics.scale, pad = Self.innerPadding
        let bottom = pad + CGFloat(renderer.metrics.height) / scale
        let font = NSFont(descriptor: (renderer.font.font(bold: false, italic: false) as NSFont).fontDescriptor,
                          size: CTFontGetSize(renderer.font.font(bold: false, italic: false)) / scale)
        strip.frame = NSRect(x: pad, y: bounds.height - bottom, width: bounds.width - pad * 2, height: bottom - TerminalMessageStrip.top)
        strip.show(held.message, font: font ?? .monospacedSystemFont(ofSize: TerminalFont.defaultPointSize, weight: .regular))
    }

    /// The strip's click: terminal.scroll-message on this terminal (ADR 0005), focused first.
    private func goToHeldMessage() {
        window?.makeFirstResponder(self)
        if runCommand?("terminal.scroll-message") != true { terminalScrollToMessage(nil) }
    }

    /// The held message's first row to the pane's first line.
    @objc public func terminalScrollToMessage(_ sender: Any?) {
        guard let held = heldMessage else { return }
        scrollHistory(by: held.message.row - held.top)
    }
}
