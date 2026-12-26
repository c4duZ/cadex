import AppKit
import UILooks
import CommandPalette
import Customize
import Icons
import Shortcuts
import Strings
import Themes

/// The settings window (⌘,): the sections in a list on the left with a search over every row, the
/// page on the right (plan 32 A). The options are lists of words (SettingsCatalog) and a control exists
/// only where its row shows (the owner, 2026-12-26). One window, brought back if open (docs/spec/settings.md).
@MainActor
public final class SettingsWindowController: NSObject, NSWindowDelegate {
    private let store: SettingsStore
    private let shortcuts: ShortcutsPage
    let catalog: SettingsCatalog
    /// The sections with "More options" open.
    private var opened: Set<SettingsSection> = []
    private let kept = KeptRows()
    private(set) var window: NSWindow?
    private let navigation = SettingsNavigation()
    /// The tokens' colors the navigation was built with: it is built once, so a theme repaints it
    /// (it stayed in Cadex Night's dark colors under a light theme until 2026-11-18).
    private var paintedWith = DesignTokens.themedColors()
    /// The glass the page was last built in: translucent, strong, the glow color.
    private var paintedGlass: (Bool, Bool, NSColor?)?
    private(set) var selected = SettingsSection.general
    private var query = ""
    private let content = NSView()
    /// The lists to arrange, from the app: "statusBar" (the Customize pages).
    public var customizePages: () -> [CustomizePage] = { [] }
    private var shownLists: [String: CustomizePageView] = [:]
    /// The About page's update line and button, from the app (nil: no updates here).
    public var aboutUpdate: () -> AboutUpdate? { get { catalog.aboutUpdate } set { catalog.aboutUpdate = newValue } }
    /// Runs a command by its id in the window in front (the About page's button).
    public var runCommand: (String) -> Void { get { catalog.run } set { catalog.run = newValue } }
    /// The agents' accounts, from the app.
    public var accounts: () -> [SettingsAccount] { get { catalog.accounts } set { catalog.accounts = newValue } }
    /// Reopens Cadex (the language counts at launch).
    private let relaunch: () -> Void

    public init(store: SettingsStore, registry: CommandRegistry, keymap: @escaping () -> Keymap,
                suspendShortcuts: @escaping (Bool) -> Void, relaunch: @escaping () -> Void) {
        self.store = store
        self.relaunch = relaunch
        shortcuts = ShortcutsPage(store: store, registry: registry, keymap: keymap, suspendShortcuts: suspendShortcuts)
        catalog = SettingsCatalog(store: store)
        super.init()
        catalog.askRelaunch = { [weak self] in self?.askRelaunch($0) }
        catalog.open = { [weak self] in self?.select($0) }
        catalog.statusBar = { [weak self] in self?.list("statusBar") ?? NSView() }
        catalog.shortcuts = { [weak self] all in self?.shortcuts.groups(all: all) { self?.select(.allShortcuts) } ?? [] }
        store.observe { [weak self] _ in self?.refreshRows() }
    }

    /// The settings changed, from a row here, ⌘K or the file: the rows on the screen show it.
    private func refreshRows() {
        guard window?.isVisible == true else { return }
        func walk(_ view: NSView) {
            if let row = view as? SettingsRowView { return row.refresh() }
            view.subviews.forEach(walk)
        }
        walk(content)
    }

    /// The command that opens this window.
    public var openCommand: Command {
        Command(id: "settings.open", title: T("Open settings", "Abrir configurações"), keywords: ["settings", "preferências", "ajustes"],
                category: .app, defaultShortcut: "cmd+,", action: .run { [weak self] in self?.show() })
    }

    /// The settings' pages in ⌘K, so every option is a command away (ADR
    /// 0005, plan 15), and terminal.toggle-ligatures.
    public var pageCommands: [Command] {
        [Command(id: "settings.open-terminal", title: T("Open Terminal Settings", "Abrir configurações do terminal"),
                 keywords: ["font", "fonte", "line height", "altura da linha", "spacing", "espaçamento", "contrast", "contraste", "cursor"],
                 category: .app, action: .run { [weak self] in self?.show(section: "terminal") }),
         Command(id: "settings.open-themes", title: T("Open Theme Settings", "Abrir configurações de temas"),
                 keywords: ["theme", "tema", "accent", "destaque", "contrast", "contraste", "background", "fundo"],
                 category: .app, action: .run { [weak self] in self?.show(section: "appearance") }),
         Command(id: "settings.open-shortcuts", title: T("Open Shortcut Settings", "Abrir configurações de atalhos"),
                 keywords: ["shortcuts", "atalhos", "keys", "teclas", "keyboard", "teclado"],
                 category: .app, action: .run { [weak self] in self?.show(section: "shortcuts") }),
         // The accounts card's "Accounts settings" (2026-11-20).
         Command(id: "settings.open-agents", title: T("Open Agent and Account Settings", "Abrir configurações de agentes e contas"),
                 keywords: ["accounts", "contas", "agents", "agentes", "claude", "codex"],
                 category: .app, action: .run { [weak self] in self?.show(section: "accounts") }),
         // The coffee's menu: keep awake's settings, in General (KeepAwakeRows).
         Command(id: "settings.open-power", title: T("Open Keep Awake Settings", "Abrir configurações do manter acordado"),
                 keywords: ["keep awake", "manter acordado", "sleep", "dormir", "lid", "tampa", "battery", "bateria", "energia"],
                 category: .app, action: .run { [weak self] in self?.show(section: "general") }),
         // The version and its update in ⌘K too (the owner, 2026-12-14: no way to force the update).
         Command(id: "settings.open-about", title: T("About Cadex", "Sobre o Cadex"),
                 keywords: ["about", "sobre", "version", "versão", "update", "atualização", "credits", "créditos"],
                 category: .app, action: .run { [weak self] in self?.show(section: "about") }),
         Command(id: "terminal.toggle-ligatures", title: T("Turn Ligatures On or Off", "Ligar ou desligar as ligaduras"),
                 keywords: ["ligatures", "ligaduras", "fira code", "font", "fonte"], category: .terminal,
                 action: .run { [store] in
                     store.update { $0.terminal.fontFeatures = TerminalText.setLigatures(
                         !TerminalText.ligatures.allSatisfy($0.terminal.fontFeatures.contains), in: $0.terminal.fontFeatures) }
                 })] + AboutLinks.commands
    }

    /// `section` (a SettingsSection's id: "memory", "statusBar") shows that page; nil keeps the one
    /// open (⌘,).
    public func show(section: String? = nil) {
        let window = self.window ?? makeWindow()
        self.window = window
        if let section, let found = SettingsSection.named(section) {
            navigation.clearSearch()
            query = ""
            select(found)
        } else if !window.isVisible {
            select(selected)
        }
        window.makeKeyAndOrderFront(nil)
        // Over the other apps' windows in a test instance in the background (CADEX_BACKGROUND),
        // which is never active, for its captures.
        if ProcessInfo.processInfo.environment["CADEX_BACKGROUND"] == "1" { window.orderFrontRegardless() }
    }

    /// The About page again, when it is shown: the update's state changed.
    public func refreshAbout() {
        guard window?.isVisible == true, selected == .about, query.isEmpty else { return }
        select(.about)
    }

    /// The lists changed elsewhere (⌘K, another window): an open list shows it.
    public func refreshLists() {
        guard window?.isVisible == true else { return }
        if selected == .accounts, query.isEmpty { select(.accounts) }
        for page in customizePages() { shownLists[page.id]?.refresh(page) }
    }

    /// Closed, the window keeps its place and size but not its page: `show` builds it again. Kept,
    /// the Shortcuts page held some 270 MB until Cadex quit (the owner's app, 2026-12-25).
    public func windowWillClose(_ notification: Notification) {
        content.subviews.forEach { $0.removeFromSuperview() }
        shownLists = [:]
        kept.clear()
        shortcuts.letGo()
    }

    /// CADEX_PERF_SETTINGS=<folder>: every section opened in turn and saved as <id>.png, then `words`
    /// typed in the search letter by letter; the milliseconds of each, by name.
    public func measure(into folder: String, words: String) -> [(String, Double)] {
        show()
        // CADEX_PERF_SETTINGS_MORE: with "More options" open.
        if ProcessInfo.processInfo.environment["CADEX_PERF_SETTINGS_MORE"] != nil { opened = Set(SettingsSection.allCases) }
        var out: [(String, Double)] = []
        func time(_ name: String, _ work: () -> Void) {
            let start = DispatchTime.now().uptimeNanoseconds
            work()
            window?.contentView?.layoutSubtreeIfNeeded()
            window?.contentView?.displayIfNeeded()
            out.append((name, Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000))
            guard let root = window?.contentView, let shot = root.bitmapImageRepForCachingDisplay(in: root.bounds) else { return }
            root.cacheDisplay(in: root.bounds, to: shot)
            try? shot.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: folder + "/" + name + ".png"))
        }
        for section in SettingsSection.allCases { time(section.rawValue) { select(section) } }
        for count in 1...max(words.count, 1) {
            time("search-\(count)") { navigation.onSearch?(String(words.prefix(count))) }
        }
        return out
    }

    private func makeWindow() -> NSWindow {
        typealias W = DesignTokens.SettingsWindow
        let width = UILooks.pt(W.Nav.width + W.Page.maxWidth)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: width, height: UILooks.pt(DesignTokens.Sheet.newTaskWidth) * 9 / 8),
                              styleMask: [.titled, .closable, .resizable, .fullSizeContentView], backing: .buffered, defer: true)
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.title = T("Settings", "Configurações")
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: width * 3 / 4, height: UILooks.pt(DesignTokens.Sheet.newTaskWidth) * 2 / 3)
        // Over the app when it is in full screen, in the same Space: a plain
        // window opened in another Space and took the user out of the app
        // (owner's report, 2026-10-20). Auxiliary windows also cannot go
        // full screen themselves.
        window.collectionBehavior = [.fullScreenAuxiliary, .moveToActiveSpace]
        window.delegate = self
        navigation.onPick = { [weak self] section in
            self?.query = ""
            self?.select(section)
        }
        navigation.onSearch = { [weak self] words in
            guard let self else { return }
            self.query = words.trimmingCharacters(in: .whitespaces)
            self.query.isEmpty ? self.select(self.selected) : self.showResults()
        }
        let line = NSView()
        line.wantsLayer = true
        line.layer?.backgroundColor = DesignTokens.Inspector.borderRight.cgColor
        let root = NSView()
        for view in [navigation, line, content] {
            view.translatesAutoresizingMaskIntoConstraints = false
            root.addSubview(view)
        }
        NSLayoutConstraint.activate([
            navigation.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            navigation.topAnchor.constraint(equalTo: root.topAnchor), navigation.bottomAnchor.constraint(equalTo: root.bottomAnchor),
            line.leadingAnchor.constraint(equalTo: navigation.trailingAnchor), line.widthAnchor.constraint(equalToConstant: DesignTokens.Stroke.hairline),
            line.topAnchor.constraint(equalTo: root.topAnchor), line.bottomAnchor.constraint(equalTo: root.bottomAnchor),
            content.topAnchor.constraint(equalTo: root.topAnchor, constant: 0),
            content.leadingAnchor.constraint(equalTo: line.trailingAnchor),
            content.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            content.bottomAnchor.constraint(equalTo: root.bottomAnchor),
        ])
        window.contentView = root
        root.wantsLayer = true
        root.layer?.backgroundColor = SettingsColors.background.cgColor
        window.center()
        // The navigation was made with the controller, maybe before the theme: in today's colors.
        repaintNavigation()
        if Glass.opacity != nil {
            window.isOpaque = false
            window.backgroundColor = .clear
            Glass.dress(root, SettingsColors.background)
        }
        paintedGlass = (Glass.opacity != nil, Glass.strong, Glass.glow)
        ThemeStore.shared.observe { [weak self] _ in self?.themeChanged() }
        // The window's opacity changes the tokens without changing the theme (appearance.windowOpacity).
        NotificationCenter.default.addObserver(forName: DesignTokens.didChange, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.tokensChanged() }
        }
        return window
    }

    /// Only the opacity's value moved (still glass, the same glass, the same colors): the tint is
    /// laid again and the page stays. Rebuilt at every value, the page swapped the window opacity's
    /// slider under the pointer mid-drag and it jumped back (the owner, 2026-11-27: "quando aumento
    /// a opacidade não consigo abaixar").
    private func tokensChanged() {
        let glass = (Glass.opacity != nil, Glass.strong, Glass.glow)
        defer { paintedGlass = glass }
        if let painted = paintedGlass, painted.0 == glass.0, painted.1 == glass.1, painted.2 == glass.2,
           glass.0, DesignTokens.themedColors() == paintedWith {
            if let root = window?.contentView { Glass.dress(root, SettingsColors.background) }
            return
        }
        themeChanged()
    }

    /// The window follows the theme like the rest of the app; the open page
    /// is rebuilt with the new colors.
    private func themeChanged() {
        guard let window else { return }
        window.appearance = NSAppearance(named: SettingsColors.isDark ? .darkAqua : .aqua)
        // Translucent with the main window (Glass): clear, with the frost and the tint under the
        // pages; solid, the window's color on the content too (the window's own left a lighter
        // grey under the pages).
        window.isOpaque = Glass.opacity == nil
        window.backgroundColor = Glass.opacity == nil ? SettingsColors.background : .clear
        if let root = window.contentView { Glass.dress(root, SettingsColors.background) }
        repaintNavigation()
        kept.clear()
        if window.isVisible { query.isEmpty ? select(selected) : showResults() }
    }

    private func repaintNavigation() {
        DesignTokens.repaint(navigation, from: paintedWith)
        paintedWith = DesignTokens.themedColors()
    }

    /// A Customize list (the status bar's items) as a page's view.
    private func list(_ id: String) -> NSView {
        guard let page = customizePages().first(where: { $0.id == id }) else { return NSView() }
        let view = CustomizePageView(page)
        shownLists[id] = view
        return view
    }

    private func select(_ section: SettingsSection) {
        // Rebuilding the same page (a theme change) keeps where it was
        // scrolled, or picking a card would jump the list to the top.
        let sameSection = selected == section
        let scrolled = (content.subviews.first as? NSScrollView)?.contentView.bounds.origin
        kept.clear()
        let commands: Set<SettingsSection> = [.shortcuts, .allShortcuts]
        if commands.contains(selected), !commands.contains(section) { shortcuts.letGo() }
        selected = section
        navigation.show(section.parent ?? section)
        shownLists = [:]
        let about = section == .about
        let page = SettingsPage.make(title: about ? "Cadex" : section.title, note: about ? T("Version", "Versão") + " " + AboutLinks.version : nil,
                                     icon: about ? NSApp.applicationIconImage : nil,
                                     back: section.parent.map { parent in { [weak self] in self?.select(parent) } }, groups: catalog.groups(section),
                                     more: (opened.contains(section), { [weak self] in self?.flipMore(section) }))
        place(page)
        if sameSection, let scrolled {
            content.layoutSubtreeIfNeeded()
            page.contentView.scroll(to: scrolled)
            page.reflectScrolledClipView(page.contentView)
        }
    }

    private func flipMore(_ section: SettingsSection) {
        if opened.remove(section) == nil { opened.insert(section) }
        select(section)
    }

    /// Every option that has the words typed, under its section's name.
    private func showResults() {
        navigation.show(nil)
        shownLists = [:]
        shortcuts.letGo()
        place(SettingsPage.results(T("Search", "Busca"), catalog.search(query), none: T("No setting has these words.", "Nenhuma configuração tem essas palavras."), kept: kept))
    }

    private func place(_ page: NSView) {
        content.subviews.forEach { $0.removeFromSuperview() }
        page.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(page)
        NSLayoutConstraint.activate([
            page.topAnchor.constraint(equalTo: content.topAnchor),
            page.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            page.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            page.bottomAnchor.constraint(equalTo: content.bottomAnchor),
        ])
    }

    /// The language, the interface's size and font count when Cadex opens:
    /// offer to reopen now, asked in the language just chosen (nil: the
    /// size or font changed, asked in the current one).
    private func askRelaunch(_ language: String?) {
        guard let window, window.attachedSheet == nil else { return }
        let pt = (language ?? store.settings.general.language) == "pt"
        let alert = NSAlert()
        alert.messageText = language == nil ? (pt ? "Reabrir o Cadex com a nova interface?" : "Reopen Cadex with the new interface?")
            : pt ? "Reabrir o Cadex em português?" : "Reopen Cadex in English?"
        alert.informativeText = pt ? "As abas e os projetos voltam como estão." : "Your tabs and projects come back as they are."
        alert.addButton(withTitle: pt ? "Reabrir agora" : "Reopen now")
        alert.addButton(withTitle: pt ? "Depois" : "Later")
        alert.beginSheetModal(for: window) { [weak self] answer in
            if answer == .alertFirstButtonReturn { self?.relaunch() }
        }
    }
}
