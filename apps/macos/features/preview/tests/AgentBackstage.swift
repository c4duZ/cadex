import AppKit
import Checks
import CommandPalette
@testable import Preview
import WebKit

// The agent's page lent to the backstage window and given back to its pane (PreviewBackstage),
// apart from Agent.swift to keep each file under 500 lines.

/// A window the system would say the owner sees, never put on screen.
final class SeenWindow: NSWindow {
    override var isVisible: Bool { true }
    override var occlusionState: NSWindow.OcclusionState { .visible }
}

let agentBackstageChecks: [(name: String, body: Checks.Body)] = [
    ("a window off screen (minimized, hidden, another Space): the agent's page goes to the backstage and back to its pane", {
        let (window, doc) = try await agentWindow()
        defer { window.close() }
        // Never ordered in, as a minimized one: not on screen.
        expect(!PreviewBackstage.isOnScreen(window))
        let pane = doc.view.superview
        guard case .ok(let text) = reply({ done in PreviewAgentCommands.run(CommandRequest(arguments: ["action": "snapshot"], folder: "/"), tab: { _ in doc }, open: { _ in nil }, reply: { done($0) }) }),
              let pay = refOf(text, #"button "Pay""#) else { return expect(false, "no snapshot with the window off screen") }
        expect(PreviewBackstage.isBackstage(doc.view.window), "kept in the backstage for the next request")
        expect(reply({ done in PreviewAgentCommands.run(CommandRequest(arguments: ["action": "click", "ref": pay], folder: "/"), tab: { _ in doc }, open: { _ in nil }, reply: { done($0) }) }) == .ok("clicked @\(pay)"))
        guard case .ok(let path) = reply({ done in PreviewAgentCommands.run(CommandRequest(arguments: ["action": "screenshot"], folder: "/"), tab: { _ in doc }, open: { _ in nil }, reply: { done($0) }) }) else {
            return expect(false, "no picture with the window off screen")
        }
        expect(FileManager.default.fileExists(atPath: path), path)
        spin(timeout: PreviewBackstage.keepFor + 2) { doc.view.superview === pane }
        expect(doc.view.superview === pane && doc.view.window === window, "back in its pane when the requests stopped")
        window.orderFrontRegardless()
        window.miniaturize(nil)
        spin(timeout: 3) { window.isMiniaturized }
        expect(!PreviewBackstage.isOnScreen(window), "a minimized window is off screen")
    }),
    ("a page in a hidden tab's pane goes back to that pane, at its place and frame, after each request", {
        let (window, doc) = try await agentWindow()
        defer { window.close() }
        // A hidden tab: its layout view, out of the window, still holds the page between two others
        // (the owner's print, 2026-11-30: the page came back to no pane and showed blank).
        let pane = NSView(frame: NSRect(x: 0, y: 0, width: 900, height: 600))
        let before = NSView(), after = NSView()
        doc.view.removeFromSuperview()
        doc.view.frame = NSRect(x: 300, y: 0, width: 600, height: 600)
        [before, doc.view, after].forEach(pane.addSubview)
        guard case .ok = reply({ done in PreviewAgentCommands.run(CommandRequest(arguments: ["action": "snapshot"], folder: "/"), tab: { _ in doc }, open: { _ in nil }, reply: { done($0) }) }) else {
            return expect(false, "no snapshot from the hidden pane")
        }
        spin(timeout: PreviewBackstage.keepFor + 2) { doc.view.superview === pane }
        expect(doc.view.superview === pane && pane.subviews == [before, doc.view, after], "back in its pane, in its place")
        expect(doc.view.frame == NSRect(x: 300, y: 0, width: 600, height: 600), "\(doc.view.frame)")
    }),
    ("a deck's page shown when lent comes back filling the holder, even when the pane changed size meanwhile", {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 800, height: 600), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        let page = PreviewDocument(url: "")
        page.agentTerminal = "t1"
        let deck = PreviewDeck(page)
        let pane = NSView(frame: window.contentView!.bounds)
        deck.view.frame = pane.bounds
        pane.addSubview(deck.view)
        try await loaded(page.web, agentPage)
        page.agent.attach()
        deck.view.layoutSubtreeIfNeeded()
        // Another tab shown: the pane leaves the window (never ordered in: off screen anyway).
        guard case .ok = reply({ done in PreviewAgentCommands.run(CommandRequest(arguments: ["action": "snapshot"], folder: "/"), tab: { _ in page }, open: { _ in nil }, reply: { done($0) }) }) else {
            return expect(false, "no snapshot from the hidden tab")
        }
        expect(PreviewBackstage.isBackstage(page.view.window), "lent")
        // The tab's layout changed while the page was away (the owner's print, 2026-12-14).
        deck.view.frame = NSRect(x: 0, y: 0, width: 1100, height: 900)
        deck.view.layoutSubtreeIfNeeded()
        let holder = deck.view.subviews.first { $0 is PageHolder }
        spin(timeout: PreviewBackstage.keepFor + 2) { page.view.superview === holder }
        deck.view.layoutSubtreeIfNeeded()
        expect(page.view.superview === holder && page.view.frame == holder?.bounds, "\(page.view.frame) in \(String(describing: holder?.bounds))")
    }),
    ("the owner back on the tab in the middle of an agent's request: the page is in its pane at once, the request still running", {
        let window = SeenWindow(contentRect: NSRect(x: 0, y: 0, width: 800, height: 600), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        let page = PreviewDocument(url: "")
        page.agentTerminal = "t1"
        // Opened by the agent with the owner on another tab: the deck was never in a window.
        let deck = PreviewDeck(page)
        try await loaded(page.web, agentPage)
        page.agent.attach()
        var got: CommandReply?
        PreviewAgentCommands.run(CommandRequest(arguments: ["action": "wait", "selector": "#nowhere", "timeout": "4"], folder: "/"),
                                 tab: { _ in page }, open: { _ in nil }, reply: { got = $0 })
        expect(PreviewBackstage.isBackstage(page.view.window), "lent")
        // The owner's print, 2026-12-15 (3.2.0): the strip alone, no bar and no page, until the request answered.
        deck.view.frame = window.contentView!.bounds
        window.contentView!.addSubview(deck.view)
        spin(timeout: 1.5) { page.view.window === window }
        window.layoutIfNeeded()
        expect(page.view.window === window && got == nil, "the pane stayed empty during the request")
        expect(page.view.frame.width == 800 && page.view.frame == page.view.superview?.bounds, "\(page.view.frame)")
        spin(timeout: 6) { got != nil }
        guard case .failed(let late) = got else { return expect(false, "the request did not answer: \(String(describing: got))") }
        expect(late.contains("did not show in time"), late)
        expect(page.view.window === window, "still in the pane after the answer")
    }),
    ("a deck's page lent while shown and no longer shown when it returns stays out of the holder", {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 800, height: 600), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        let agentPageDoc = PreviewDocument(url: "")
        agentPageDoc.agentTerminal = "t1"
        let deck = PreviewDeck(agentPageDoc)
        deck.view.frame = window.contentView!.bounds
        window.contentView!.addSubview(deck.view)
        try await loaded(agentPageDoc.web, agentPage)
        agentPageDoc.agent.attach()
        guard case .ok = reply({ done in PreviewAgentCommands.run(CommandRequest(arguments: ["action": "snapshot"], folder: "/"), tab: { _ in agentPageDoc }, open: { _ in nil }, reply: { done($0) }) }) else {
            return expect(false, "no snapshot")
        }
        expect(PreviewBackstage.isBackstage(agentPageDoc.view.window), "lent")
        // The owner chose another page while the agent's was away.
        let owner = PreviewDocument(url: "")
        deck.add(owner, show: true)
        let holder = owner.view.superview
        spin(timeout: PreviewBackstage.keepFor + 2) { agentPageDoc.view.window == nil }
        expect(agentPageDoc.view.superview == nil, "the agent's page came back over the owner's")
        expect(holder?.subviews == [owner.view], "\(String(describing: holder?.subviews))")
    }),
    ("two agents' pages lent at once each get a window of their own, the second not resizing the first", {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 800, height: 600), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        let a = PreviewDocument(url: ""), b = PreviewDocument(url: "")
        a.view.frame = NSRect(x: 0, y: 0, width: 700, height: 500)
        b.view.frame = NSRect(x: 0, y: 0, width: 390, height: 844)
        let releaseA = PreviewBackstage.lend(a.view), releaseB = PreviewBackstage.lend(b.view)
        expect(PreviewBackstage.isBackstage(a.view.window) && PreviewBackstage.isBackstage(b.view.window))
        expect(a.view.window !== b.view.window, "one window each")
        expect(a.view.frame.size == NSSize(width: 700, height: 500), "\(a.view.frame)")
        releaseA()
        releaseB()
        spin(timeout: PreviewBackstage.keepFor + 2) { a.view.window == nil && b.view.window == nil }
        expect(a.view.window == nil && b.view.window == nil, "both windows given up")
    }),
]
