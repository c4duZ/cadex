import AppKit
import Terminal

/// Saving and rebuilding a window's tabs (docs/spec/projects.md), and the
/// switches a space needs: shown or hidden, closed all at once.
extension TabsController {
    /// The tabs as they are now, in order, with the active one.
    public func snapshot() -> TabsSnapshot {
        var items: [TabsSnapshot.Item] = []
        var active: Int?
        for id in list.order {
            guard let tab = tabs[id] else { continue }
            // An agent's web page shown whole goes with the app: nothing to restore.
            if isPageTab(tab), tab.focused.document?.isPage != true { continue }
            if id == list.active || (id == barAnchor?.id && active == nil) { active = items.count }
            items.append(tab.snapshot(home: home))
        }
        return TabsSnapshot(items: items, active: active)
    }

    /// Rebuilds saved tabs after the current ones: terminals with new
    /// shells in the saved folders; documents made by `makeDocument` from
    /// their identity (nil when the file is gone). A lone document that is
    /// gone drops its tab; one beside others becomes a terminal in its
    /// folder, so the layout stays (docs/spec/projects.md).
    public func restore(_ snapshot: TabsSnapshot, makeDocument: (String) -> TabDocument?) {
        var ids: [Int?] = []
        for item in snapshot.items {
            switch item {
            case let .terminal(title, layout, focus, color):
                let id = restoreTab(title: title, layout: layout, focus: focus, makeDocument: makeDocument)
                if let id { tabs[id]?.color = color }
                ids.append(id)
            case let .document(identity):
                ids.append(restoreTab(title: nil, layout: .document(identity: identity), focus: 0, makeDocument: makeDocument))
            }
        }
        if let index = snapshot.active, index < ids.count, let id = ids[index] { select(id) }
    }

    private func restoreTab(title: String?, layout: TabsSnapshot.Layout, focus: Int,
                            makeDocument: (String) -> TabDocument?) -> Int? {
        var counter = nextPane
        var tree = PaneTree.from(layout) {
            defer { counter += 1 }
            return counter
        }
        var panes: [Int: Pane] = [:]
        var gone: [Int] = []
        for (pane, leaf) in zip(tree.leaves, layout.leaves) {
            switch leaf {
            case .pane(let folder, let session, let agent):
                let terminal = makeTerminal(cwd: folder, keptID: session)
                panes[pane] = .terminal(terminal)
                // The shell the daemon still had: its Claude runs on in it, nothing to type.
                if let agent { Self.restoreAgent(terminal, agent, session != nil && terminal.keptID == session) }
            case .document(let identity):
                // A document that does not come back (a web preview, a diff, a file that went) leaves
                // no pane: the others take its room as before it opened. A terminal in its place read
                // as a stray big terminal where the preview was (the owner, 2026-12-15).
                if let document = makeDocument(identity) { panes[pane] = .document(document) } else { gone.append(pane) }
            case .split:
                break
            }
        }
        for pane in gone {
            guard let rest = tree.removing(pane) else { return nil }
            tree = rest
        }
        guard !panes.isEmpty, panes.count == tree.leaves.count else { return nil }
        nextPane = counter
        let leaves = tree.leaves
        let tab = Tab(id: nextId, tree: tree, panes: panes, focused: leaves[min(max(focus, 0), leaves.count - 1)])
        nextId += 1
        tab.customTitle = title
        add(tab)
        for (pane, content) in panes { wire(content, pane: pane, in: tab) }
        list.insert(tab.id)
        showActive()
        return tab.id
    }

    /// The app's: a restored pane's Claude (its conversation, account and flags) comes back;
    /// `stillRunning`, the daemon kept the shell and the Claude in it.
    @MainActor public static var restoreAgent: (TerminalView, TabsSnapshot.PaneAgent, _ stillRunning: Bool) -> Void = { _, _, _ in }

    /// A space comes into the window (or leaves it): only the shown tabs
    /// retitle the window and take the keyboard.
    public func setShown(_ shown: Bool) {
        isShown = shown
        if shown { showActive() }
    }

    /// Ends every tab without asking: the caller asked (shouldCloseAll).
    /// `keepingSessions`: shells the daemon keeps go on running there (the
    /// main window closing, plan 19 E2); the rest ends.
    public func closeAll(keepingSessions: Bool = false) {
        for tab in tabs.values {
            for pane in tab.ordered {
                if keepingSessions, let terminal = pane.terminal, terminal.keptID != nil {
                    terminal.detachSession()
                    pane.view.removeFromSuperview()
                } else {
                    end(pane)
                }
            }
            tab.view.removeFromSuperview()
        }
        tabs = [:]
        list = TabList()
    }
}
