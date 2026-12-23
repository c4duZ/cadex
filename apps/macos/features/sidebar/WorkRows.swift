import AppKit
import Icons
import Menus
import StateGlyph
import Strings
import UILooks

/// A project's avatar (components.workSidebar.avatar): its picture, else its emoji, else two letters
/// on its color.
@MainActor
final class WorkAvatar: NSView {
    typealias A = DesignTokens.WorkSidebar.Avatar

    private let picture = SharpPictureView()
    private let mark = NSTextField(labelWithString: "")
    private var fill: NSColor?

    init(_ project: WorkProject) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = UILooks.pt(A.radius)
        layer?.masksToBounds = true
        mark.font = UILooks.font(A.fontSize, weight: A.weight)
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
        fill = tint
        paint()
        picture.path = project.image
        picture.picture = live
        picture.isHidden = project.image == nil && live == nil
        mark.isHidden = !picture.isHidden
        mark.stringValue = project.emoji.flatMap { $0.isEmpty ? nil : $0 } ?? project.initials
    }

    func paint() {
        let colors = DesignTokens.avatar(fill)
        layer?.backgroundColor = colors.fill.cgColor
        mark.textColor = colors.ink
    }

    var pictureShown: Bool { !picture.isHidden }
}

/// A project's line, and the ones that stand with it (New Project…, Open Folder…, a recent):
/// the avatar or an icon, the name and, at the right, a knot per terminal while it is folded, or a
/// small note. Under the pointer, the project's page and the fold (components.workSidebar.row).
@MainActor
final class WorkRow: WorkPressView {
    typealias R = DesignTokens.WorkSidebar.Row

    /// What the line shows: equal, nothing is written nor painted.
    struct Face: Equatable {
        var title: String
        /// The avatar; nil: `icon` in its square.
        var project: WorkProject?
        var icon: Icon?
        /// Unfolded or not; nil: nothing to fold.
        var folded: Bool?
        var beads: [GlyphState?] = []
        /// Words at the right (a recent's day, a shortcut).
        var note = ""
        /// Said after the name by VoiceOver ("3 terminals").
        var spoken = ""
    }

    var onFold: (() -> Void)?
    /// A project's page (the owner, 2026-11-20: it showed nowhere): set, its icon shows under the pointer.
    var onOpenPage: (() -> Void)?
    /// Past a few points the press is a drag (plan 38: the order of the rail stays); the sidebar gets
    /// each move and the release.
    var onDrag: ((NSEvent, Bool) -> Void)?
    /// An image file dropped on a project's line becomes its picture, as on the strip's tile (plan 38,
    /// left from phase H): set, the line takes file drops.
    var onDropImage: ((URL) -> Void)? {
        didSet { onDropImage == nil ? unregisterDraggedTypes() : registerForDraggedTypes([.fileURL]) }
    }
    /// The project whose line it is; nil: another line.
    var projectID: String? { face.icon == nil ? face.project?.id : nil }
    private(set) var face: Face
    private(set) var changes = 0

    private let press = RailPress()
    private let name: NSTextField
    private let avatar: WorkAvatar?
    private let slot: WorkIconSlot?
    private let page = WorkAct(.squaresFour, size: R.icon, T("Project page", "Página do projeto"))
    private let fold = WorkAct(.caretDown, size: R.Action.caret, "")
    private let add = WorkAct(.plus, size: R.icon, T("New terminal", "Novo terminal"))
    private let beads = WorkBeads()
    private let note = NSTextField(labelWithString: "")
    private let trailing = NSStackView()

    override var title: String { face.title }
    var liveAvatar: WorkAvatar? { avatar }

    init(_ face: Face) {
        self.face = face
        name = WorkLook.lineLabel(UILooks.font(R.fontSize))
        avatar = face.icon == nil ? face.project.map(WorkAvatar.init) : nil
        slot = face.icon.map(WorkIconSlot.init)
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = UILooks.pt(R.Project.radius)
        note.font = UILooks.monospacedDigits(R.Meta.fontSize, weight: R.Meta.weight)
        page.onPress = { [weak self] in self?.onOpenPage?() }
        fold.onPress = { [weak self] in self?.onFold?() }
        add.onPress = { [weak self] in self?.onPress?() }
        trailing.setViews([page, fold, add, beads, note], in: .trailing)
        trailing.spacing = UILooks.pt(R.Meta.gap)
        trailing.setHuggingPriority(.required, for: .horizontal)
        trailing.setContentCompressionResistancePriority(.required, for: .horizontal)
        layOut(avatar ?? slot ?? NSView())
        write(face)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("WorkRow is created in code") }

    func update(_ face: Face) {
        guard face != self.face else { return }
        write(face)
    }

    private func write(_ face: Face) {
        let before = self.face
        self.face = face
        let words = WorkLook.oneLine(face.title)
        if name.stringValue != words { name.stringValue = words }
        if toolTip != words { toolTip = words }
        if let project = face.project, !project.looksLike(before.project) { avatar?.show(project) }
        beads.show(face.beads)
        note.stringValue = face.note
        fold.show(face.folded == true ? .caretRight : .caretDown, face.folded == true ? T("Unfold", "Desdobrar") : T("Fold", "Dobrar"))
        speak([words, face.spoken, face.note].filter { !$0.isEmpty }.joined(separator: ", "))
        setAccessibilityExpanded(face.folded == false)
        paint()
    }

    /// A project without a terminal steps back: its name and face quiet (the owner, 2026-12-23, in
    /// place of "nothing open").
    private var rests: Bool { projectID != nil && face.project?.terminals == 0 && !onRecents }
    /// A recent: no project is open, so none of them is quieter than another.
    var onRecents = false { didSet { paint() } }

    override func paint() {
        changes += 1
        layer?.backgroundColor = hovering ? WorkLook.veil(WorkLook.V.hover).cgColor : nil
        let quiet = projectID == nil
        name.font = UILooks.font(R.fontSize, weight: quiet ? .regular : rests ? R.Project.restWeight : R.Project.weight)
        name.textColor = quiet && hovering ? R.Project.color : quiet || rests ? WorkLook.soft : R.Project.color
        avatar?.alphaValue = rests ? R.Project.restOpacity : 1
        avatar?.paint()
        slot?.tint = quiet && hovering ? R.Project.color : WorkLook.soft
        note.textColor = WorkLook.soft
        let project = hovering && projectID != nil && !onRecents
        page.isHidden = !(project && !rests && onOpenPage != nil)
        fold.isHidden = !(project && face.folded != nil)
        add.isHidden = !(project && rests)
        beads.isHidden = face.beads.isEmpty
        note.isHidden = face.note.isEmpty
        for act in [page, fold, add] { act.paint() }
        beads.paint()
    }

    /// The fold and the page for VoiceOver: under the pointer only, they had no way in from there.
    override func accessibilityCustomActions() -> [NSAccessibilityCustomAction]? {
        var actions: [NSAccessibilityCustomAction] = []
        if let folded = face.folded {
            actions.append(NSAccessibilityCustomAction(name: folded ? T("Unfold", "Desdobrar") : T("Fold", "Dobrar")) { [weak self] in self?.onFold?(); return true })
        }
        if let onOpenPage { actions.append(NSAccessibilityCustomAction(name: T("Project page", "Página do projeto")) { onOpenPage(); return true }) }
        return actions
    }

    private func layOut(_ mark: NSView) {
        for view in [mark, name, trailing] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: UILooks.rowHeight(R.Project.height)),
            mark.leadingAnchor.constraint(equalTo: leadingAnchor, constant: UILooks.pt(R.padding.left)),
            mark.centerYAnchor.constraint(equalTo: centerYAnchor),
            name.leadingAnchor.constraint(equalTo: mark.trailingAnchor, constant: UILooks.pt(R.gap)),
            name.centerYAnchor.constraint(equalTo: centerYAnchor),
            name.trailingAnchor.constraint(equalTo: trailing.leadingAnchor, constant: -UILooks.pt(R.Meta.gap)),
            trailing.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -UILooks.pt(R.padding.right)),
            trailing.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard super.hitTest(point) != nil else { return nil }
        let inside = convert(point, from: superview)
        return [page, fold, add].first { !$0.isHidden && $0.convert($0.bounds, to: self).contains(inside) } ?? self
    }
    override func mouseDown(with event: NSEvent) { press.down(event) }
    override func mouseDragged(with event: NSEvent) {
        if onDrag != nil, press.moved(event) { onDrag?(event, false) }
    }
    override func mouseUp(with event: NSEvent) {
        if press.up() { onDrag?(event, true); return }
        super.mouseUp(with: event)
    }
    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        onDropImage != nil && RailTile.droppedImage(sender) != nil ? .copy : []
    }
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard let onDropImage, let url = RailTile.droppedImage(sender) else { return false }
        onDropImage(url)
        return true
    }
}
