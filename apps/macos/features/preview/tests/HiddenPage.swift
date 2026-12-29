import AppKit
import Checks
import CommandPalette
@testable import Preview
import WebKit

// An agent's page in no pane (HiddenPages; docs/adr/0054-agent-page-hidden.md).

private let t1 = AgentPageKey(terminal: "t1")

/// A page held hidden for terminal "t1", loaded and driven.
@MainActor
func hiddenPage(_ pages: HiddenPages, name: String = "", clean: Bool = false) async throws -> PreviewDocument {
    let page = PreviewDocument(url: "", clean: clean)
    pages.hold(page, for: AgentPageKey(terminal: "t1", name: name))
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
        guard let shown = pages.release(t1) else { return expect(false, "not held") }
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
        guard let shown = pages.release(t1) else { return expect(false, "not held") }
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
        pages.stop(t1)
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
        expect(pages.page(t1) === page, "attached just now: acting")
        spin(timeout: PreviewAgent.quietAfter + 2) { !page.agent.acting }
        pages.sweep()
        expect(pages.page(t1) === page, "not idle long enough")
        pages.sweep(now: later)
        expect(pages.page(t1) == nil && !page.isHiddenPage, "idle")
        _ = try await hiddenPage(pages)
        pages.isOpen = { _ in false }
        pages.sweep()
        expect(pages.page(t1) == nil, "its terminal closed")
    }),
    ("an agent's pages are apart by name, each at its own size, asked at the same time; one closes and the others stay", {
        let pages = HiddenPages()
        let phone = try await hiddenPage(pages, name: "phone"), desk = try await hiddenPage(pages, name: "desk")
        expect(pages.count == 2 && phone.agentKey == AgentPageKey(terminal: "t1", name: "phone"))
        expect(AgentPageKey(id: phone.agentKey?.id ?? "") == phone.agentKey && AgentPageKey(terminal: "t1", name: " a|b\n").name == "ab")
        phone.agent.resize("390x844") { _ in }
        var texts: [String: String] = [:]
        for (name, page) in [("phone", phone), ("desk", desk)] {
            PreviewAgentCommands.run(CommandRequest(arguments: ["action": "eval", "code": "innerWidth"], folder: "/", terminal: "t1"), tab: { _ in page }, open: { _ in nil },
                                     reply: { if case .ok(let text) = $0 { texts[name] = text } })
        }
        spin { texts.count == 2 }
        expect(texts["phone"]?.contains("390") == true && texts["desk"]?.contains("390") == false, "\(texts)")
        pages.close(AgentPageKey(terminal: "t1", name: "phone"))
        expect(pages.count == 1 && pages.inUse.first?.key.name == "desk")
    }),
    ("the limit is said before a page is made; close closes only the page meant", {
        var opened = 0, closed: [PreviewDocument] = []
        let page = try await hiddenPage(HiddenPages())
        let run = { (arguments: [String: String], page: PreviewDocument?) in
            reply { done in
                PreviewAgentCommands.run(CommandRequest(arguments: arguments, folder: "/", terminal: "t1"), tab: { _ in page }, open: { _ in opened += 1; return nil },
                                         close: { closed.append($0) }, noPage: { _ in "you have 4 pages" }, reply: { done($0) })
            }
        }
        expect(run(["action": "goto", "url": "http://localhost:1/"], nil) == .failed("you have 4 pages") && opened == 0)
        expect(run(["action": "close"], nil) == .failed("you have 4 pages") && closed.isEmpty)
        expect(run(["action": "close"], page) == .ok("closed") && closed.count == 1 && closed.first === page)
    }),
    ("hidden again from its pane the page goes on, not closed; the last one takes the pane with it", {
        let pages = HiddenPages()
        let page = try await hiddenPage(pages)
        _ = pages.release(t1)
        let deck = PreviewDeck(PreviewDocument(url: ""))
        var paneClosed = false
        deck.closePane = { paneClosed = true }
        deck.add(page, show: true)
        expect(!page.hide.isHidden && deck.pages.first?.hide.isHidden == true, "only the agent's page hides")
        deck.release(page)
        pages.hold(page, for: t1)
        expect(deck.pages.count == 1 && deck.current !== page && !paneClosed && page.view.superview == nil)
        guard case .ok? = runBrowser(["action": "snapshot"], on: page) else { return expect(false, "the agent lost it") }
        _ = pages.release(t1)
        let alone = PreviewDeck(page)
        alone.closePane = { paneClosed = true }
        alone.release(page)
        expect(paneClosed && alone.pages.isEmpty && page.agent.refusal() == nil)
    }),
    ("the only page of the agents, shown: its line still shows it, hides it and closes it (the owner, 2026-12-28)", {
        let page = PreviewDocument(url: "")
        page.agentTerminal = "t1"
        let deck = PreviewDeck(page)
        deck.isWhole = true
        expect(deck.staysOutOfBar)
        var ran: [String] = []
        let registry = CommandRegistry()
        registry.register(PreviewCommands.all(open: { _, _ in }, agentPages: AgentPageActions(show: { ran.append("show " + $0.id) }, hide: { ran.append("hide " + $0.id) },
                                                                                             close: { ran.append("close " + $0.id) }, all: { [t1] }, inFront: { t1 }), active: { nil }))
        for id in ["show", "hide", "close"] {
            let reply = registry.run("preview.\(id)-agent-page", request: CommandRequest(arguments: ["page": t1.id], folder: ""))
            expect(reply == .ok("done"), "\(id): \(reply)")
        }
        expect(ran == ["show t1|", "hide t1|", "close t1|"], "\(ran)")
        deck.add(PreviewDocument(url: ""), show: true)
        expect(!deck.staysOutOfBar, "a page of the owner's in it: back in the bar")
    }),
    ("the peek is one small picture, and the page is out of every window after it", {
        let pages = HiddenPages()
        let page = try await hiddenPage(pages)
        var image: NSImage?
        page.takePeek(width: 248) { image = $0 }
        spin { image != nil }
        expect(image.map { abs($0.size.width - 248) < 1 } == true, "\(image?.size ?? .zero)")
        spin(timeout: PreviewBackstage.keepFor + 2) { page.view.window == nil }
        expect(page.view.window == nil)
    }),
    ("a clean page keeps nothing and shares nothing: not the owner's logins, nor another clean page's", {
        let mine = PreviewDocument(url: ""), clean = PreviewDocument(url: "", clean: true), other = PreviewDocument(url: "", clean: true)
        let store = { (page: PreviewDocument) in page.web.configuration.websiteDataStore }
        expect(clean.isClean && !mine.isClean && !store(clean).isPersistent)
        expect(store(clean) !== store(mine) && store(clean) !== store(other))
    }),
]
