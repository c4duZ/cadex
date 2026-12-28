import AppKit
import Menus
import Strings
import UILooks

/// The sidebar (docs/adr/0039-sidebar-with-work-and-files.md; plan 38; the reference
/// docs/design/sidebar/6-estrutura-ideal.html, with the look of 7-cada-linha-conta.html): the
/// "Trabalho | Arquivos" switch, then the Work list (`WorkSidebarList.swift`: projects and their
/// terminals, the Board beside its title) or the Files view (the app's explorer and Changes, `setFiles`).
/// Every click comes back by a callback or runs a command by id (ADR 0005).
@MainActor
public final class WorkSidebarView: NSView {
    typealias W = DesignTokens.WorkSidebar
    public var onPickProject: ((String) -> Void)?
    public var onPickPlace: ((String) -> Void)?
    /// A line taken off the list before its time (its ✕, or pulled to the left); on a line that heads
    /// others, all of its that ended.
    public var onClearPlace: ((String) -> Void)?
    /// A page under a terminal (WorkPage): its click, its ✕, and the picture under the pointer.
    public var onPickPage: ((String) -> Void)?
    public var onClosePage: ((String) -> Void)?
    public var peekPage: ((String) -> NSView?)?
    public var onToggle: ((String) -> Void)?
    public var menuFor: ((String) -> [MenuEntry])?
    /// A project line's page icon (shown under the pointer): the app opens that project's page.
    public var onOpenProjectPage: ((String) -> Void)?
    /// A right click on a task's line: its menu's entries (each runs a command).
    public var menuForPlace: ((String) -> [MenuEntry])?
    /// "N changes · see" clicked, at the end of Files: the app shows Changes there.
    public var onShowChanges: (() -> Void)?
    /// A project dragged to a new place: its folder and the projects' folders in the new order.
    public var onMove: ((String, [String]) -> Void)?
    /// An image file dropped on a project's line: its folder and the file (it becomes the picture).
    public var onDropImage: ((String, URL) -> Void)?
    /// Nothing open: a recent clicked, its folder (the app opens the project).
    public var onPickRecent: ((String) -> Void)?
    /// The switch was clicked: the app shows that view (and runs what goes with it).
    public var onMode: ((WorkSidebarMode) -> Void)?
    /// The Work list came into sight (true) or left it: the app reads what only it shows (plan 45).
    public var onSeen: ((Bool) -> Void)? { didSet { tellSeen(again: true) } }
    private var seen = false
    /// The Board's page shows in the center: its button is lit.
    public var boardOpen = false { didSet { head.board.lit = boardOpen } }
    public private(set) var mode: WorkSidebarMode = .work

    let run: (String) -> Void
    /// The edge of the Work list when a project waiting on you is scrolled out of sight.
    let edge = WorkEdge()
    let switchRow = WorkSwitch()
    let head = WorkHead()
    let content = NSView()
    let list = NSStackView()
    let scroll = NSScrollView()
    var files: NSView?
    /// Files' parts: the head in words, the host (the app's Files and Changes), the changes line.
    private let filesStack = NSStackView()
    private let filesHead = WorkFilesHead()
    private let changesLine = WorkChangesLine()
    /// The Memória page's parts (plan 40 C, `WorkSidebarMemory.swift`): "‹ Trabalho" in the
    /// switch's place, the sections the app gives.
    let backRow = WorkBackRow()
    public internal(set) var memoryHost: NSView?
    var shown: (projects: [WorkProject], place: String?)?
    /// Each line of the list by its project or terminal, and whether `shown` waits to be drawn.
    var lines: [String: WorkPressView] = [:]
    var stale = false
    /// Nothing open: the recents drawn instead of the projects (`WorkRecents.swift`).
    var recentsShown: [WorkRecent]?

    /// The avatar being edited, over the project's own (`WorkLiveAvatar.swift`).
    var live: (face: WorkProject, picture: CGImage?)?

    public init(run: @escaping (String) -> Void) {
        self.run = run
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = W.bg.cgColor
        // The veils are the text's color made thin, which no token's color maps to: `repaint` does not
        // find them. After it, so it does not swap what was just painted.
        themeWatch = NotificationCenter.default.addObserver(forName: DesignTokens.didChange, object: nil, queue: .main) { [weak self] _ in
            DispatchQueue.main.async { self?.repaintLines() }
        }
        head.board.onPress = { [weak self] in self?.run("view.board") }
        edge.isHidden = true
        edge.onPress = { [weak self] in self?.scrollToWaiting() }
        content.addSubview(edge)
        edge.translatesAutoresizingMaskIntoConstraints = false
        scroll.contentView.postsBoundsChangedNotifications = true
        clipWatch = NotificationCenter.default.addObserver(forName: NSView.boundsDidChangeNotification, object: scroll.contentView, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.updateEdge() }
        }
        switchRow.onPick = { [weak self] mode in self?.onMode?(mode) }
        list.orientation = .vertical
        list.alignment = .leading
        list.spacing = 0
        let clip = WorkClip()
        clip.drawsBackground = false
        scroll.contentView = clip
        scroll.documentView = list
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        list.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(scroll)
        scroll.translatesAutoresizingMaskIntoConstraints = false
        let border = NSView()
        border.wantsLayer = true
        border.layer?.backgroundColor = W.borderRight.cgColor
        backRow.onPress = { [weak self] in self?.run("sidebar.show-work") }
        let column = NSStackView(views: [switchRow, backRow, head, content])
        column.orientation = .vertical
        column.alignment = .leading
        column.spacing = 0
        column.setCustomSpacing(UILooks.pt(W.Switch.marginBottom), after: switchRow)
        column.setCustomSpacing(UILooks.pt(DesignTokens.MemoryPanel.Nav.Back.marginBottom), after: backRow)
        for view in [column, border] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        let pad = W.padding
        NSLayoutConstraint.activate([
            column.topAnchor.constraint(equalTo: topAnchor, constant: UILooks.pt(pad.top)),
            column.leadingAnchor.constraint(equalTo: leadingAnchor, constant: UILooks.pt(pad.left)),
            column.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -UILooks.pt(pad.right)),
            column.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -UILooks.pt(pad.bottom)),
            scroll.topAnchor.constraint(equalTo: content.topAnchor),
            scroll.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            list.topAnchor.constraint(equalTo: clip.topAnchor),
            list.leadingAnchor.constraint(equalTo: clip.leadingAnchor),
            list.widthAnchor.constraint(equalTo: clip.widthAnchor),
            edge.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: UILooks.pt(W.Edge.inset)),
            edge.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -UILooks.pt(W.Edge.inset)),
            edge.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -UILooks.pt(W.Edge.inset)),
            border.topAnchor.constraint(equalTo: topAnchor),
            border.bottomAnchor.constraint(equalTo: bottomAnchor),
            border.trailingAnchor.constraint(equalTo: trailingAnchor),
            border.widthAnchor.constraint(equalToConstant: DesignTokens.Stroke.hairline),
        ])
        content.setContentHuggingPriority(.init(1), for: .vertical)
        // Each part as wide as the sidebar: a stack's .width alignment left them at their own width,
        // the switch small at the right (seen in the app, 2026-11-19).
        for view in [switchRow, backRow, head, content] as [NSView] {
            view.widthAnchor.constraint(equalTo: column.widthAnchor).isActive = true
        }
        setMode(.work)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("WorkSidebarView is created in code") }

    override public var mouseDownCanMoveWindow: Bool { false }

    /// Work or Files: the list, or the files view the app gave; Memory, the page's sections.
    public func setMode(_ next: WorkSidebarMode) {
        mode = next
        switchRow.select(next)
        arrange()
    }

    /// What shows, from the mode and whether anything is open: the list (the projects or, with nothing
    /// open, the recents) with its head, the Files view, or the Memória page's sections.
    func arrange() {
        let listed = mode != .memory && (mode == .work || recentsShown != nil)
        backRow.isHidden = mode != .memory
        memoryHost?.isHidden = mode != .memory
        // Nothing open: there is no place to look at.
        switchRow.isHidden = mode == .memory || recentsShown != nil
        scroll.isHidden = !listed
        head.isHidden = !listed
        files?.isHidden = mode != .files || recentsShown != nil
        drawIfSeen()
        updateEdge()
        tellSeen()
    }

    override public func viewDidUnhide() {
        super.viewDidUnhide()
        drawIfSeen()
        tellSeen()
    }

    override public func viewDidHide() {
        super.viewDidHide()
        tellSeen()
    }

    override public func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        let center = NotificationCenter.default
        // The occlusion alone may come while the window still says it is minimized.
        let turns = [NSWindow.didChangeOcclusionStateNotification, NSWindow.didMiniaturizeNotification, NSWindow.didDeminiaturizeNotification]
        let app = [NSApplication.didHideNotification, NSApplication.didUnhideNotification]
        for name in turns + app { center.removeObserver(self, name: name, object: nil) }
        if let window {
            for name in turns { center.addObserver(self, selector: #selector(windowCovered), name: name, object: window) }
            for name in app { center.addObserver(self, selector: #selector(windowCovered), name: name, object: nil) }
        }
        tellSeen()
    }

    @objc private func windowCovered() { tellSeen() }

    /// The app is hidden, or the window minimized or all under others: nobody sees the list.
    private var isCovered: Bool {
        guard let window else { return true }
        return NSApplication.shared.isHidden || window.isMiniaturized || (window.isVisible && !window.occlusionState.contains(.visible))
    }

    private func tellSeen(again: Bool = false) {
        let now = !isCovered && !scroll.isHidden && !isHiddenOrHasHiddenAncestor
        guard now != seen || again else { return }
        seen = now
        onSeen?(now)
    }

    private func repaintLines() {
        switchRow.select(switchRow.chosen)
        head.paint()
        list.repaintWorkLines()
    }

    /// The Files page's buttons, in the head at the right of the name.
    public func setFilesActions(_ view: NSView) { filesHead.hold(view) }

    /// The Files view (the explorer and Changes, with their header and foot), held for the Files
    /// mode, under the head in words and over the changes line (plan 38 phase D).
    public func setFiles(_ view: NSView) {
        files?.removeFromSuperview()
        filesStack.removeFromSuperview()
        files = filesStack
        filesStack.orientation = .vertical
        filesStack.alignment = .leading
        filesStack.spacing = 0
        filesStack.setViews([filesHead, view, changesLine], in: .top)
        for part in [filesHead, view, changesLine] as [NSView] {
            part.widthAnchor.constraint(equalTo: filesStack.widthAnchor).isActive = true
        }
        view.setContentHuggingPriority(.init(1), for: .vertical)
        filesStack.setCustomSpacing(UILooks.pt(W.Changes.marginTop), after: view)
        changesLine.isHidden = true
        changesLine.onPress = { [weak self] in self?.onShowChanges?() }
        filesStack.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(filesStack)
        NSLayoutConstraint.activate([
            filesStack.topAnchor.constraint(equalTo: content.topAnchor),
            filesStack.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            filesStack.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            filesStack.bottomAnchor.constraint(equalTo: content.bottomAnchor),
        ])
        arrange()
    }

    /// Files' head: where it is, in words ("kite-fix", "task of cadex · against main").
    public func setFilesHead(title: String, detail: String) { filesHead.say(title, detail) }

    /// "N changes · see" at the end of the tree; none with no change or while Changes shows.
    public func setChanges(count: Int, showingChanges: Bool) {
        changesLine.say(count)
        changesLine.isHidden = count == 0 || showingChanges
    }

    private var clipWatch: NSObjectProtocol?
    private var themeWatch: NSObjectProtocol?

    /// For tests.
    var filesShown: Bool { !filesStack.isHidden && filesStack.superview != nil }
    var filesHeadSaid: String { filesHead.said }
    var changesSaid: String { changesLine.isHidden ? "" : changesLine.said }
}

/// The list's clip, laid from the top.
private final class WorkClip: NSClipView {
    override var isFlipped: Bool { true }
}
