import AppKit
import Icons
import Menus
import Strings
import Terminal

/// The tabs of a window: opening, closing, switching, renaming and
/// reordering (docs/spec/tabs.md). Its actions are commands (TabCommands).
@MainActor
public final class TabsController {
    public let view: TabsView
    /// The tab strip, for the window's title bar.
    public let bar = TabBarView()
    /// The active tab, its focused pane or that pane's folder changed: the
    /// status bar follows.
    public var onActiveChange: (() -> Void)?
    /// "Abrir no preview" was clicked in a terminal, for a local address.
    public var onOpenPreview: ((String) -> Void)?
    /// A terminal opens a file in the app (a pasted image's tag): the path
    /// and beside, in a new tab, or nil for the setting.
    public var onOpenFile: ((String, Bool?) -> Void)?
    /// Anything the snapshot holds changed (tabs, panes, folders, titles):
    /// the spaces save it.
    public var onStateChange: (() -> Void)?
    /// The right click's menu on a tab, built by the app from commands
    /// (rename, color, close), for the tab already selected.
    public var contextMenu: (() -> [MenuEntry])?
    /// A terminal tab's discreet sign after its title (the memory paused, plan 35 I); the app says.
    public var markOf: ((TerminalView) -> Icon?)?
    /// A right click on a group's item in the bar (a task's, plan 36 D): the app's menu for it.
    public var groupMenu: ((String) -> [MenuEntry])?
    /// Runs a command by id: the pane headers' buttons (ADR 0005).
    public var runCommand: ((String) -> Bool)?
    /// The group of a folder (a task's worktree, else the project): the bar shows the active
    /// tab's group only (TabsGroups.swift); nil shows every tab.
    public var groupOf: ((String?) -> String)?
    /// The items a group's bar ends with (TabsGroups.swift).
    public var extrasOf: ((String) -> [TabsExtra])?
    /// New tabs' panes flat (TabsLanes.plainPanes).
    var plainDefault = false
    /// Each second while a command shows "running N s": the tree's note moves too.
    public var onCommandTick: (() -> Void)?
    /// The pane header's "+" menu, built by the app from commands.
    public var paneMenu: (() -> [MenuEntry])?
    /// The last tab closed. Without it, the window closes (one space).
    public var onEmpty: (() -> Void)?
    /// Whether these tabs are the ones in the window. Spaces keep the
    /// others alive but hidden: they must not retitle the window or take
    /// the keyboard.
    public var isShown = true
    /// The main window's tabs: with terminal.keepSessions their terminals
    /// live in the terminal daemon and outlive the app (plan 19 phase E2).
    public var keepsSessions = false
    var list = TabList()
    var tabs: [Int: Tab] = [:]
    var nextId = 1
    var nextPane = 1
    /// The tabs under "» N" now (TabsBarOverflow.swift).
    var overflowHidden: [Int] = []
    /// Terminals by their last focus, newest first (TabsTerminals.swift).
    var recentTerminals: [ObjectIdentifier] = []
    weak var window: NSWindow?
    let home = NSHomeDirectory()
    /// Coalesces title refreshes while output streams in.
    private var titleRefreshPending = false

    public init(window: NSWindow) {
        self.window = window
        view = TabsView(frame: window.contentView?.bounds ?? .zero)
        bar.onSelect = { [weak self] id in
            guard let self else { return }
            if id == Self.overflowItem { return self.showOverflow() }
            if id <= extraItemBase {
                let extras = self.extraItems
                guard extras.indices.contains(extraItemBase - id) else { return }
                let extra = extras[extraItemBase - id]
                // A group's item goes to its tabs; the others run their command (plan 36 D).
                if let group = extra.group { self.enterGroup(group) } else { _ = self.runCommand?(extra.command) }
                return
            }
            self.select(id)
        }
        bar.onClose = { [weak self] id in if id > extraItemBase { self?.closeTab(id) } }
        // The bar's width changed: as many tabs as fit, the rest under "» N" (plan 36 D).
        bar.onResize = { [weak self] in
            guard let self else { return }
            let items = self.barItems()
            if items != self.bar.items { self.bar.items = items }
        }
        bar.onRename = { [weak self] in self?.rename($0) }
        bar.onContextMenu = { [weak self] id, point in
            guard let self else { return }
            var entries: [MenuEntry] = []
            if id > extraItemBase {
                entries = self.contextMenu?() ?? []
            } else if self.extraItems.indices.contains(extraItemBase - id), let group = self.extraItems[extraItemBase - id].group, !group.isEmpty {
                // A task's item: the app's menu for that task (plan 36; the tree's menu until then).
                entries = self.groupMenu?(group) ?? []
            }
            guard !entries.isEmpty else { return }
            PopupMenu.show(entries, at: point, in: self.bar)
        }
        bar.onStyleChange = { [weak self] in self?.refreshHeaders() }
        bar.onMove = { [weak self] id, index in
            guard id > extraItemBase else { return }
            self?.moveShown(id, to: index)
            self?.refreshBar()
        }
    }

    /// The focused pane's terminal in the active tab, if it is one.
    public var activeTerminal: TerminalView? { activeTab?.focused.terminal }
    var activeTab: Tab? { list.active.flatMap { tabs[$0] } }
    public var count: Int { list.order.count }

    // MARK: Opening and switching

    /// ⌘T: a terminal in `cwd`, or in the active terminal's folder, or home.
    public func newTab(cwd: String? = nil) {
        let terminal = makeTerminal(cwd: cwd)
        addTab(.terminal(terminal))
    }

    /// A new tab with one pane, right of the active one, and selects it.
    func addTab(_ content: Pane) {
        let pane = nextPane
        nextPane += 1
        let tab = Tab(id: nextId, pane: pane, content: content)
        nextId += 1
        add(tab)
        wire(content, pane: pane, in: tab)
        list.insert(tab.id)
        showActive()
    }

    func add(_ tab: Tab) {
        tabs[tab.id] = tab
        tab.layout.plain = plainDefault
        tab.onLayoutChange = { [weak self] in self?.onStateChange?() }
        wireHeaders(tab)
    }

    /// The folder new terminals start in: the focused pane's (a terminal's
    /// folder, or a document's file's).
    private var activeFolder: String? { activeTab?.focused.folder }

    /// A terminal in `cwd`, or in the active terminal's folder, or home
    /// when that folder is gone (docs/spec/tabs.md, casos de borda).
    /// `keptID`: the daemon's name of a saved pane's shell, to take back.
    func makeTerminal(cwd: String?, keptID: String? = nil) -> TerminalView {
        let folder = cwd ?? activeFolder ?? home
        let start = FileManager.default.fileExists(atPath: folder) ? folder : home
        return TerminalView(frame: view.bounds, cwd: start, keep: keepsSessions, keptID: keptID)
    }

    // MARK: Panes

    /// ⌘D (right) and ⌘⇧D (down): a new pane in the same folder, focused.
    func split(_ axis: PaneTree.Axis) {
        guard let tab = activeTab, tab.canSplit(axis: axis) else {
            NSSound.beep()
            return
        }
        split(tab, axis: axis, with: .terminal(makeTerminal(cwd: tab.focused.folder)))
    }

    /// Splits `tab`'s focused pane; `content` goes into the new one, focused.
    func split(_ tab: Tab, axis: PaneTree.Axis, with content: Pane) {
        let pane = nextPane
        nextPane += 1
        tab.split(axis: axis, pane: pane, content: content)
        wire(content, pane: pane, in: tab)
        refreshBar()
    }

    /// ⌘] and ⌘[.
    public func focusPane(step: Int) {
        guard let tab = activeTab, let next = tab.tree.cycling(from: tab.focusedPane, by: step) else { return }
        tab.focus(next)
        refreshBar()
    }

    /// ⌘ + arrow (TabsMosaic.swift: only with a pane on that side).
    func focusPane(_ direction: PaneTree.Direction) {
        guard let tab = activeTab,
              let next = tab.tree.neighbor(of: tab.focusedPane, direction, in: tab.layout.bounds)
        else { return }
        tab.focus(next)
        refreshBar()
    }

    public var activePaneCount: Int { activeTab?.tree.leaves.count ?? 0 }

    /// The active tab's work color (tab.set-color); the app paints the
    /// window's accent with it over the project's (plan 15, phase D).
    public var activeColor: String? { activeTab?.color }

    public func setActiveColor(_ name: String?) {
        activeTab?.color = name
        refreshBar()
    }

    func select(_ id: Int) {
        list.select(id)
        showActive()
    }

    /// ⌘1 to ⌘9.
    public func select(position: Int) {
        let shown = shownIDs
        guard position >= 1, position <= shown.count else { return }
        let id = shown[position - 1]
        select(id)
    }

    /// The next or previous tab of the bar, going round (⇧⌘] and ⇧⌘[, as Safari, Terminal and
    /// every Mac app with tabs; only most-recent-use was there: UX audit, 2026-11-18).
    public func selectAdjacent(step: Int) {
        let shown = shownIDs
        guard shown.count > 1 else { return }
        let here = shown.firstIndex { $0 == activeTab?.id } ?? 0
        select(shown[(here + step + shown.count) % shown.count])
    }

    /// Ctrl+Tab.
    public func selectPreviouslyUsed() {
        if let id = list.previouslyUsed { select(id) }
    }

    /// Leaving a page (the board): the tab used before, else any other tab.
    public func goBack() {
        if let id = list.backTo { select(id) }
    }

    /// Ctrl+Shift+Tab.
    public func selectLeastRecentlyUsed() {
        if let id = list.leastRecentlyUsed { select(id) }
    }

    func showActive() {
        guard let tab = activeTab else { return }
        view.show(tab.view, banner: tab.banner)
        if isShown { tab.focusContent() }
        refreshBar()
    }

    func wire(_ content: Pane, pane: Int, in tab: Tab) {
        switch content {
        case .terminal(let terminal): wire(terminal, pane: pane, in: tab)
        case .document(let document): wire(document, pane: pane, in: tab)
        }
    }

    /// A click anywhere in a document gives its pane the focus, as a
    /// terminal's onFocus does (plan 8): the recognizer sees the press
    /// first and lets it through, so text selection and links still work.
    private func wire(_ document: TabDocument, pane: Int, in tab: Tab) {
        document.onChange = { [weak self] in self?.refreshBar() }
        document.view.gestureRecognizers.filter { $0 is PanePressRecognizer }.forEach(document.view.removeGestureRecognizer)
        let press = PanePressRecognizer()
        press.onPress = { [weak self, weak tab, weak document] in
            guard let tab else { return }
            if tab.focusedPane != pane {
                tab.noteFocus(pane)
                self?.refreshBar()
            }
            // The glow and the keyboard go together: a press on a part of the document that takes no
            // keyboard (the preview's page strip, its bar, the empty canvas) moved the glow and left
            // the keys in the terminal (the owner, 2026-12-15: back to the preview, the keys still
            // went to the terminal); a click back on that terminal, already holding the keyboard,
            // said no focus change, and the glow stayed stuck on the preview.
            guard let document, let window = document.view.window else { return }
            let holder = (window.firstResponder as? NSView).map { $0.isDescendant(of: document.view) } ?? false
            if !holder { document.focus() }
        }
        document.view.addGestureRecognizer(press)
    }

    private func wire(_ terminal: TerminalView, pane: Int, in tab: Tab) {
        // The shell exited by itself: nothing to ask, the pane just goes.
        terminal.onShellExit = { [weak self, weak tab] in
            guard let tab else { return }
            self?.removePane(pane, from: tab)
        }
        terminal.onActivity = { [weak self] in self?.scheduleTitleRefresh() }
        terminal.onOpenPreview = { [weak self] url in self?.onOpenPreview?(url) }
        terminal.runCommand = { [weak self] id in self?.runCommand?(id) ?? false }
        terminal.onOpenFile = { [weak self] path, beside in self?.onOpenFile?(path, beside) }
        terminal.onProgramTitle = { [weak self] _ in self?.refreshBar() }
        terminal.onAgentStatus = { [weak self] in self?.refreshBar() }
        terminal.onFocus = { [weak self, weak tab, weak terminal] in
            tab?.noteFocus(pane)
            if let terminal { self?.noteFocus(terminal) }
            self?.refreshBar()
        }
    }

    // MARK: Titles

    private func scheduleTitleRefresh() {
        guard !titleRefreshPending else { return }
        titleRefreshPending = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            self?.titleRefreshPending = false
            self?.refreshBar()
        }
    }

    func refreshBar() {
        bar.items = barItems()
        armCommandClock()
        activeTab?.layout.refreshHeaders()
        onStateChange?()
        guard isShown else { return }
        if let document = activeDocument {
            window?.title = document.title
            onActiveChange?()
            return
        }
        let program = activeTerminal?.programTitle ?? ""
        window?.title = program.isEmpty ? (activeTab?.title(home: home) ?? "Cadex") : program
        onActiveChange?()
    }

    /// A tab in the strip, titled and iconed by its focused pane.
    func barItem(_ tab: Tab) -> TabBarView.Item {
        let title = tab.title(home: home)
        guard let document = tab.focused.document else {
            let terminal = tab.focused.terminal
            return TabBarView.Item(id: tab.id, title: title, active: tab.id == list.active,
                                   tip: TabAgentTitle.tip(terminal?.agentStatus, folder: terminal?.currentDirectory.map(shortPath),
                                                         hibernated: terminal?.isHibernated ?? false),
                                   state: TabCommandLooks.state(of: tab),
                                   unseen: terminal?.agentFinishedUnseen ?? false,
                                   mark: terminal.flatMap { markOf?($0) })
        }
        return TabBarView.Item(id: tab.id, title: title, active: tab.id == list.active,
                               tip: document.identity.hasPrefix("/") ? shortPath(document.identity) : nil)
    }

    /// The home folder as ~, as the shell writes it.
    private func shortPath(_ path: String) -> String {
        path == home || path.hasPrefix(home + "/") ? "~" + path.dropFirst(home.count) : path
    }

    /// "Renomear aba": empty goes back to the folder name.
    public func renameActive() {
        if let id = list.active { rename(id) }
    }

    func rename(_ id: Int) {
        guard let tab = tabs[id], let window else { return }
        let alert = NSAlert()
        alert.messageText = T("Rename tab", "Renomear aba")
        alert.informativeText = T("Leave empty to go back to the folder name.", "Deixe vazio para voltar ao nome da pasta.")
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
        field.stringValue = tab.customTitle ?? ""
        field.placeholderString = tab.title(home: home)
        alert.accessoryView = field
        alert.addButton(withTitle: T("Rename", "Renomear"))
        alert.addButton(withTitle: T("Cancel", "Cancelar")).keyEquivalent = "\u{1B}"
        alert.window.initialFirstResponder = field
        alert.beginSheetModal(for: window) { [weak self] response in
            MainActor.assumeIsolated {
                guard response == .alertFirstButtonReturn else { return }
                let name = field.stringValue.trimmingCharacters(in: .whitespaces)
                tab.customTitle = name.isEmpty ? nil : name
                self?.refreshBar()
            }
        }
    }

    /// A document tab's icon from its identity: a file by its type and
    /// color, as in the explorer (owner, 2026-10-19: the tabs had one icon
    /// for every document); the git history and web pages by their kind.
    /// The file's Material drawing, when it has one (docs/adr/0011).
    static func tabImage(for identity: String) -> NSImage? {
        guard !identity.hasPrefix("history:"), !identity.hasPrefix("preview:") else { return nil }
        return FileIcons.image(forFileNamed: (identity as NSString).lastPathComponent)
    }

    static func tabIcon(for identity: String) -> (Icon, NSColor?) {
        if identity.hasPrefix("history:") { return (.gitCommit, nil) }
        if identity.hasPrefix("preview:") { return (.globe, nil) }
        // A path, or a diff ("diff:work:/repo/file"): the file's own name.
        let name = (identity as NSString).lastPathComponent
        return (FileIcons.icon(forFileNamed: name), FileIcons.color(forFileNamed: name))
    }
}
