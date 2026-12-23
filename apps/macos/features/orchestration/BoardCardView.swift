import AppKit
import Menus
import StateGlyph
import Strings
import UILooks

/// An agent on the board (components.board.agentCard; the owner chose option B, 2026-12-23): the
/// project's avatar with the state's knot, the name and the age, one line of what it does or asks, and
/// on the foot the answer or its numbers. Always 92 pt. It is updated in place, and placed by hand:
/// what fits decides the buttons, and it is measured where it is drawn.
@MainActor
final class BoardCardView: NSView {
    typealias C = BoardLook.C
    private(set) var card: BoardCard
    /// How many times it wrote its texts: an equal update writes none.
    private(set) var changes = 0
    var onOpen: (() -> Void)?
    /// The request the button was made for, never the one the card has by then.
    var onAnswer: ((BoardAsk, BoardReply) -> Void)?
    var onRead: (() -> Void)?
    var rightMenu: (() -> [MenuEntry])?

    private let face = BoardFace()
    private let name = LineLook.label(UILooks.font(C.Name.fontSize))
    private let age = LineLook.label(UILooks.monospacedDigits(C.Name.age))
    let says = LineLook.label(UILooks.font(C.Says.fontSize))
    private let numbers = BoardNumbers()
    /// "Answer in the terminal", "Answer sent".
    private let note = LineLook.label(UILooks.font(C.Foot.fontSize))
    private(set) var buttons: [NSButton] = []
    private var made: Made?
    /// Answered from here, the agent has not moved on yet: the request as it was.
    private(set) var sent: BoardAsk?
    /// The agent's report of that same request, still there for a moment after its hook was answered.
    private var echo: String?
    private var hovering = false { didSet { if hovering != oldValue { paintGround() } } }
    private var pressed = false

    /// What the foot's buttons are, and for which request: the same again keeps them.
    private struct Made: Equatable { let ask: BoardAsk; let kind: Kind }
    enum Kind: Equatable { case none, allow, options, read, choose }

    init(_ card: BoardCard) {
        self.card = card
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = UILooks.pt(BD.Card.radius)
        layer?.borderWidth = DesignTokens.Stroke.hairline
        [face, name, age, says, numbers, note].forEach(addSubview)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
        write()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("BoardCardView is created in code") }

    func update(_ card: BoardCard) {
        guard card != self.card else { return }
        self.card = card
        // The agent moved on, or asks something else: what was sent is done with.
        if sent?.kind == .permission, let ask = card.ask, ask.kind == .permission, card.state == .needs, !ask.canAnswer, echo == nil || echo == ask.message {
            echo = ask.message
        } else if card.state != .needs || card.ask != nil { sent = nil }
        write()
    }

    /// The answer went: until the agent reports something else there is nothing to press.
    func markSent(_ ask: BoardAsk) {
        (sent, echo) = (ask, nil)
        write()
    }

    private func write() {
        changes += 1
        name.stringValue = LineLook.oneLine(card.name)
        age.stringValue = card.age
        face.show(card)
        numbers.show(card)
        note.stringValue = sent != nil ? T("Answer sent", "Resposta enviada") : T("Answer in the terminal", "Responda no terminal")
        let place = [card.project, card.agent, card.group ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
        toolTip = [card.name, BoardWords.whole(card), place].joined(separator: "\n")
        setAccessibilityElement(true)
        setAccessibilityLabel(([LineLook.oneLine(card.name), card.project, card.state.words, card.unseen ? T("not seen yet", "ainda não visto") : "", BoardWords.whole(card), card.age, card.group ?? ""]
            + BoardNumbers.spoken(card)).filter { !$0.isEmpty }.joined(separator: ", "))
        paint()
        needsLayout = true
    }

    // MARK: Colors

    func paint() {
        paintGround()
        name.font = UILooks.font(C.Name.fontSize, weight: card.unseen ? C.Name.unseenWeight : C.Name.weight)
        name.textColor = C.Name.color
        age.textColor = LineLook.soft
        note.textColor = LineLook.soft
        face.paint()
        numbers.paint()
        says.attributedStringValue = Self.words(card)
    }

    private func paintGround() {
        layer?.backgroundColor = BoardLook.card.cgColor
        layer?.borderColor = (hovering ? C.hoverBorder : C.border).cgColor
    }

    /// The line: the command in the code's font, a question in the text's color, a state quiet.
    private static func words(_ card: BoardCard) -> NSAttributedString {
        let line = BoardWords.line(card), asks = card.state == .needs && card.ask != nil && line.own
        let font = UILooks.font(C.Says.fontSize), one = NSMutableParagraphStyle()
        one.lineBreakMode = .byTruncatingTail
        let text = NSMutableAttributedString()
        if !line.lead.isEmpty { text.append(NSAttributedString(string: line.lead + " ", attributes: [.font: font, .foregroundColor: C.Says.color])) }
        let code = asks && card.ask?.kind == .permission
        text.append(NSAttributedString(string: line.body, attributes: [
            .font: code ? UILooks.monospaced(C.Says.code) : font,
            .foregroundColor: asks ? C.Says.asks : line.own ? C.Says.color : LineLook.soft,
        ]))
        text.addAttribute(.paragraphStyle, value: one, range: NSRange(location: 0, length: text.length))
        return text
    }

    // MARK: Places

    override var isFlipped: Bool { true }

    /// Whether the whole request is on the line, letter by letter: measured with its font in the
    /// width it has now.
    var showsAll: Bool {
        guard let ask = card.ask, BoardWords.isPlain(ask.body), BoardWords.isPlain(ask.lead), says.frame.width > 0 else { return false }
        return LineLook.width(says) <= says.frame.width
            && says.cell?.expansionFrame(withFrame: says.bounds, in: says).isEmpty == true
    }

    private func kind(width: CGFloat) -> Kind {
        guard card.state == .needs, sent == nil, let ask = card.ask else { return .none }
        if ask.kind == .permission { return !ask.canAnswer ? .none : showsAll ? .allow : .read }
        guard ask.options.count > 1 else { return .none }
        let gap = UILooks.pt(C.Foot.buttonGap), needed = ask.options.reduce(-gap) { $0 + DesignButton.compactWidth($1) + gap }
        return showsAll && ask.options.allSatisfy(BoardWords.isPlain) && needed <= width ? .options : .choose
    }

    override func layout() {
        super.layout()
        let inset = UILooks.labelInset, side = UILooks.pt(C.side), width = bounds.width - side * 2
        guard width > 0 else { return }
        let top = UILooks.rowHeight(C.top), textX = side + BoardFace.side + UILooks.pt(C.Avatar.gap)
        face.frame = NSRect(x: side, y: top + UILooks.rowHeight(C.Avatar.top), width: BoardFace.side + BoardFace.overhang, height: BoardFace.side + BoardFace.overhang)
        func line(_ label: NSTextField, x: CGFloat, y: CGFloat, width: CGFloat, room: CGFloat) {
            let height = min(ceil(label.font.map { $0.ascender - $0.descender + $0.leading } ?? room), room)
            label.frame = NSRect(x: x - inset, y: y + ((room - height) / 2).rounded(), width: max(width, 0) + inset * 2, height: height)
        }
        let right = side + width, ageWidth = LineLook.width(age) - inset * 2
        line(age, x: right - ageWidth, y: top, width: ageWidth, room: BoardLook.nameRoom)
        line(name, x: textX, y: top, width: right - ageWidth - UILooks.pt(C.Name.gap) - textX, room: BoardLook.nameRoom)
        line(says, x: textX, y: top + BoardLook.nameRoom, width: right - textX, room: BoardLook.saysRoom)
        let foot = NSRect(x: side, y: bounds.height - UILooks.rowHeight(C.bottom) - BoardLook.footRoom, width: width, height: BoardLook.footRoom)
        numbers.frame = foot
        line(note, x: side, y: foot.minY, width: width, room: foot.height)
        arrange(kind(width: width), in: foot)
    }

    /// The buttons for this request, made once for it: a button whose request changed is taken out,
    /// so it can never answer the one that came in its place.
    private func arrange(_ kind: Kind, in foot: NSRect) {
        let asks = card.state == .needs
        numbers.isHidden = asks
        note.isHidden = !asks || kind != .none
        let next = card.ask.map { Made(ask: $0, kind: kind) }
        if next != made {
            made = next
            buttons.forEach { $0.removeFromSuperview() }
            buttons = card.ask.map { make(kind, for: $0) } ?? []
            for button in buttons {
                button.translatesAutoresizingMaskIntoConstraints = true
                addSubview(button)
            }
            setAccessibilityRole(buttons.isEmpty ? .button : .group)
            setAccessibilityChildren(buttons)
        }
        var x = foot.minX
        for button in buttons {
            let size = button.fittingSize
            button.frame = NSRect(x: x, y: foot.minY + (foot.height - size.height) / 2, width: min(size.width, foot.maxX - x), height: size.height)
            x += size.width + UILooks.pt(C.Foot.buttonGap)
        }
    }

    private func make(_ kind: Kind, for ask: BoardAsk) -> [NSButton] {
        func answer(_ title: String, _ style: DesignButton.Style, _ reply: BoardReply) -> NSButton {
            BoardAnswer.button(title, style) { [weak self] in self?.answer(ask, reply) }
        }
        let read = { (title: String) in BoardAnswer.button(title, .secondary) { [weak self] in self?.onRead?() } }
        let deny = { answer(T("Deny", "Negar"), .secondary, .deny) }
        return switch kind {
        case .none: []
        case .allow: [answer(T("Allow", "Permitir"), .primary, .allow), deny()]
        case .read: [read(T("Read all", "Ler tudo")), deny()]
        case .options: ask.options.enumerated().map { answer($0.element, .secondary, .option($0.offset)) }
        case .choose: [read(T("See the \(ask.options.count) options", "Ver as \(ask.options.count) opções"))]
        }
    }

    private func answer(_ ask: BoardAsk, _ reply: BoardReply) {
        // Measured again at the click: Allow never goes with a part of the command out of sight.
        guard card.ask == ask, reply != .allow || showsAll else { return needsLayout = true }
        onAnswer?(ask, reply)
    }

    // MARK: Mouse

    override var mouseDownCanMoveWindow: Bool { false }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .pointingHand) }
    /// The buttons take their clicks; all the rest is the card.
    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let hit = super.hitTest(point) else { return nil }
        return hit is NSButton ? hit : self
    }
    override func mouseEntered(with event: NSEvent) { hovering = true }
    override func mouseExited(with event: NSEvent) { hovering = false }
    /// A card that moved away from the pointer gets no exit event.
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if hovering, let window, window.isKeyWindow, !bounds.contains(convert(window.mouseLocationOutsideOfEventStream, from: nil)) { hovering = false }
    }
    override func mouseDown(with event: NSEvent) { pressed = true }
    /// Only a press that began here: a card that came under the pointer meanwhile opens nothing.
    override func mouseUp(with event: NSEvent) {
        defer { pressed = false }
        if pressed, bounds.contains(convert(event.locationInWindow, from: nil)) { onOpen?() }
    }
    override func rightMouseDown(with event: NSEvent) {
        guard let entries = rightMenu?(), !entries.isEmpty else { return super.rightMouseDown(with: event) }
        PopupMenu.show(entries, at: convert(event.locationInWindow, from: nil), in: self)
    }
    override func accessibilityPerformPress() -> Bool { onOpen?(); return onOpen != nil }
}

/// The button of an answer. The second click of a double click is not a click of its own: the first
/// one answered, the next card came up under the pointer, and it would take the answer.
@MainActor
enum BoardAnswer {
    static func button(_ title: String, _ style: DesignButton.Style, fill: Bool = false, _ action: @escaping @MainActor () -> Void) -> NSButton {
        let button = DesignButton.make(LineLook.oneLine(title), style, fill: fill, compact: true, action: action)
        (button as? DesignButtonView)?.once = true
        return button
    }
}
