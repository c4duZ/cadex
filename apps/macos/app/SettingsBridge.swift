import AgentTools
import Agents
import SessionKit
import Worktrees
import AppKit
import Settings
import Machines
import Orchestration
import Preview
import SSH
import Shortcuts
import Tabs
import Terminal
import Themes

/// Connects settings.json to the features that use it: the terminal
/// preferences, the theme and (through `onShortcuts`) the keymap. A choice
/// made elsewhere ("não perguntar de novo" in an alert) comes back here and
/// is saved, so the file stays the one place (docs/spec/settings.md).
@MainActor
final class SettingsBridge {
    let store = SettingsStore()
    /// The shortcuts section changed.
    var onShortcuts: (([String: String?]) -> Void)?
    /// The explorer section changed (hidden files).
    var onExplorer: ((Settings.Explorer) -> Void)?
    /// The markdown section changed (how notes open).
    var onMarkdown: ((Settings.Markdown) -> Void)?
    /// computerUse changed (ComputerUseWiring.swift).
    var onComputerUse: ((Settings.ComputerUse) -> Void)?
    /// The status bar section changed (which items, on which side).
    var onStatusBar: ((Settings.StatusBar) -> Void)?
    /// The power section changed (the display; the mode counts at launch).
    var onPower: ((Settings.Power) -> Void)?
    /// The background image or vibrancy changed.
    var onLooks: ((WindowBackdrop.Looks) -> Void)?
    private var lastShortcuts: [String: String?]?

    /// general.openFiles: files open beside the focused pane unless it
    /// says "tab". Read at each opening, so a change counts at once.
    var opensBeside: Bool { store.settings.general.openFiles != "tab" }

    /// preview.pickTarget: a picked element is copied, not pasted into the
    /// agent's terminal. Read at each pick.
    var picksToClipboard: Bool { store.settings.preview.pickTarget == "clipboard" }

    /// preview.pickScreenshot: a picture of the picked element goes along.
    var picksScreenshot: Bool { store.settings.preview.pickScreenshot }

    func start() {
        store.observe { [weak self] settings in self?.apply(settings) }
        // "Increase contrast" in the system changes the theme, not the settings.
        var wasHighContrast = ThemeStore.shared.isHighContrast
        ThemeStore.shared.observe { [weak self] theme in
            // Claude's fixed-color theme, light or dark as the theme is: the terminal swaps its colors
            // for the theme's (ClaudeDress, plan 33; the -ansi ones have no diff background).
            SessionKit.shared.claudeTheme = theme.dark ? "dark" : "light"
            guard ThemeStore.shared.isHighContrast != wasHighContrast else { return }
            wasHighContrast = ThemeStore.shared.isHighContrast
            self?.applyLooks()
        }
        store.watchForEdits()
        NotificationCenter.default.addObserver(forName: TerminalPreferences.didChange, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.saveTerminalChoices() }
        }
    }

    private func apply(_ settings: Settings) {
        EditorLooks.refresh()
        let a = settings.appearance
        ThemeStore.shared.apply(.init(
            dark: a.darkTheme.isEmpty ? a.theme : a.darkTheme, light: a.lightTheme.isEmpty ? a.theme : a.lightTheme,
            mode: ThemeMode(rawValue: a.mode) ?? .system,
            accent: a.accent.isEmpty ? nil : try? ThemeFile.parse(a.accent, field: "appearance.accent"),
            highContrast: a.highContrast))
        TabsController.documentsOnLeft = settings.tabs.documentSide == "left"
        applyLooks()
        onExplorer?(settings.explorer)
        onMarkdown?(settings.markdown)
        onPower?(settings.power)
        onStatusBar?(settings.statusBar)
        AgentsController.shared.isEnabled = settings.agents.sessions
        AgentUsageController.shared.isEnabled = settings.agents.accounts
        SSHController.shared.pings = settings.ssh.ping
        MachinesController.shared.isEnabled = settings.machines.tailscale
        MachinesController.shared.acceptRemote = settings.machines.acceptRemote
        WebWiring.apply(.init(enabled: settings.web.enabled && settings.machines.tailscale, port: settings.web.port,
                              https: settings.web.https, httpsPort: settings.web.httpsPort))
        Self.applyOrchestration(settings.orchestration)
        AgentsController.shared.names = settings.agents.accountNames.reduce(into: [:]) { $0[Self.expand($1.key)] = $1.value }
        AgentsController.shared.hidden = Set(settings.agents.hiddenAccounts.map(Self.expand))
        AgentHistoryController.shared.isEnabled = settings.agents.history
        SessionKit.shared.hooksEnabled = settings.agents.stateHooks
        // Cadex's preview as the browser needs the agent allowed to drive it (agentTools.browser).
        let web = settings.agentTools.webBrowser
        SessionKit.shared.browserRule = web == "cadex" && !settings.agentTools.browser ? "none" : web
        SessionKit.shared.computerUse = settings.computerUse.enabled
        Self.applyAgentTools(settings.agentTools.enabled)
        AuthorshipHub.apply(settings.review.authorship)
        MemoryWiring.apply(settings.memory)
        MemoryMarkerWiring.apply(enabled: settings.memory.enabled)
        MemoryWiring.writeAgentConfig(settings.memory, agents: settings.agents)
        onComputerUse?(settings.computerUse)
        WorktreesController.shared.rootSetting = settings.worktrees.root
        WorktreesController.shared.setupHooks = settings.worktrees.setupHooks.reduce(into: [:]) { $0[Self.expand($1.key)] = $1.value }
        AgentUsageController.shared.activeAccount = settings.agents.activeAccount.isEmpty ? nil : Self.expand(settings.agents.activeAccount)
        AgentUsageController.shared.hiddenLogins = settings.agents.hiddenLogins.reduce(into: [:]) { $0[Self.expand($1.key)] = $1.value }
        let agents = settings.agents
        // agents.mutedMachines: "local" is this Mac, the others a machine's
        // name (plan 23); checked per session by the notifier, the bell still counts.
        let speaks = agents.sessions
        AgentNotifier.shared.mutedMachines = Set(agents.mutedMachines)
        AgentNotifier.shared.kinds = .init(permission: speaks && agents.notifyPermission,
                                           question: speaks && agents.notifyQuestion,
                                           finished: speaks && agents.notifyFinished)
        AgentAttention.shared.isEnabled = agents.attention
        AgentNotifier.shared.sounds = [.permission: agents.soundPermission, .question: agents.soundQuestion, .finished: agents.soundFinished]
        if settings.shortcuts != lastShortcuts {
            lastShortcuts = settings.shortcuts
            onShortcuts?(settings.shortcuts)
        }
    }

    /// The background image and vibrancy, both off in high contrast (no
    /// transparency, plan 15); the system's "Increase contrast" changing
    /// comes through the theme.
    private func applyLooks() {
        let a = store.settings.appearance
        let plain = ThemeStore.shared.isHighContrast
        onLooks?(Self.looks(a, plain: plain))
        var preferences = Self.terminalPreferences(from: store.settings)
        if plain { preferences.minimumContrast = max(preferences.minimumContrast, Theme.highContrastText) }
        TerminalPreferences.current = preferences
        HoldToQuit.isOn = store.settings.general.holdToQuit
        TabsController.mosaic = store.settings.terminal.newPane != "beside"
        PreviewSize.defaultSize = PreviewSize(rawValue: store.settings.preview.defaultSize) ?? .fit
        PreviewData.keepsData = store.settings.preview.keepData
        if let screen = Settings.screenSize(store.settings.preview.browserSize) {
            PreviewSize.browserScreen = CGSize(width: screen.width, height: screen.height)
        }
        if let screen = Settings.phoneSize(store.settings.preview.phoneSize) {
            PreviewSize.phoneScreen = CGSize(width: screen.width, height: screen.height)
        }
        // The bar's right-click menu chooses a screen: it is the setting from then on.
        PreviewSize.onScreenChosen = { [weak self] kind, size in
            let text = "\(Int(size.width))x\(Int(size.height))"
            self?.store.update { settings in
                if kind == .phone { settings.preview.phoneSize = text } else { settings.preview.browserSize = text }
            }
        }
    }

    /// The window's looks from the settings; none of them in high contrast (no transparency).
    static func looks(_ a: Settings.Appearance, plain: Bool) -> WindowBackdrop.Looks {
        guard !plain else { return .init(fullScreen: a.fullScreen) }
        // One glass (the owner, 2026-11-27): the strong glass's look whenever the window is
        // translucent, the opacity its tint; the Normal and Strong choice is gone.
        let opacity = a.windowOpacity
        return .init(image: a.backgroundImage.map { .init(path: $0, opacity: a.backgroundOpacity, blur: a.backgroundBlur) },
                     vibrancy: a.vibrancy, opacity: opacity, fullScreen: a.fullScreen,
                     strongGlass: opacity < 1, glowBorders: a.paneBorder == "glow")
    }

    /// "~/.claude-x" in settings.json, the full folder in the app.
    static func expand(_ path: String) -> String { (path as NSString).expandingTildeInPath }

    /// The other way, so settings.json reads the same on another Mac.
    static func tilde(_ path: String) -> String { (path as NSString).abbreviatingWithTildeInPath }

    static func terminalPreferences(from settings: Settings) -> TerminalPreferences {
        var p = TerminalPreferences()
        p.shell = settings.general.shell
        p.confirmClose = settings.general.confirmClose
        p.confirmMultilinePaste = settings.general.confirmMultilinePaste
        p.fontFamily = settings.terminal.fontFamily
        p.fontSize = CGFloat(settings.terminal.fontSize)
        p.cursorShape = ["block": .block, "underline": .underline][settings.terminal.cursor] ?? .bar
        p.cursorBlink = settings.terminal.cursorBlink
        p.historyLines = settings.terminal.historyLines
        p.optionAsMeta = settings.terminal.optionAsMeta
        p.copyOnSelect = settings.terminal.copyOnSelect
        p.minimumContrast = settings.terminal.minimumContrast
        p.lineHeight = settings.terminal.lineHeight
        p.letterSpacing = settings.terminal.letterSpacing
        p.fontFeatures = settings.terminal.fontFeatures
        p.keepSessions = settings.terminal.keepSessions
        return p
    }

    /// The questions the terminal and the tabs can turn off by themselves.
    private func saveTerminalChoices() {
        let current = TerminalPreferences.current
        store.update {
            $0.general.confirmClose = current.confirmClose
            $0.general.confirmMultilinePaste = current.confirmMultilinePaste
        }
    }

    /// agentTools.enabled (docs/adr/0024-agent-tools.md): the kit puts
    /// `cadex` first on the session's PATH, registers `cadex mcp` (which
    /// inherits the session's token) and passes the skills plugin; off,
    /// none of it, and the socket refuses command requests.
    static func applyAgentTools(_ on: Bool) {
        let kit = SessionKit.shared
        kit.agentToolsOnPath = on && kit.toolsPath != nil
        guard on, let tools = kit.toolsPath else { return kit.withdraw("agent-tools") }
        // Claude Code asks before every MCP tool; the ones that only read
        // the page go without asking (docs/adr/0024-agent-tools.md). browser_resize too: it only
        // changes the screen the agent's page sees, and checking a layout takes many (2026-12-14).
        // The DevTools' readers too (ADR 0046); browser_eval asks, as a click does.
        let reads = ["browser_show", "browser_close", "browser_snapshot", "browser_screenshot", "browser_wait", "browser_console", "browser_notes", "browser_resize",
                     "browser_network", "browser_elements", "browser_sources", "browser_performance", "browser_storage", "browser_secret"].map { "mcp__cadex__" + $0 }
        // A run's agent reports by `cadex run orchestration.…` (plan 24 D2):
        // asked every time, a run of several agents would wait on the owner
        // at each report. They only touch Cadex's state, and the app refuses
        // them from a session that is no dispatch or coordinator (ADR 0033).
        let reports = ["report-done", "report-heartbeat", "ask", "send-message", "inbox", "spawn", "retry"]
            .map { "Bash(cadex run orchestration.\($0):*)" } + ["Bash(cadex skills get:*)"]
        kit.contribute("agent-tools", SessionKitPart(settings: ["permissions": ["allow": reads + reports]],
                                                     pluginDirs: AgentToolsPlugin.folder.map { [$0] } ?? [],
                                                     mcpServers: ["cadex": ["command": tools, "args": ["mcp"]]]))
    }

    /// orchestration.* (plan 24 phase B): the switches and caps. Off, the
    /// state stays closed (OrchestrationController).
    static func applyOrchestration(_ o: Settings.Orchestration) {
        let controller = OrchestrationController.shared
        var limits = OrchestrationController.Limits()
        limits.maxAgents = o.maxAgents
        limits.maxDepth = o.maxDepth
        limits.heartbeatMinutes = o.heartbeatMinutes
        limits.keepAwakeDuringRuns = o.keepAwakeDuringRuns
        limits.defaultBudgetUsd = o.defaultBudgetUsd
        limits.defaultMaxMinutes = o.defaultMaxMinutes
        controller.limits = limits
        controller.isEnabled = o.enabled
        controller.automationsEnabled = o.automations
    }
}
