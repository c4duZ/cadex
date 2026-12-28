import AppKit

/// The agents' pages that are in no pane (docs/spec/preview.md, Escondido;
/// docs/adr/0054-agent-page-hidden.md): an agent checking something, or taking a
/// picture, no longer opens the preview beside its terminal (the owner,
/// 2026-12-28). One page per terminal, held here until it is shown, its
/// terminal closes or it is idle; each request lends it the backstage window
/// (PreviewBackstage), as a page of a tab not shown.
@MainActor
public final class HiddenPages {
    public static let shared = HiddenPages()

    /// A page nobody asked anything of for this long closes: each holds a web process.
    static let idleLimit: TimeInterval = 600
    static let sweepEvery: TimeInterval = 10

    /// Whether a terminal is still open, by its key (the app).
    public var isOpen: (String) -> Bool = { _ in true }
    private var pages: [String: PreviewDocument] = [:]
    private var watchers: [UUID: () -> Void] = [:]
    private var timer: Timer?

    public init() {}

    /// One page the owner can be told of.
    public struct Entry {
        public let terminal: String
        /// "localhost:3000", or what the agent is opening.
        public let place: String
        public let title: String
        public let isClean: Bool
        public let isActing: Bool
    }

    /// The pages agents hold now, the last used first; one the owner stopped is not in use.
    public var inUse: [Entry] {
        pages.filter { !$0.value.agent.stoppedByOwner }.sorted { $0.value.agent.lastActed > $1.value.agent.lastActed }.map { terminal, page in
            Entry(terminal: terminal, place: page.place, title: page.title, isClean: page.isClean, isActing: page.agent.acting)
        }
    }

    public func page(of terminal: String) -> PreviewDocument? { pages[terminal] }

    public func hold(_ page: PreviewDocument, for terminal: String) {
        if pages[terminal] !== page { close(terminal) }
        page.agentTerminal = terminal
        page.isHiddenPage = true
        page.onChange = { [weak self] in self?.changed() }
        pages[terminal] = page
        watchTime()
        changed()
    }

    /// The page to put in a pane, no longer held here.
    public func release(_ terminal: String) -> PreviewDocument? {
        guard let page = pages.removeValue(forKey: terminal) else { return nil }
        page.isHiddenPage = false
        page.onChange = nil
        changed()
        return page
    }

    /// The owner stops the agent on it: refused until its next goto, as Esc does on a page shown.
    public func stop(_ terminal: String) {
        guard let page = pages[terminal] else { return }
        page.agent.attach()  // a page still opening is not attached, and stop() would do nothing
        page.agent.stop()
        page.web.stopLoading()
        changed()
    }

    public func close(_ terminal: String) {
        guard let page = release(terminal) else { return }
        page.close()
        page.view.removeFromSuperview()
    }

    /// Closes the pages whose terminal is gone, and the idle ones.
    func sweep(now: Date = Date()) {
        for (terminal, page) in pages where !isOpen(terminal) || (!page.agent.acting && now.timeIntervalSince(page.agent.lastActed) >= Self.idleLimit) {
            close(terminal)
        }
    }

    // MARK: Watching

    public func watch(_ body: @escaping () -> Void) -> UUID {
        let id = UUID()
        watchers[id] = body
        return id
    }

    public func unwatch(_ id: UUID) { watchers[id] = nil }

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
