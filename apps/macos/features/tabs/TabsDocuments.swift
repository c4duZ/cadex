import AppKit
import Terminal

/// Documents in panes (docs/spec/tabs.md, "Documentos em painéis"): a
/// document lives in a pane like a terminal, alone in its tab or beside
/// others.
extension TabsController {
    /// The focused pane's document in the active tab, if it is one.
    public var activeDocument: TabDocument? { activeTab?.focused.document }

    /// The open document with this identity, in any pane of any tab.
    public func document(identity: String) -> TabDocument? {
        allDocuments.first { $0.identity == identity }
    }

    /// The documents in the tab that holds `terminal` (an agent's preview goes in its own tab).
    public func documents(inTabOf terminal: TerminalView) -> [TabDocument] {
        list.order.compactMap { tabs[$0] }.first { $0.terminals.contains { $0 === terminal } }?.documents ?? []
    }

    /// Every open document, for passing on disk changes.
    public var allDocuments: [TabDocument] { list.order.flatMap { tabs[$0]?.documents ?? [] } }

    /// Shows `document` in a new tab to the right of the active one, or
    /// goes to the pane that already shows the same identity.
    public func open(_ document: TabDocument) {
        open(document, beside: false)
    }

    /// tabs.documentSide: a document opened beside docks at the left.
    nonisolated(unsafe) public static var documentsOnLeft = false

    /// Shows `document` beside the panes, or in a new tab when `beside` is
    /// false. Beside, in this order (docs/spec/tabs.md): the pane that
    /// already shows it; the active tab's document pane with nothing
    /// unsaved, which it replaces; docked at one side with half the tab,
    /// the other panes sharing the other half (issue #5); a split to the
    /// right of the focused pane; a new tab when there is no room. Opening
    /// file after file never stacks splits. `keeping`: the document that
    /// asked (the history opening a diff), never replaced by what it opens.
    public func open(_ document: TabDocument, beside: Bool, keeping: TabDocument? = nil) {
        if reveal(identity: document.identity) { return }
        // A page (the review, the history, a project's page) is the center whole: never beside a
        // terminal, whatever the setting says (plan 31 E; the history opened as a narrow split).
        guard beside, !document.isPage, let tab = activeTab else {
            addTab(.document(document))
            if document.isPage, let id = list.active { closeOtherPages(than: id) }
            return
        }
        if let pane = reusablePane(in: tab, keeping: keeping) {
            replace(pane, in: tab, with: document)
        } else if tab.dockedPane == nil, tab.canDock {
            dock(document, in: tab)
        } else if tab.canSplit(axis: .horizontal) {
            split(tab, axis: .horizontal, with: .document(document))
        } else {
            addTab(.document(document))
        }
    }

    /// Puts `document` beside `terminal`, in that terminal's own tab, without bringing the tab
    /// forward when the owner is on another one: the agent's browser opening while the owner works
    /// elsewhere pulled them to the agent's tab (the owner, 2026-11-26). True: it shows now (the
    /// terminal's tab is the one on screen); false: it went in behind (in a tab of its own when the
    /// terminal's has no room); nil: no tab here holds the terminal.
    public func openQuietly(_ document: TabDocument, besideTerminal terminal: TerminalView) -> Bool? {
        guard let id = list.order.first(where: { tabs[$0]?.terminals.contains { $0 === terminal } == true }), let tab = tabs[id],
              let pane = tab.tree.leaves.first(where: { tab.panes[$0]?.terminal === terminal }) else { return nil }
        // No room beside the terminal: a tab of its own, behind the one shown. The fallback brought
        // the agent's tab forward and took the owner from their work (the owner, 2026-12-03).
        let roomy = reusablePane(in: tab, keeping: nil) != nil || (tab.dockedPane == nil && tab.canDock) || tab.canSplit(axis: .horizontal)
        guard roomy else {
            addTabBehind(.document(document))
            return false
        }
        if isShown, id == list.active {
            tab.focus(pane)
            open(document, beside: true)
            // Opened without the keyboard: open(beside:) focused the page, and the blank page put
            // the owner's typing into its address (the owner, 2026-12-15).
            tab.focus(pane)
            return true
        }
        tab.noteFocus(pane)
        if let reusable = reusablePane(in: tab, keeping: nil) {
            replace(reusable, in: tab, with: document)
        } else if tab.dockedPane == nil, tab.canDock {
            dock(document, in: tab)
        } else {
            split(tab, axis: .horizontal, with: .document(document))
        }
        // Back in that tab, the owner finds the terminal they left, not the page.
        tab.noteFocus(pane)
        return false
    }

    /// `document` in a tab of its own behind the one shown.
    public func openBehind(_ document: TabDocument) {
        addTabBehind(.document(document))
    }

    /// A new tab right of the active one that stays behind it: the active tab stays shown.
    func addTabBehind(_ content: Pane) {
        let shown = list.active
        let pane = nextPane
        nextPane += 1
        let tab = Tab(id: nextId, pane: pane, content: content)
        nextId += 1
        add(tab)
        wire(content, pane: pane, in: tab)
        list.insert(tab.id)
        if let shown { list.select(shown) }
        showActive()
    }

    /// A document pane whose content can go without asking: the focused
    /// one first, then the first in reading order.
    private func reusablePane(in tab: Tab, keeping: TabDocument?) -> Int? {
        let clean = { (id: Int) in
            tab.panes[id]?.document.map { !$0.hasUnsavedChanges && $0 !== keeping } ?? false
        }
        if clean(tab.focusedPane) { return tab.focusedPane }
        return tab.tree.leaves.first(where: clean)
    }

    private func dock(_ document: TabDocument, in tab: Tab) {
        let pane = nextPane
        nextPane += 1
        tab.dock(pane: pane, content: .document(document), first: Self.documentsOnLeft, share: document.besideShare)
        wire(.document(document), pane: pane, in: tab)
        refreshBar()
    }

    private func replace(_ pane: Int, in tab: Tab, with document: TabDocument) {
        guard let old = tab.panes[pane] else { return }
        tab.replace(pane: pane, with: .document(document))
        wire(.document(document), pane: pane, in: tab)
        end(old)
        tab.focus(pane)
        refreshBar()
    }

    /// Selects the tab and focuses the pane showing `identity`, if any.
    public func reveal(identity: String) -> Bool {
        for id in list.order {
            guard let tab = tabs[id], let pane = tab.pane(identity: identity) else { continue }
            tab.noteFocus(pane)
            select(id)
            return true
        }
        return false
    }
}
