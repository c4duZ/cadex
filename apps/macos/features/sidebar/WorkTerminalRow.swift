import AppKit
import Icons
import StateGlyph
import Strings
import UILooks

/// A terminal under its project (components.workSidebar.terminal; docs/design/sidebar/
/// 7-cada-linha-conta.html, option B): its state is a knot on the thread under the project's avatar,
/// the name and, under it, what its agent does, asks or since when it is done. Both are one line
/// always (the owner, 2026-12-23); without anything to say the row is the name alone.
@MainActor
final class WorkTerminalRow: WorkPressView {
    typealias L = DesignTokens.WorkSidebar.Terminal
    private(set) var place: WorkPlace
    /// The terminal you are in.
    private(set) var lit = false
    private(set) var last = false
    /// How many times it wrote or painted: an equal update does neither.
    private(set) var changes = 0

    private let face = NSView()
    private let name: NSTextField
    private let says: NSTextField
    private let note: NSTextField
    private let sign = NSImageView()
    private let knot = StateGlyphView(size: L.knot)
    private let dot = NSView()
    private let above = NSView()
    private let below = NSView()
    private var tall: NSLayoutConstraint?
    /// The name up to the row's end, or up to the note when there is one.
    private var ends: (row: NSLayoutConstraint, note: NSLayoutConstraint)?
    /// Off the list before its time (`WorkTerminalRow+Clear.swift`).
    var onClear: (() -> Void)?
    let cross = WorkAct(.x, size: DesignTokens.WorkSidebar.Row.Action.caret, "")
    let word = WorkWordAct()
    let wheel = WorkSwipeWheel()
    var swipe = WorkSwipe()
    var pressedAt: CGFloat?
    var settling: DispatchWorkItem?
    /// What moves with the pull, and what gives way to the ✕.
    private var slides: [NSLayoutConstraint] = []
    private var rests: [CGFloat] = []
    private var saysEnd: NSLayoutConstraint?

    override var title: String { place.name }

    init(_ place: WorkPlace, lit: Bool, last: Bool) {
        self.place = place
        name = WorkLook.lineLabel(UILooks.font(L.fontSize))
        says = WorkLook.lineLabel(UILooks.font(L.says))
        note = WorkLook.lineLabel(UILooks.monospacedDigits(L.says))
        super.init(frame: .zero)
        for view in [above, below, dot, knot, sign, face] as [NSView] {
            view.wantsLayer = true
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        face.layer?.cornerRadius = UILooks.pt(L.radius)
        dot.layer?.cornerRadius = UILooks.pt(L.dot) / 2
        [name, says, note, cross, word].forEach(face.addSubview)
        for act in [cross, word] { act.onPress = { [weak self] in self?.onClear?() } }
        layOut()
        write(place, lit: lit, last: last)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("WorkTerminalRow is created in code") }

    /// New content in the same view: the scroll, the pointer's highlight and the spinning ring stay.
    func update(_ place: WorkPlace, lit: Bool, last: Bool) {
        guard place != self.place || lit != self.lit || last != self.last else { return }
        write(place, lit: lit, last: last)
    }

    private func write(_ place: WorkPlace, lit: Bool, last: Bool) {
        if place.icon != self.place.icon || sign.image == nil {
            sign.image = place.icon?.fittedImage(size: UILooks.pt(DesignTokens.WorkSidebar.Row.icon))
        }
        (self.place, self.lit, self.last) = (place, lit, last)
        if note.stringValue != place.note { note.stringValue = place.note }
        let (off, on) = place.note.isEmpty ? (ends?.note, ends?.row) : (ends?.row, ends?.note)
        off?.isActive = false
        on?.isActive = true
        sign.isHidden = place.icon == nil
        let words = WorkLook.oneLine(place.name), said = WorkLook.oneLine(place.says)
        if name.stringValue != words { name.stringValue = words }
        if says.stringValue != said { says.stringValue = said }
        says.isHidden = said.isEmpty
        tall?.constant = Self.height(says: !said.isEmpty)
        knot.state = place.state
        knot.isHidden = place.state == nil
        dot.isHidden = place.state != nil || place.icon != nil
        below.isHidden = last
        if place.icon == nil { cross.show(.x, place.clear) } else { word.show(place.clear) }
        if !clears { rest() }
        let tip = [words, said, place.tip].filter { !$0.isEmpty }.joined(separator: "\n")
        if toolTip != tip { toolTip = tip }
        speak([words, place.state?.words, place.unseen ? T("not seen yet", "ainda não visto") : nil, said.isEmpty ? nil : said,
               place.note.isEmpty ? nil : place.note, place.tip.isEmpty ? nil : place.tip]
            .compactMap { $0 }.joined(separator: ", "))
        setAccessibilitySelected(lit)
        paint()
    }

    override func paint() {
        changes += 1
        let thread = WorkLook.veil(WorkLook.V.thread).cgColor
        for view in [above, below, dot] { view.layer?.backgroundColor = thread }
        face.layer?.backgroundColor = lit ? WorkLook.veil(WorkLook.V.selected).cgColor : hovering ? WorkLook.veil(WorkLook.V.hover).cgColor : nil
        let strong = place.unseen || lit
        name.font = UILooks.font(L.fontSize, weight: place.unseen ? L.unseenWeight : lit ? L.onWeight : .regular)
        name.textColor = strong ? DesignTokens.Color.textPrimary : DesignTokens.WorkSidebar.Row.color
        if place.icon != nil {
            name.font = UILooks.font(DesignTokens.FontSize.meta, weight: L.onWeight)
            name.textColor = lit ? DesignTokens.Color.textPrimary : WorkLook.soft
        }
        note.textColor = WorkLook.soft
        let offers = hovering && !place.clear.isEmpty
        cross.isHidden = !(offers && place.icon == nil)
        word.isHidden = !(offers && place.icon != nil)
        // The word takes the note's place while it shows; the ✕, the end of both lines.
        note.isHidden = place.note.isEmpty || !word.isHidden
        let side = UILooks.pt(L.padding.left), room = cross.isHidden ? side : side + UILooks.pt(WorkAct.A.size)
        ends?.row.constant = -room
        saysEnd?.constant = -room
        cross.paint()
        word.paint()
        sign.contentTintColor = name.textColor
        // What it asks reads as the name does; the amber is only on the knot (amber text was 2.7:1 in a
        // light theme and 1.1:1 over glass, measured 2026-12-23).
        says.textColor = place.state == .needs ? DesignTokens.Color.textPrimary : WorkLook.soft
    }

    /// The words and their ground, pulled to the left; the knot and the thread stay.
    func slide(to offset: CGFloat, share: CGFloat, animated: Bool) {
        let to = zip(slides, rests).map { ($0, $1 + offset) }
        // The words pass where the knot is.
        knot.alphaValue = 1 - share
        let fade = 1 - share * (1 - DesignTokens.WorkSidebar.Row.Project.restOpacity)
        guard animated, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            to.forEach { $0.constant = $1 }
            return face.alphaValue = fade
        }
        NSAnimationContext.runAnimationGroup { _ in
            to.forEach { $0.animator().constant = $1 }
            face.animator().alphaValue = fade
        }
    }

    private static func room(_ design: CGFloat, _ font: NSFont) -> CGFloat { LineLook.room(design, font) }

    private static var nameRoom: CGFloat { room(L.nameHeight, UILooks.font(L.fontSize)) }

    /// 28 pt with the name alone, 44 with what it says: never by what the texts are.
    static func height(says: Bool) -> CGFloat {
        UILooks.rowHeight(L.padding.top) + nameRoom + (says ? room(L.saysHeight, UILooks.font(L.says)) : 0) + UILooks.rowHeight(L.padding.bottom)
    }

    private func layOut() {
        typealias A = DesignTokens.WorkSidebar.Avatar
        typealias R = DesignTokens.WorkSidebar.Row
        // Under the avatar's middle.
        let axis = UILooks.pt(R.padding.left + A.size / 2), start = UILooks.pt(R.padding.left + A.size) + DesignTokens.Stroke.hairline
        let side = UILooks.pt(L.padding.left), nameTop = UILooks.rowHeight(L.padding.top)
        let nameMiddle = nameTop + Self.nameRoom / 2
        let saysMiddle = nameTop + Self.nameRoom + Self.room(L.saysHeight, UILooks.font(L.says)) / 2
        let tall = heightAnchor.constraint(equalToConstant: 0)
        self.tall = tall
        var rules = [
            tall,
            face.topAnchor.constraint(equalTo: topAnchor), face.bottomAnchor.constraint(equalTo: bottomAnchor),
            cross.trailingAnchor.constraint(equalTo: face.trailingAnchor, constant: -side / 2), cross.centerYAnchor.constraint(equalTo: face.centerYAnchor),
            word.trailingAnchor.constraint(equalTo: face.trailingAnchor, constant: -side), word.centerYAnchor.constraint(equalTo: name.centerYAnchor),
            name.centerYAnchor.constraint(equalTo: face.topAnchor, constant: nameMiddle),
            says.centerYAnchor.constraint(equalTo: face.topAnchor, constant: saysMiddle),
            above.topAnchor.constraint(equalTo: topAnchor),
            above.bottomAnchor.constraint(equalTo: topAnchor, constant: nameMiddle - UILooks.pt(L.knotGap)),
            below.topAnchor.constraint(equalTo: topAnchor, constant: nameMiddle + UILooks.pt(L.knotGap)),
            below.bottomAnchor.constraint(equalTo: bottomAnchor),
            dot.widthAnchor.constraint(equalToConstant: UILooks.pt(L.dot)), dot.heightAnchor.constraint(equalToConstant: UILooks.pt(L.dot)),
        ]
        slides = [face.leadingAnchor.constraint(equalTo: leadingAnchor, constant: start), face.trailingAnchor.constraint(equalTo: trailingAnchor)]
        rests = slides.map(\.constant)
        rules += slides
        let saysEnd = says.trailingAnchor.constraint(equalTo: face.trailingAnchor, constant: -side)
        self.saysEnd = saysEnd
        ends = (name.trailingAnchor.constraint(equalTo: face.trailingAnchor, constant: -side), name.trailingAnchor.constraint(equalTo: note.leadingAnchor, constant: -side))
        note.setContentCompressionResistancePriority(.required, for: .horizontal)
        note.setContentHuggingPriority(.required, for: .horizontal)
        rules += [name.leadingAnchor.constraint(equalTo: face.leadingAnchor, constant: side), says.leadingAnchor.constraint(equalTo: face.leadingAnchor, constant: side),
                  saysEnd,
                  note.trailingAnchor.constraint(equalTo: face.trailingAnchor, constant: -side), note.firstBaselineAnchor.constraint(equalTo: name.firstBaselineAnchor)]
        for line in [above, below] {
            rules += [line.widthAnchor.constraint(equalToConstant: DesignTokens.Stroke.hairline), line.centerXAnchor.constraint(equalTo: leadingAnchor, constant: axis)]
        }
        for mark in [dot, knot, sign] as [NSView] {
            rules += [mark.centerXAnchor.constraint(equalTo: leadingAnchor, constant: axis), mark.centerYAnchor.constraint(equalTo: topAnchor, constant: nameMiddle)]
        }
        NSLayoutConstraint.activate(rules)
    }
}
