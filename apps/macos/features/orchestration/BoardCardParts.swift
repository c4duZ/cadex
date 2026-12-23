import AppKit
import Icons
import StateGlyph
import Strings
import UILooks

/// The project's avatar with the state's knot on its corner (components.board.agentCard.avatar and
/// knot): the only place of a card with the state's color.
@MainActor
final class BoardFace: NSView {
    typealias C = BoardLook.C
    private let avatar = ProjectAvatarView(radius: C.Avatar.radius, fontSize: C.Avatar.fontSize, weight: C.Avatar.weight)
    /// The card's color around the knot, so it reads over any picture.
    private let ring = NSView()
    private let knot = StateGlyphView(size: C.Knot.size)

    override init(frame: NSRect) {
        super.init(frame: frame)
        ring.wantsLayer = true
        [avatar, ring, knot].forEach(addSubview)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("BoardFace is created in code") }

    override var isFlipped: Bool { true }

    /// The avatar's square and the knot past its corner.
    static var side: CGFloat { UILooks.pt(C.Avatar.size) }
    static var overhang: CGFloat { UILooks.pt(C.Knot.x + C.Knot.size / 2 + C.Knot.ring - C.Avatar.size) + UILooks.pt(StateGlyphLook.margin(size: C.Knot.size)) }

    func show(_ card: BoardCard) {
        avatar.show(card.face)
        knot.state = card.state
        paint()
    }

    func paint() {
        avatar.paint()
        ring.layer?.backgroundColor = BoardLook.solidCard.cgColor
        knot.needsLayout = true
    }

    override func layout() {
        super.layout()
        avatar.frame = NSRect(x: 0, y: 0, width: Self.side, height: Self.side)
        let middle = NSPoint(x: UILooks.pt(C.Knot.x), y: UILooks.pt(C.Knot.y))
        func around(_ size: CGFloat) -> NSRect { NSRect(x: middle.x - size / 2, y: middle.y - size / 2, width: size, height: size) }
        let ringed = UILooks.pt(C.Knot.size + C.Knot.ring * 2)
        ring.frame = around(ringed)
        ring.layer?.cornerRadius = ringed / 2
        knot.frame = around(knot.intrinsicContentSize.width)
    }
}

/// What the agent spent and did, on the card's foot: how full the context is, the files of this turn
/// and the lines. What it does not say is not there; what does not fit goes whole, never cut.
@MainActor
final class BoardNumbers: NSView {
    typealias C = BoardLook.C
    private let track = NSView()
    private let level = NSView()
    private let percent = LineLook.label(UILooks.monospacedDigits(C.Foot.fontSize, weight: DesignTokens.FontWeight.medium))
    private let icon = NSImageView(image: Icon.file.fittedImage(size: UILooks.pt(C.Foot.icon)))
    private let files = LineLook.label(UILooks.monospacedDigits(C.Foot.fontSize))
    private let added = LineLook.label(UILooks.monospacedDigits(C.Foot.fontSize))
    private let removed = LineLook.label(UILooks.monospacedDigits(C.Foot.fontSize))
    /// The model, when there is no number; without it, that there is none.
    private let plain = LineLook.label(UILooks.font(C.Foot.fontSize))
    private var card: BoardCard?

    override init(frame: NSRect) {
        super.init(frame: frame)
        for view in [track, level] {
            view.wantsLayer = true
            view.layer?.cornerRadius = UILooks.pt(C.Meter.radius)
        }
        track.addSubview(level)
        [track, percent, icon, files, added, removed, plain].forEach(addSubview)
        track.toolTip = T("How full the context is", "Quanto do contexto está usado")
        percent.toolTip = track.toolTip
        icon.toolTip = T("Files edited this turn", "Arquivos editados nesta rodada")
        files.toolTip = icon.toolTip
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("BoardNumbers is created in code") }

    override var isFlipped: Bool { true }

    static func lines(_ card: BoardCard) -> Bool { (card.added ?? 0) + (card.removed ?? 0) > 0 }
    static func any(_ card: BoardCard) -> Bool { card.context != nil || card.files > 0 || lines(card) }

    /// The numbers in words, for VoiceOver.
    static func spoken(_ card: BoardCard) -> [String] {
        [card.context.map { T("context \($0)% full", "contexto \($0)% usado") },
         card.files > 0 ? (card.files == 1 ? T("1 file this turn", "1 arquivo nesta rodada") : T("\(card.files) files this turn", "\(card.files) arquivos nesta rodada")) : nil,
         lines(card) ? T("\(card.added ?? 0) lines added, \(card.removed ?? 0) removed", "\(card.added ?? 0) linhas a mais, \(card.removed ?? 0) a menos") : nil].compactMap { $0 }
    }

    func show(_ card: BoardCard) {
        self.card = card
        percent.stringValue = card.context.map { "\($0)%" } ?? ""
        files.stringValue = "\(card.files)"
        added.stringValue = "+\(card.added ?? 0)"
        removed.stringValue = "−\(card.removed ?? 0)"
        plain.stringValue = card.plain.isEmpty ? T("No numbers from this agent", "Este agente não dá números") : card.plain
        paint()
        needsLayout = true
    }

    func paint() {
        let full = (card?.context ?? 0) >= Int(C.Meter.full)
        track.layer?.backgroundColor = LineLook.veil(DesignTokens.WorkSidebar.Veil.press).cgColor
        level.layer?.backgroundColor = (full ? DesignTokens.Color.textPrimary : LineLook.soft).cgColor
        percent.textColor = full ? DesignTokens.Color.textPrimary : LineLook.soft
        for label in [files, plain] { label.textColor = LineLook.soft }
        icon.contentTintColor = LineLook.soft
        added.textColor = BoardLook.added
        removed.textColor = BoardLook.removed
    }

    override func layout() {
        super.layout()
        guard let card, bounds.width > 0 else { return }
        let gap = UILooks.pt(C.Foot.gap), inner = UILooks.pt(C.Foot.inner), inset = UILooks.labelInset
        let meterWidth = UILooks.pt(C.Meter.width), iconSide = UILooks.pt(C.Foot.icon)
        let word = { (label: NSTextField) in LineLook.width(label) - inset * 2 }
        let hasLines = Self.lines(card), linesWidth = hasLines ? word(added) + inner + word(removed) : 0
        let meter = card.context == nil ? 0 : meterWidth + inner + word(percent)
        let fileWidth = card.files == 0 ? 0 : iconSide + inner + word(files)
        func total(_ parts: [CGFloat]) -> CGFloat { parts.reduce(0, +) + gap * CGFloat(max(parts.filter { $0 > 0 }.count - 1, 0)) }
        let showsLines = hasLines && total([meter, linesWidth]) <= bounds.width
        let showsFiles = card.files > 0 && total([meter, fileWidth, showsLines ? linesWidth : 0]) <= bounds.width
        track.isHidden = card.context == nil
        percent.isHidden = track.isHidden
        for view in [icon, files] as [NSView] { view.isHidden = !showsFiles }
        for view in [added, removed] { view.isHidden = !showsLines }
        plain.isHidden = Self.any(card)
        func put(_ label: NSTextField, _ x: CGFloat) {
            let height = label.intrinsicContentSize.height
            label.frame = NSRect(x: x - inset, y: ((bounds.height - height) / 2).rounded(), width: word(label) + inset * 2, height: height)
        }
        var x: CGFloat = 0
        if !track.isHidden {
            let height = UILooks.pt(C.Meter.height)
            track.frame = NSRect(x: 0, y: ((bounds.height - height) / 2).rounded(), width: meterWidth, height: height)
            level.frame = NSRect(x: 0, y: 0, width: meterWidth * CGFloat(min(max(card.context ?? 0, 0), 100)) / 100, height: height)
            put(percent, meterWidth + inner)
            x = meter + gap
        }
        if showsFiles {
            icon.frame = NSRect(x: x, y: ((bounds.height - iconSide) / 2).rounded(), width: iconSide, height: iconSide)
            put(files, x + iconSide + inner)
        }
        if showsLines {
            put(added, bounds.width - linesWidth)
            put(removed, bounds.width - word(removed))
        }
        let height = plain.intrinsicContentSize.height
        plain.frame = NSRect(x: -inset, y: ((bounds.height - height) / 2).rounded(), width: bounds.width + inset * 2, height: height)
    }
}
