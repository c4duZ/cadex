import AppKit
import Checks
@testable import CommandPalette
@testable import Shortcuts
import Explorer
import Search
import Editor
import Markdown
import MediaPreview
import Preview
import SourceControl
import GitHistory
import Projects
import Tabs
import Terminal

// Tests of the shortcuts feature. Run with `make macos-test` (see
// shared/checks/Checks.swift for why this is an executable).

/// Every command the app registers, as main.swift does.
@MainActor
func appRegistry() -> CommandRegistry {
    let registry = CommandRegistry()
    let palette = CommandPaletteController(registry: registry) { _ in nil }
    registry.register(palette.openCommand)
    registry.register(StandardCommands.all)
    registry.register(TerminalCommands.all)
    registry.register(TabCommands.all { nil })
    registry.register(ExplorerCommands.all(ExplorerController(root: NSTemporaryDirectory()) { _ in false }))
    registry.register(EditorCommands.all { nil })
    registry.register(MediaCommands.all { nil })
    registry.register(PreviewCommands.all(open: { _, _ in }, active: { nil }))
    registry.register(SourceControlCommands.all(SourceControlController(folder: NSTemporaryDirectory()) { _ in false },
                                                palette: palette))
    registry.register(HistoryCommands.all(open: { _ in }, repository: { nil }, active: { nil }))
    registry.register(ProjectsCommands.all(ProjectsController { fatalError("not called") }, palette: palette) { "/" })
    registry.register(MarkdownCommands.all(MarkdownController(root: NSTemporaryDirectory(), findFiles: { _ in [] }, open: { _, _ in }),
                                           palette: palette) { nil })
    registry.register(SearchCommands.all(SearchController(root: NSTemporaryDirectory(), showHidden: false) { _, _, _ in },
                                         palette: palette))
    return registry
}

/// ⌘Q as the keyboard sends it: down, repeating, up, or ⌘ let go.
@MainActor
func quitKey(_ type: NSEvent.EventType, _ flags: NSEvent.ModifierFlags = .command, repeats: Bool = false) -> NSEvent {
    NSEvent.keyEvent(with: type, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0, context: nil,
                     characters: type == .flagsChanged ? "" : "q", charactersIgnoringModifiers: type == .flagsChanged ? "" : "q",
                     isARepeat: repeats, keyCode: type == .flagsChanged ? 55 : 12)!
}

let exitCode = await Checks.run([
    ("⌘Q quits only when held: a tap, ⌘ let go or a lost release do not, and holding quits once", { @MainActor in
        let registry = CommandRegistry()
        var quits = 0, shown: [String] = [], hidden = 0
        var held: NSEvent.ModifierFlags = .command
        registry.register(Command(id: "app.quit", title: "Quit", category: .app, defaultShortcut: "cmd+q", action: .run { quits += 1 }))
        let hold = HoldToQuit(seconds: 0.1, notice: .init(show: { keys, _ in shown.append(keys) }, hide: { hidden += 1 }), modifiersNow: { held })
        let dispatcher = ShortcutDispatcher(registry: registry, keymap: Keymap(registry: registry), hold: hold)
        let wait = { try await Task.sleep(for: .milliseconds(250)) }

        expect(dispatcher.handle(quitKey(.keyDown)), "taken: the menu's ⌘Q must not see it")
        hold.released(quitKey(.keyUp))
        try await wait()
        expect(quits == 0 && shown == ["⌘Q"] && hidden == 1, "a tap: \(quits) \(shown) \(hidden)")

        _ = dispatcher.handle(quitKey(.keyDown))
        hold.released(quitKey(.flagsChanged, []))
        try await wait()
        expect(quits == 0, "⌘ let go first")

        _ = dispatcher.handle(quitKey(.keyDown))
        held = []
        try await wait()
        expect(quits == 0 && !hold.isHolding, "the release reached another app")

        held = .command
        _ = dispatcher.handle(quitKey(.keyDown))
        expect(dispatcher.handle(quitKey(.keyDown, repeats: true)), "the repeats are taken too")
        try await wait()
        expect(quits == 1, "held to the end: \(quits)")
        expect(dispatcher.handle(quitKey(.keyDown, repeats: true)) && !hold.isHolding, "still down after it: no second round")

        HoldToQuit.isOn = false
        defer { HoldToQuit.isOn = true }
        _ = dispatcher.handle(quitKey(.keyDown))
        expect(quits == 2, "off: at once, as before")
    }),
    ("the notice says the keys and its line fills", { @MainActor in
        let view = HoldToQuitView(text: "Hold ⌘Q to quit")
        view.frame.size = view.fittingSize
        expect(view.frame.width > 100 && view.frame.height > 40, "\(view.frame)")
        if let path = ProcessInfo.processInfo.environment["CADEX_HOLD_SHOT"], let picture = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
            view.fill(in: 1)
            view.cacheDisplay(in: view.bounds, to: picture)
            try picture.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
        }
    }),
    ("a press another part takes first ends there: ⌘1 in ⌘J's list is not tab.select-1", { @MainActor in
        let registry = CommandRegistry()
        var ran = 0
        registry.register(Command(id: "tab.select-1", title: "Tab 1", category: .tabs, defaultShortcut: "cmd+1", action: .run { ran += 1 }))
        let dispatcher = ShortcutDispatcher(registry: registry, keymap: Keymap(registry: registry))
        guard let press = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0, windowNumber: 0, context: nil,
                                           characters: "1", charactersIgnoringModifiers: "1", isARepeat: false, keyCode: 18) else { return expect(false) }
        var wanted = true
        dispatcher.takenFirst = { _ in wanted }
        expect(dispatcher.handle(press) && ran == 0, "the palette took it: handled, the command not run")
        wanted = false
        expect(dispatcher.handle(press) && ran == 1, "otherwise the shortcut runs")
    }),
    ("a key marked for a window that cannot take the keyboard (the echo of the preview agent's key) runs no shortcut", { @MainActor in
        let registry = CommandRegistry()
        var ran = 0
        registry.register(Command(id: "preview.stop-picking", title: "Stop", category: .view, defaultShortcut: "escape", action: .run { ran += 1 }))
        let dispatcher = ShortcutDispatcher(registry: registry, keymap: Keymap(registry: registry))
        let sink = NSWindow(contentRect: .zero, styleMask: [.borderless], backing: .buffered, defer: false)
        sink.isReleasedWhenClosed = false
        defer { sink.close() }
        @MainActor func escape(_ window: Int) -> NSEvent? {
            NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: window, context: nil,
                             characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: 53)
        }
        guard let echo = escape(sink.windowNumber), let typed = escape(0) else { return expect(false) }
        expect(!dispatcher.handle(echo) && ran == 0, "the echo is no one's press")
        expect(dispatcher.handle(typed) && ran == 1, "the owner's Esc runs it")
    }),
    ("⇧⌘H, as the keyboard sends it (H in capitals, the h key), runs its command (a shifted letter reaches the dispatcher)", { @MainActor in
        let registry = CommandRegistry()
        var ran = 0
        registry.register(Command(id: "preview.open", title: "Preview", category: .view, defaultShortcut: "cmd+shift+h", action: .run { ran += 1 }))
        let dispatcher = ShortcutDispatcher(registry: registry, keymap: Keymap(registry: registry))
        guard let press = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [.command, .shift], timestamp: 0, windowNumber: 0, context: nil,
                                           characters: "H", charactersIgnoringModifiers: "H", isARepeat: false, keyCode: 4) else { return expect(false) }
        expect(KeyCombo(event: press)?.description == "shift+cmd+h", String(describing: KeyCombo(event: press)?.description))
        expect(dispatcher.handle(press) && ran == 1)
    }),
    ("key combinations parse, print and label", {
        let combo = KeyCombo("cmd+shift+d")
        expect(combo == KeyCombo(key: "d", command: true, shift: true))
        expect(combo?.description == "shift+cmd+d")
        expect(combo?.label == "⇧⌘D")
        expect(KeyCombo("cmd+opt+left")?.label == "⌥⌘←")
        expect(KeyCombo("ctrl+tab")?.isTerminalControlKey == false)
        expect(KeyCombo("ctrl+b")?.isTerminalControlKey == true)
        expect(KeyCombo("hyper+x") == nil)
        expect(KeyCombo("cmd+") == nil)
    }),
    ("every default shortcut points to a registered command, without repeats", {
        let registry = appRegistry()
        let keymap = Keymap(registry: registry)
        expect(keymap.problems.isEmpty, "\(keymap.problems)")
        for (_, id) in keymap.bindings { expect(registry.command(id) != nil, id) }
        expect(keymap.command(for: KeyCombo("cmd+k")!) == "palette.open")
        expect(keymap.combo(for: "terminal.clear")?.label == "⌘L")
    }),
    ("⌘ + arrow goes to the pane on that side, else on to what had it (⌘↑: the history's top)", {
        let keymap = Keymap(registry: appRegistry())
        expect(keymap.commands(for: KeyCombo("cmd+up")!) == ["pane.focus-up", "terminal.scroll-top"], "\(keymap.commands(for: KeyCombo("cmd+up")!))")
        expect(keymap.commands(for: KeyCombo("cmd+left")!) == ["pane.focus-left"])
        expect(keymap.combo(for: "terminal.scroll-top")?.label == "⌘↑", "the menu still shows it")
        expect(keymap.command(for: KeyCombo("cmd+d")!) == "pane.split-auto")
        expect(keymap.command(for: KeyCombo("cmd+opt+right")!) == "pane.move-right")
    }),
    ("the preferences file overrides, adds and turns off shortcuts", {
        let registry = appRegistry()
        var keymap = Keymap(registry: registry)
        keymap.applyPreferences([
            "cmd+shift+l": "terminal.clear",
            "cmd+l": NSNull(),
            "cmd+f": "edit.copy",
            "ctrl+r": "edit.find",
            "cmd+j": "nao.existe",
        ], registry: registry)
        expect(keymap.command(for: KeyCombo("cmd+shift+l")!) == "terminal.clear")
        expect(keymap.command(for: KeyCombo("cmd+l")!) == nil)
        expect(keymap.command(for: KeyCombo("cmd+f")!) == "edit.copy")
        expect(keymap.command(for: KeyCombo("ctrl+r")!) == nil, "Ctrl+letter is the terminal's")
        expect(keymap.problems.count == 3, "\(keymap.problems)")
    }),
    ("every command that can run is found by its own title", {
        let registry = appRegistry()
        // The ones that cannot run now are left out of the palette.
        for command in registry.commands where command.unavailableReason() == nil {
            let found = PaletteModel.items(for: command.title, registry: registry) { _ in nil }.map(\.id)
            expect(found.contains(command.id), "\(command.id) not found by \"\(command.title)\"")
        }
        expect(registry.commands.allSatisfy { !$0.title.isEmpty })
    }),
    ("every menu item runs a registered command", {
        let registry = appRegistry()
        let menu = CommandMenu(registry: registry) { _ in nil }.build()
        // Every level (the areas' submenus, plan 37); the palette is also in Help.
        func ids(_ items: [NSMenuItem]) -> [String] {
            items.flatMap { item in [item.representedObject as? String].compactMap { $0 } + ids(item.submenu?.items ?? []) }
        }
        let all = ids(menu.items)
        expect(Set(all) == Set(registry.commands.map(\.id)), "every command is in the menu")
        expect(all.allSatisfy { registry.command($0) != nil })
    }),
    ("shortcuts from settings.json override and turn off defaults", {
        let registry = appRegistry()
        var keymap = Keymap(registry: registry)
        keymap.applyPreferences(["cmd+shift+t": "tab.new", "cmd+l": nil] as [String: String?], registry: registry)
        expect(keymap.command(for: KeyCombo("cmd+shift+t")!) == "tab.new")
        expect(keymap.command(for: KeyCombo("cmd+l")!) == nil)
        expect(keymap.problems.isEmpty, "\(keymap.problems)")
    }),
])
exit(exitCode)
