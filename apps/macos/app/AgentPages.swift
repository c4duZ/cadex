import AppKit
import CommandPalette
import Preview
import Terminal

/// Each agent's page of the browser tools, by its terminal's key (docs/spec/preview.md, Agente no
/// preview): hidden (HiddenPages) until there is something for the owner to see, or in the preview
/// beside its terminal.
extension WindowSession {
    /// The page the asking agent drives. A goto that asks for a clean page, or for the owner's
    /// logins, while it holds the other kind has none: `openAgentPreview` replaces it.
    func agentPreview(_ request: CommandRequest) -> PreviewDocument? {
        guard let page = AgentPreviewTabs.page(of: request.terminal) else { return nil }
        if request["action"] == "goto", let clean = request["clean"], (clean == "true") != page.isClean { return nil }
        return page
    }

    /// The agent's page for its goto: hidden, or, with preview.agentPages "visible" or when it asks
    /// to show it, a blank preview beside its terminal.
    func openAgentPreview(_ request: CommandRequest, shown: Bool = false) -> PreviewDocument? {
        let clean = request["clean"] == "true"
        let old = AgentPreviewTabs.page(of: request.terminal)
        let wasShown = old != nil && old?.isHiddenPage == false
        let page: PreviewDocument?
        if shown || wasShown || request["show"] == "true" || settings.store.settings.preview.agentPages == "visible" {
            page = placeAgentPage(request.terminal, clean: clean)
        } else {
            page = opener?.makePreview("", clean: clean)
            if let page { HiddenPages.shared.hold(page, for: request.terminal) }
        }
        guard let page else { return nil }
        // The one it had goes: an agent has one page.
        if let old {
            if old.isHiddenPage { HiddenPages.shared.close(request.terminal) }
            if let deck = old.deck {
                if deck.current === old { deck.show(page, focus: false) }
                deck.closePage(old)
            }
        }
        AgentPreviewTabs.tabs[request.terminal] = AgentPreviewTabs.Held(document: page)
        return page
    }

    /// browser_show: the hidden page to the pane beside the agent's terminal. The owner on another
    /// tab or project stays there (2026-11-26), and the agent is told.
    func showAgentPage(_ request: CommandRequest) -> CommandReply {
        guard let page = AgentPreviewTabs.page(of: request.terminal) else { return .failed("no page yet: call browser_goto first") }
        if page.isHiddenPage {
            guard let held = HiddenPages.shared.release(request.terminal) else { return .failed("the page is closed") }
            guard placeAgentPage(request.terminal, page: held) != nil else {
                HiddenPages.shared.hold(held, for: request.terminal)
                return .failed("the preview could not open")
            }
        }
        page.deck?.show(page, focus: false)
        let seen = page.view.window.map { $0 === window && $0.isVisible && !$0.isMiniaturized && $0.occlusionState.contains(.visible) } ?? false
        return .ok("shown beside your terminal" + (seen ? "" : "; the owner is not looking at this tab now (cadex_notify if it cannot wait)"))
    }

    /// `page`, or a blank one, in the preview beside the agent's terminal, kept as its tab.
    /// With the owner on another tab or project, it goes in behind: they are not pulled to the
    /// agent's tab, and the sidebar and the top bar stay (the owner, 2026-11-26).
    private func placeAgentPage(_ terminal: String, page: PreviewDocument? = nil, clean: Bool = false) -> PreviewDocument? {
        let doc: PreviewDocument
        if let found = app.locate({ AppDelegate.key($0) == terminal }), found.window === self,
           let spaces = projects?.projects, spaces.indices.contains(found.space),
           let quiet = opener?.openAgentPreview(beside: found.terminal, in: spaces[found.space].tabs, page: page, clean: clean) {
            doc = quiet
        } else {
            // The terminal is in no project of this window (a session typed elsewhere): a preview
            // in a tab of its own, behind the one shown; nothing comes forward.
            guard let tabs, let made = opener?.openPreviewBehind(in: tabs, page: page, clean: clean) else { return nil }
            doc = made
        }
        doc.agentTerminal = terminal
        return doc
    }
}

extension AppDelegate {
    /// The owner asked to see it (the status bar, ⌘K): its terminal's tab comes forward, the page beside.
    func ownerShowsHiddenPage(_ terminal: String) {
        guard let found = locate({ Self.key($0) == terminal }) else { return NSSound.beep() }
        goToAgent(key: terminal, pid: 0)
        _ = found.window.showAgentPage(CommandRequest(arguments: [:], folder: "", terminal: terminal))
    }
}

/// Each agent terminal's page, by the terminal's key; a closed one lets go (weak, and in no deck).
@MainActor
enum AgentPreviewTabs {
    struct Held { weak var document: PreviewDocument? }
    static var tabs: [String: Held] = [:]

    static func page(of terminal: String) -> PreviewDocument? {
        tabs[terminal]?.document.flatMap { $0.isHiddenPage || $0.deck != nil ? $0 : nil }
    }
}
