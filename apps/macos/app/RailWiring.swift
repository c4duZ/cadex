import AppKit
import Agents
import Inspector
import CommandPalette
import Orchestration
import Preview
import Projects
import Sidebar
import Strings
import StateGlyph
import Terminal
import Themes

extension WindowSession {
    /// The sidebar (docs/adr/0039-sidebar-with-work-and-files.md; plan 38 phase B): the Work list
    /// from what is open now; a project's click goes to its last place, a place's to its tabs; the
    /// caret folds; the right click is the project's menu (the rail's, plan 36).
    func makeSidebar() -> WorkSidebarView {
        let sidebar = WorkSidebarView { [weak self] id in _ = self?.commands.run(id) }
        sidebar.onPickProject = { [weak self] folder in self?.pickProject(folder) }
        // The project's page, by its icon on the line (the name goes to the terminals).
        sidebar.onOpenProjectPage = { [weak self] folder in
            guard !Self.isLoose(folder), !folder.hasPrefix(Self.botProject) else { return }
            self?.pickProject(folder)
            _ = self?.commands.run("project.show-overview")
        }
        sidebar.onSeen = { [weak self] seen in self?.watchBots(seen) }
        sidebar.onPickPlace = { [weak self] folder in self?.pickPlace(folder) }
        // An agent's web pages, under its terminal (AgentPages.swift).
        sidebar.onPickPage = { [weak self] id in self?.app.toggleAgentPage(id) }
        sidebar.onClosePage = { [weak self] id in _ = self?.commands.run("preview.close-agent-page", request: CommandRequest(arguments: ["page": id], folder: "")) }
        sidebar.peekPage = { id in AgentPageKey(id: id).flatMap(AgentPreviewTabs.page).map { AgentPagePeek($0) } }
        sidebar.onClearPlace = { [weak self] line in self?.clearBotLine(line) }
        sidebar.onToggle = { [weak self] folder in self?.toggleProject(folder) }
        sidebar.menuFor = { [weak self] folder in folder.hasPrefix(Self.botProject) ? [] : self?.railMenu(folder) ?? [] }
        // A task's terminal: the task's menu (status, remove…), found by the terminal's folder.
        sidebar.menuForPlace = { [weak self] id in
            guard let self else { return [] }
            let key = id.hasPrefix(Self.terminalPlace) ? String(id.dropFirst(Self.terminalPlace.count)) : nil
            let terminal = key.flatMap { key in (self.projects?.projects ?? []).flatMap(\.tabs.allTerminals).first { AppDelegate.key($0) == key } }
            guard let task = key == nil ? id : self.taskFolder(containing: terminal?.currentDirectory) else { return [] }
            return self.treeMenu(task: task)
        }
        sidebar.onPickRecent = { [weak self] folder in self?.homeOpen(folder) }
        sidebar.onDropImage = { [weak self] folder, url in self?.dropProjectImage(folder, url) }
        sidebar.onShowChanges = { [weak self] in _ = self?.commands.run("git.show") }
        // Dragged: the order kept in projects.json, as the rail's (plan 36 E); pinned does not change.
        sidebar.onMove = { [weak self] folder, order in
            guard let self, let projects = self.projects else { return }
            projects.arrange(order, moved: folder, pinned: projects.isPinned(folder))
            self.drawRail()
        }
        sidebar.onMode = { [weak self] mode in
            _ = self?.commands.run(mode == .work ? "sidebar.show-work" : "sidebar.show-files")
        }
        return sidebar
    }

    /// The projects as the sidebar lists them: the pinned first in their order, then the open ones
    /// not pinned; the home folder's terminals are no project (plan 36). Each with main and its
    /// tasks, their states and terminals, and how many of its agents wait on you.
    func sidebarModel() -> [WorkProject] {
        let all = (projects?.projects ?? []).filter { !Self.isLoose($0.folder) }
        let ordered = all.filter(\.pinned) + all.filter { !$0.pinned }
        let tree = Dictionary(treeModel().map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        // The queue's requests by project too: the amber knot and the queue never disagree.
        let cards = AgentAttention.shared.cards
        let asking = Dictionary(grouping: cards, by: \.project).mapValues(\.count)
        let asks = Dictionary(cards.compactMap { card in card.key.map { ($0, card) } }, uniquingKeysWith: { first, _ in first })
        // The home folder's terminals: no project, but a line at the end while any is open, so going
        // into a project never loses them (the owner, 2026-11-20: "se eu entrar em projeto, eu vou
        // perder ele").
        let loose = (projects?.projects ?? []).first { Self.isLoose($0.folder) && !$0.tabs.allTerminals.isEmpty }.map { project in
            let terminals = project.tabs.allTerminals
            let states = terminals.compactMap { Self.treeRow($0).state }
            return WorkProject(id: project.folder, name: T("No project", "Sem projeto"), emoji: "~", state: Self.summary(states),
                               terminals: terminals.count, waiting: states.filter { $0 == .needs }.count, pinned: false,
                               knots: terminals.map { Self.treeRow($0).state })
        }
        return ordered.map { project in
            let terminals = project.tabs.allTerminals
            let states = terminals.compactMap { Self.treeRow($0).state }
            let tint = Self.workTint(project.color)
            let node = tree[project.folder]
            let open = Dictionary(terminals.map { (AppDelegate.key($0), $0) }, uniquingKeysWith: { first, _ in first })
            // One line per terminal open in the project, its own and its tasks' (the owner, 2026-11-20:
            // "main 1", the branch with a count, said nothing of what runs; and the worktrees git knows
            // of filled the list with lines nobody had open). The board and ⌘J still list the tasks.
            // A shell with nothing running is named by its folder, as its tab ("macos"), not "Terminal".
            var places = (node?.terminals ?? []).map { row in
                let name = row.state == nil && row.title == T("Terminal", "Terminal") && !row.detail.isEmpty
                    ? (row.detail as NSString).lastPathComponent : row.title
                return WorkPlace(id: Self.terminalPlace + row.id, name: name, isMain: true, state: row.state,
                                 says: Self.says(open[row.id], ask: asks[row.id]), unseen: open[row.id]?.agentFinishedUnseen == true, pages: workPages(of: row.id))
            }
            for task in node?.tasks ?? [] {
                places += task.terminals.map { row in
                    // Not "main": the right click gives the task's menu.
                    // A shell at the task's folder is named as the task already: once, not "x · x".
                    WorkPlace(id: Self.terminalPlace + row.id, name: row.title == task.name ? task.name : task.name + " · " + row.title,
                              isMain: false, state: row.state, says: Self.says(open[row.id], ask: asks[row.id]),
                              unseen: open[row.id]?.agentFinishedUnseen == true, pages: workPages(of: row.id))
                }
            }
            return WorkProject(id: project.folder, name: project.name, tint: tint, image: projects?.imageURL(project.image)?.path,
                               emoji: project.emoji, state: Self.summary(states), terminals: terminals.count,
                               waiting: max(states.filter { $0 == .needs }.count, asking[project.name] ?? 0), expanded: isExpanded(project.folder),
                               places: places, pinned: project.pinned)
        } + (loose.map { [$0] } ?? [])
    }

    /// The second line of a terminal: what its agent does now in its own words, what it asks, or since
    /// when it is done (the owner, 2026-12-23). From what the terminal already reported: nothing is
    /// read for it, and the tree's one-minute clock moves the age. A shell has none.
    static func says(_ terminal: TerminalView?, ask card: AgentRequest?) -> String {
        guard let terminal, let status = terminal.agentStatus else { return "" }
        let since = terminal.agentStateSince.flatMap { Date().timeIntervalSince($0) < 60 ? nil : age(since: $0) }
        return WorkSays.text(treeRow(terminal).state, message: status.message, ask: asked(status, card), age: since ?? "")
    }

    /// The request in a sentence, as the queue says it; without one, what the report says it waits for.
    private static func asked(_ status: TerminalAgentStatus, _ card: AgentRequest?) -> String {
        // A permission read from Claude's session file has no command: "permission prompt" is no tool.
        if let card, card.kind == .question || !card.detail.isEmpty { return askWords(card) }
        if status.message.hasPrefix("approve ") { return waitingText(status.message) }
        return waiting(status) ?? ""
    }

    /// The narrow window's strip (plan 38 G): the projects' squares, the requests' box, Files and the
    /// board; a square's click goes to the project, the right click is its menu, dragging reorders.
    func makeStrip() -> RailView {
        let rail = RailView { [weak self] id in _ = self?.commands.run(id) }
        rail.onPick = { [weak self] folder in self?.pickProject(folder) }
        rail.menuFor = { [weak self] folder in self?.railMenu(folder) ?? [] }
        rail.onDropImage = { [weak self] folder, url in self?.dropProjectImage(folder, url) }
        rail.onMove = { [weak self] folder, order, pinned in
            self?.projects?.arrange(order, moved: folder, pinned: pinned)
            self?.drawRail()
        }
        return rail
    }

    /// The strip's squares, from the sidebar's model.
    func stripModel(_ projects: [WorkProject]) -> [RailProject] {
        projects.map { RailProject(id: $0.id, name: $0.name, tint: $0.tint, state: $0.waiting > 0 ? .needs : $0.state,
                                   open: $0.terminals > 0, image: $0.image, emoji: $0.emoji, pinned: $0.pinned) }
    }

    /// Redrawn with the tree (TreeWiring.drawTree), from what is open now; the place lit is where
    /// the top bar's tabs are: a task's, or the project's main.
    func drawRail() {
        guard let sidebar = workspace?.sidebar else { return }
        let folder = projects?.activeFolder.flatMap { Self.isLoose($0) ? nil : $0 }
        // The focused terminal's line is lit (no line while a page shows).
        let place = botPlaceShown ?? (folder != nil && tabs?.showsPage == false ? tabs?.activeTerminal.map { Self.terminalPlace + AppDelegate.key($0) } : nil)
        let work = sidebarModel(), model = withBots(work)
        if model.isEmpty { drawNothingOpen(sidebar) } else { sidebar.show(model, place: place) }
        workspace?.statusBar.only = work.isEmpty ? Self.nothingOpenItems : nil
        sidebar.boardOpen = tabs?.activeDocument?.identity == BoardDocument.identity
        if let strip = workspace?.rail {
            strip.show(stripModel(work), chosen: folder)
            strip.requests = AgentAttention.shared.cards.count
        }
        showPlace()
        // The line lit under the Edit project sheet may have moved.
        if let editSheet { DispatchQueue.main.async { editSheet.refreshLit() } }
    }

    /// Folded or unfolded, as the owner left it (projects.json, plan 38); the shown one unfolded
    /// until the owner folds it.
    func isExpanded(_ folder: String) -> Bool {
        if let choice = projects?.projects.first(where: { $0.folder == folder })?.expanded { return choice }
        // A robot's session running in it opens it too, or its line would show nowhere (plan 45).
        return folder == projects?.activeFolder || botGroups().contains { $0.project == folder && !$0.group.sessions.isEmpty }
    }

    func toggleProject(_ folder: String) {
        if folder.hasPrefix(Self.botProject) {
            foldedBots.formSymmetricDifference([folder])
            return drawRail()
        }
        projects?.setExpanded(!isExpanded(folder), for: folder)
        drawRail()
    }

    /// A place clicked: its project shown and its tabs in the top bar (a task's, or the project's own).
    /// A sidebar line that is a terminal: its id is the terminal's key after this.
    static let terminalPlace = "terminal:"

    func pickPlace(_ folder: String) {
        if pickBot(folder) { return }
        if folder.hasPrefix(Self.terminalPlace) { return pickInTree(.terminal(String(folder.dropFirst(Self.terminalPlace.count)))) }
        if let project = projects?.projects.first(where: { $0.folder == folder }) {
            pickProject(project.folder)
            _ = commands.run("project.show-terminals")
            return
        }
        pickInTree(.task(folder))
    }

    /// The terminals opened in the home folder: tabs of no project (ADR 0038, decided 2026-11-18).
    /// The home folder's terminals, one row each: the sidebar shows "No project" with no lines, but the
    /// phone listed it empty, as if nothing were open there (2026-12-15).
    func looseTerminalRows() -> [WorkTreeTerminal] {
        (projects?.projects ?? []).first { Self.isLoose($0.folder) }?.tabs.allTerminals.map(Self.treeRow) ?? []
    }

    static func isLoose(_ folder: String) -> Bool {
        folder == NSHomeDirectory() || folder == URL(fileURLWithPath: NSHomeDirectory()).resolvingSymlinksInPath().path
    }

    /// A tile clicked: that project's tabs and column; one without a terminal gets one in its folder.
    func pickProject(_ folder: String) {
        guard let projects, let index = projects.projects.firstIndex(where: { $0.folder == folder }) else { return }
        projects.select(index)
        let tabs = projects.projects[index].tabs
        if tabs.allTerminals.isEmpty { tabs.newTab(cwd: folder) }
        // A page in the center (Projects, Automations) gives way to the terminals.
        if tabs.showsPage { tabs.leavePage() }
        refreshTree()
    }
}
