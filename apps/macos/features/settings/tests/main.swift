import Checks
import AppKit
@testable import Settings
import Themes
import CommandPalette
import Shortcuts
import UILooks
import Customize

// Tests of the settings feature. Run with `make macos-test` (see
// shared/checks/Checks.swift for why this is an executable).

let exitCode = await Checks.run([
    ("the Shortcuts page has one light button for each command, Default only where it was changed, and goes when the window closes", {
        // The owner's app, 2026-12-25: 754 system buttons, 270 MB, held after the window closed.
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("keys-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: file) }
        let store = SettingsStore(file: file)
        store.update { $0.shortcuts = ["cmd+shift+y": "test.one"] }
        let registry = CommandRegistry()
        for id in ["test.one", "test.two", "test.three"] {
            registry.register(Command(id: id, title: id, category: .app, defaultShortcut: id == "test.two" ? "cmd+shift+u" : nil, action: .run {}))
        }
        let controller = SettingsWindowController(store: store, registry: registry, keymap: { Keymap(registry: registry) },
                                                  suspendShortcuts: { _ in }, relaunch: {})
        for i in 0..<300 { registry.register(Command(id: "test.many-\(i)", title: "many \(i)", category: .terminal, action: .run {})) }
        controller.show(section: "allShortcuts")
        func lists(_ v: NSView) -> [LazyRows] { ((v as? LazyRows).map { [$0] } ?? []) + v.subviews.flatMap(lists) }
        @MainActor func list() -> LazyRows? {
            controller.window?.contentView?.layoutSubtreeIfNeeded()
            return controller.window?.contentView.flatMap { lists($0).first }
        }
        func buttons(_ v: NSView) -> [DesignButtonView] { ((v as? DesignButtonView).map { [$0] } ?? []) + v.subviews.flatMap(buttons) }
        guard let shown = list() else { return expect(false, "no list on the page") }
        expect(shown.made > 5 && shown.made < 100, "only the rows in reach are made: \(shown.made) of 300")
        let titles = buttons(shown)
        expect(titles.allSatisfy { !$0.isBordered } && titles.filter { $0.title.contains("U") }.count == 1, "the keys are the title")
        expect(titles.filter { $0.toolTip != nil }.count == 1, "Default only where the shortcut was changed")
        let clip = shown.enclosingScrollView?.contentView
        let before = Set(titles.map(ObjectIdentifier.init))
        clip?.scroll(to: NSPoint(x: 0, y: shown.frame.height - 300))
        expect(shown.made > 5 && shown.made < 100, "at the end too: \(shown.made)")
        expect(!buttons(shown).contains { before.contains(ObjectIdentifier($0)) }, "the first rows are gone")
        controller.window?.close()
        expect(controller.window?.contentView.map(lists)?.isEmpty == true, "no page is kept in the closed window")
        controller.show()
        expect((list()?.made ?? 0) > 5, "shown again, the page is back")
        controller.window?.close()
    }),
    ("the window opacity moving keeps the open page: the slider under the pointer is not swapped", {
        // The owner, 2026-11-27: each value rebuilt the page, the slider was replaced mid-drag and
        // jumped back. A glass that turns solid, or strong, still rebuilds it.
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("opacity-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: file) }
        let controller = SettingsWindowController(store: SettingsStore(file: file), registry: CommandRegistry(),
                                                  keymap: { Keymap(registry: CommandRegistry()) }, suspendShortcuts: { _ in }, relaunch: {})
        Glass.set(opacity: 0.4)
        controller.show(section: "appearance")
        defer { controller.window?.close(); Glass.set(opacity: nil) }
        @MainActor func sliders() -> [NSSlider] {
            func walk(_ v: NSView) -> [NSSlider] { ((v as? NSSlider).map { [$0] } ?? []) + v.subviews.flatMap(walk) }
            return controller.window?.contentView.map(walk) ?? []
        }
        guard let before = sliders().first else { return expect(false, "no slider on the appearance page") }
        Glass.set(opacity: 0.6)
        expect(sliders().contains { $0 === before }, "the same slider after the opacity moved")
        Glass.set(opacity: 0.6, strong: true)
        expect(!sliders().contains { $0 === before }, "the strong glass rebuilds the page")
    }),
    ("the themes page saves what is chosen: Glow in the Pane borders popup, and the window opacity without a mouse-up", {
        // The owner, 2026-11-27: Strong glass chosen in Settings, nothing changed and Settings
        // showed Normal again (every popup lost its action).
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("glass-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: file) }
        let store = SettingsStore(file: file)
        let catalog = SettingsCatalog(store: store)
        let view = SettingsPage.make(title: "Appearance", groups: catalog.appearance())
        func popups(_ v: NSView) -> [NSPopUpButton] { ((v as? NSPopUpButton).map { [$0] } ?? []) + v.subviews.flatMap(popups) }
        guard let borders = popups(view).first(where: { $0.itemArray.contains { $0.representedObject as? String == "glow" } }) else {
            return expect(false, "no Pane borders popup")
        }
        borders.selectItem(at: borders.itemArray.firstIndex { $0.representedObject as? String == "glow" }!)
        borders.sendAction(borders.action, to: borders.target)
        expect(store.settings.appearance.paneBorder == "glow", store.settings.appearance.paneBorder)
        expect(SettingsStore(file: file).settings.appearance.paneBorder == "glow", "saved to the file")
        // The window opacity: a move without the mouse coming up (a key, the last drag) is saved too.
        func sliders(_ v: NSView) -> [NSSlider] { ((v as? NSSlider).map { [$0] } ?? []) + v.subviews.flatMap(sliders) }
        guard let opacity = sliders(view).first(where: { $0.maxValue == Settings.windowOpacityRange.upperBound && $0.minValue == Settings.windowOpacityRange.lowerBound })
        else { return expect(false, "no opacity slider") }
        opacity.doubleValue = 0.5
        opacity.sendAction(opacity.action, to: opacity.target)
        let end = Date().addingTimeInterval(2)
        while store.settings.appearance.windowOpacity != 0.5, Date() < end { try await Task.sleep(nanoseconds: 50_000_000) }
        expect(SettingsStore(file: file).settings.appearance.windowOpacity == 0.5, "\(store.settings.appearance.windowOpacity)")
    }),
    ("terminal.newPane: mosaic by default, beside read and saved, anything else ignored", {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("newpane-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: file) }
        let store = SettingsStore(file: file)
        expect(store.settings.terminal.newPane == "mosaic")
        store.update { $0.terminal.newPane = "beside" }
        expect(SettingsStore(file: file).settings.terminal.newPane == "beside", "saved to the file")
        let text = (try? String(contentsOf: file, encoding: .utf8)) ?? ""
        try? text.replacingOccurrences(of: "\"beside\"", with: "\"spiral\"").write(to: file, atomically: true, encoding: .utf8)
        expect(SettingsStore(file: file).settings.terminal.newPane == "mosaic", "an unknown value keeps the default")
    }),
    ("the agents' settings guide has every key settings.json writes, and its theme example is a theme", {
        // Cadex configured by agents (the owner, 2026-11-22): a key added without its line in the
        // guide (core/features/agent-tools/guides/settings.md) fails here.
        let guidePath = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../../../../../core/features/agent-tools/guides/settings.md").standardized.path
        guard let guide = try? String(contentsOfFile: guidePath, encoding: .utf8) else { return expect(false, "no guide at \(guidePath)") }
        let written = try JSONSerialization.jsonObject(with: SettingsFile.write(Settings())) as! [String: Any]
        var missing: [String] = []
        for (section, value) in written where section != "version" && section != "shortcuts" {
            for key in (value as? [String: Any] ?? [:]).keys where !guide.contains("`\(section).\(key)`") {
                missing.append("\(section).\(key)")
            }
        }
        expect(missing.isEmpty, "keys not in the guide: \(missing.sorted())")
        guard let start = guide.range(of: "{ \"name\": \"My theme\""),
              let end = guide.range(of: "```", range: start.upperBound..<guide.endIndex) else { return expect(false, "no theme example") }
        let theme = try ThemeFile.read(Data(guide[start.lowerBound..<end.lowerBound].utf8))
        expect(theme.name == "My theme" && theme.dark, "the example reads as a theme")
    }),
    ("one glass: a file in the strong glass keeps its look at the slider's floor once, and the glass key is gone", {
        // The owner, 2026-11-27: the slider changed nothing under the strong glass (its tint held at
        // 0.62); one glass now, the opacity its tint.
        func read(_ json: String) -> Settings { SettingsFile.read(Data(json.utf8)).0 }
        expect(read(#"{"version": 7, "appearance": {"glass": "strong", "windowOpacity": 0.5}}"#).appearance.windowOpacity == 0.1)
        expect(read(#"{"version": 7, "appearance": {"glass": "normal", "windowOpacity": 0.3}}"#).appearance.windowOpacity == 0.3, "the normal glass keeps its opacity")
        expect(read(#"{"version": 8, "appearance": {"glass": "strong", "windowOpacity": 0.2}}"#).appearance.windowOpacity == 0.2, "after the move, the slider is the owner's")
        let written = String(decoding: SettingsFile.write(read(#"{"version": 7, "appearance": {"glass": "strong"}}"#)), as: UTF8.self)
        expect(!written.contains("\"glass\""), "no glass key written")
    }),
    ("an old file on Caffeine moves to Cadex Night once; a theme picked since stays (ADR 0035)", {
        func read(_ json: String) -> Settings { SettingsFile.read(Data(json.utf8)).0 }
        let old = read(#"{"appearance": {"theme": "caffeine", "darkTheme": "caffeine"}}"#)
        expect(old.appearance.theme == "cadex-night", old.appearance.theme)
        expect(old.appearance.darkTheme == "caffeine", "a dark theme was a choice: it stays")
        expect(read(#"{"version": 99}"#).version == 99, "a newer file keeps its version")
        expect(read(#"{"version": 4, "terminal": {"lineHeight": 1}}"#).terminal.lineHeight == 1.6, "the old default moves to the mockups' 1.6")
        expect(read(#"{"version": 4, "terminal": {"lineHeight": 1.2}}"#).terminal.lineHeight == 1.2, "a height the owner chose stays")
        expect(read(#"{"version": 5, "terminal": {"lineHeight": 1}}"#).terminal.lineHeight == 1, "after the move, 1 is a choice")
        expect(read(#"{"appearance": {"theme": "dracula"}}"#).appearance.theme == "dracula")
        expect(read(#"{"version": 2, "appearance": {"theme": "caffeine"}}"#).appearance.theme == "caffeine")
        expect(Settings().appearance.theme == "cadex-night")
        let written = try JSONSerialization.jsonObject(with: SettingsFile.write(old)) as! [String: Any]
        expect(written["version"] as? Int == Settings.currentVersion)
    }),
    ("About: the update's line and button from the app, a row per link, each link a command; no selectable text", {
        // The owner, 2026-12-14: no way to force the update from the settings, and the credits'
        // paragraph came up selected in blue.
        var ran: [String] = []
        let available = AboutUpdate(status: "A versão 9.9.9 está disponível", button: ("Instalar e reabrir", "app.install-update"))
        let catalog = SettingsCatalog(store: SettingsStore(file: FileManager.default.temporaryDirectory.appendingPathComponent("about-\(UUID()).json")))
        catalog.aboutUpdate = { available }
        catalog.run = { ran.append($0) }
        let page = SettingsPage.make(title: "Cadex", groups: catalog.about())
        page.frame = NSRect(x: 0, y: 0, width: 760, height: 720)
        page.layoutSubtreeIfNeeded()
        func walk(_ v: NSView) -> [NSView] { [v] + v.subviews.flatMap(walk) }
        let views = walk(page)
        let texts = views.compactMap { $0 as? NSTextField }
        expect(texts.contains { $0.stringValue == "A versão 9.9.9 está disponível" }, "the update's line")
        expect(!texts.contains { $0.isSelectable }, "no selectable text: it showed selected in blue")
        guard let button = views.compactMap({ $0 as? NSButton }).first(where: { $0.title == "Instalar e reabrir" }) else {
            return expect(false, "no install button")
        }
        button.performClick(nil)
        expect(ran == ["app.install-update"], "\(ran)")
        let links = views.filter { $0.accessibilityRole() == .link }
        expect(links.count == AboutLinks.all.count, "a row per link: \(links.count)")
        _ = links.first?.accessibilityPerformPress()
        expect(ran.last == AboutLinks.all.first?.id, "a link runs its command: \(ran)")
        expect(Set(AboutLinks.commands.map(\.id)) == Set(AboutLinks.all.map(\.id)), "each link is a command")
        snapshot(page, "about")
    }),
    ("settings saved and read back are the same", {
        var settings = Settings()
        settings.terminal.fontSize = 15
        settings.terminal.cursor = "block"
        settings.appearance.theme = "tokyo-night"
        settings.appearance.backgroundImage = "/tmp/fundo.png"
        settings.explorer.showHidden = false
        settings.explorer.followTerminal = false
        settings.markdown.openAs = "rendered"
        settings.general.openFiles = "tab"
        settings.general.language = "pt"
        settings.power.mode = "running"
        settings.power.onAtLaunch = true
        settings.power.keepDisplayOn = true
        settings.shortcuts = ["cmd+shift+t": "tab.new", "cmd+t": nil]
        settings.appearance.darkTheme = "catppuccin-macchiato"
        settings.appearance.lightTheme = "github"
        settings.appearance.accent = "#FF8800"
        settings.appearance.highContrast = true
        settings.appearance.uiZoom = 1.25
        settings.appearance.density = "compact"
        settings.appearance.uiFont = "Avenir Next"
        settings.appearance.uiFontSize = 14
        settings.terminal.minimumContrast = 4.5
        settings.terminal.lineHeight = 1.2
        settings.terminal.letterSpacing = 0.5
        settings.terminal.fontFeatures = ["calt", "liga", "ss01", "-zero"]
        settings.tabs.documentSide = "left"
        let (read, problems) = SettingsFile.read(SettingsFile.write(settings))
        expect(problems.isEmpty, "\(problems)")
        expect(read == settings, "\(read)")
    }),
    ("plan 15's values out of range are clamped; a bad accent or feature is a problem", {
        let json = #"{"terminal": {"lineHeight": 9, "letterSpacing": -5, "minimumContrast": 40, "fontFeatures": ["calt", "ligatures"]},"#
            + #" "appearance": {"accent": "orange", "uiZoom": 3, "density": "tiny"},}"#
        let (read, problems) = SettingsFile.read(Data(json.utf8))
        expect(read.terminal.lineHeight == 2 && read.terminal.letterSpacing == -1 && read.terminal.minimumContrast == 21)
        expect(read.terminal.fontFeatures == ["calt"] && read.appearance.accent.isEmpty, "\(read.terminal.fontFeatures)")
        expect(read.appearance.uiZoom == 1.5 && read.appearance.density == "normal")
        expect(problems.count == 3, "\(problems)")
    }),
    ("the active account and the projects' accounts are kept; a wrong one is a warning", {
        var settings = Settings()
        expect(settings.agents.activeAccount.isEmpty && settings.agents.projectAccounts.isEmpty)
        settings.agents.activeAccount = "~/.claude-work"
        settings.agents.projectAccounts = ["~/code/app": "~/.claude-bkdg"]
        let read = SettingsFile.read(SettingsFile.write(settings)).0
        expect(read.agents.activeAccount == "~/.claude-work" && read.agents.projectAccounts == ["~/code/app": "~/.claude-bkdg"])
        let (bad, problems) = SettingsFile.read(Data(#"{"agents": {"projectAccounts": ["x"]}}"#.utf8))
        expect(bad.agents.projectAccounts.isEmpty && problems.count == 1, "\(problems)")
    }),
    ("the browser size's screen: any <width>x<height> in range is kept, anything else is a problem", {
        expect(Settings.screenSize("2560x1440")! == (2560, 1440) && Settings.screenSize("1440 × 900")! == (1440, 900))
        expect(Settings.screenSize("1920") == nil && Settings.screenSize("100x100") == nil && Settings.screenSize("9000x5000") == nil)
        let (read, problems) = SettingsFile.read(Data(#"{"preview": {"browserSize": "2560x1440"}}"#.utf8))
        expect(read.preview.browserSize == "2560x1440" && problems.isEmpty, "\(problems)")
        let (bad, wrong) = SettingsFile.read(Data(#"{"preview": {"browserSize": "big"}}"#.utf8))
        expect(bad.preview.browserSize == "1920x1080" && wrong.count == 1, "\(wrong)")
    }),
    ("the old panes' settings (the shade and the headers, gone in plan 28) read with no problem", {
        let (_, problems) = SettingsFile.read(Data(#"{"tabs": {"unfocusedDim": 0.3, "paneHeaders": "never", "documentSide": "left"}}"#.utf8))
        expect(problems.isEmpty, "\(problems)")
    }),
    ("a file of the old sidebar (its icon list, gone in plan 27) reads with no problem", {
        let (read, problems) = SettingsFile.read(Data(#"{"version": 4, "sidebar": {"items": ["files", "agents"]}}"#.utf8))
        expect(problems.isEmpty && read.version == Settings.currentVersion, "\(problems)")
    }),
    ("the right panel opens on Changes; open or closed and its tab come back; a tab it lacks is a problem", {
        let fresh = SettingsFile.read(Data("{}".utf8)).0.inspector
        expect(fresh.visible && fresh.tab == "changes", "\(fresh)")
        var settings = Settings()
        settings.inspector.visible = false
        settings.inspector.tab = "history"
        expect(SettingsFile.read(SettingsFile.write(settings)).0.inspector == settings.inspector)
        let (read, problems) = SettingsFile.read(Data(#"{"inspector": {"tab": "accounts"}}"#.utf8))
        expect(read.inspector.tab == "changes" && problems.count == 1, "\(problems)")
        settings.inspector.width = 410
        expect(SettingsFile.read(SettingsFile.write(settings)).0.inspector.width == 410, "the dragged width comes back")
        expect(SettingsFile.read(Data(#"{"inspector": {"width": 5000}}"#.utf8)).0.inspector.width == Settings.inspectorWidths.upperBound, "kept in range")
    }),
    ("the interface is in English unless the file says pt; anything else is a problem", {
        expect(SettingsFile.read(Data("{}".utf8)).0.general.language == "en")
        let (read, problems) = SettingsFile.read(Data(#"{"general": {"language": "fr"}}"#.utf8))
        expect(read.general.language == "en" && problems.count == 1, "\(problems)")
    }),
    ("the coffee turns on always unless the file says running; off at launch", {
        let defaults = SettingsFile.read(Data("{}".utf8)).0.power
        expect(defaults.mode == "always" && !defaults.onAtLaunch)
        let (read, problems) = SettingsFile.read(Data(#"{"power": {"mode": "forever"}}"#.utf8))
        expect(read.power.mode == "always" && problems.count == 1, "\(problems)")
    }),
    ("a note opens as source unless the file says rendered; anything else is a problem", {
        let (read, problems) = SettingsFile.read(Data(#"{"markdown": {"openAs": "slides"}}"#.utf8))
        expect(read.markdown.openAs == "source" && problems.count == 1, "\(problems)")
    }),
    ("the tailnet's machines are read unless turned off; the users kept per machine", {
        expect(SettingsFile.read(Data("{}".utf8)).0.machines == Settings.Machines())
        var settings = Settings()
        settings.machines.tailscale = false
        settings.machines.acceptRemote = true
        settings.machines.users = ["pc.tail1234.ts.net": "dev"]
        let (read, problems) = SettingsFile.read(SettingsFile.write(settings))
        expect(problems.isEmpty && read.machines == settings.machines, "\(read.machines) \(problems)")
        let (bad, wrong) = SettingsFile.read(Data(#"{"machines": {"tailscale": 1, "users": ["dev"]}}"#.utf8))
        expect(bad.machines.tailscale && bad.machines.users.isEmpty && wrong.count == 2, "\(wrong)")
    }),
    ("orchestration: off by default, kept across a write, numbers bounded", {
        let defaults = SettingsFile.read(Data("{}".utf8)).0.orchestration
        expect(!defaults.enabled && !defaults.automations && defaults.maxAgents == 6 && defaults.maxDepth == 2)
        expect(defaults.heartbeatMinutes == 10 && defaults.keepAwakeDuringRuns && defaults.defaultBudgetUsd == 5 && defaults.defaultMaxMinutes == 60)
        var settings = Settings()
        settings.orchestration.enabled = true
        settings.orchestration.maxAgents = 3
        settings.orchestration.defaultBudgetUsd = 2.5
        let (read, problems) = SettingsFile.read(SettingsFile.write(settings))
        expect(problems.isEmpty && read.orchestration == settings.orchestration, "\(read.orchestration) \(problems)")
        let (wild, _) = SettingsFile.read(Data(#"{"orchestration": {"maxAgents": 500, "maxDepth": -3, "defaultBudgetUsd": 0}}"#.utf8))
        expect(wild.orchestration.maxAgents == 20 && wild.orchestration.maxDepth == 0 && wild.orchestration.defaultBudgetUsd == 0.1)
    }),
    ("the memory is on and shared across accounts unless the file says otherwise", {
        let defaults = SettingsFile.read(Data("{}".utf8)).0.memory
        expect(defaults.enabled && defaults.shareAcrossAccounts && defaults.consolidateInSession && defaults.consolidateAtContext == 70)
        var settings = Settings()
        settings.memory.enabled = false
        settings.memory.shareAcrossAccounts = false
        settings.memory.consolidateInSession = false
        settings.memory.consolidateAtContext = 85
        let (read, problems) = SettingsFile.read(SettingsFile.write(settings))
        expect(problems.isEmpty && read.memory == settings.memory, "\(read.memory) \(problems)")
        let (bad, wrong) = SettingsFile.read(Data(#"{"memory": {"enabled": "no", "shareAcrossAccounts": false}}"#.utf8))
        expect(bad.memory.enabled && !bad.memory.shareAcrossAccounts && wrong.count == 1, "\(wrong)")
        expect(defaults.backgroundAgent && defaults.dailyBudgetUsd == 0 && !defaults.requireApproval, "the memory agent starts on, proposals go in (ADR 0037)")
        // An older file wrote the old defaults: the memory and its agent come on once (plan 32 C).
        let old = SettingsFile.read(Data(#"{"version": 6, "memory": {"enabled": false, "backgroundAgent": false, "requireApproval": true}}"#.utf8)).0.memory
        expect(old.enabled && old.backgroundAgent && !old.requireApproval, "\(old)")
        let chosen = SettingsFile.read(Data(#"{"version": 7, "memory": {"enabled": false, "backgroundAgent": false}}"#.utf8)).0.memory
        expect(!chosen.enabled && !chosen.backgroundAgent, "after the move, off is a choice")
        var agent = Settings()
        agent.memory.backgroundAgent = false
        agent.memory.dailyBudgetUsd = 2.5
        agent.memory.requireApproval = true
        expect(SettingsFile.read(SettingsFile.write(agent)).0.memory == agent.memory)
        let clamped = SettingsFile.read(Data(#"{"memory": {"consolidateAtContext": 300}}"#.utf8)).0.memory
        expect(clamped.consolidateAtContext == 95, "the milestone percent stays in 10…95")
    }),
    ("files open beside unless the file says tab; anything else is a problem", {
        expect(SettingsFile.read(Data("{}".utf8)).0.general.openFiles == "beside")
        let (read, problems) = SettingsFile.read(Data(#"{"general": {"openFiles": "janela"}}"#.utf8))
        expect(read.general.openFiles == "beside" && problems.count == 1, "\(problems)")
    }),
    ("a broken file gives the defaults and says why", {
        let (read, problems) = SettingsFile.read(Data("{ quebrado".utf8))
        expect(read == Settings())
        expect(problems.count == 1)
    }),
    ("a wrong field falls back alone; the rest still counts", {
        let json = #"{"terminal": {"fontSize": "grande", "cursor": "losango", "copyOnSelect": true}}"#
        let (read, problems) = SettingsFile.read(Data(json.utf8))
        expect(read.terminal.fontSize == 13 && read.terminal.cursor == "bar")
        expect(read.terminal.copyOnSelect)
        expect(problems.count == 2, "\(problems)")
    }),
    ("sizes and history are kept within the limits", {
        let json = #"{"terminal": {"fontSize": 99, "historyLines": 5000000}}"#
        let (read, _) = SettingsFile.read(Data(json.utf8))
        expect(read.terminal.fontSize == 32)
        expect(read.terminal.historyLines == 100_000)
    }),
    ("holding ⌘Q to quit is on unless the file turns it off", {
        expect(SettingsFile.read(Data("{}".utf8)).0.general.holdToQuit)
        expect(!SettingsFile.read(Data(#"{"general": {"holdToQuit": false}}"#.utf8)).0.general.holdToQuit)
    }),
    ("a picked background image is kept as a copy", {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("cadex-bg-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let original = root.appendingPathComponent("foto.png")
        try Data([1, 2, 3]).write(to: original)
        let copy = try BackgroundImages.keepCopy(of: original, into: root.appendingPathComponent("backgrounds"))
        try FileManager.default.removeItem(at: original)
        expect(FileManager.default.fileExists(atPath: copy) && copy.hasSuffix(".png"), copy)
    }),
    ("the store saves on change and reads a hand edit back", {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("cadex-settings-\(UUID())/settings.json")
        defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        let store = SettingsStore(file: file)
        var seen: [Double] = []
        store.observe { seen.append($0.terminal.fontSize) }
        store.update { $0.terminal.fontSize = 16 }
        expect(SettingsFile.read(try Data(contentsOf: file)).0.terminal.fontSize == 16)

        var edited = store.settings
        edited.terminal.fontSize = 18
        try SettingsFile.write(edited).write(to: file)
        store.load()
        expect(store.settings.terminal.fontSize == 18)
        expect(seen == [13, 16, 18], "\(seen)")
    }),
    ("a bar from before the redesign becomes the new one, once; the coffee stays for who had it (2026-12-25)", {
        func read(_ json: String) -> Settings.StatusBar { SettingsFile.read(Data(json.utf8)).0.statusBar }
        let old = read(#"{"version": 9, "statusBar": {"left": ["project", "usage"], "right": ["phone", "ram", "cpu", "ssh", "drawer", "update"]}}"#)
        expect(old == Settings.StatusBar(), "\(old)")
        expect(old.left == ["project", "agents", "browser", "usage"] && old.right == ["mac", "machines", "phone", "update"], "\(old)")
        let coffee = read(#"{"version": 8, "statusBar": {"left": ["project"], "right": ["ram", "keepAwake"]}}"#)
        expect(coffee.right == ["mac", "machines", "phone", "keepAwake", "update"], "\(coffee)")
        let now = read(#"{"version": 10, "statusBar": {"left": ["usage"], "right": []}}"#)
        expect(now.left == ["browser", "usage"] && now.right.isEmpty, "arranged after the redesign, it is the owner's: \(now)")
        // The agent's hidden page is said in a bar chosen before it existed (ADR 0054); taken out later, it stays out.
        expect(read(#"{"version": 10, "statusBar": {"left": ["project", "usage"], "right": []}}"#).left == ["project", "browser", "usage"])
        expect(read(#"{"version": 11, "statusBar": {"left": ["project", "usage"], "right": []}}"#).left == ["project", "usage"])
    }),
    ("an old file is moved once and written back, so a later hand edit to Caffeine stays", {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("cadex-settings-\(UUID())/settings.json")
        defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(#"{"appearance": {"theme": "caffeine"}}"#.utf8).write(to: file)
        let store = SettingsStore(file: file)
        store.load()
        let saved = try Data(contentsOf: file)
        expect(SettingsFile.version(of: saved) == Settings.currentVersion && store.settings.appearance.theme == "cadex-night")
        var back = store.settings
        back.appearance.theme = "caffeine"
        try SettingsFile.write(back).write(to: file)
        store.load()
        expect(store.settings.appearance.theme == "caffeine", "chosen after the move: stays")
    }),
    ("the themes page builds cards only for the rows on screen", {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("cadex-themes-page-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = await SettingsStore(file: folder.appendingPathComponent("settings.json"))
        await MainActor.run {
            let catalog = SettingsCatalog(store: store)
            let page = SettingsPage.make(title: "Themes", groups: catalog.themes.groups())
            page.frame = NSRect(x: 0, y: 0, width: 900, height: 640)
            page.layoutSubtreeIfNeeded()
            let cards = cardViews(in: page)
            expect(cards > 0 && cards < 40, "\(cards) cards")
            snapshot(page, "themes-page")
        }
    }),
    ("the Phone section: what must be on, the cadex command and how it is used from the phone", {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("cadex-phone-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = await SettingsStore(file: folder.appendingPathComponent("settings.json"))
        await MainActor.run {
            let catalog = SettingsCatalog(store: store)
            let words = (catalog.phone() + catalog.phoneSSH()).flatMap(\.items).map(\.title)
            expect(words.contains("Cadex on the phone") && words.contains("The cadex command") && words.contains("Remote Login"), "\(words)")
            expect(SettingsSection.phoneSSH.parent == .phone)
            expect(!PhoneSSH.macName.contains(" ") && PhoneSSH.macName == PhoneSSH.macName.lowercased(), PhoneSSH.macName)
        }
    }),
    ("each module has its section and the search finds a setting by its words (plan 32)", {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("cadex-settings-\(UUID())/settings.json")
        defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        let store = SettingsStore(file: file)
        let catalog = SettingsCatalog(store: store)
        @MainActor func found(_ words: String) -> [String] { catalog.search(words).map(\.section) }
        expect(found("tailnet").contains("Machines"), "\(found("tailnet"))")
        expect(found("hibernate").isEmpty, "Cadex never ends a quiet agent (2026-12-23)")
        expect(found("Option as Meta") == ["Terminal"], "\(found("Option as Meta"))")
        expect(found("hidden files") == ["Files"], "\(found("hidden files"))")
        expect(found("daily cap") == ["Memory"], "\(found("daily cap"))")
        expect(found("teto").contains("Memory") && found("tampa") == ["General"], "the Portuguese words too")
        expect(found("mosh") == ["Phone"], "\(found("mosh"))")
        expect(found("ZZZ nothing").isEmpty)
        // Every section of the list has options, none twice in the window, none a page of explaining.
        let listed = SettingsSection.groups.flatMap(\.sections) + [.about]
        expect(Set(listed).count == listed.count && Set(SettingsSection.allCases.filter { $0.parent == nil }) == Set(listed), "each section is in the list once")
        for section in listed where section != .shortcuts {
            let items = catalog.groups(section).flatMap(\.items)
            expect(!items.isEmpty, "\(section) has options")
            for item in items { expect((item.detail() ?? "").count <= 60, "\(item.title): the line is short") }
        }
        let toggled = SettingsSection.allCases.flatMap { catalog.groups($0).flatMap(\.items) }.filter { $0.changed != nil }.map(\.title)
        expect(Set(toggled).count >= toggled.count - 2, "an option lives in one place: \(toggled.sorted())")
    }),
    ("a row marks what the owner changed, goes back to the usual value, and follows a change from elsewhere (2026-12-26)", {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("rows-\(UUID()).json")
        defer { try? FileManager.default.removeItem(at: file) }
        let store = SettingsStore(file: file)
        let item = SettingsItem.toggle(store, "Copy", nil, \.terminal.copyOnSelect)
        let row = SettingsRowView(item, first: true, last: true)
        store.observe { _ in row.refresh() }
        func walk(_ v: NSView) -> [NSView] { [v] + v.subviews.flatMap(walk) }
        func toggle() -> ThemeSwitch? { walk(row).compactMap { $0 as? ThemeSwitch }.first }
        // The name takes the row's room, not the short line's (cut to "Im…" in the first photos).
        let wide = SettingsRowView(SettingsItem(title: "A name longer than its line", detail: { "Short" }, control: { SettingsPage.toggle(true) { _ in } }), first: true, last: true)
        wide.widthAnchor.constraint(equalToConstant: 500).isActive = true
        wide.layoutSubtreeIfNeeded()
        let name = walk(wide).compactMap { $0 as? NSTextField }.first { $0.stringValue.hasPrefix("A name") }
        expect((name?.frame.width ?? 0) >= (name?.intrinsicContentSize.width ?? 1), "\(name?.frame.width ?? 0)")
        let mine = toggle()
        expect(item.changed?() == false && mine?.isOn == false)
        mine?.flip()
        expect(store.settings.terminal.copyOnSelect && item.changed?() == true, "the switch saves")
        expect(toggle() === mine, "its own change keeps the control")
        item.reset?()
        expect(!store.settings.terminal.copyOnSelect && toggle()?.isOn == false && toggle() !== mine, "back, with the control of now")
        store.update { $0.terminal.copyOnSelect = true }
        expect(toggle()?.isOn == true, "changed from ⌘K, the row shows it")
        // A number the list does not have joins it; one a hair off is the same.
        store.update { $0.terminal.lineHeight = 0.9000000000000001 }
        let height = SettingsCatalog(store: store).terminal()[0].items[2].control() as? NSPopUpButton
        expect(height?.titleOfSelectedItem == "0.90×", "\(height?.titleOfSelectedItem ?? "nil")")
        // The agents' browser and whether they get Cadex's are one popup.
        store.update { $0.agentTools.browser = false }
        let browser = SettingsCatalog(store: store).permissions()[0].items[2]
        expect((browser.control() as? NSPopUpButton)?.selectedItem?.representedObject as? String == "off")
        browser.reset?()
        expect(store.settings.agentTools.browser)
    }),
    ("the search makes only the rows in reach, and a long list of fonts only when it opens (2026-12-26)", {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("search-\(UUID()).json")
        defer { try? FileManager.default.removeItem(at: file) }
        let catalog = SettingsCatalog(store: SettingsStore(file: file))
        let found = catalog.search("a")
        let kept = KeptRows()
        let page = SettingsPage.results("Search", found, none: "", kept: kept)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 760, height: 500), styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = page
        page.layoutSubtreeIfNeeded()
        func rows(_ v: NSView) -> Int { (v is SettingsRowView ? 1 : 0) + v.subviews.reduce(0) { $0 + rows($1) } }
        let all = found.reduce(0) { $0 + $1.items.count }
        expect(all > 50 && rows(page) > 5 && rows(page) < 35, "\(rows(page)) of \(all)")
        func first(_ v: NSView) -> SettingsRowView? { (v as? SettingsRowView) ?? v.subviews.lazy.compactMap(first).first }
        let row = first(page)
        window.contentView = SettingsPage.results("Search", catalog.search("a"), none: "", kept: kept)
        window.contentView?.layoutSubtreeIfNeeded()
        expect(row != nil && window.contentView.flatMap(first) === row, "the next letter keeps the rows")
        let font = catalog.terminal()[0].items[0].control() as? NSPopUpButton
        expect(font?.numberOfItems == 1, "\(font?.numberOfItems ?? 0) fonts before it opens")
        expect(TerminalText.fixedWidthFonts().contains("Menlo") && !TerminalText.fixedWidthFonts().contains("Helvetica"))
    }),

])

/// The card views in a view tree.
@MainActor func cardViews(in view: NSView) -> Int {
    (view is ThemeCard ? 1 : 0) + view.subviews.reduce(0) { $0 + cardViews(in: $1) }
}

/// With CADEX_SNAPSHOT_DIR set, saves a picture of `view` there: the way to
/// look at a page when the screen cannot be captured.
@MainActor func snapshot(_ view: NSView, _ name: String) {
    guard let dir = ProcessInfo.processInfo.environment["CADEX_SNAPSHOT_DIR"] else { return }
    // In a window, for the window's background and the controls' looks.
    let window = NSWindow(contentRect: view.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
    window.appearance = NSAppearance(named: SettingsColors.isDark ? .darkAqua : .aqua)
    let root = NSView(frame: view.bounds)
    root.wantsLayer = true
    root.layer?.backgroundColor = SettingsColors.background.cgColor
    root.addSubview(view)
    window.contentView = root
    root.layoutSubtreeIfNeeded()
    guard let bitmap = root.bitmapImageRepForCachingDisplay(in: root.bounds) else { return }
    root.cacheDisplay(in: root.bounds, to: bitmap)
    try? bitmap.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name + ".png"))
}
exit(exitCode)
