import AppKit
import CoreGraphics
import Checks
@testable import Tabs
import StateGlyph
import UILooks
import Icons
import Terminal

// Tests of the tabs feature. Run with `make macos-test` (see
// shared/checks/Checks.swift for why this is an executable).

/// A document that is nothing but its identity, for the tabs' rules.
@MainActor
final class FakeDocument: TabDocument {
    let view = NSView()
    let identity: String
    var title: String { (identity as NSString).lastPathComponent }
    var hasUnsavedChanges = false
    var onChange: (() -> Void)?
    var closed = false
    /// What confirmClose answers: true closes, as "Descartar" would.
    var closes = true

    init(_ identity: String) { self.identity = identity }

    func focus() {}
    func confirmClose(in window: NSWindow?, then close: @escaping @MainActor () -> Void) { if closes { close() } }
    func close() { closed = true }
}

@MainActor
func makeTabs() -> TabsController {
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1200, height: 600), styleMask: [.titled], backing: .buffered, defer: false)
    let tabs = TabsController(window: window)
    tabs.view.frame = NSRect(x: 0, y: 0, width: 1200, height: 600)
    return tabs
}

@MainActor
func eventually(_ body: () -> Bool) async -> Bool {
    for _ in 0..<100 {
        if body() { return true }
        try? await Task.sleep(nanoseconds: 50_000_000)
    }
    return false
}

let exitCode = await Checks.run(groupChecks + mosaicChecks + [
    ("a terminal moves between tabs with its shell alive (the drawer's ⌘↩); the last one empties the drawer", { @MainActor in
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 800, height: 500), styleMask: [.titled], backing: .buffered, defer: false)
        let drawer = TabsController(window: window), project = TabsController(window: window)
        var emptied = 0
        drawer.onEmpty = { emptied += 1 }
        drawer.newTab(cwd: NSTemporaryDirectory())
        project.newTab(cwd: NSTemporaryDirectory())
        let moved = drawer.takeFocusedTerminal()
        expect(moved != nil && emptied == 1 && drawer.count == 0)
        if let moved { project.adopt(moved) }
        expect(project.count == 2 && project.activeTerminal === moved && moved?.session != nil, "the shell goes on")
        project.closeAll()
    }),
    ("a tab whose agent waits for a permission shows the needs-you glyph and the folder's name (not the agent's title), and the tip says what", {
        let tabs = makeTabs()
        tabs.newTab()
        guard let terminal = tabs.activeTerminal else { return expect(false, "no terminal") }
        // The app gathers every terminal's state on this notice (the bell, the board).
        var notices = 0
        let observer = NotificationCenter.default.addObserver(forName: TerminalView.agentDidChange, object: terminal, queue: .main) { _ in notices += 1 }
        defer { NotificationCenter.default.removeObserver(observer) }
        // As Claude Code does: it names the conversation (OSC 2) and reports blocked (OSC 7501), and keeps running.
        terminal.session?.write("sh -c \"printf '\\\\033]2;Fix login\\\\007\\\\033]7501;state=blocked:app=claude-code:kind=permission:msg=YXBwcm92ZSBCYXNoOiBybSB4\\\\007'; sleep 20\"\n")
        // The tab is named by where the agent works, as the owner asked (2026-11-18), never by the
        // title the agent writes.
        let shown = await eventually { tabs.bar.items.first?.state == .needs && tabs.bar.items.first?.title != "Fix login" }
        expect(shown, "\(tabs.bar.items.map(\.title))")
        expect(notices >= 1, "the terminal tells the app its agent changed")
        expect(tabs.bar.items.first?.tip?.hasPrefix("approve Bash: rm x") == true, "\(String(describing: tabs.bar.items.first?.tip))")
        terminal.session?.write("\u{3}")
        let back = await eventually { tabs.bar.items.first?.state == nil }
        expect(back, "back at the shell, no agent sign: \(tabs.bar.items.map(\.title))")
    }),
    ("a tab with an agent: the glyph of its state, the conversation's name, what it does in the tip", {
        let working = TerminalAgentStatus(state: .working, kind: .none, app: "claude-code", message: "Creating empty file…")
        let waiting = TerminalAgentStatus(state: .blocked, kind: .permission, app: "claude-code", message: "approve Bash: touch x")
        let done = TerminalAgentStatus(state: .done, kind: .none, app: "claude-code", message: "")
        expect(TabAgentTitle.state(working) == .working && TabAgentTitle.state(waiting) == .needs)
        expect(TabAgentTitle.state(done) == .done)
        expect(TabAgentTitle.state(nil) == nil, "no agent, no glyph")
        expect(TabAgentTitle.tip(waiting, folder: "~/code/app") == "approve Bash: touch x\n~/code/app")
        expect(TabAgentTitle.tip(nil, folder: "~/code/app") == "~/code/app")
    }),
    ("a picked element goes to an agent first, then any running program, never an idle shell", {
        let order = AgentCandidate.order([
            AgentCandidate(title: "~/painel", running: false),
            AgentCandidate(title: "npm run dev", running: true),
            AgentCandidate(title: "✳ Ajustar o botão", running: true),
            AgentCandidate(title: "claude", running: false),
            AgentCandidate(title: "Codex", running: true),
        ])
        expect(order == [2, 4, 1], "\(order)")
    }),
    ("a pick goes to the terminal clicked last, in any tab; never clicked ones after", {
        // Terminals 1, 2, 3 in the tabs' order; 3 was clicked, then the
        // preview, then 1, then the preview again: 1 first, then 3.
        expect(AgentCandidate.recentFirst([1, 2, 3], recent: [1, 3]) == [1, 3, 2])
        expect(AgentCandidate.recentFirst([1, 2], recent: [9, 2]) == [2, 1], "a closed terminal is skipped")
        expect(AgentCandidate.recentFirst([1, 2], recent: []) == [1, 2])
    }),
    ("splitting puts the new pane after the old one, half and half", {
        let tree = PaneTree.leaf(1).splitting(1, axis: .horizontal, newPane: 2)
        expect(tree == .split(.horizontal, .leaf(1), .leaf(2), ratio: 0.5))
        let frames = tree.frames(in: CGRect(x: 0, y: 0, width: 201, height: 100), gap: 1)
        expect(frames[1] == CGRect(x: 0, y: 0, width: 100, height: 100), "\(frames)")
        expect(frames[2] == CGRect(x: 101, y: 0, width: 100, height: 100), "\(frames)")
    }),
    ("closing a pane gives its space to the sibling", {
        // 1 | (2 over 3); closing 2 leaves 1 | 3.
        let tree = PaneTree.leaf(1)
            .splitting(1, axis: .horizontal, newPane: 2)
            .splitting(2, axis: .vertical, newPane: 3)
        expect(tree.leaves == [1, 2, 3])
        expect(tree.removing(2) == .split(.horizontal, .leaf(1), .leaf(3), ratio: 0.5))
        expect(tree.removing(1) == .split(.vertical, .leaf(2), .leaf(3), ratio: 0.5))
        expect(PaneTree.leaf(1).removing(1) == nil)
    }),
    ("⌘] and ⌘[ go through the panes in reading order, wrapping", {
        let tree = PaneTree.leaf(1).splitting(1, axis: .horizontal, newPane: 2).splitting(2, axis: .vertical, newPane: 3)
        expect(tree.cycling(from: 1, by: 1) == 2)
        expect(tree.cycling(from: 3, by: 1) == 1)
        expect(tree.cycling(from: 1, by: -1) == 3)
    }),
    ("⌘⌥ arrows go to the pane on that side", {
        // 1 | (2 over 3)
        let tree = PaneTree.leaf(1).splitting(1, axis: .horizontal, newPane: 2).splitting(2, axis: .vertical, newPane: 3)
        let rect = CGRect(x: 0, y: 0, width: 200, height: 200)
        expect(tree.neighbor(of: 1, .right, in: rect) != nil)
        expect(tree.neighbor(of: 2, .down, in: rect) == 3)
        expect(tree.neighbor(of: 3, .up, in: rect) == 2)
        expect(tree.neighbor(of: 3, .left, in: rect) == 1)
        expect(tree.neighbor(of: 1, .left, in: rect) == nil)
    }),
    ("dragging a divider sets the ratio of that split only", {
        let tree = PaneTree.leaf(1).splitting(1, axis: .horizontal, newPane: 2).splitting(2, axis: .vertical, newPane: 3)
        let moved = tree.settingRatio(0.3, at: [true])
        expect(moved == .split(.horizontal, .leaf(1), .split(.vertical, .leaf(2), .leaf(3), ratio: 0.3), ratio: 0.5))
        expect(tree.settingRatio(0.7, at: []) == .split(.horizontal, .leaf(1), .split(.vertical, .leaf(2), .leaf(3), ratio: 0.5), ratio: 0.7))
    }),
    ("a new tab goes right after the active one and becomes active", {
        var list = TabList()
        list.insert(1)
        list.insert(2)
        list.select(1)
        list.insert(3)
        expect(list.order == [1, 3, 2], "\(list.order)")
        expect(list.active == 3)
    }),
    ("positions for ⌘1 to ⌘9", {
        var list = TabList()
        [1, 2, 3].forEach { list.insert($0) }
        expect(list.id(atPosition: 1) == 1 && list.id(atPosition: 3) == 3)
        expect(list.id(atPosition: 5) == nil && list.id(atPosition: 0) == nil)
    }),
    ("leaving a page goes back to the tab used before, else to any other (the board had nowhere to go)", {
        var list = TabList()
        [1, 2].forEach { list.insert($0) }
        list.select(1)
        expect(list.backTo == 2, "used before: \(list.recent)")
        var alone = TabList()
        alone.insert(1)
        expect(alone.backTo == nil, "one tab: nowhere")
        alone.insert(2)
        alone.remove(1)
        alone.insert(3)
        expect(alone.backTo == 2, "the other tab even with no use before it: \(alone.recent)")
    }),
    ("Ctrl+Tab goes back to the tab used before", {
        var list = TabList()
        [1, 2, 3].forEach { list.insert($0) }
        list.select(1)
        expect(list.previouslyUsed == 3, "\(list.recent)")
        expect(list.leastRecentlyUsed == 2, "\(list.recent)")
    }),
    ("closing the active tab activates the one used before it", {
        var list = TabList()
        [1, 2, 3].forEach { list.insert($0) }
        list.select(1)
        list.select(3)
        list.remove(3)
        expect(list.active == 1, "\(String(describing: list.active))")
        list.remove(1)
        list.remove(2)
        expect(list.active == nil && list.order.isEmpty)
    }),
    ("dragging moves a tab to a new position", {
        var list = TabList()
        [1, 2, 3].forEach { list.insert($0) }
        list.move(1, to: 2)
        expect(list.order == [2, 3, 1], "\(list.order)")
        list.move(1, to: -5)
        expect(list.order == [1, 2, 3], "\(list.order)")
    }),
    ("the folder gives the tab title, home is ~", {
        expect(folderTitle("/Users/cadu/projeto", home: "/Users/cadu") == "projeto")
        expect(folderTitle("/Users/cadu", home: "/Users/cadu") == "~")
        expect(folderTitle(nil, home: "/Users/cadu") == "~")
        expect(folderTitle("/", home: "/Users/cadu") == "/")
    }),
    ("a saved layout comes back with the same splits, ratios and folders", {
        let tree = PaneTree.leaf(1).splitting(1, axis: .horizontal, newPane: 2).splitting(2, axis: .vertical, newPane: 3)
            .settingRatio(0.3, at: [])
        let folders = [1: "/a", 2: "/b", 3: "/c"]
        let layout = tree.snapshot { .pane(folder: folders[$0]!) }
        expect(layout.folders == ["/a", "/b", "/c"])
        let snapshot = TabsSnapshot(items: [.terminal(title: "api", layout: layout, focus: 2), .document(identity: "/x.md")], active: 1)
        let data = try! JSONEncoder().encode(snapshot)
        let back = try! JSONDecoder().decode(TabsSnapshot.self, from: data)
        expect(back == snapshot, String(decoding: data, as: UTF8.self))
        var next = 10
        let rebuilt = PaneTree.from(layout) { defer { next += 1 }; return next }
        expect(rebuilt == .split(.horizontal, .leaf(10), .split(.vertical, .leaf(11), .leaf(12), ratio: 0.5), ratio: 0.3), "\(rebuilt)")
    }),
    ("tabs saved and restored come back the same, documents through the app", {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 800, height: 500), styleMask: [.titled], backing: .buffered, defer: false)
        let first = TabsController(window: window)
        // realpath, as the shell reports it: resolvingSymlinksInPath drops /private.
        let tmp = String(cString: realpath(NSTemporaryDirectory(), nil))
        let saved = TabsSnapshot(items: [
            .terminal(title: nil, layout: .pane(folder: tmp), focus: 0),
            .terminal(title: "dois", layout: .split(sideBySide: true, ratio: 0.4, first: .pane(folder: "/"), second: .pane(folder: tmp)), focus: 1),
            .document(identity: "/sumiu.txt"),
        ], active: 1)
        var asked: [String] = []
        first.restore(saved) { asked.append($0); return nil }
        expect(asked == ["/sumiu.txt"] && first.count == 2, "\(asked) \(first.count)")
        // The document could not be reopened: the rest stays, the active one too.
        var expected = saved
        expected.items.removeLast()
        let ok = await eventually { first.snapshot() == expected }
        expect(ok, "\(first.snapshot())")
        first.closeAll()
        expect(first.count == 0)
    }),
    ("a pane's Claude is saved and comes back through the app; a file from before reads the same", {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 800, height: 500), styleMask: [.titled], backing: .buffered, defer: false)
        let tabs = TabsController(window: window)
        let tmp = String(cString: realpath(NSTemporaryDirectory(), nil))
        let agent = TabsSnapshot.PaneAgent(sessionID: "s-1", folder: tmp, configDir: "/u/.claude-bkdg", kitSession: "k-1")
        // As a version with hibernation saved it: it resumes as any other.
        let sleeping = try! JSONDecoder().decode(TabsSnapshot.PaneAgent.self, from: Data(#"{"sessionID":"s-2","folder":"/","hibernated":true}"#.utf8))
        let saved = TabsSnapshot(items: [.terminal(title: nil, layout: .split(sideBySide: true, ratio: 0.5, first: .pane(folder: tmp, agent: agent),
                                                                              second: .pane(folder: "/", agent: sleeping)), focus: 0)], active: 0)
        let json = try! JSONEncoder().encode(saved)
        expect((try? JSONDecoder().decode(TabsSnapshot.self, from: json)) == saved)
        let old = #"{"items":[{"terminal":{"layout":{"pane":{"folder":"/"}},"focus":0}}],"active":0}"#
        expect((try? JSONDecoder().decode(TabsSnapshot.self, from: Data(old.utf8)))?.items == [.terminal(title: nil, layout: .pane(folder: "/"), focus: 0)])
        var restored: [(String, Bool)] = []
        let before = TabsController.restoreAgent
        TabsController.restoreAgent = { terminal, agent, running in
            restored.append((agent.sessionID, running))
            terminal.agentResume = TerminalAgentResume(sessionID: agent.sessionID, folder: agent.folder, configDir: agent.configDir, kitSession: agent.kitSession)
        }
        defer { TabsController.restoreAgent = before }
        tabs.restore(saved) { _ in nil }
        expect(restored.map(\.0) == ["s-1", "s-2"] && restored.allSatisfy { !$0.1 }, "a new shell: not running, \(restored)")
        // Saved again with no Claude running (agentStatus): not saved, as after /exit.
        guard case .terminal(_, .split(_, _, let a, let b), _, _) = tabs.snapshot().items.first else { return expect(false) }
        expect(a == .pane(folder: tmp, agent: nil) && b == .pane(folder: "/", agent: nil), "\(a) \(b)")
        tabs.closeAll()
    }),
    ("a document tab's icon comes from what it shows", {
        expect(TabsController.tabIcon(for: "/repo/README.md").0 == .fileMd)
        expect(TabsController.tabIcon(for: "/repo/App.swift").1 == .systemOrange)
        expect(TabsController.tabIcon(for: "diff:work:/repo/core/build.zig").0 == .fileCode)
        expect(TabsController.tabIcon(for: "history:/repo").0 == .gitCommit)
        expect(TabsController.tabIcon(for: "preview:http://localhost:3000").0 == .globe)
    }),
    ("the middle button closes the tab under it, on release over the same tab", {
        let bar = TabBarView(frame: NSRect(x: 0, y: 0, width: 400, height: 30))
        bar.items = [.init(id: 1, title: "um", active: true), .init(id: 2, title: "dois", active: false)]
        var closed: [Int] = []
        bar.onClose = { closed.append($0) }
        // Built in memory and handed to the view: never posted, so the
        // owner's pointer and apps are untouched.
        func middle(_ type: CGEventType, x: CGFloat) -> NSEvent {
            let cg = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: CGPoint(x: x, y: 10), mouseButton: .center)!
            return NSEvent(cgEvent: cg)!
        }
        bar.otherMouseDown(with: middle(.otherMouseDown, x: 20))
        bar.otherMouseUp(with: middle(.otherMouseUp, x: 20))
        expect(closed == [1], "\(closed)")
        // Pressed on one tab, released on another: nothing closes.
        bar.otherMouseDown(with: middle(.otherMouseDown, x: 20))
        bar.otherMouseUp(with: middle(.otherMouseUp, x: 390))
        expect(closed == [1], "\(closed)")
    }),
    ("panes in a row share the space equally, nested splits too", {
        // 1 | 2 | 3 by splitting the last pane each time.
        let three = PaneTree.leaf(1).splitting(1, axis: .horizontal, newPane: 2)
            .splitting(2, axis: .horizontal, newPane: 3).balanced()
        let frames = three.frames(in: CGRect(x: 0, y: 0, width: 300, height: 100))
        expect(frames.values.allSatisfy { abs($0.width - 100) <= 1 }, "\(frames)")
        // 1 | (2 over 3): the column counts once across, its two halves split down.
        let mixed = PaneTree.leaf(1).splitting(1, axis: .horizontal, newPane: 2)
            .splitting(2, axis: .vertical, newPane: 3).balanced()
        let f = mixed.frames(in: CGRect(x: 0, y: 0, width: 200, height: 100))
        expect(f[1]?.width == 100 && f[2]?.width == 100 && f[2]?.height == 50, "\(f)")
        // Closing one of three gives the other two half each.
        let two = three.removing(2)!.balanced()
        expect(two.frames(in: CGRect(x: 0, y: 0, width: 300, height: 100)).values.allSatisfy { $0.width == 150 })
    }),
    ("a terminal tab's mark (the memory paused, plan 35 I): from the app, after the title, with room for it", {
        let tabs = makeTabs()
        tabs.newTab(cwd: "/")
        var paused = false
        tabs.markOf = { _ in paused ? .pause : nil }
        let plain = tabs.barItems()
        paused = true
        let marked = tabs.barItems()
        expect(plain.first?.mark == nil && marked.first?.mark == .pause, "\(marked)")
        let bar = TabBarView(frame: NSRect(x: 0, y: 0, width: 600, height: 30))
        expect(bar.naturalWidth(marked[0]) > bar.naturalWidth(plain[0]))
        tabs.closeAll()
    }),
    ("a document opens in a tab of its own; its identity again goes back to it", {
        let tabs = makeTabs()
        tabs.newTab(cwd: "/")
        let a = FakeDocument("/repo/a.md")
        tabs.open(a)
        expect(tabs.count == 2 && tabs.activeDocument === a && tabs.activeTerminal == nil)
        tabs.select(position: 1)
        expect(tabs.activeDocument == nil && tabs.activeTerminal != nil)
        tabs.open(FakeDocument("/repo/a.md"))
        expect(tabs.count == 2 && tabs.activeDocument === a, "\(tabs.count)")
        tabs.closeAll()
    }),
    ("an agent's page with no room beside its terminal goes in a tab of its own, behind: the owner's tab stays", {
        let tabs = makeTabs()
        tabs.view.frame = NSRect(x: 0, y: 0, width: 120, height: 120)
        tabs.newTab(cwd: "/")
        let agentTerminal = tabs.activeTerminal!
        tabs.activeTab!.layout.frame = tabs.view.bounds
        let agentTab = tabs.activeTab!
        tabs.newTab(cwd: "/")
        let ownerTab = tabs.activeTab!
        guard !agentTab.canDock, !agentTab.canSplit(axis: .horizontal) else { tabs.closeAll(); return expect(false, "the tab still has room") }
        let page = FakeDocument("preview:agent")
        let shown = tabs.openQuietly(page, besideTerminal: agentTerminal)
        expect(shown == false && tabs.activeTab === ownerTab, "the owner stays where they were")
        expect(tabs.document(identity: "preview:agent") === page && tabs.count == 3, "\(tabs.count)")
        tabs.closeAll()
    }),
    ("the focused pane decides the active terminal or document, in any tab", {
        let tabs = makeTabs()
        tabs.newTab(cwd: "/")
        let tab = tabs.activeTab!
        let b = FakeDocument("/repo/b.swift")
        tabs.split(tab, axis: .horizontal, with: .document(b))
        expect(tabs.activeDocument === b && tabs.activeTerminal == nil && tabs.activePaneCount == 2)
        tabs.focusPane(step: 1)
        expect(tabs.activeDocument == nil && tabs.activeTerminal != nil)
        tabs.newTab(cwd: "/")
        expect(tabs.document(identity: "/repo/b.swift") === b && tabs.allDocuments.count == 1)
        // A new terminal beside a document starts in the document's folder.
        tabs.open(b)
        expect(tabs.activeTab === tab && tabs.activeDocument === b)
        expect(tab.focused.folder == "/repo")
        tabs.closeAll()
        expect(b.closed)
    }),
    ("an old snapshot's document item comes back the same: a document tab is a tab of one pane", {
        let json = """
        {"items":[{"terminal":{"layout":{"pane":{"folder":"/"}},"focus":0}},{"document":{"identity":"/x.md"}}],"active":1}
        """
        let old = try! JSONDecoder().decode(TabsSnapshot.self, from: Data(json.utf8))
        let tabs = makeTabs()
        tabs.restore(old) { FakeDocument($0) }
        expect(tabs.count == 2 && tabs.activeDocument?.identity == "/x.md")
        let ok = await eventually {
            tabs.snapshot() == TabsSnapshot(items: [
                .terminal(title: nil, layout: .pane(folder: "/"), focus: 0),
                .terminal(title: nil, layout: .document(identity: "/x.md"), focus: 0),
            ], active: 1)
        }
        expect(ok, "\(tabs.snapshot())")
        tabs.closeAll()
    }),
    ("a terminal and a document side by side come back side by side; a gone document leaves its room to the others", {
        let tmp = String(cString: realpath(NSTemporaryDirectory(), nil))
        let layout = TabsSnapshot.Layout.split(sideBySide: true, ratio: 0.5, first: .pane(folder: "/"), second: .document(identity: tmp + "/a.md"))
        let saved = TabsSnapshot(items: [.terminal(title: nil, layout: layout, focus: 1)], active: 0)
        let tabs = makeTabs()
        tabs.restore(saved) { FakeDocument($0) }
        let same = await eventually { tabs.snapshot() == saved }
        expect(same && tabs.activeDocument?.identity == tmp + "/a.md", "\(tabs.snapshot())")
        let gone = makeTabs()
        gone.restore(saved) { _ in nil }
        // No terminal in its place (the owner, 2026-12-15): the terminal alone, with the whole tab.
        let alone = TabsSnapshot.Layout.pane(folder: "/")
        let ok = await eventually { gone.snapshot().items == [.terminal(title: nil, layout: alone, focus: 0)] }
        expect(ok, "\(gone.snapshot())")
        tabs.closeAll()
        gone.closeAll()
    }),
    ("beside: a split to the right first, then the document pane is reused, never stacked", {
        let tabs = makeTabs()
        tabs.newTab(cwd: "/")
        tabs.view.layoutSubtreeIfNeeded()
        let a = FakeDocument("/r/a.md"), b = FakeDocument("/r/b.md")
        tabs.open(a, beside: true)
        expect(tabs.count == 1 && tabs.activePaneCount == 2 && tabs.activeDocument === a)
        expect(tabs.activeTab?.tree == .split(.horizontal, .leaf(1), .leaf(2), ratio: 0.5), "\(tabs.activeTab!.tree)")
        tabs.focusPane(step: 1)
        tabs.open(b, beside: true)
        expect(tabs.activePaneCount == 2 && tabs.activeDocument === b && a.closed, "\(tabs.activePaneCount)")
        // Already open: its pane gets the focus, nothing else changes.
        tabs.newTab(cwd: "/")
        tabs.open(FakeDocument("/r/b.md"), beside: true)
        expect(tabs.count == 2 && tabs.activeDocument === b && tabs.activePaneCount == 2)
        tabs.closeAll()
    }),
    ("pane headers on every pane (plan 28); ✕ closes that pane alone; maximize", {
        let tabs = makeTabs()
        tabs.newTab(cwd: "/")
        tabs.view.layoutSubtreeIfNeeded()
        guard let layout = tabs.activeTab?.layout else { return expect(false) }
        layout.layoutSubtreeIfNeeded()
        expect(layout.headerViews.count == 1, "one pane has its header too (the Pane mockup)")
        expect(layout.headerViews.values.first?.frame.origin == .zero && layout.headerViews.values.first?.frame.width == layout.bounds.width,
               "alone, edge to edge with no box around it (2026-12-26)")
        let doc = FakeDocument("/r/CLAUDE.md")
        tabs.open(doc, beside: true)
        layout.layoutSubtreeIfNeeded()
        expect(layout.headerViews.count == 2, "\(layout.headerViews.count)")
        // The gap's grab band sits on top, along all of it, wider than the gap.
        let handles = layout.subviews.compactMap { $0 as? DividerHandle }
        expect(handles.count == 1 && handles[0].frame.height == layout.paneArea.height + 16 && handles[0].frame.width == PaneLayoutView.gap + 16,
               "\(handles.map(\.frame))")
        for y in stride(from: layout.paneArea.minY + 5, to: layout.paneArea.maxY, by: 120) {
            let hit = layout.hitTest(layout.convert(CGPoint(x: handles[0].frame.midX + 6, y: y), to: layout.superview))
            expect(hit is DividerHandle, "the handle at y \(y), not \(String(describing: hit))")
        }
        let docPane = tabs.activeTab!.tree.leaves.last!
        expect(layout.headerViews[docPane]?.info.title == doc.title && layout.headerViews[docPane]?.focused == true)
        // Under the center's padding, the box's line and its header (a document: no body padding).
        let top = layout.paneArea.minY + DesignTokens.Stroke.hairline + PaneHeaderView.height
        expect(layout.panes[docPane]!.frame.minY == top, "the pane starts under its header: \(layout.panes[docPane]!.frame.minY)")
        // Issue #1: the file's ✕ closes the file only, never the tab or the window.
        layout.onHeaderAction?(docPane, .close)
        layout.layoutSubtreeIfNeeded()
        expect(doc.closed && tabs.count == 1 && tabs.activePaneCount == 1 && layout.headerViews.count == 1)
        tabs.open(FakeDocument("/r/b.md"), beside: true)
        let terminalPane = tabs.activeTab!.tree.leaves.first!
        layout.onHeaderAction?(terminalPane, .zoom)
        layout.layoutSubtreeIfNeeded()
        // Maximized: the whole center, no box around it, less its header and the terminal's padding.
        let pad = DesignTokens.Pane.bodyPadding
        let own = TerminalView.innerPadding
        let tall = layout.bounds.height - PaneHeaderView.height - (UILooks.pt(pad.top) - own) - (UILooks.pt(pad.bottom) - own)
        expect(layout.zoomed == terminalPane && layout.panes[terminalPane]!.frame.height == tall, "\(layout.panes[terminalPane]!.frame.height) \(tall)")
        expect(layout.panes[tabs.activeTab!.tree.leaves.last!]!.superview == nil, "the other pane is out of view")
        tabs.toggleZoom()
        layout.layoutSubtreeIfNeeded()
        expect(layout.zoomed == nil && layout.headerViews.count == 2)
        if let dir = ProcessInfo.processInfo.environment["CADEX_SNAPSHOT_DIR"] {
            let root = NSView(frame: NSRect(x: 0, y: 0, width: 900, height: 160))
            root.wantsLayer = true
            root.layer?.backgroundColor = NSColor(white: 0.11, alpha: 1).cgColor
            root.appearance = NSAppearance(named: .darkAqua)
            layout.removeFromSuperview()
            layout.translatesAutoresizingMaskIntoConstraints = true
            layout.frame = root.bounds
            layout.headerStyle = TabBarView.Style(activeFill: .darkGray, hoverFill: .gray, text: .white, secondaryText: NSColor(white: 0.6, alpha: 1),
                                                  accent: NSColor(red: 0.98, green: 0.45, blue: 0.2, alpha: 1))
            root.addSubview(layout)
            let window = NSWindow(contentRect: root.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
            window.appearance = NSAppearance(named: .darkAqua)
            window.contentView = root
            for (id, view) in layout.panes {
                view.wantsLayer = true
                view.layer?.backgroundColor = NSColor(white: id == layout.focused ? 0.13 : 0.1, alpha: 1).cgColor
            }
            layout.layoutSubtreeIfNeeded()
            layout.headerViews.values.forEach { $0.layoutSubtreeIfNeeded() }
            if let bitmap = root.bitmapImageRepForCachingDisplay(in: root.bounds) {
                root.cacheDisplay(in: root.bounds, to: bitmap)
                try? bitmap.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: dir + "/pane-headers.png"))
            }
        }
        tabs.closeAll()
    }),
    ("a pane header under the pointer: the buttons take the time's place, nothing moves, Needs you stays", {
        let root = NSView(frame: NSRect(x: 0, y: 0, width: 760, height: 200))
        root.wantsLayer = true
        root.layer?.backgroundColor = NSColor(white: 0.13, alpha: 1).cgColor
        let window = NSWindow(contentRect: root.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentView = root
        @MainActor func make(_ state: GlyphState, _ trailing: String, width: CGFloat, y: CGFloat) -> PaneHeaderView {
            let header = PaneHeaderView(frame: NSRect(x: 0, y: y, width: width, height: PaneHeaderView.height))
            header.info = PaneHeaderView.Info(title: "Ajustar o cartão de máquinas", icon: .terminalWindow, state: state, detail: "alfa · main",
                                              trailing: trailing, accountSwitch: true, facts: [PaneFact("Model", "Opus 5.6")])
            root.addSubview(header)
            header.layoutSubtreeIfNeeded()
            return header
        }
        @MainActor func all(_ v: NSView) -> [NSView] { [v] + v.subviews.flatMap(all) }
        @MainActor func frames(_ v: NSView) -> [NSRect] { all(v).map { $0.convert($0.bounds, to: v) } }
        @MainActor func text(_ header: PaneHeaderView, _ words: String) -> NSView? { all(header).first { ($0 as? NSTextField)?.stringValue == words } }
        @MainActor func buttons(_ header: PaneHeaderView) -> NSView? { all(header).first { $0 is PaneHeaderButtons } }
        let working = make(.working, "39 min", width: 760, y: 0), needs = make(.needs, "Needs you", width: 760, y: 40)
        let narrow = make(.needs, "Needs you", width: 240, y: 80), rest = make(.working, "39 min", width: 760, y: 120)
        expect(buttons(working)?.alphaValue == 0 && working.hitTest(NSPoint(x: 740, y: 16)) is PaneHeaderButton == false, "out of sight, no click")
        for header in [working, needs, narrow] {
            let before = frames(header)
            header.mouseEntered(with: NSEvent())
            try? await Task.sleep(for: .milliseconds(250))
            header.layoutSubtreeIfNeeded()
            expect(frames(header) == before, "nothing moves under the pointer")
            expect(buttons(header)?.alphaValue == 1)
        }
        expect(text(working, "39 min")?.alphaValue == 0 && text(needs, "Needs you")?.alphaValue == 1)
        if let words = text(needs, "Needs you"), let set = buttons(needs) {
            expect(set.convert(set.bounds, to: needs).maxX <= words.convert(words.bounds, to: needs).minX, "beside, not over")
        }
        expect((text(narrow, "Ajustar o cartão de máquinas")?.frame.width ?? 0) > 60, "a narrow pane keeps its name")
        expect(working.card != nil, "a card with the model")
        working.info.facts = []
        expect(working.card?.canOpen() == false, "no agent any more: no card")
        _ = rest
        if let dir = ProcessInfo.processInfo.environment["CADEX_SNAPSHOT_DIR"], let bitmap = root.bitmapImageRepForCachingDisplay(in: root.bounds) {
            root.cacheDisplay(in: root.bounds, to: bitmap)
            try? bitmap.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: dir + "/header-hover.png"))
        }
    }),
    ("dragging a pane: zones by the diagonals, center and header swap, measured on the start", {
        let three = PaneTree.split(.horizontal, .leaf(1), .split(.horizontal, .leaf(2), .leaf(3), ratio: 0.5), ratio: 0.5)
        expect(three.moving(1, beside: 3, edge: .down) == .split(.horizontal, .leaf(2), .split(.vertical, .leaf(3), .leaf(1), ratio: 0.5), ratio: 0.5))
        expect(three.swapping(1, 3) == .split(.horizontal, .leaf(3), .split(.horizontal, .leaf(2), .leaf(1), ratio: 0.5), ratio: 0.5))
        // Two panes side by side: 1 on the left (0-600), 2 on the right (600-1200), 24 pt headers.
        let frames: [Int: CGRect] = [1: CGRect(x: 0, y: 0, width: 600, height: 600), 2: CGRect(x: 600, y: 0, width: 600, height: 600)]
        func drop(_ x: CGFloat, _ y: CGFloat) -> PaneDrop? { PaneDrop.at(CGPoint(x: x, y: y), dragged: 1, frames: frames, header: 24) }
        expect(drop(900, 10) == PaneDrop(target: 2, side: nil), "the owner's case: right along the header row swaps")
        expect(drop(900, 312) == PaneDrop(target: 2, side: nil), "the center swaps")
        expect(drop(1180, 300) == PaneDrop(target: 2, side: .right) && drop(900, 590) == PaneDrop(target: 2, side: .down))
        expect(drop(1150, 150) == PaneDrop(target: 2, side: .right) && drop(1150, 40) == PaneDrop(target: 2, side: .up), "corners go by the diagonal")
        expect(drop(300, 300) == nil, "over itself: nothing")
        let two = PaneTree.split(.horizontal, .leaf(1), .leaf(2), ratio: 0.5)
        expect(PaneDrop(target: 2, side: .left).applied(to: two, dragged: 1) == .split(.horizontal, .leaf(2), .leaf(1), ratio: 0.5), "a drop that changes nothing swaps")
        expect(PaneDrop(target: 2, side: .down).applied(to: two, dragged: 1) == .split(.vertical, .leaf(2), .leaf(1), ratio: 0.5))
        // A real tab: gray windows while dragging, the real panes only on release.
        let tabs = makeTabs()
        tabs.newTab(cwd: "/")
        tabs.view.layoutSubtreeIfNeeded()
        tabs.open(FakeDocument("/r/a.md"), beside: true)
        guard let layout = tabs.activeTab?.layout else { return expect(false) }
        layout.layoutSubtreeIfNeeded()
        let (terminal, document) = (layout.tree.leaves[0], layout.tree.leaves[1])
        let start = layout.convert(CGPoint(x: 900, y: 10), to: nil)
        let left = layout.convert(CGPoint(x: 20, y: 300), to: nil)
        layout.onHeaderAction?(document, .drag(.began, start))
        layout.onHeaderAction?(document, .drag(.moved, left))
        @MainActor func board() -> PaneDragBoard? { layout.superview?.subviews.compactMap { $0 as? PaneDragBoard }.last }
        expect(board()?.frame == layout.frame && layout.tree.leaves == [terminal, document], "empty boxes over the view, real panes untouched")
        expect(board()?.layer?.backgroundColor == nil, "the window shows between the boxes as it does without the drag")
        if let dir = ProcessInfo.processInfo.environment["CADEX_SNAPSHOT_DIR"] {
            try? await Task.sleep(nanoseconds: 500_000_000)
            if let host = layout.superview, let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
                host.cacheDisplay(in: host.bounds, to: bitmap)
                try? bitmap.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: dir + "/pane-drag.png"))
            }
        }
        layout.onHeaderAction?(document, .drag(.ended, left))
        expect(layout.tree.leaves == [document, terminal], "\(layout.tree)")
        // The tab goes away in the middle of a drag: the panes are in sight when it is back.
        layout.onHeaderAction?(document, .drag(.began, start))
        if let parent = layout.superview {
            layout.removeFromSuperview()
            expect(layout.alphaValue == 1, "in sight again")
            parent.addSubview(layout)
        }
        // Dropped with no zone (over itself): nothing changes.
        layout.onHeaderAction?(terminal, .drag(.began, left))
        layout.onHeaderAction?(terminal, .drag(.ended, layout.convert(CGPoint(x: 900, y: 300), to: nil)))
        expect(layout.tree.leaves == [document, terminal])
        tabs.closeAll()
    }),
    ("dragging a tab: the others slide live, the window cannot move meanwhile, it lands at its middle", {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 800, height: 40), styleMask: [.titled], backing: .buffered, defer: false)
        let bar = TabBarView(frame: NSRect(x: 0, y: 0, width: 600, height: 30))
        window.contentView?.addSubview(bar)
        bar.items = [1, 2, 3].map { TabBarView.Item(id: $0, title: "t\($0)", active: $0 == 1) }
        var moved: (Int, Int)?
        bar.onMove = { moved = ($0, $1) }
        let width = bar.frame(at: 0).width
        bar.mouseEntered(with: NSEvent())
        expect(window.isMovable == false, "the pointer on the strip locks the window before any click")
        bar.beginDrag(1, at: 10)
        bar.moveDrag(to: 10 + width * 1.2)
        expect(bar.dragOrder == [2, 1, 3], "the second slid left while dragging: \(bar.dragOrder)")
        bar.moveDrag(to: 10 + width * 2.2)
        expect(bar.dragOrder == [2, 3, 1])
        bar.endDrag()
        expect(moved?.0 == 1 && moved?.1 == 2, "\(String(describing: moved))")
        bar.mouseExited(with: NSEvent())
        expect(window.isMovable, "free again when the pointer leaves")
    }),
    ("docking: a pane at one side of the outermost split keeps its share", {
        let three = PaneTree.split(.horizontal, .leaf(1), .split(.horizontal, .leaf(2), .leaf(3), ratio: 0.5), ratio: 0.5)
        let docked = three.docking(9, first: false)
        expect(docked == .split(.horizontal, three, .leaf(9), ratio: 0.5))
        expect(three.docking(9, first: true) == .split(.horizontal, .leaf(9), three, ratio: 0.5))
        // A web preview takes 70% beside the terminals, on either side (2026-11-24).
        if case .split(_, let rest, .leaf(9), let terminals) = three.docking(9, first: false, share: 0.7) {
            expect(rest == three && abs(terminals - 0.3) < 0.001, "right: the terminals 30%: \(terminals)")
        } else { expect(false, "docked at the right") }
        expect(three.docking(9, first: true, share: 0.7) == .split(.horizontal, .leaf(9), three, ratio: 0.7), "left: the preview 70%")
        guard case .split(_, let rest, _, let ratio) = docked.balanced(keeping: 9) else { return expect(false) }
        expect(ratio == 0.5, "the file keeps half: \(ratio)")
        expect(rest == three.balanced(), "the panes beside it share theirs evenly")
        guard case .split(_, _, _, let even) = docked.balanced(keeping: nil) else { return expect(false) }
        expect(abs(even - 0.75) < 0.001, "without docking, four in a row")
    }),
    ("beside: the file takes half the tab, the terminals share the rest and get it back (issue #5)", {
        let tabs = makeTabs()
        tabs.newTab(cwd: "/")
        tabs.view.layoutSubtreeIfNeeded()
        tabs.split(.horizontal)
        let terminals = tabs.activeTab!.tree
        let doc = FakeDocument("/r/notes.md")
        tabs.open(doc, beside: true)
        guard let tab = tabs.activeTab, case .split(.horizontal, let rest, .leaf(let docPane), let ratio) = tab.tree else {
            return expect(false, "\(tabs.activeTab!.tree)")
        }
        expect(ratio == 0.5 && rest == terminals && tab.panes[docPane]?.document === doc, "\(tab.tree)")
        // A new terminal splits the terminals' half; the file keeps its own.
        tab.focus(rest.leaves[0])
        tabs.split(.horizontal)
        guard case .split(_, let more, .leaf(docPane), 0.5) = tab.tree else { return expect(false, "\(tab.tree)") }
        expect(more.leaves.count == 3, "\(more)")
        tabs.removePane(docPane, from: tab)
        expect(tab.tree == more.balanced(), "closing the file gives the terminals the whole tab")
        TabsController.documentsOnLeft = true
        tabs.open(FakeDocument("/r/left.md"), beside: true)
        guard case .split(.horizontal, .leaf(let leftPane), more.balanced(), 0.5) = tab.tree else { return expect(false, "\(tab.tree)") }
        expect(tab.panes[leftPane]?.document != nil)
        TabsController.documentsOnLeft = false
        tabs.closeAll()
    }),
    ("beside: an unsaved document is not replaced, and the asking one stays", {
        let tabs = makeTabs()
        tabs.newTab(cwd: "/")
        tabs.view.layoutSubtreeIfNeeded()
        let a = FakeDocument("/r/a.swift")
        tabs.open(a, beside: true)
        a.hasUnsavedChanges = true
        let b = FakeDocument("/r/b.swift")
        tabs.open(b, beside: true)
        expect(tabs.activePaneCount == 3 && !a.closed && tabs.activeDocument === b)
        // The history opening a diff: the diff goes beside it, not over it.
        let c = FakeDocument("diff:work:/r/b.swift")
        tabs.open(c, beside: true, keeping: b)
        expect(!b.closed && tabs.activePaneCount == 4, "\(tabs.activePaneCount)")
        a.hasUnsavedChanges = false
        tabs.closeAll()
    }),
    ("beside with no room to split opens a new tab; the setting off opens a new tab", {
        let tabs = makeTabs()
        tabs.newTab(cwd: "/")
        tabs.view.frame.size.width = 200
        tabs.view.layoutSubtreeIfNeeded()
        tabs.open(FakeDocument("/r/a.md"), beside: true)
        expect(tabs.count == 2 && tabs.activePaneCount == 1, "\(tabs.count)")
        tabs.open(FakeDocument("/r/b.md"), beside: false)
        expect(tabs.count == 3)
        tabs.closeAll()
    }),
    ("a press in a document gives its pane the focus; ⌘] goes through it", {
        let tabs = makeTabs()
        tabs.newTab(cwd: "/")
        tabs.view.layoutSubtreeIfNeeded()
        let a = FakeDocument("/r/a.md")
        tabs.open(a, beside: true)
        tabs.focusPane(step: 1)
        expect(tabs.activeTerminal != nil)
        let press = a.view.gestureRecognizers.compactMap { $0 as? PanePressRecognizer }
        expect(press.count == 1)
        let down = NSEvent.mouseEvent(with: .leftMouseDown, location: .zero, modifierFlags: [], timestamp: 0,
                                      windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
        press.first?.mouseDown(with: down)
        expect(tabs.activeDocument === a && tabs.activeTerminal == nil)
        tabs.focusPane(step: 1)
        expect(tabs.activeTerminal != nil)
        tabs.closeAll()
    }),
    ("⌘D in a document opens a terminal beside it; ⌘W asks the document", {
        let tabs = makeTabs()
        tabs.newTab(cwd: "/")
        tabs.view.layoutSubtreeIfNeeded()
        let a = FakeDocument("/tmp/a.md")
        tabs.open(a, beside: false)
        tabs.view.layoutSubtreeIfNeeded()
        tabs.split(.horizontal)
        expect(tabs.activePaneCount == 2 && tabs.activeTerminal != nil)
        tabs.focusPane(step: -1)
        a.closes = false
        tabs.closeFocusedPane()
        expect(tabs.activePaneCount == 2 && !a.closed, "cancelled: the pane stays")
        a.closes = true
        tabs.closeFocusedPane()
        expect(tabs.activePaneCount == 1 && a.closed && tabs.activeTerminal != nil)
        tabs.closeAll()
    }),
    ("the tab's title and dot come from its panes", {
        let tabs = makeTabs()
        tabs.newTab(cwd: "/")
        tabs.view.layoutSubtreeIfNeeded()
        let a = FakeDocument("/r/a.md")
        tabs.open(a, beside: true)
        expect(tabs.bar.items.first?.title == "a.md")
        a.hasUnsavedChanges = true
        tabs.focusPane(step: 1)
        expect(tabs.bar.items.first?.title.hasPrefix("● ") == true, "\(tabs.bar.items)")
        a.hasUnsavedChanges = false
        tabs.closeAll()
    }),
    ("the strip shows each tab's state glyph before its name; unseen is bold (CADEX_SNAPSHOT_DIR: tab-states.png)", {
        let bar = TabBarView(frame: NSRect(x: 0, y: 0, width: 920, height: 40))
        bar.style = .init(activeFill: DesignTokens.Color.bgChip, hoverFill: DesignTokens.Color.bgSelected,
                          text: DesignTokens.Color.textPrimary, secondaryText: DesignTokens.Color.textSecondary,
                          accent: DesignTokens.Color.stateWorking)
        bar.items = [
            .init(id: 1, title: "Claude", active: true, state: .working),
            .init(id: 2, title: "Fix login", active: false, state: .needs),
            .init(id: 3, title: "bell-cards", active: false, state: .done, unseen: true),
            .init(id: 4, title: "hero-images", active: false, state: .failed),
            .init(id: 5, title: "~", active: false),
        ]
        bar.layoutSubtreeIfNeeded()
        let glyphs = bar.subviews.compactMap { $0 as? StateGlyphView }
        expect(glyphs.count == 4, "\(glyphs.count) glyphs")
        expect(glyphs.contains { $0.state == .working && $0.size == DesignTokens.StateGlyph.sizes[1] }, "active: the larger glyph")
        bar.items.removeLast(2)
        expect(bar.subviews.compactMap { $0 as? StateGlyphView }.count == 3, "a tab gone takes its glyph")
        bar.items += [.init(id: 4, title: "hero-images", active: false, state: .failed), .init(id: 5, title: "~", active: false)]
        snapshot(bar, "tab-states")
    }),
] + pageChecks)

/// With CADEX_SNAPSHOT_DIR set, saves a picture of `view` there, to put the strip beside the mockup.
@MainActor func snapshot(_ view: NSView, _ name: String) {
    guard let dir = ProcessInfo.processInfo.environment["CADEX_SNAPSHOT_DIR"] else { return }
    let window = NSWindow(contentRect: view.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
    window.appearance = NSAppearance(named: .darkAqua)
    let root = NSView(frame: view.bounds)
    root.wantsLayer = true
    root.layer?.backgroundColor = DesignTokens.Color.bgChrome.cgColor
    root.addSubview(view)
    window.contentView = root
    root.layoutSubtreeIfNeeded()
    guard let bitmap = root.bitmapImageRepForCachingDisplay(in: root.bounds) else { return }
    root.cacheDisplay(in: root.bounds, to: bitmap)
    try? bitmap.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name + ".png"))
}
exit(exitCode)
