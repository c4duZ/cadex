import Agents
import AppKit
import StateGlyph
import Worktrees
import Menus
import StatusBar
import GitHistory
import Home
import CommandPalette
import Editor
import Explorer
import Markdown
import Memory
import Preview
import Search
import Settings
import Shortcuts
import SourceControl
import Projects
import Tabs
import Themes
import UILooks

/// One window (docs/spec/workspace.md): its workspace folder, projects and
/// tabs, explorer, search and git, and its own commands, which the menu and
/// the shortcuts run while it has the focus. ⌘N makes another; only the
/// main one (opened with the app) saves its projects.
@MainActor
final class WindowSession: NSObject, NSWindowDelegate {
    let window: NSWindow
    let commands = CommandRegistry()
    var menu: CommandMenu?
    /// The project a right click in the rail chose, for the command its menu runs next (plan 36 B).
    var projectTarget: String?
    /// The Edit project sheet while it shows (its lit line follows the sidebar).
    weak var editSheet: FrameSheet?
    /// The app menu for this window's commands, set when it is key.
    private(set) var mainMenu: NSMenu?
    var palette: CommandPaletteController?
    var projects: ProjectsController?
    /// The shown project's tabs: every command acts on these.
    var tabs: TabsController? { projects?.active }
    var workspace: WorkspaceView?
    let folder: WorkspaceFolder
    /// The window the app opened with: its projects are saved and restored.
    let isMain: Bool
    unowned let app: AppDelegate
    var explorer: ExplorerController?
    var search: SearchController?
    var opener: FileOpener?
    var markdown: MarkdownController?
    /// The Esc of the pages (`PageWiring.swift`).
    var pageKeys: Any?
    var git: SourceControlController?
    /// The focused terminal's folder last seen, and whether the tree follows
    /// it (FolderFollow.swift).
    var lastTerminalFolder: String?
    var followTerminal = true
    /// The status bar's Terminals item (StatusBarWiring.swift).
    var terminalsLabel: StatusLabel?
    /// The status bar's Project, keep-awake and update items (StatusBarItems.swift).
    var projectLabel: StatusLabel?
    var lastBranch: SourceControlController.Branch?
    var keepAwakeLabel: StatusLabel?
    var updateLabel: StatusLabel?
    var terminalsItem: StatusItem?
    /// The work's tree: the tasks of each project, listed by git off the main thread, and the
    /// worktrees' watch (TreeWiring.swift).
    var treeTasks: [String: [TaskWorktree]] = [:]
    /// The files with a change (the git marks), for Files' "N changes · see" (plan 38 phase D).
    var changedFiles = 0
    /// Each project's branch, read with its tasks (not on every redraw: review of 2026-11-17).
    var treeBranches: [String: String] = [:]
    var treeWatch: UUID?
    /// Each project's repository, for the robot's sessions (BotsWiring.swift); read with its tasks.
    var treeRepositories: [String: String] = [:]
    var botsWatch: UUID?
    /// The robot's repositories with no project here that the owner folded.
    var foldedBots: Set<String> = []
    var treeObserver: NSObjectProtocol?
    /// The newest list asked: an older one that comes back later is dropped.
    var treeLoad = 0
    /// The project folders the tasks were last listed for: a switch alone lists nothing.
    var treeFolders: [String] = []
    /// A redraw is on its way: changes in a burst (a title, a status) make one.
    var treeRefreshPending = false
    /// Each task's lines added and removed against its start, counted off the main thread.
    var treeTallies: [String: (added: Int, removed: Int)] = [:]
    /// Each task's state and since when (the row's age), and the tasks changed while not looked at
    /// (the name in bold).
    var treeStates: [String: (state: GlyphState, since: Date)] = [:]
    var treeUnread: Set<String> = []
    /// A count of the diffs is on its way: an agent's statuses in a burst make one.
    var treeTallyTimer: Timer?
    /// The rows' age moves on by itself: a redraw a minute.
    var treeClock: Timer?
    /// The pane headers' agent details (PaneHeaderWiring.swift): the agent notice and the minute clock.
    var paneHeaderObserver: NSObjectProtocol?
    var paneHeaderClock: Timer?
    /// The title bar's account follows the usage files as a session writes them: it read them only
    /// every 60 s and on a focus change, and stayed on an old number (the owner, 2026-12-15).
    var titleUsageWatch: UUID?
    /// The history read while a project's page shows (ProjectPageWiring.swift).
    var projectPageHistory: UUID?
    /// Each project's memory pages, read with its page (plan 34 E): the sections list them at each key.
    var projectMemory: [String: [MemoryPage]] = [:]
    /// The terminal drawer, made on its first show (DrawerWiring.swift).
    var drawer: DrawerView?
    /// The status bar items' cards (StatusBarCards.swift), kept while the window is.
    var statusCards: [HoverCard] = []
    /// The listening ports with their process (the Ports card), read with `ports`.
    var listeners: [(port: UInt16, pid: Int32)] = []
    /// The folder card's sizes, measured when it opens (StatusBarMoreCards.swift).
    var folderSizes: (folder: String, total: UInt64, largest: [(name: String, bytes: UInt64)])?
    var measuringFolder: String?
    var folderCard: HoverCard?
    /// The New Task sheet while it shows (NewTaskWiring.swift).
    var newTaskSheet: NewTaskSheet?
    /// The home screen while shown, and its choices (HomeWiring.swift).
    var home: HomeView?
    var homeChoice = HomeChoice()
    /// The status bar's Agent usage item, for the theme's colors.
    weak var usageStrip: AgentUsageStrip?
    /// The bell's popover (AgentsAttention.swift).
    let bellPanel = AnchoredPanel()
    /// The bell's popover content (AgentsAttention.swift), for its sub-tab.
    weak var bellContent: AgentAttentionView?
    /// The Ports item's label and what it last read (SSHWiring.swift).
    weak var portsLabel: StatusLabel?
    var ports: [UInt16] = []
    /// The Docker context each terminal was told to use (plan 23,
    /// machines.docker-context), by terminal; the status bar shows the focused one's.
    var dockerContexts: [ObjectIdentifier: String] = [:]
    weak var dockerLabel: StatusLabel?
    weak var dockerItem: StatusItem?
    var portsCard: HoverCard?
    /// The Memory page (MemoryPageWiring.swift) and its History watch,
    /// held only while the page shows.
    weak var memoryPage: MemoryView?
    var memoryHistoryWatch: UUID?

    var settings: SettingsBridge { app.settings }

    init(app: AppDelegate, folder: WorkspaceFolder, isMain: Bool) {
        self.app = app
        self.folder = folder
        self.isMain = isMain
        window = Self.makeWindow()
        super.init()
        window.delegate = self
        // Cadex's full screen (CadexWindow): the window's buttons and the toolbar go and come back.
        NotificationCenter.default.addObserver(self, selector: #selector(ownFullScreenChanged),
                                               name: CadexWindow.ownFullScreenDidChange, object: window)
        setUpCommands()
        connectWindow()
        let current = settings.store.settings
        applyExplorer(current.explorer)
        applyMarkdown(current.markdown)
        let looks = current.appearance
        applyLooks(SettingsBridge.looks(looks, plain: ThemeStore.shared.isHighContrast))
        startProjects()
        startPaneHeaders()
        startAccountSwitch()
    }

    /// The title area is the app's (fullSizeContentView, transparent title
    /// bar); an empty compact toolbar makes it 38 points tall with the window
    /// buttons centered in it.
    private static func makeWindow() -> NSWindow {
        let window = CadexWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1100, height: 700),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered, defer: false)
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.toolbar = NSToolbar()
        window.toolbarStyle = .unifiedCompact
        // Room for the window buttons, the bar's group, one tab and a
        // terminal of a few columns; 600 pt felt like a wall (2026-10-19).
        window.minSize = NSSize(width: 480, height: 300)
        window.title = "Cadex"
        // A window made in code frees itself on close by default, leaving
        // self.window dangling; applicationShouldTerminate then crashed
        // reading it (EXC_BAD_ACCESS, crash reports of 2026-10-19).
        window.isReleasedWhenClosed = false
        return window
    }

    /// The opener, the shell view and the links between the features.
    private func connectWindow() {
        let opener = FileOpener(tabs: { [weak self] in self?.tabs },
                                every: { [weak self] in self?.projects?.projects.map(\.tabs) ?? [] },
                                opensBeside: { [weak self] in self?.settings.opensBeside ?? true })
        opener.onEditorOpened = { [weak self] document in self?.markdown?.attach(document) }
        opener.runCommand = { [weak self] id in self?.commands.run(id) ?? false }
        opener.runCommandWith = { [weak self] id, arguments in
            guard let self else { return false }
            if case .ok = self.commands.run(id, request: CommandRequest(arguments: arguments, folder: self.folder.root)) { return true }
            return false
        }
        opener.onReview = { [weak self] request in self?.openReview(diff: request) }
        opener.onPickElement = { [weak self] delivery in
            let driving = delivery.agentTerminal.flatMap { key in self?.app.locate { AppDelegate.key($0) == key }?.terminal }
            return ElementPickDelivery.deliver(delivery, tabs: self?.tabs, toClipboard: self?.settings.picksToClipboard ?? false, driving: driving)
        }
        opener.picksScreenshot = { [weak self] in self?.settings.picksScreenshot ?? true }
        // A web preview takes the sidebar's room: it slides away (the owner, 2026-11-20); the top bar
        // stays (2026-12-03). The saved choice stays, so the next launch keeps the owner's.
        opener.onPreviewOpened = { [weak self] in
            guard let workspace = self?.workspace else { return }
            if workspace.inspectorVisible { workspace.setInspector(visible: false) }
        }
        self.opener = opener
        guard let explorer, let git else { return }
        explorer.openFile = { [weak opener] path in opener?.open(path) }
        explorer.openFileAs = { [weak opener] path, beside in opener?.open(path, beside: beside) }
        explorer.onFolderChange = { [weak self, weak opener] folders in
            opener?.foldersChanged(folders)
            self?.git?.diskChanged(folders)
            self?.reviewsDiskChanged(folders)
            AuthorshipHub.diskChanged(folders)
        }
        startTree()
        let workspace = WorkspaceView(explorer: explorer, sidebar: makeSidebar(), rail: makeStrip(), inspector: makeInspector(explorer: explorer, git: git)) { [weak self] id in self?.commands.run(id) }
        window.contentView = workspace
        self.workspace = workspace
        workspace.inspector.reorder(settings.store.settings.inspector.order)
        workspace.titleBar.newMenu = { [weak self] in self?.newTabMenu() ?? [] }
        workspace.titleBar.placeMenu = { [weak self] in self?.placeMenu() ?? [] }
        showLocation(folder.root)
        showPanelFolder(folder.root)
        applyInspector(settings.store.settings.inspector)
        // A window opened later shows what already needs you, not only the next change.
        workspace.onSidebarShown = { [weak self] _ in self?.drawQueue() }
        drawQueue()
        workspace.statusBar.onNavigate = { [weak self] folder in self?.tabs?.activeTerminal?.changeDirectory(to: folder) }
        setUpStatusBar(workspace.statusBar, git: git)
        // The account up top opens the accounts card on hover, as the status bar's usage does.
        // The accounts card of the approved proposal (2026-11-18), the status bar's own; the old block
        // card came back with the account on 2026-11-20 and the owner asked for this one.
        var accountCard: HoverCard?
        accountCard = HoverCard(over: workspace.titleBar.accountView, below: true) { [weak self] in
            AgentAccountsCard.make(chosen: self?.shownAccountDir(), inSession: self?.focusedRunsAgent() ?? false, launch: { self?.chooseFromCard($0); accountCard?.close() }, run: { _ = self?.commands.run($0) }, close: { accountCard?.close() })
        }
        if let accountCard { statusCards.append(accountCard) }
        titleUsageWatch = AgentUsageController.shared.watch { [weak self] in self?.refreshTitleAccount() }
        // After the status bar's items exist: they show keep-awake and the update (review of
        // 2026-11-17: before, a new window drew them in the wrong state).
        showPower()
        showUpdate()
        explorer.revealSidebar = { [weak workspace] in workspace?.showInspector("files") }
        git.onOpenFile = { [weak opener] path, beside in opener?.open(path, beside: beside) }
        wireChanges(git)
        git.onOpenDiff = { [weak opener] request, beside in opener?.openDiff(request, beside: beside) }
        git.onMarks = { [weak self, weak explorer] marks in
            explorer?.gitMarks = marks
            self?.changedFiles = marks.count
            self?.showChangesLine()
        }
        startPageKeys()
        startPerfHooks()
    }

    /// Whether a terminal in any project of this window runs a program.
    var hasRunningProgram: Bool { projects?.projects.contains { $0.tabs.hasRunningProgram } ?? false }

    /// The menu and the shortcut labels from the keymap in effect.
    func applyKeymap(_ keymap: Keymap) {
        let menu = CommandMenu(registry: commands) { keymap.combo(for: $0)?.menuKeyEquivalent }
        mainMenu = menu.build()
        self.menu = menu
        workspace?.inspector.setShortcut(app.keymapLabel("view.toggle-sidebar"))
    }

    // MARK: Settings, from SettingsBridge through the app

    func applyExplorer(_ prefs: Settings.Explorer) {
        explorer?.showHidden = prefs.showHidden
        followTerminal = prefs.followTerminal
        search?.setRoot(folder.root, showHidden: prefs.showHidden)
    }

    func applyMarkdown(_ prefs: Settings.Markdown) {
        markdown?.opensRendered = prefs.openAs == "rendered"
    }

    func applyLooks(_ looks: WindowBackdrop.Looks) {
        workspace?.setLooks(looks)
        (window as? CadexWindow)?.usesOwnFullScreen = looks.ownFullScreen
    }

    // MARK: Opening things

    /// A preview tab for `url` (empty: a blank one); the tab already showing
    /// that address is reloaded instead (docs/spec/preview.md).
    func openPreview(_ url: String, beside: Bool? = nil) {
        opener?.openPreview(url, beside: beside)
    }

    /// Folders and files given at launch (command line) or dropped on the
    /// Dock icon: a folder becomes the workspace; a file opens in a tab,
    /// its folder becoming the workspace when it is outside the current one.
    func openLaunchItems(_ paths: [String]) {
        var isFolder: ObjCBool = false
        let existing = paths.filter { FileManager.default.fileExists(atPath: $0, isDirectory: &isFolder) }
        let folders = existing.filter { FileManager.default.fileExists(atPath: $0, isDirectory: &isFolder) && isFolder.boolValue }
        if let first = folders.first { folder.open(first) }
        for file in existing where !folders.contains(file) {
            let real = FileOpener.canonical(file)
            if !real.hasPrefix(folder.root + "/") { folder.open((real as NSString).deletingLastPathComponent) }
            opener?.open(real)
        }
    }

    // MARK: NSWindowDelegate

    func windowDidBecomeKey(_ notification: Notification) {
        app.sessionBecameKey(self)
    }

    /// In full screen macOS puts the toolbar in a band of its own over the
    /// content, which covered the title bar the app draws: the bar showed
    /// empty (owner, 2026-10-19). The (empty) toolbar goes while in full
    /// screen; the title bar view moves to the edge (TitleBarView).
    /// Since 2026-11-30 the bar follows AppKit's title area there instead (WorkspaceFullScreenRow).
    func windowWillEnterFullScreen(_ notification: Notification) {
        // As the bar will be: shown with it open (it keeps AppKit's title area on screen), hidden up.
        window.toolbar?.isVisible = !(workspace?.topBarCollapsed ?? false)
        workspace?.fullScreenRow.willEnter(window)
    }

    func windowDidEnterFullScreen(_ notification: Notification) {
        workspace?.applyTopBarToWindow()
        // One turn later: AppKit finishes its own work after this call (Chromium's notes).
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.workspace?.fullScreenRow.didEnter(self.window)
        }
    }

    func windowWillExitFullScreen(_ notification: Notification) {
        workspace?.fullScreenRow.willExit(window)
    }

    @objc private func ownFullScreenChanged() {
        workspace?.stopMenuBarFollow()
        workspace?.updateTopTracking()
        workspace?.applyTopBarToWindow()
    }

    func windowDidExitFullScreen(_ notification: Notification) {
        workspace?.fullScreenRow.didExit(window)
        // The top bar gone with the sidebar keeps the toolbar off too (WorkspaceView.collapseTopBar).
        window.toolbar?.isVisible = !(workspace?.topBarCollapsed ?? false)
        workspace?.applyTopBarToWindow()
    }

    /// The tabs ask before closing over a running program; close() after
    /// the confirmation does not come back here.
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        guard let projects else { return true }
        projects.saveNow()
        return projects.shouldCloseAll(then: { sender.close() })
    }

    /// Its shells end with it: with another window open the app goes on.
    func windowWillClose(_ notification: Notification) {
        // What this window watched lets go: the tree's tasks, the bar's items.
        if let treeWatch { WorktreesController.shared.stop(treeWatch) }
        watchBots(false)
        if let treeObserver { NotificationCenter.default.removeObserver(treeObserver) }
        treeClock?.invalidate()
        if let pageKeys { NSEvent.removeMonitor(pageKeys) }
        if let paneHeaderObserver { NotificationCenter.default.removeObserver(paneHeaderObserver) }
        paneHeaderClock?.invalidate()
        if let titleUsageWatch { AgentUsageController.shared.stop(titleUsageWatch) }
        treeTallyTimer?.invalidate()
        workspace?.statusBar.stopReading()
        bellPanel.close()
        projects?.closeAll()
        app.sessionClosed(self)
    }
}
