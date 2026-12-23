import AppKit
import Icons
import Menus
import Strings
import StateGlyph
import UILooks

/// A project's avatar (components.workSidebar.avatar): its picture, else its emoji, else two letters
/// on its color.
@MainActor
final class WorkAvatar: NSView {
    typealias A = DesignTokens.WorkSidebar.Avatar

    private let picture = SharpPictureView()
    private let mark = NSTextField(labelWithString: "")

    init(_ project: WorkProject) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = UILooks.pt(A.radius)
        layer?.masksToBounds = true
        mark.font = UILooks.font(A.fontSize, weight: A.weight)
        mark.textColor = DesignTokens.Color.textPrimary
        mark.alignment = .center
        for view in [picture, mark] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: UILooks.pt(A.size)), heightAnchor.constraint(equalToConstant: UILooks.pt(A.size)),
            mark.centerXAnchor.constraint(equalTo: centerXAnchor), mark.centerYAnchor.constraint(equalTo: centerYAnchor),
            picture.topAnchor.constraint(equalTo: topAnchor), picture.bottomAnchor.constraint(equalTo: bottomAnchor),
            picture.leadingAnchor.constraint(equalTo: leadingAnchor), picture.trailingAnchor.constraint(equalTo: trailingAnchor),
        ])
        show(project)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("WorkAvatar is created in code") }

    /// `live`: a picture still in memory, being cut in the Edit project sheet.
    func show(_ project: WorkProject, live: CGImage? = nil) {
        let tint = project.tint.map { NSColor(srgbRed: $0[0], green: $0[1], blue: $0[2], alpha: 1) } // token-exempt: the project's own color, from the app
        // Without a color, line.control as the reference's: on bg.button it all but vanished and the
        // one project with a color looked bigger than the others (the owner, 2026-11-20).
        layer?.backgroundColor = (tint ?? A.bg).cgColor
        picture.path = project.image
        picture.picture = live
        picture.isHidden = project.image == nil && live == nil
        mark.isHidden = !picture.isHidden
        mark.stringValue = project.emoji.flatMap { $0.isEmpty ? nil : $0 } ?? project.initials
    }

    var pictureShown: Bool { !picture.isHidden }
}

/// One line of the Work list (components.workSidebar.row): an optional caret, an optional avatar,
/// the name and, on the right, what it holds (the state glyph and the terminals, "nada aberto", or
/// the amber count of requests). The whole line takes the click; lit for the place you are in.
@MainActor
final class WorkRow: NSView {
    typealias R = DesignTokens.WorkSidebar.Row
    /// The trailing info.
    enum Meta: Equatable { case terminals(GlyphState?, Int), nothing(String), waiting(Int), none }

    var onPress: (() -> Void)?
    var onCaret: (() -> Void)?
    var rightMenu: (() -> [MenuEntry])?
    /// Past a few points the press is a drag (a project's line, plan 38: the order of the rail stays);
    /// the sidebar gets each move and the release.
    var onDrag: ((NSEvent, Bool) -> Void)?
    /// An image file dropped on a project's line becomes its picture, as on the strip's tile (plan 38,
    /// left from phase H): set, the line takes file drops.
    var onDropImage: ((URL) -> Void)? {
        didSet { onDropImage == nil ? unregisterDraggedTypes() : registerForDraggedTypes([.fileURL]) }
    }
    /// A project's page (the owner, 2026-11-20: it showed nowhere): set, an icon shows at the right
    /// while the pointer is on the line, and a click on it runs this instead of `onPress`.
    var onOpenPage: (() -> Void)? { didSet { pageIcon.isHidden = true } }
    private let pageIcon = NSImageView()
    private let press = RailPress()
    let title: String
    /// The project whose line it is; nil: another line.
    var projectID: String?
    private(set) var selected = false
    private let caret = NSImageView()
    private var hovering = false {
        didSet {
            paint()
            pageIcon.isHidden = !(hovering && onOpenPage != nil)
        }
    }

    /// `caretSlot`: the arrow's room kept empty, so the line's avatar and name stand under the
    /// projects' (New Project…). `dim`: the name in the quiet color.
    init(title: String, caret: Bool?, caretSlot: Bool = false, avatar: NSView?, bold: Bool, dim: Bool = false, fontSize: CGFloat, meta: Meta, selected: Bool) {
        self.title = title
        self.selected = selected
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = UILooks.pt(R.radius)
        var views: [NSView] = []
        if let caret {
            // Phosphor's carets: the ▸ and ▾ characters drew as dots at this size (seen in the app).
            self.caret.image = (caret ? Icon.caretDown : Icon.caretRight).fittedImage(size: UILooks.pt(R.Caret.size))
            self.caret.contentTintColor = R.Caret.color
            self.caret.widthAnchor.constraint(equalToConstant: UILooks.pt(R.Caret.size)).isActive = true
            views.append(self.caret)
        } else if caretSlot {
            let room = NSView()
            room.translatesAutoresizingMaskIntoConstraints = false
            room.widthAnchor.constraint(equalToConstant: UILooks.pt(R.Caret.size)).isActive = true
            views.append(room)
        }
        if let avatar { views.append(avatar) }
        let name = NSTextField(labelWithString: title)
        name.font = UILooks.font(fontSize, weight: bold ? R.Project.weight : .regular)
        name.textColor = selected ? R.Selected.color : dim ? R.dim : bold ? R.Project.color : R.color
        name.lineBreakMode = .byTruncatingTail
        name.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        views.append(name)
        let spacer = NSView()
        spacer.setContentHuggingPriority(.init(1), for: .horizontal)
        views.append(spacer)
        pageIcon.image = Icon.squaresFour.fittedImage(size: UILooks.pt(DesignTokens.WorkSidebar.Foot.Row.icon))
        pageIcon.contentTintColor = R.icon
        pageIcon.isHidden = true
        pageIcon.setAccessibilityLabel(T("Project page", "Página do projeto"))
        views.append(pageIcon)
        views += Self.metaViews(meta)
        let stack = NSStackView(views: views)
        stack.spacing = UILooks.pt(R.gap)
        stack.alignment = .centerY
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: UILooks.rowHeight(R.height)),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: UILooks.pt(R.padding.left)),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -UILooks.pt(R.padding.right)),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        toolTip = title
        setAccessibilityRole(.button)
        setAccessibilityLabel(title)
        paint()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("WorkRow is created in code") }

    static func metaViews(_ meta: Meta) -> [NSView] {
        typealias M = R.Meta
        typealias Q = DesignTokens.WorkSidebar.Queue.Count
        switch meta {
        case .none: return []
        case .nothing(let words):
            let text = NSTextField(labelWithString: words)
            text.font = UILooks.font(M.fontSize, weight: M.weight)
            text.textColor = R.dim
            return [text]
        case .terminals(let state, let count):
            var views: [NSView] = []
            if let state { views.append(StateGlyphView(size: UILooks.pt(DesignTokens.StateGlyph.sizes[1]), state: state)) }
            if count > 0 {
                let number = NSTextField(labelWithString: "\(count)")
                number.font = UILooks.monospacedDigits(M.fontSize, weight: M.weight)
                number.textColor = M.color
                views.append(number)
            }
            let box = NSStackView(views: views)
            box.spacing = UILooks.pt(M.gap)
            return [box]
        case .waiting(let count):
            let pill = NSTextField(labelWithString: "\(count)")
            pill.font = UILooks.font(Q.fontSize, weight: Q.weight)
            pill.textColor = Q.color
            pill.alignment = .center
            pill.wantsLayer = true
            pill.layer?.backgroundColor = Q.bg.cgColor
            pill.layer?.cornerRadius = UILooks.pt(Q.radius)
            pill.widthAnchor.constraint(greaterThanOrEqualToConstant: UILooks.pt(Q.padding.left * 2) + 8).isActive = true
            return [pill]
        }
    }

    private func paint() {
        layer?.backgroundColor = selected ? R.Selected.bg.cgColor : hovering ? R.Selected.bg.withAlphaComponent(0.5).cgColor : nil // token-exempt: the hover is the selection at half
    }

    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { !isHidden && frame.contains(point) ? self : nil }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeInKeyWindow], owner: self))
    }
    override func mouseEntered(with event: NSEvent) { hovering = true }
    override func mouseExited(with event: NSEvent) { hovering = false }
    override func mouseDown(with event: NSEvent) { press.down(event) }
    override func mouseDragged(with event: NSEvent) {
        if onDrag != nil, press.moved(event) { onDrag?(event, false) }
    }
    override func mouseUp(with event: NSEvent) {
        if press.up() { onDrag?(event, true); return }
        let point = convert(event.locationInWindow, from: nil)
        guard bounds.contains(point) else { return }
        // The caret's room (the padding and the caret) folds; the rest goes.
        if onCaret != nil, point.x < UILooks.pt(R.padding.left + R.Caret.size + R.gap) { return onCaret?() ?? () }
        // The page's icon, a little wider than drawn so the click need not be exact.
        if let onOpenPage, !pageIcon.isHidden, pageIcon.convert(pageIcon.bounds, to: self).insetBy(dx: -6, dy: -6).contains(point) {
            return onOpenPage()
        }
        onPress?()
    }
    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        onDropImage != nil && RailTile.droppedImage(sender) != nil ? .copy : []
    }
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard let onDropImage, let url = RailTile.droppedImage(sender) else { return false }
        onDropImage(url)
        return true
    }
    override func rightMouseDown(with event: NSEvent) {
        guard let entries = rightMenu?(), !entries.isEmpty else { return super.rightMouseDown(with: event) }
        PopupMenu.show(entries, at: convert(event.locationInWindow, from: nil), in: self)
    }
}

/// An icon in the avatar's square (New Project…, Open Folder…): the foot's icon size and color, so
/// the line's name starts where the projects' names start.
@MainActor
final class WorkIconSlot: NSView {
    init(_ icon: Icon) {
        super.init(frame: .zero)
        let glyph = NSImageView(image: icon.fittedImage(size: UILooks.pt(DesignTokens.WorkSidebar.Foot.Row.icon)))
        glyph.contentTintColor = DesignTokens.WorkSidebar.Row.icon
        glyph.translatesAutoresizingMaskIntoConstraints = false
        addSubview(glyph)
        translatesAutoresizingMaskIntoConstraints = false
        let side = UILooks.pt(DesignTokens.WorkSidebar.Avatar.size)
        NSLayoutConstraint.activate([widthAnchor.constraint(equalToConstant: side), heightAnchor.constraint(equalToConstant: side),
                                     glyph.centerXAnchor.constraint(equalTo: centerXAnchor), glyph.centerYAnchor.constraint(equalTo: centerYAnchor)])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("WorkIconSlot is created in code") }
}
