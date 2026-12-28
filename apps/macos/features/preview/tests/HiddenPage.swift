import AppKit
import Checks
import CommandPalette
@testable import Preview
import WebKit

// An agent's page in no pane (HiddenPages; docs/adr/0054-agent-page-hidden.md).

/// A page held hidden for terminal "t1", loaded and driven.
@MainActor
func hiddenPage(_ pages: HiddenPages, clean: Bool = false) async throws -> PreviewDocument {
    let page = PreviewDocument(url: "", clean: clean)
    pages.hold(page, for: "t1")
    page.view.frame = NSRect(x: 0, y: 0, width: 1280, height: 800)
    page.view.layoutSubtreeIfNeeded()
    try await loaded(page.web, agentPage)
    page.agent.attach()
    return page
}

@MainActor
func runBrowser(_ arguments: [String: String], on page: PreviewDocument?, show: (CommandRequest) -> CommandReply = { _ in .failed("no") }) -> CommandReply? {
    reply { done in
        PreviewAgentCommands.run(CommandRequest(arguments: arguments, folder: "/", terminal: "t1"), tab: { _ in page }, open: { _ in nil }, show: show, reply: { done($0) })
    }
}

let hiddenPageChecks: [(name: String, body: Checks.Body)] = [
    ("a hidden page is read, clicked and pictured in no pane, again after the backstage let it go; then shown as it is", {
        let pages = HiddenPages()
        let page = try await hiddenPage(pages)
        for round in 1...2 {
            guard case .ok(let text)? = runBrowser(["action": "snapshot"], on: page), let pay = refOf(text, #"button "Pay""#) else { return expect(false, "no snapshot \(round)") }
            expect(PreviewBackstage.isBackstage(page.view.window), "in the window never shown")
            expect(runBrowser(["action": "click", "ref": pay], on: page) == .ok("clicked @\(pay)"))
            guard case .ok(let path)? = runBrowser(["action": "screenshot"], on: page), let image = NSImage(contentsOfFile: path) else { return expect(false, "no picture \(round)") }
            expect(image.size.width > 600, "a real page's size: \(image.size)")
            spin(timeout: PreviewBackstage.keepFor + 2) { page.view.superview == nil }
            expect(page.view.superview == nil, "in no pane between requests")
        }
        guard let shown = pages.release("t1") else { return expect(false, "not held") }
        let deck = PreviewDeck(shown)
        deck.view.frame = NSRect(x: 0, y: 0, width: 700, height: 500)
        deck.view.layoutSubtreeIfNeeded()
        expect(!shown.isHiddenPage && shown.deck === deck && shown.view.superview is PageHolder && pages.inUse.isEmpty)
        // evaluate, not WebKit's async call: going on from that one holds the main queue the tests spin.
        let log = try await evaluate(shown.web, "document.getElementById('log').textContent", .page) as? String
        expect(log == "trusted=true", "the same page, as the agent left it: \(log ?? "")")
    }),
    ("shown in the middle of the agent's work, the page is in the pane and not in the backstage", {
        let pages = HiddenPages()
        let page = try await hiddenPage(pages)
        guard case .ok? = runBrowser(["action": "snapshot"], on: page) else { return expect(false, "no snapshot") }
        expect(PreviewBackstage.isBackstage(page.view.window))
        guard let shown = pages.release("t1") else { return expect(false, "not held") }
        let deck = PreviewDeck(shown)
        spin(timeout: PreviewBackstage.keepFor + 1) { false }
        expect(shown.view.superview is PageHolder && deck.current === shown, "the lease that ended did not take it out")
    }),
    ("browser_show asks the app; goto shows a hidden page only when asked, and says when the owner does not see it", {
        let pages = HiddenPages()
        let page = try await hiddenPage(pages)
        let server = try TinyServer()
        spin { server.port != 0 }
        let url = "http://127.0.0.1:\(server.port)/"
        var shows = 0
        let show = { (_: CommandRequest) -> CommandReply in shows += 1; return .ok("shown") }
        guard case .ok(let hidden)? = runBrowser(["action": "goto", "url": url], on: page, show: show) else { return expect(false, "no goto") }
        expect(hidden.contains("hidden from the owner") && shows == 0, hidden)
        expect(pages.inUse.first?.place == "127.0.0.1:\(server.port)", pages.inUse.first?.place ?? "none")
        expect(runBrowser(["action": "show"], on: page, show: show) == .ok("shown") && shows == 1)
        _ = runBrowser(["action": "goto", "url": url, "show": "true"], on: page, show: show)
        expect(shows == 2)
        expect(runBrowser(["action": "show"], on: nil, show: show) == .failed("no page yet: call browser_goto first") && shows == 2)
    }),
    ("the owner stops a hidden page: out of the bar, the agent refused, show too", {
        let pages = HiddenPages()
        let page = try await hiddenPage(pages)
        var told = 0
        let token = pages.watch { told += 1 }
        expect(pages.inUse.count == 1)
        pages.stop("t1")
        expect(pages.inUse.isEmpty && told > 0)
        for action in ["snapshot", "show"] {
            guard case .failed(let why)? = runBrowser(["action": action], on: page) else { return expect(false, action) }
            expect(why.contains("the owner stopped you"), why)
        }
        pages.unwatch(token)
    }),
    ("a hidden page closes with its terminal, or idle for ten minutes; never while the agent works it", {
        let pages = HiddenPages()
        let page = try await hiddenPage(pages)
        let later = Date().addingTimeInterval(HiddenPages.idleLimit + 1)
        pages.sweep(now: later)
        expect(pages.page(of: "t1") === page, "attached just now: acting")
        spin(timeout: PreviewAgent.quietAfter + 2) { !page.agent.acting }
        pages.sweep()
        expect(pages.page(of: "t1") === page, "not idle long enough")
        pages.sweep(now: later)
        expect(pages.page(of: "t1") == nil && !page.isHiddenPage, "idle")
        _ = try await hiddenPage(pages)
        pages.isOpen = { _ in false }
        pages.sweep()
        expect(pages.page(of: "t1") == nil, "its terminal closed")
    }),
    ("a clean page keeps nothing and shares nothing: not the owner's logins, nor another clean page's", {
        let mine = PreviewDocument(url: ""), clean = PreviewDocument(url: "", clean: true), other = PreviewDocument(url: "", clean: true)
        let store = { (page: PreviewDocument) in page.web.configuration.websiteDataStore }
        expect(clean.isClean && !mine.isClean && !store(clean).isPersistent)
        expect(store(clean) !== store(mine) && store(clean) !== store(other))
    }),
]
