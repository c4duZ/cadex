import AppKit
import CommandPalette
import Preview
import Sidebar
import Tabs
import Terminal

/// Each agent's pages of the browser tools, by its terminal's key and the page's name
/// (docs/spec/preview.md, Agente no preview): hidden (HiddenPages) until there is something for the
/// owner to see, or in a preview. The sidebar lists them under the agent's terminal.
extension WindowSession {
    private func key(_ request: CommandRequest) -> AgentPageKey {
        AgentPageKey(terminal: request.terminal, name: request["page"] ?? "")
    }

    /// The page the asking agent means: the one it names; without a name, the one with none or the
    /// only one it has. A goto that asks for a clean page, or for the owner's logins, while it holds
    /// the other kind has none: `openAgentPreview` replaces it.
    func agentPreview(_ request: CommandRequest) -> PreviewDocument? {
        let key = key(request), goto = request["action"] == "goto"
        var page = AgentPreviewTabs.page(key)
        if page == nil, key.name.isEmpty, !goto {
            let all = AgentPreviewTabs.pages(of: request.terminal)
            if all.count == 1 { page = all[0] }
        }
        guard let page else { return nil }
        if goto, let clean = request["clean"], (clean == "true") != page.isClean { return nil }
        return page
    }

    /// Why the request has no page, in words the agent can act on; nil when a goto may make one.
    func whyNoAgentPage(_ request: CommandRequest) -> String? {
        let key = key(request), mine = AgentPreviewTabs.pages(of: request.terminal)
        let names = mine.map { $0.agentPageName.isEmpty ? "(no name)" : $0.agentPageName }.joined(separator: ", ")
        if request["action"] == "goto" {
            if AgentPreviewTabs.page(key) != nil { return nil }
            if mine.count >= HiddenPages.perAgent { return "you have \(mine.count) pages, the most at once: \(names). Close one (browser_close) or go to the address in one of them (page)" }
            if HiddenPages.shared.count >= HiddenPages.most { return "the agents have \(HiddenPages.most) hidden pages open, the most Cadex keeps: close one of yours, or try again later" }
            return nil
        }
        if mine.isEmpty { return "no page yet: call browser_goto first" }
        return key.name.isEmpty ? "say which page: \(names)" : "no page called \(key.name); yours: \(names)"
    }

    /// The agent's page for its goto: hidden, or, with preview.agentPages "visible" or when it asks
    /// to show it, a blank preview beside its terminal.
    func openAgentPreview(_ request: CommandRequest, shown: Bool = false) -> PreviewDocument? {
        let clean = request["clean"] == "true", key = key(request)
        let old = AgentPreviewTabs.page(key)
        let wasShown = old != nil && old?.isHiddenPage == false
        let page: PreviewDocument?
        if shown || wasShown || request["show"] == "true" || settings.store.settings.preview.agentPages == "visible" {
            page = placeAgentPage(key, clean: clean)
        } else {
            page = opener?.makePreview("", clean: clean)
            if let page { HiddenPages.shared.hold(page, for: key) }
        }
        guard let page else { return nil }
        // The one of that name goes.
        if let old {
            if old.isHiddenPage { HiddenPages.shared.close(key) }
            if let deck = old.deck {
                if deck.current === old { deck.show(page, focus: false) }
                deck.closePage(old)
            }
        }
        AgentPreviewTabs.keep(page)
        return page
    }

    /// browser_show: the hidden page to the pane beside the agent's terminal. The owner on another
    /// tab or project stays there (2026-11-26), and the agent is told.
    func showAgentPage(_ request: CommandRequest) -> CommandReply {
        guard let page = agentPreview(request), let key = page.agentKey else { return .failed(whyNoAgentPage(request) ?? "no page yet: call browser_goto first") }
        if page.isHiddenPage {
            guard let held = HiddenPages.shared.release(key) else { return .failed("the page is closed") }
            guard placeAgentPage(key, page: held) != nil else {
                HiddenPages.shared.hold(held, for: key)
                return .failed("the preview could not open")
            }
        }
        page.deck?.show(page, focus: false)
        let seen = page.view.window.map { $0 === window && $0.isVisible && !$0.isMiniaturized && $0.occlusionState.contains(.visible) } ?? false
        return .ok("shown beside your terminal" + (seen ? "" : "; the owner is not looking at this tab now (cadex_notify if it cannot wait)"))
    }

    /// One page gone, hidden or in a pane (browser_close, the ✕ of its line).
    func closeAgentPage(_ page: PreviewDocument) {
        if page.isHiddenPage, let key = page.agentKey { HiddenPages.shared.close(key) } else { page.deck?.closePage(page) }
    }

    /// `page`, or a blank one, in the preview beside the agent's terminal, kept as its tab.
    /// With the owner on another tab or project, it goes in behind: they are not pulled to the
    /// agent's tab, and the sidebar and the top bar stay (the owner, 2026-11-26).
    private func placeAgentPage(_ key: AgentPageKey, page: PreviewDocument? = nil, clean: Bool = false) -> PreviewDocument? {
        let doc: PreviewDocument
        if let found = app.locate({ AppDelegate.key($0) == key.terminal }), found.window === self,
           let spaces = projects?.projects, spaces.indices.contains(found.space),
           let quiet = opener?.openAgentPreview(beside: found.terminal, in: spaces[found.space].tabs, page: page, clean: clean) {
            doc = quiet
        } else {
            // The terminal is in no project of this window (a session typed elsewhere): a preview
            // in a tab of its own, behind the one shown; nothing comes forward.
            guard let tabs, let made = opener?.openPreviewBehind(in: tabs, page: page, clean: clean) else { return nil }
            doc = made
        }
        doc.agentTerminal = key.terminal
        doc.agentPageName = key.name
        return doc
    }

    /// The owner went to another tab: a page opened whole from the sidebar hides again, so none is left
    /// behind in a tab the bar does not show, nor kept past its idle time. A turn later: on the way
    /// from one line to another its terminal is in front for an instant.
    func hideWholePagesLeft(in tabs: TabsController) {
        DispatchQueue.main.async { [weak tabs] in
            guard let tabs else { return }
            for deck in tabs.allDocuments.compactMap({ $0 as? PreviewDeck }) where deck.staysOutOfBar && deck !== tabs.activeDocument {
                for page in deck.pages {
                    guard let key = page.agentKey else { continue }
                    deck.release(page)
                    HiddenPages.shared.hold(page, for: key)
                }
            }
        }
    }

    /// The lines under a terminal in the sidebar: its pages out of sight, or opened whole from there. One
    /// in the preview beside the terminal is already in front of the owner (the owner, 2026-12-28).
    func workPages(of terminal: String) -> [WorkPage] {
        AgentPreviewTabs.pages(of: terminal).compactMap { page in
            guard let key = page.agentKey, page.isHiddenPage || page.deck?.staysOutOfBar == true else { return nil }
            return WorkPage(id: key.id, name: page.agentPageName, address: page.shortAddress(whole: page.agentPageName.isEmpty),
                            acting: page.isAgentActing, shown: page.isInFront(of: window))
        }
    }
}

/// The owner's side: a line of the sidebar, the page's bar, ⌘K.
extension AppDelegate {
    var agentPageActions: AgentPageActions {
        AgentPageActions(show: { [weak self] in self?.showAgentPage($0) }, hide: { [weak self] in self?.hideAgentPage($0) },
                         close: { [weak self] key in
                             guard let page = AgentPreviewTabs.page(key) else { return }
                             self?.sessions.first?.closeAgentPage(page)
                         },
                         all: { AgentPreviewTabs.all.compactMap(\.agentKey) },
                         inFront: { [weak self] in AgentPreviewTabs.all.first { page in self?.sessions.contains { page.isInFront(of: $0.window) } == true }?.agentKey })
    }

    /// The click on its line: in front already, it hides; else it comes whole to the center.
    func toggleAgentPage(_ id: String) {
        guard let key = AgentPageKey(id: id), let page = AgentPreviewTabs.page(key) else { return }
        let shown = sessions.contains { page.isInFront(of: $0.window) }
        _ = (sessions.first { $0.window.isKeyWindow } ?? sessions.first)?.commands
            .run(shown ? "preview.hide-agent-page" : "preview.show-agent-page", request: CommandRequest(arguments: ["page": id], folder: ""))
    }

    /// Whole, in a tab of its own in the agent's project (the owner, 2026-12-28); one already in a
    /// preview comes forward where it is. The sidebar stays, to hide it from its line.
    private func showAgentPage(_ key: AgentPageKey) {
        guard let page = AgentPreviewTabs.page(key), let found = locate({ Self.key($0) == key.terminal }) else { return NSSound.beep() }
        goToAgent(key: key.terminal, pid: 0)
        guard let tabs = found.window.tabs else { return }
        if let deck = page.deck {
            deck.show(page, focus: false)
            _ = everyTabs(of: found.window).first { $0.reveal(identity: deck.identity) }
        } else if let held = HiddenPages.shared.release(key) {
            found.window.opener?.openAgentPageWhole(held, in: tabs)
        }
        HiddenPages.shared.refresh()
    }

    private func everyTabs(of window: WindowSession) -> [TabsController] { (window.projects?.projects ?? []).map(\.tabs) }

    /// Out of its pane, the agent goes on with it; the owner is back at its terminal.
    private func hideAgentPage(_ key: AgentPageKey) {
        guard let page = AgentPreviewTabs.page(key), let deck = page.deck else { return }
        deck.release(page)
        HiddenPages.shared.hold(page, for: key)
        goToAgent(key: key.terminal, pid: 0)
    }
}

/// The agents' pages in the order they were opened; a closed one lets go (weak, and in no deck).
@MainActor
enum AgentPreviewTabs {
    private struct Held { weak var document: PreviewDocument? }
    private static var held: [Held] = []

    static func keep(_ page: PreviewDocument) {
        held.removeAll { $0.document == nil || $0.document === page || !isOpen($0.document) }
        held.append(Held(document: page))
        HiddenPages.shared.refresh()
    }

    static var all: [PreviewDocument] { held.compactMap(\.document).filter { isOpen($0) } }

    static func pages(of terminal: String) -> [PreviewDocument] { all.filter { $0.agentTerminal == terminal } }

    static func page(_ key: AgentPageKey) -> PreviewDocument? { pages(of: key.terminal).first { $0.agentPageName == key.name } }

    private static func isOpen(_ page: PreviewDocument?) -> Bool { page.map { $0.isHiddenPage || $0.deck != nil } ?? false }
}
