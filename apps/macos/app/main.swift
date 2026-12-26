import AgentTools
import AppKit
import Customize
import CommandPalette
import Explorer
import Menus
import Power
import Settings
import Shortcuts
import Strings
import Tabs
import Themes
import Updates
import UILooks

/// What the windows share: settings, the settings window, the keymap and
/// the shortcut dispatcher. Each window is a WindowSession; ⌘N opens
/// another (docs/spec/workspace.md).
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let settings = SettingsBridge()
    private(set) var sessions: [WindowSession] = []
    /// The window the menu and the shortcuts act on.
    private weak var current: WindowSession?
    private var dispatcher: ShortcutDispatcher?
    private var keymap: Keymap?
    private var shortcuts: [String: String?] = [:]
    /// The commands' titles and defaults for the settings window and the
    /// keymap: the same in every window, copied from the main one.
    private let catalog = CommandRegistry()
    private lazy var settingsWindow: SettingsWindowController = {
        let controller = SettingsWindowController(
            store: settings.store, registry: catalog,
            keymap: { [weak self] in self?.keymap ?? Keymap(registry: CommandRegistry()) },
            suspendShortcuts: { [weak self] on in self?.dispatcher?.isSuspended = on },
            relaunch: { [weak self] in self?.relaunch() })
        // The status bar's items and the accounts of the window in use (⌘, opens it too).
        controller.aboutUpdate = { [weak self] in self.flatMap { AboutUpdateLine.of($0.updates) } }
        controller.runCommand = { [weak self] id in _ = (self?.current ?? self?.sessions.first)?.commands.run(id) }
        controller.customizePages = { [weak self] in
            guard let session = self?.sessions.first(where: { $0.window.isKeyWindow || $0.window.isMainWindow }) ?? self?.sessions.first,
                  let workspace = session.workspace else { return [] }
            return session.customizePages(workspace)
        }
        controller.accounts = { [weak self] in
            guard let self else { return [] }
            return (self.sessions.first { $0.window.isKeyWindow || $0.window.isMainWindow } ?? self.sessions.first)?.settingsAccounts() ?? []
        }
        return controller
    }()
    /// Quitting to open again (the language changed): applicationWillTerminate
    /// starts the new Cadex.
    private var relaunching = false

    var settingsCommand: Command { settingsWindow.openCommand }
    /// The settings window on a section ("statusBar", "agents", "memory"), its lists from `session`
    /// (the status bar's items and the accounts are this window's; plan 32 B).
    func measureSettings(into folder: String, words: String) -> [(String, Double)] { settingsWindow.measure(into: folder, words: words) }
    func showSettings(_ section: String) { settingsWindow.show(section: section) }

    /// The open settings window shows the lists again (they changed from ⌘K or a window).
    func refreshSettingsLists() { settingsWindow.refreshLists() }
    var settingsPageCommands: [Command] { settingsWindow.pageCommands }
    /// The Cadex symbol by the clock: filled while keep-awake is on.
    private var menuBarItem: MenuBarItem?
    /// Keep-awake, for the whole app: a program running in any window counts.
    private(set) lazy var power = PowerController { [weak self] in self?.sessions.contains(where: \.hasRunningProgram) ?? false }
    /// The in-app updater: one state for every window's title bar.
    let updates = UpdateController()

    func applicationDidFinishLaunching(_ notification: Notification) {
        // A write to a connection the other side closed is an error, not the end of Cadex: an agent's
        // `cadex` gave up after 40 s while computer use asked the owner, the answer went to the closed
        // socket and SIGPIPE killed the app (2026-11-20, launchd: "exited due to SIGPIPE").
        signal(SIGPIPE, SIG_IGN)
        // Before any text is made: every view reads its texts once (ADR 0015).
        Strings.setLanguage(Language(rawValue: settings.store.settings.general.language) ?? .en)
        // layout.json's note and the defaults beside it (the panes' mosaic, docs/spec/tabs.md).
        TabsController.prepareLayoutFile()
        // The same for the interface's zoom, density and font (plan 15, phase D).
        let a = settings.store.settings.appearance
        UILooks.configure(zoom: a.uiZoom, compact: a.density == "compact", fontFamily: a.uiFont, fontSize: a.uiFontSize)
        connectSettings()
        settings.start()
        // The popup menus take the theme's colors, the same as ⌘K's.
        ThemeStore.shared.observe { theme in
            let ui = theme.interface
            MenuStyle.current = MenuStyle(
                background: ui.panel.nsColor, border: ui.panelBorder.nsColor, text: ui.text.nsColor,
                secondaryText: ui.secondaryText.nsColor,
                // The proposal's blue-gray row (#202833 on the dark theme): the accent over the panel.
                selection: ui.panel.nsColor.blended(withFraction: 0.14, of: ui.accent.nsColor) ?? ui.tabActive.nsColor, accent: ui.accent.nsColor,
                keycap: ui.field.nsColor)
        }
        startPower()
        startUpdates()
        startMemory()
        startAgentNotifications()
        startRemoteAgents()
        startMachines()
        startPreviewSharing()
        startAttention()
        startProgramNotifications()
        startAgentRestore()
        startAgentRecords()
        startAgentTools()
        startAutomations()
        startTypedClaude()
        startRemoteTerminals()
        startWebHome()
        startWebTerminal()
        startWebReading()
        startWebTheme()
        startWebStart()
        startWebAccount()
        startWebOpen()
        startWebPush()
        startComputerUse()
        let main = WindowSession(app: self, folder: WorkspaceFolder(), isMain: true)
        sessions.append(main)
        catalog.register(main.commands.commands)
        applyShortcuts()
        main.openLaunchItems(Self.launchFiles)
        CommandLine.arguments.dropFirst().filter { $0.hasPrefix("http://") || $0.hasPrefix("https://") }.forEach { main.openPreview($0) }
        main.window.center()
        // CADEX_BACKGROUND=1 shows the window without taking the keyboard,
        // for checking the app while someone else uses the machine: opening
        // it activated the app and sent the owner's typing into a terminal
        // (2026-10-19).
        if ProcessInfo.processInfo.environment["CADEX_BACKGROUND"] == "1" {
            sessionBecameKey(main)
            // CADEX_MINIMIZED=1 (make perf, an agent's picture of the app): the window off screen on
            // every run; shown, or on another Space when the owner was in a full-screen app, it
            // measured two different paths and the preview's CPU jumped between 3 and 14 %
            // (2026-12-09). Never ordered in: shown and then minimized, each run flashed on the
            // owner's screen (the owner, 2026-12-23: "parar de piscar Cadex na minha tela").
            if ProcessInfo.processInfo.environment["CADEX_MINIMIZED"] == "1" {
                // A panel of its own (a card's "Read all") orders its window in with it: clear, and
                // far off every screen, with what opens under it.
                (main.window as? CadexWindow)?.staysOff = true
                main.window.alphaValue = 0
                main.window.setFrameOrigin(NSPoint(x: -30000, y: -30000))
            } else if UnseenRun.isOn {
                UnseenRun.show(main.window)
            } else {
                main.window.orderFrontRegardless()
            }
        } else {
            main.window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    /// "Nova janela" (⌘N): a terminal in the workspace folder of the window
    /// it ran in, a step down and right of it. Not saved (only the main one).
    func newWindow(from source: WindowSession) {
        let folder = WorkspaceFolder(arguments: ["cadex"])
        folder.open(source.folder.root)
        let session = WindowSession(app: self, folder: folder, isMain: false)
        sessions.append(session)
        if let keymap { session.applyKeymap(keymap) }
        if source.window.isAnyFullScreen {
            session.window.center()
        } else {
            session.window.setFrame(source.window.frame.offsetBy(dx: 28, dy: -28), display: false)
        }
        session.window.makeKeyAndOrderFront(nil)
    }

    /// The menu and the shortcuts run the commands of the window in front.
    func sessionBecameKey(_ session: WindowSession) {
        current = session
        dispatcher?.registry = session.commands
        if let menu = session.mainMenu { NSApp.mainMenu = menu }
    }

    /// On at launch in the settings' mode, if they say so; the display
    /// setting counts live.
    private func startPower() {
        let prefs = settings.store.settings.power
        power.keepDisplayOn = prefs.keepDisplayOn
        power.defaultMode = PowerController.Mode(rawValue: prefs.mode) ?? .always
        power.onChange = { [weak self] in self?.showPower() }
        applyLid(prefs)
        menuBarItem = MenuBarItem(onClick: { [weak self] in self?.runPowerButton() },
                                  menu: { [weak self] in (self?.current ?? self?.sessions.first)?.keepAwakeMenu() ?? [] })
        if prefs.onAtLaunch { power.set(PowerController.Mode(rawValue: prefs.mode) ?? .always) }
        showPower()
    }

    /// The lid on battery (ADR 0048): turned on without the sudoers rule, the system asks for the
    /// owner's password once; refused, the setting goes back off.
    private func applyLid(_ prefs: Settings.Power) {
        power.minBattery = prefs.minBattery
        if prefs.lidOnBattery, !power.lidAllowed, !power.allowLid() {
            settings.store.update { $0.power.lidOnBattery = false }
            return
        }
        power.lidOnBattery = prefs.lidOnBattery
    }

    /// The coffee and the menu bar symbol show the state, the tip what a
    /// click does.
    func showPower() {
        sessions.forEach { $0.showPower() }
        menuBarItem?.show(on: power.mode != .off, tip: powerTip)
    }

    var powerTip: String {
        switch power.mode {
        case .off:
            settings.store.settings.power.mode == "running"
                ? T("Keep awake while a program runs", "Manter acordado com programa rodando")
                : T("Keep awake", "Manter acordado")
        case .always: T("Keeping the computer awake (click to turn off)", "Mantendo o computador acordado (clique para desligar)")
        case .running: power.isHolding
            ? T("Awake: a program is running (click to turn off)", "Acordado: um programa está rodando (clique para desligar)")
            : T("Awake when a program runs (click to turn off)", "Acordado quando um programa rodar (clique para desligar)")
        }
    }

    /// The menu bar symbol runs the coffee's command, in the window in
    /// front or any other.
    private func runPowerButton() {
        _ = (current ?? sessions.first)?.commands.run("power.toggle")
    }


    /// The panel's buttons run commands in the window in front; installing
    /// reopens as "Reopen now" does (docs/adr/0016-in-app-updates.md).
    private func startUpdates() {
        updates.onChange = { [weak self] in
            self?.sessions.forEach { $0.showUpdate() }
            self?.settingsWindow.refreshAbout()
        }
        updates.runCommand = { [weak self] id in _ = (self?.current ?? self?.sessions.first)?.commands.run(id) }
        updates.relaunch = { [weak self] in self?.relaunch() }
        updates.start()
    }

    func sessionClosed(_ session: WindowSession) {
        sessions.removeAll { $0 === session }
    }

    func keymapLabel(_ id: String) -> String? {
        keymap?.combo(for: id)?.label
    }

    /// The settings that reach every window; a new window reads them when
    /// it is made.
    private func connectSettings() {
        settings.onExplorer = { [weak self] prefs in self?.sessions.forEach { $0.applyExplorer(prefs) } }
        settings.onMarkdown = { [weak self] prefs in self?.sessions.forEach { $0.applyMarkdown(prefs) } }
        settings.onStatusBar = { [weak self] prefs in self?.sessions.forEach { $0.applyStatusBar(prefs) } }
        settings.onPower = { [weak self] prefs in
            self?.power.keepDisplayOn = prefs.keepDisplayOn
            self?.power.defaultMode = PowerController.Mode(rawValue: prefs.mode) ?? .always
            self?.applyLid(prefs)
            self?.showPower()
        }
        settings.onLooks = { [weak self] looks in self?.sessions.forEach { $0.applyLooks(looks) } }
        settings.onShortcuts = { [weak self] shortcuts in
            self?.shortcuts = shortcuts
            self?.applyShortcuts()
        }
    }

    /// Builds the keymap from the commands' defaults and the shortcuts in
    /// settings.json, then each window's menu and the dispatcher from it.
    /// Runs again when the shortcuts change; waits for the first window.
    private func applyShortcuts() {
        guard let main = sessions.first else { return }
        var keymap = Keymap(registry: catalog)
        keymap.applyPreferences(shortcuts, registry: catalog)
        keymap.problems.forEach { NSLog("atalhos: %@", $0) }
        self.keymap = keymap
        sessions.forEach { $0.applyKeymap(keymap) }
        if let dispatcher {
            dispatcher.update(keymap: keymap)
        } else {
            let dispatcher = ShortcutDispatcher(registry: main.commands, keymap: keymap)
            // ⌘1…⌘9 in ⌘J's list are its own, not tab.select-N (plan 29).
            dispatcher.takenFirst = { [weak self] event in self?.sessions.contains { $0.palette?.takePress(event) == true } ?? false }
            dispatcher.start()
            self.dispatcher = dispatcher
        }
        sessionBecameKey(current ?? main)
    }

    /// A folder dropped on the Dock icon becomes the workspace of the window
    /// in front (docs/spec/workspace.md). Needs the .app bundle's document
    /// types, which come with packaging (plan 7).
    func application(_ application: NSApplication, open urls: [URL]) {
        (current ?? sessions.first)?.openLaunchItems(urls.map(\.path))
    }

    /// Files (not folders: WorkspaceFolder takes those) named on the
    /// command line, absolute.
    private static var launchFiles: [String] {
        let cwd = FileManager.default.currentDirectoryPath
        return CommandLine.arguments.dropFirst().compactMap { arg in
            guard !arg.hasPrefix("-") else { return nil }
            let path = (arg as NSString).isAbsolutePath ? arg : cwd + "/" + arg
            var isFolder: ObjCBool = false
            return FileManager.default.fileExists(atPath: path, isDirectory: &isFolder) && !isFolder.boolValue ? path : nil
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    /// One question for the running programs and unsaved files of every
    /// window.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let open = sessions.filter { $0.window.isVisible }
        guard !open.isEmpty else { return .terminateNow }
        let tabs = open.flatMap { $0.projects?.projects.map(\.tabs) ?? [] }
        let now = TabsController.shouldClose(
            tabs, in: (current ?? open[0]).window,
            then: { NSApp.reply(toApplicationShouldTerminate: true) },
            cancelled: { [weak self] in
                self?.relaunching = false
                NSApp.reply(toApplicationShouldTerminate: false)
            })
        return now ? .terminateNow : .terminateLater
    }

    /// The main window's spaces as they were at the end, for the next launch.
    func applicationWillTerminate(_ notification: Notification) {
        AgentToolsServer.shared.stop()
        power.quit()
        sessions.first { $0.isMain }?.projects?.saveNow()
        if relaunching { openAgain() }
    }

    /// "Reopen now" after the language changed: quits as usual (asking over
    /// running programs, saving the spaces), then a new Cadex opens.
    private func relaunch() {
        relaunching = true
        NSApp.terminate(nil)
    }

    /// A shell waits for this process to end and opens Cadex again: the
    /// bundle through `open`, or the bare executable during development.
    private func openAgain() {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        if Bundle.main.bundleIdentifier != nil {
            // The CADEX_ variables go along: a test instance reopened by an
            // update would otherwise take the keyboard and the owner's spaces.
            let env = ProcessInfo.processInfo.environment.filter { $0.key.hasPrefix("CADEX_") }
                .flatMap { ["--env", "\($0.key)=\($0.value)"] }
            process.arguments = ["-c", "pid=$1; shift; while kill -0 \"$pid\" 2>/dev/null; do sleep 0.2; done; open -n \"$@\"",
                                 "sh", String(getpid())] + env + [Bundle.main.bundlePath]
        } else if let executable = Bundle.main.executablePath {
            process.arguments = ["-c", "while kill -0 \"$1\" 2>/dev/null; do sleep 0.2; done; \"$0\" >/dev/null 2>&1 &",
                                 executable, String(getpid())]
        }
        try? process.run()
    }
}

let app = NSApplication.shared
UnseenRun.start()
// Run as a regular app (Dock icon, menu bar) even when launched as a bare
// executable during development, before there is an .app bundle.
// Not a run off screen or unseen (CADEX_MINIMIZED, UnseenRun.swift): its icon came and went in the owner's Dock (2026-12-23).
app.setActivationPolicy(ProcessInfo.processInfo.environment["CADEX_MINIMIZED"] == "1" || UnseenRun.isOn ? .prohibited : .regular)
// ⌃⌘F is window.toggle-full-screen, in the menus as every command; AppKit's own "Enter Full Screen"
// item would be a second one with the same key (2026-11-24).
UserDefaults.standard.set(false, forKey: "NSFullScreenMenuItemEverywhere")
// The bare executable has no bundle, so no icon: the Dock showed a generic
// one in development while Cadex.app had ours (owner, 2026-10-19).
if Bundle.main.bundleIdentifier == nil {
    let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../..")
    app.applicationIconImage = NSImage(contentsOf: repo.appendingPathComponent("docs/cadex-icon.png").standardized)
}
// Before any terminal or the terminal daemon starts (plan 22, phase C).
AppDelegate.exportTypedClaudeEnvironment()
let delegate = AppDelegate()
app.delegate = delegate
app.run()
