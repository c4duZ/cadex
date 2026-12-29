import AppKit
import Editor
import Explorer
import GitHistory
import MediaPreview
import Preview
import SourceControl
import Tabs
import Terminal
import Themes

/// Where a chosen file opens (explorer, ⌘P, ⌘⇧F): media for images,
/// video, audio, PDF and what Quick Look shows; the editor for the rest.
/// Files, diffs, the history and web previews open beside the focused
/// pane or in a new tab, as general.openFiles says (docs/spec/tabs.md).
@MainActor
final class FileOpener {
    /// The shown project's tabs, where things open.
    private let currentTabs: () -> TabsController?
    /// Every project's tabs, for disk changes.
    private let everyTabs: () -> [TabsController]
    /// A file was opened in a new editor tab (markdown attaches its help).
    var onEditorOpened: ((EditorDocument) -> Void)?
    /// Runs a command by id, for tabs whose menus fire commands (history).
    var runCommand: ((String) -> Bool)?
    var runCommandWith: ((String, [String: String]) -> Bool)?
    /// A file's diff is the review opened on that file (plan 31 A): the app opens it.
    var onReview: ((SourceControlController.DiffRequest) -> Void)?
    /// Hands an element picked in a preview over (ElementPickDelivery).
    var onPickElement: ((PickDelivery) -> PickOutcome)?
    /// A web preview opened or came to the front (the window gives it the room).
    var onPreviewOpened: (() -> Void)?
    /// The setting: a picked element carries a picture of itself.
    var picksScreenshot: (() -> Bool)?
    /// The setting: beside (true) or in a new tab.
    private let opensBeside: () -> Bool

    init(tabs: @escaping () -> TabsController?, every: @escaping () -> [TabsController],
         opensBeside: @escaping () -> Bool) {
        currentTabs = tabs
        everyTabs = every
        self.opensBeside = opensBeside
    }

    /// Opens `path`, at a 1-based line when given; `beside` overrides the
    /// setting ("Abrir ao lado", "Abrir em nova aba"). `from` is the
    /// document asking (a diff opening its file), which stays in its pane.
    func open(_ given: String, line: Int? = nil, beside: Bool? = nil, from source: TabDocument? = nil) {
        guard let tabs = currentTabs() else { return }
        let path = Self.canonical(given)
        // A file opened on purpose (a link, ⌘K, the SSH form's ~/.ssh/config) opens wherever it is:
        // its folder joins the authorized ones, as on restoring (makeDocument). Outside them the
        // editor showed only "The file is outside the open folder" (the owner, 2026-12-07: "isso
        // aqui não deveria interferir em nada NUNCA"). The agent's requests are held to its task
        // before they get here (AgentToolsWiring.agentPath).
        _ = WorkspaceFolder.allow((path as NSString).deletingLastPathComponent)
        let document = tabs.document(identity: path) ?? makeFile(path)
        tabs.open(document, beside: beside ?? opensBeside(), keeping: source)
        if let line, let editor = document as? EditorDocument {
            // After the tab is in the window, so the view has its size.
            DispatchQueue.main.async { editor.reveal(line: line) }
        }
    }

    /// A saved pane's document, made without opening it (the spaces place
    /// it): files that still exist and the git history. Diffs and web
    /// previews are passing things and stay closed. Its folder is
    /// authorized again: the core forgets them between launches, and the
    /// history of a repository outside the workspace failed (2026-10-19).
    func makeDocument(identity: String) -> TabDocument? {
        if identity.hasPrefix("/") {
            guard FileManager.default.fileExists(atPath: identity),
                  WorkspaceFolder.allow((identity as NSString).deletingLastPathComponent) != nil else { return nil }
            return makeFile(identity)
        }
        guard identity.hasPrefix("history:") else { return nil }
        let root = String(identity.dropFirst("history:".count))
        guard FileManager.default.fileExists(atPath: root + "/.git"), WorkspaceFolder.allow(root) != nil else { return nil }
        return makeHistory(root)
    }

    /// Media for images, video, audio, PDF and what Quick Look shows; the
    /// editor for the rest.
    private func makeFile(_ path: String) -> TabDocument {
        guard let kind = MediaKind.of(path: path) else { return makeEditor(path) }
        let media = MediaDocument(path: path, kind: kind)
        media.openExternally = { NSWorkspace.shared.open(URL(fileURLWithPath: $0)) }
        return media
    }

    /// A file's git diff: the review, a page, opened on that file (plan 31 A; the two narrow
    /// columns beside the terminal left). A file in conflict opens in three columns.
    func openDiff(_ request: SourceControlController.DiffRequest, from source: TabDocument? = nil, beside: Bool? = nil) {
        if request.conflict { return openConflict(repo: request.repo, path: request.path, beside: beside) }
        onReview?(request)
    }

    /// A file in conflict, in three columns and the result (plan 21 phase C).
    func openConflict(repo: String, path: String, beside: Bool? = nil) {
        guard let tabs = currentTabs() else { return }
        if let existing = tabs.document(identity: ConflictDocument.identity(repo: repo, path: path)) {
            return tabs.open(existing)
        }
        let conflict = ConflictDocument(repo: repo, path: path)
        conflict.runCommand = { [weak self] id in self?.runCommand?(id) ?? false }
        tabs.open(conflict, beside: beside ?? opensBeside())
    }

    /// The repository's history in a tab; again, its tab, read again.
    func openHistory(_ root: String, beside: Bool? = nil, selecting sha: String? = nil) {
        guard let tabs = currentTabs() else { return }
        if let existing = tabs.document(identity: HistoryDocument.identity(for: root)) as? HistoryDocument {
            existing.reload()
            if let sha { existing.select(sha: sha) }
            return tabs.open(existing)
        }
        let history = makeHistory(root)
        if let sha { history.select(sha: sha) }
        tabs.open(history, beside: beside ?? opensBeside())
    }

    /// A web page (a local server, a URL); again, its page in its preview, loaded again.
    func openPreview(_ url: String, beside: Bool? = nil) {
        guard let tabs = currentTabs() else { return }
        let identity = PreviewDocument.identity(for: url)
        for deck in tabs.allDocuments.compactMap({ $0 as? PreviewDeck }) {
            guard let page = deck.page(identity: identity) else { continue }
            deck.show(page)
            page.reload()
            tabs.open(deck)
            return onPreviewOpened?() ?? ()
        }
        tabs.open(makeDeck(makePreview(url)), beside: beside ?? opensBeside())
        onPreviewOpened?()
    }

    /// The agent's blank preview beside its terminal, in that terminal's tabs (any project of the
    /// window): the sidebar and the top bar go only when it shows now; with the owner on another
    /// tab or project it goes in behind, and nothing moves (the owner, 2026-11-26). Nil when that
    /// tab has no room beside the terminal.
    /// With a preview already in that tab, the agent gets a page of its own in it: four terminals
    /// in a tab took turns replacing one another's preview (the owner, 2026-12-03). The page shows
    /// only when the one shown is the owner's blank one; else the owner keeps theirs.
    /// The preview of the terminal's tab first, then any of the project's: agents in different tabs
    /// opened a preview each, where the owner wants one with a page per agent, as Chrome's tabs
    /// (the owner, 2026-12-14).
    /// `page`: the agent's page coming out of hiding, always the one shown then.
    func openAgentPreview(beside terminal: TerminalView, in tabs: TabsController, page: PreviewDocument? = nil, clean: Bool = false) -> PreviewDocument? {
        let preview = page ?? makePreview("", clean: clean)
        let decks = tabs.documents(inTabOf: terminal).compactMap { $0 as? PreviewDeck }
            + tabs.allDocuments.compactMap { $0 as? PreviewDeck }
        // Never one opened whole from the sidebar: it is out of the bar, and hides when left.
        if let deck = decks.first(where: { !$0.staysOutOfBar }) {
            let blank = deck.current.currentURL == nil && deck.current.agentTerminal == nil
            deck.add(preview, show: blank || page != nil)
            return preview
        }
        guard let shown = tabs.openQuietly(makeDeck(preview), besideTerminal: terminal) else { return nil }
        if shown { onPreviewOpened?() }
        return preview
    }

    /// A blank preview in a tab of its own behind the one shown (an agent whose terminal is in no
    /// project of this window).
    func openPreviewBehind(in tabs: TabsController, page: PreviewDocument? = nil, clean: Bool = false) -> PreviewDocument {
        let preview = page ?? makePreview("", clean: clean)
        tabs.openBehind(makeDeck(preview))
        return preview
    }

    /// An agent's page alone in a tab in front, from the sidebar. Not `onPreviewOpened`: that closes the
    /// sidebar, where the page's line hides it again.
    func openAgentPageWhole(_ page: PreviewDocument, in tabs: TabsController) {
        let deck = makeDeck(page)
        deck.isWhole = true
        tabs.open(deck)
    }

    private func makeDeck(_ first: PreviewDocument) -> PreviewDeck {
        let deck = PreviewDeck(first)
        deck.makePage = { [weak self] in self?.makePreview("") ?? PreviewDocument(url: "") }
        deck.closePane = { [weak self, weak deck] in
            guard let self, let deck else { return }
            _ = self.everyTabs().first { $0.closePane(of: deck) }
        }
        return deck
    }

    /// Also an agent's hidden page, wired as any other for when it is shown.
    func makePreview(_ url: String, clean: Bool = false) -> PreviewDocument {
        let preview = PreviewDocument(url: url, clean: clean)
        preview.runCommand = { [weak self] id in self?.runCommand?(id) ?? false }
        preview.runCommandWith = { [weak self] id, arguments in self?.runCommandWith?(id, arguments) ?? false }
        preview.onPickElement = { [weak self] delivery in self?.onPickElement?(delivery) ?? .copied(note: nil) }
        preview.takesPictures = { [weak self] in self?.picksScreenshot?() ?? true }
        return preview
    }

    func makeHistory(_ root: String) -> HistoryDocument {
        let history = HistoryDocument(root: root)
        history.runCommand = { [weak self] id in self?.runCommand?(id) ?? false }
        history.onOpenDiff = { [weak self, weak history] repo, sha, path, orig in
            self?.openDiff(.init(repo: repo, path: path, orig: orig, staged: false, commit: sha), from: history)
        }
        return history
    }

    /// The real path, as the core compares them: /tmp/x is /private/tmp/x.
    /// NSString's resolvingSymlinksInPath drops /private on purpose, so the
    /// Markdown index did not know the note (2026-10-19).
    static func canonical(_ path: String) -> String {
        guard let real = realpath(path, nil) else { return path }
        defer { free(real) }
        return String(cString: real)
    }

    private func makeEditor(_ path: String) -> EditorDocument {
        let document = EditorDocument(path: path)
        document.openExternally = { NSWorkspace.shared.open(URL(fileURLWithPath: $0)) }
        onEditorOpened?(document)
        return document
    }

    /// Folders changed on disk: open files in them read themselves again.
    func foldersChanged(_ folders: [String]) {
        let changed = Set(folders)
        let documents = everyTabs().flatMap(\.allDocuments)
        for document in documents where changed.contains((document.identity as NSString).deletingLastPathComponent) {
            (document as? EditorDocument)?.diskMayHaveChanged()
            (document as? MediaDocument)?.diskMayHaveChanged()
        }
        for case let history as HistoryDocument in documents {
            history.diskChanged(folders)
        }
    }
}

/// The editor's font and colors: the terminal's font and the theme's
/// terminal palette, so code reads like the terminal next to it.
@MainActor
enum EditorLooks {
    static func update(theme: Theme, font: NSFont) {
        let t = theme.terminal
        let ui = theme.interface
        EditorAppearance.current = EditorAppearance(
            // The terminal's ground, as see-through as the terminal's (a translucent window or a
            // background image): code beside a terminal had stayed a solid block (2026-11-18).
            font: font, background: t.background.color(alpha: TerminalAppearance.current?.backgroundAlpha ?? 1),
            foreground: t.foreground.nsColor,
            currentLine: t.foreground.color(alpha: 0.06), lineNumber: ui.secondaryText.color(alpha: 0.7),
            selection: t.selection.color(alpha: 0.45),
            tokens: EditorAppearance.tokens(ansi: t.ansi.map(\.value), foreground: t.foreground.value))
    }

    /// As the terminal picks it: "SF Mono" (or a missing family) is the
    /// system's monospaced font.
    static func font(family: String, size: CGFloat) -> NSFont {
        if family != "SF Mono", let font = NSFont(name: family, size: size) { return font }
        return .monospacedSystemFont(ofSize: size, weight: .regular)
    }

    /// From the current theme and terminal preferences.
    static func refresh() {
        let prefs = TerminalPreferences.current
        update(theme: ThemeStore.shared.current, font: font(family: prefs.fontFamily, size: prefs.fontSize))
    }
}
