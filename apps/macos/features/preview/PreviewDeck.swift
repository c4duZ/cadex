import AppKit
import Tabs

/// The preview of a tab: one pane with pages, as a browser's tabs (docs/spec/preview.md, Páginas).
/// The owner's page and one page per agent terminal that drives the browser: four terminals in a
/// tab used to open four previews, each agent's first goto taking the pane of the one before
/// (the owner, 2026-12-03). Only the page shown is in the pane; the others are out of the window,
/// and an agent's request lends its page the backstage window (PreviewBackstage), so the agent
/// works whatever the owner looks at. The strip of pages is always there, with + for a new one.
@MainActor
public final class PreviewDeck: NSObject, TabDocument {
    public let view = NSView()
    public var onChange: (() -> Void)?
    /// Fixed at creation (the first page's): the tabs find the pane by it.
    public let identity: String
    /// Opened whole from the sidebar (an agent's page): out of the title bar while only agents' pages
    /// are in it, and hidden again when the owner goes elsewhere.
    public var isWhole = false
    public var staysOutOfBar: Bool { isWhole && pages.allSatisfy { $0.agentTerminal != nil } }
    public private(set) var pages: [PreviewDocument] = []
    public private(set) var current: PreviewDocument
    /// The name of an agent's terminal, for its page's tab (given by the app).
    @MainActor public static var agentName: ((String) -> String?)?
    /// A blank page wired as the app wires every preview (given by the app; nil: a bare one).
    public var makePage: (() -> PreviewDocument)?
    let strip = PreviewPageStrip()
    private let holder = PageHolder()
    private var stripHeight: NSLayoutConstraint?
    /// Pages an agent acted on since the owner last looked at them.
    private var unseen: Set<ObjectIdentifier> = []

    public init(_ first: PreviewDocument) {
        identity = first.identity
        current = first
        super.init()
        layout()
        add(first, show: true)
    }

    // MARK: Pages

    /// Adds a page; shown now only when `show`.
    public func add(_ page: PreviewDocument, show: Bool) {
        pages.append(page)
        page.deck = self
        // At the pane's size: an agent's page never shown went to the backstage at 1280×800.
        if holder.bounds.width > 0 { page.view.frame = holder.bounds }
        page.onChange = { [weak self] in self?.pageChanged() }
        page.onAgentActed = { [weak self, weak page] in
            guard let self, let page, page !== self.current else { return }
            self.unseen.insert(ObjectIdentifier(page))
            self.drawStrip()
        }
        // Never the keyboard: an agent's page shown in the owner's tab took it from their terminal.
        if show { self.show(page, focus: false) } else { drawStrip() }
    }

    /// Puts `page` in the pane; the one shown before leaves it. `focus`: the keyboard goes to it
    /// (the owner choosing a page); never for what an agent opens.
    public func show(_ page: PreviewDocument, focus: Bool = true) {
        guard pages.contains(where: { $0 === page }) else { return }
        if current.view.superview === holder, current !== page { current.view.removeFromSuperview() }
        current = page
        unseen.remove(ObjectIdentifier(page))
        // Lent to the backstage by an agent's request: taken back; the request's return finds it gone.
        if page.view.superview !== holder {
            page.view.removeFromSuperview()
            page.view.frame = holder.bounds
            holder.addSubview(page.view)
        }
        drawStrip()
        onChange?()
        if focus, view.window != nil { page.focus() }
    }

    /// Closes the preview's pane, from its last page (the app: the tabs that show it).
    public var closePane: (() -> Void)?

    /// Closes a page; the last one closes the preview's pane, as a browser's last tab closes its
    /// window (the owner, 2026-12-14: the last page had no × and the middle button did nothing).
    public func closePage(_ page: PreviewDocument) {
        guard let at = pages.firstIndex(where: { $0 === page }) else { return }
        guard pages.count > 1 else { return closePane?() ?? () }
        pages.remove(at: at)
        unseen.remove(ObjectIdentifier(page))
        if page === current { show(pages[min(at, pages.count - 1)]) }
        page.view.removeFromSuperview()
        page.close()
        page.deck = nil
        if page.agentTerminal != nil { HiddenPages.shared.changed() }
        drawStrip()
    }

    /// `page` out of the preview without closing it (an agent's page the owner hides again); the last
    /// one takes the pane with it.
    public func release(_ page: PreviewDocument) {
        guard let at = pages.firstIndex(where: { $0 === page }) else { return }
        pages.remove(at: at)
        unseen.remove(ObjectIdentifier(page))
        page.onAgentActed = nil
        page.deck = nil
        if page === current, let next = pages.indices.contains(at) ? pages[at] : pages.last { show(next, focus: false) }
        // Lent to the backstage by a request: it stays there until the request ends.
        if page.view.superview === holder { page.view.removeFromSuperview() }
        if pages.isEmpty { closePane?() } else { drawStrip() }
    }

    /// A blank page of the owner's, shown, its address ready (preview.new-page, the strip's +).
    public func newPage() {
        let page = makePage?() ?? PreviewDocument(url: "")
        add(page, show: true)
        if view.window != nil { page.focus() }
    }

    /// The next or the previous page, around.
    public func step(_ by: Int) {
        guard pages.count > 1, let at = pages.firstIndex(where: { $0 === current }) else { return }
        show(pages[(at + by + pages.count) % pages.count])
    }

    /// Where an agent's page lent to the backstage goes back: the holder while it is the page
    /// shown, nowhere otherwise (PreviewBackstage.lend). Remembered, it came back over the page
    /// the owner had switched to meanwhile (2026-12-14).
    func home(of page: PreviewDocument) -> NSView? { page === current && page.deck === self ? holder : nil }

    public func page(identity: String) -> PreviewDocument? { pages.first { $0.identity == identity } }

    /// The page an agent's terminal drives.
    public func page(forAgent terminal: String) -> PreviewDocument? { pages.first { $0.agentTerminal == terminal } }

    /// The page the owner sees in a pane's document: a deck's, or a lone preview.
    public static func shown(in document: TabDocument?) -> PreviewDocument? {
        (document as? PreviewDeck)?.current ?? document as? PreviewDocument
    }

    private func pageChanged() {
        drawStrip()
        onChange?()
    }

    // MARK: TabDocument

    public var title: String { current.title }
    public var hasUnsavedChanges: Bool { false }
    public var barIsHeader: Bool { true }

    /// ⌘W closes the page shown and nothing else, never asking, as a terminal's pane closes alone; the
    /// last page takes the pane with it (closePage). It closed every page at once (the owner, 2026-12-15).
    public func closeInner() -> Bool {
        closePage(current)
        return true
    }
    public var besideShare: CGFloat { current.besideShare }
    public func focus() { current.focus() }
    public func confirmClose(in window: NSWindow?, then close: @escaping @MainActor () -> Void) { close() }
    public func close() {
        for page in pages { page.close() }
    }

    // MARK: Drawing

    private func layout() {
        for v in [strip, holder] as [NSView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(v)
        }
        let height = strip.heightAnchor.constraint(equalToConstant: 0)
        stripHeight = height
        NSLayoutConstraint.activate([
            strip.topAnchor.constraint(equalTo: view.topAnchor),
            strip.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            strip.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            height,
            holder.topAnchor.constraint(equalTo: strip.bottomAnchor),
            holder.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            holder.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            holder.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        strip.onSelect = { [weak self] index in
            guard let self, self.pages.indices.contains(index) else { return }
            self.show(self.pages[index])
        }
        strip.onNew = { [weak self] in
            guard let self else { return }
            if self.current.runCommand?("preview.new-page") != true { self.newPage() }
        }
        strip.onClose = { [weak self] index in
            guard let self, self.pages.indices.contains(index) else { return }
            self.show(self.pages[index])
            if self.current.runCommand?("preview.close-page") != true { self.closePage(self.pages[index]) }
        }
    }

    /// An agent began or stopped working one of the pages.
    func refreshStrip() { drawStrip() }

    private func drawStrip() {
        stripHeight?.constant = strip.height
        strip.show(pages.map { page in
            PreviewPageStrip.Item(title: label(of: page), agent: page.agentTerminal == nil ? nil : (page.agentController?.acting == true ? .acting : .idle),
                                  isCurrent: page === current, hasNews: unseen.contains(ObjectIdentifier(page)))
        })
    }

    /// "<terminal> · <page>" for an agent's page, the page's title for the owner's.
    private func label(of page: PreviewDocument) -> String {
        guard let terminal = page.agentTerminal, let name = Self.agentName?(terminal), !name.isEmpty else { return page.title }
        return name + " · " + (page.agentPageName.isEmpty ? page.title : page.agentPageName)
    }
}

/// The pane under the strip: the page shown always fills it. Autoresizing only followed the
/// holder's own changes, so a page that came back from the backstage, or was put in before the
/// holder's last size, kept its old frame: the owner's print (2026-12-14) showed the page ending
/// a hundred points above the pane's bottom after switching tabs, the 1920 × 1080 page off center.
final class PageHolder: NSView {
    override func layout() {
        super.layout()
        for page in subviews where page.frame != bounds { page.frame = bounds }
    }

    override func didAddSubview(_ subview: NSView) {
        super.didAddSubview(subview)
        needsLayout = true
    }
}
