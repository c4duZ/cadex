import AppKit

/// One page of an agent: its terminal, and the name it gave the page when it has more than one
/// ("phone", "admin"), empty for the one it did not name.
public struct AgentPageKey: Hashable, Sendable {
    public let terminal: String
    public let name: String

    public init(terminal: String, name: String = "") {
        self.terminal = terminal
        self.name = String(name.filter { !$0.isNewline && $0 != "|" }.trimmingCharacters(in: .whitespaces).prefix(24))
    }

    /// The key in one text, for a command's `page=` and the sidebar's line.
    public var id: String { terminal + "|" + name }

    public init?(id: String) {
        guard let bar = id.firstIndex(of: "|") else { return nil }
        self.init(terminal: String(id[..<bar]), name: String(id[id.index(after: bar)...]))
    }
}

/// The agents' pages that are in no pane (docs/spec/preview.md, Escondido;
/// docs/adr/0054-agent-page-hidden.md): an agent checking something, or taking a
/// picture, no longer opens the preview beside its terminal (the owner,
/// 2026-12-28). Up to `perAgent` pages per terminal, held here until shown, its
/// terminal closes or it is idle. In no window, WebKit neither draws a page nor runs
/// its animations: each request lends it the backstage window (PreviewBackstage),
/// as a page of a tab not shown, and it is out of it again seconds later.
@MainActor
public final class HiddenPages {
    public static let shared = HiddenPages()

    /// A page nobody asked anything of for this long closes: each holds a web process.
    static let idleLimit: TimeInterval = 600
    static let sweepEvery: TimeInterval = 10
    /// Each page is a web process: 4 of one agent, 8 hidden in all (the owner's Mac froze with its
    /// memory full, 2026-12-28).
    public static let perAgent = 4
    public static let most = 8

    /// Whether a terminal is still open, by its key (the app).
    public var isOpen: (String) -> Bool = { _ in true }
    private var pages: [AgentPageKey: PreviewDocument] = [:]
    private var watchers: [UUID: () -> Void] = [:]
    private var timer: Timer?

    public init() {}

    /// One page the owner can be told of.
    public struct Entry {
        public let key: AgentPageKey
        /// "localhost:3000", or what the agent is opening.
        public let place: String
        public let title: String
        public let isClean: Bool
        public let isActing: Bool
    }

    /// The pages agents hold now, the last used first; one the owner stopped is not in use.
    public var inUse: [Entry] {
        pages.filter { !$0.value.agent.stoppedByOwner }.sorted { $0.value.agent.lastActed > $1.value.agent.lastActed }.map { key, page in
            Entry(key: key, place: page.place, title: page.title, isClean: page.isClean, isActing: page.agent.acting)
        }
    }

    public var count: Int { pages.count }

    public func page(_ key: AgentPageKey) -> PreviewDocument? { pages[key] }

    public func hold(_ page: PreviewDocument, for key: AgentPageKey) {
        if pages[key] !== page { close(key) }
        page.agentTerminal = key.terminal
        page.agentPageName = key.name
        // Hidden again after a long look by the owner: idle from now, not from its last request.
        page.agent.touch()
        page.isHiddenPage = true
        page.onChange = { [weak self] in self?.changed() }
        pages[key] = page
        watchTime()
        changed()
    }

    /// The page to put in a pane, no longer held here.
    public func release(_ key: AgentPageKey) -> PreviewDocument? {
        guard let page = pages.removeValue(forKey: key) else { return nil }
        page.isHiddenPage = false
        page.onChange = nil
        changed()
        return page
    }

    /// The owner stops the agent on it: refused until its next goto, as Esc does on a page shown.
    public func stop(_ key: AgentPageKey) {
        guard let page = pages[key] else { return }
        page.agent.attach()  // a page still opening is not attached, and stop() would do nothing
        page.agent.stop()
        page.web.stopLoading()
        changed()
    }

    public func close(_ key: AgentPageKey) {
        guard let page = release(key) else { return }
        page.close()
        page.view.removeFromSuperview()
    }

    /// Closes the pages whose terminal is gone, and the idle ones.
    func sweep(now: Date = Date()) {
        for (key, page) in pages where !isOpen(key.terminal) || (!page.agent.acting && now.timeIntervalSince(page.agent.lastActed) >= Self.idleLimit) {
            close(key)
        }
    }

    // MARK: Watching

    public func watch(_ body: @escaping () -> Void) -> UUID {
        let id = UUID()
        watchers[id] = body
        return id
    }

    public func unwatch(_ id: UUID) { watchers[id] = nil }

    /// An agent's page came to a pane, or left one: the sidebar lists both kinds.
    public func refresh() { changed() }

    func changed() {
        if pages.isEmpty { timer?.invalidate(); timer = nil }
        for body in watchers.values { body() }
    }

    private func watchTime() {
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: Self.sweepEvery, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.sweep() }
        }
    }
}
