import AppKit
import UILooks
import Icons
import Menus
import Tabs
import WebKit
import Strings

/// A web page in a tab (docs/spec/preview.md): the server an agent started
/// in the terminal, next to the code. The page is isolated: no object of
/// the app and no message channel in it, no file: URLs, website data only
/// while the app runs. The element picker reads it from a world of its own
/// (PreviewPicker, docs/adr/0018-element-picker.md).
@MainActor
public final class PreviewDocument: NSObject, TabDocument, WKNavigationDelegate, WKUIDelegate, NSTextFieldDelegate {
    public let view: NSView = PreviewRootView()
    public var onChange: (() -> Void)?
    let web: PickingWebView
    let address = NSTextField()
    let overlay = PickerOverlay()
    let pick = NSButton(title: "", target: nil, action: nil)
    /// The page's dot in the address box (PreviewBar.swift).
    let dot = NSView()
    /// The size chooser, an icon whose menu has the pane's size, the phones and the screens
    /// (PreviewBarSend.swift; the owner, 2026-12-15: it was two toggles, browser and phone).
    let browser = PreviewBar.icon(.frameCorners, PreviewSize.browser.title)
    /// Pick element's crosshair, beside the camera (`pick`); blue while picking.
    let sendMore = PreviewBar.icon(.crosshair, T("Pick an element", "Escolher elemento"))
    /// The size shown, from preview.defaultSize at opening.
    var size = PreviewSize.defaultSize
    /// A screen of the agent's choosing (browser_resize), over `size` while set: any width and
    /// height, laid out for real and drawn smaller as the fixed sizes are.
    var screen: CGSize?
    /// The page's own size: the agent's screen, else the fixed size's; nil: the pane's.
    var pageCanvas: CGSize? { screen ?? size.canvas }
    /// "1440 × 900" in the address box while the agent's screen is on (the owner sees what it chose).
    let screenTag = NSTextField(labelWithString: "")
    /// The page filling the pane, or at a fixed size in the middle of `stage` (sizes.fixed: center,
    /// width and height, the last two set from the stage at each layout).
    var sizes: (fill: [NSLayoutConstraint], fixed: [NSLayoutConstraint]) = ([], [])
    /// The web view's room: at a fixed size, the page at that size drawn smaller (PreviewCanvas).
    lazy var canvas = PreviewCanvas(web)
    /// The room under the bar the page has.
    let stage = NSLayoutGuide()
    lazy var picker = PreviewPicker(web: web, overlay: overlay)
    /// Runs a command by id: the bar's pick button fires preview.pick-element.
    /// The page's dot as the page last set it (loading, failed), under the agent's blue.
    var dotState: (loading: Bool, failed: Bool) = (false, false)
    public var runCommand: ((String) -> Bool)?
    /// The same with arguments (preview.set-screen kind= size=, the bar's right-click menu).
    public var runCommandWith: ((String, [String: String]) -> Bool)?
    /// More controls at the end of the bar, given by the app (plan 23:
    /// sharing the page on the tailnet); their menus run commands by id. The
    /// preview does not know what they are (PreviewBarFit.swift).
    @MainActor public static var barExtras: ((PreviewDocument) -> [PreviewBarExtra])?
    /// The app's controls for this page, asked once.
    lazy var extras: [PreviewBarExtra] = Self.barExtras?(self) ?? []
    /// The sizes and the app's controls, at the bar's end until it is narrow.
    lazy var tools: [NSButton] = extras.enumerated().map { makeExtraButton($1, at: $0) }
    /// "…": the tools' menu when the bar has no room for them.
    lazy var more = PreviewBar.icon(.dotsThree, T("More", "Mais"))
    let hide = PreviewBar.icon(.eyeSlash, T("Hide the page (the agent goes on with it)", "Esconder a página (o agente continua nela)"))
    var barFit = PreviewBarFit.full
    /// The deck the page is in (PreviewDeck); nil once closed.
    public internal(set) weak var deck: PreviewDeck?
    /// An agent's request reached this page (the deck marks it when not shown).
    var onAgentActed: (() -> Void)?
    /// The bar is the pane's header (the PreviewOne mockup).
    public var barIsHeader: Bool { true }
    /// Beside a terminal it takes 70% of the tab, the sidebar already closed for it: a page
    /// needs the room, the terminal a column (the owner, 2026-11-24).
    public var besideShare: CGFloat { 0.7 }
    /// The page shown now (nil before the first load).
    public var currentURL: URL? { web.url }
    let progress = NSProgressIndicator()
    let back = PreviewBar.icon(.caretLeft, T("Back", "Voltar"))
    let forward = PreviewBar.icon(.caretRight, T("Forward", "Avançar"))
    /// The page-less view: what to type and the local servers, or why the page did not load.
    let start = PreviewStart()
    private var observations: [NSKeyValueObservation] = []
    /// Loaded when the tab first shows: a page loaded before its view was
    /// in a window was never drawn (2026-10-19).
    private var pending: String?
    /// Fixed at creation: the same address opens the same tab.
    public let identity: String

    /// The tail Safari adds to WebKit's user agent. Without it Google took
    /// the preview for an unknown browser: the old basic HTML page, then the
    /// "unusual traffic" captcha on searching (owner, 2026-10-19).
    static var safariUserAgent: String {
        let info = NSDictionary(contentsOfFile: "/Applications/Safari.app/Contents/Info.plist")
        let version = info?["CFBundleShortVersionString"] as? String ?? "18.0"
        return "Version/\(version) Safari/605.1.15"
    }

    /// A page of its own logins and storage, empty at first and gone with it: the agent sees a site
    /// as a new visitor, not as the owner (browser_goto clean, 2026-12-28).
    public let isClean: Bool
    /// In no pane: an agent's page the owner did not ask to see (HiddenPages).
    public internal(set) var isHiddenPage = false

    /// The server and port of the page, or of the address it is opening.
    public var place: String {
        guard let url = web.url ?? Self.url(from: address.stringValue), let host = url.host else { return T("a page", "uma página") }
        return url.port.map { "\(host):\($0)" } ?? host
    }

    /// "localhost:3000/checkout" or, with the page's name beside it, ":3000/checkout" on this Mac.
    public func shortAddress(whole: Bool) -> String {
        guard let url = web.url, let host = url.host else { return place }
        let path = url.path == "/" ? "" : url.path
        let local = host == "localhost" || host == "127.0.0.1"
        return !whole && local && url.port != nil ? ":\(url.port ?? 0)" + path : place + path
    }

    /// The page the owner looks at in `window`: its tab is the one shown and it is its preview's page.
    public func isInFront(of window: NSWindow) -> Bool {
        guard let deck, deck.current === self, deck.view.window === window else { return false }
        return !deck.view.isHiddenOrHasHiddenAncestor  // the home screen over the tabs
    }

    /// An empty `url` opens a blank tab with the address bar ready.
    public init(url: String, clean: Bool = false) {
        isClean = clean
        identity = Self.identity(for: url)
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = clean ? .nonPersistent() : PreviewData.store
        configuration.applicationNameForUserAgent = Self.safariUserAgent
        web = PickingWebView(frame: .zero, configuration: configuration)
        super.init()
        HoverTip.attach(T("Pick an element (⌘⇧C)", "Escolher elemento (⌘⇧C)"), to: pick)
        picker.onStateChange = { [weak self] in self?.showPicking() }
        picker.agentTerminal = { [weak self] in self?.agentController?.isAttached == true ? self?.agentTerminal : nil }
        picker.onNote = { [weak self] element, box in
            self?.picker.holdsWhileNoting = true
            self?.notes.edit(element, at: box)
        }
        web.navigationDelegate = self
        web.uiDelegate = self
        // "Inspecionar elemento" in the page's context menu (macOS 13.3+).
        if #available(macOS 13.3, *) { web.isInspectable = true }
        layoutBar()
        observations = [
            web.observe(\.title) { [weak self] _, _ in MainActor.assumeIsolated { self?.onChange?() } },
            web.observe(\.estimatedProgress) { [weak self] web, _ in
                MainActor.assumeIsolated { self?.showProgress(web.estimatedProgress, loading: web.isLoading) }
            },
            web.observe(\.isLoading) { [weak self] web, _ in
                MainActor.assumeIsolated { self?.showProgress(web.estimatedProgress, loading: web.isLoading) }
            },
            web.observe(\.canGoBack) { [weak self] web, _ in MainActor.assumeIsolated { self?.back.isEnabled = web.canGoBack } },
            web.observe(\.canGoForward) { [weak self] web, _ in MainActor.assumeIsolated { self?.forward.isEnabled = web.canGoForward } },
        ]
        pending = url
        address.stringValue = Self.url(from: url)?.absoluteString ?? ""
        start.open = { [weak self] address in self?.load(address); self?.focus() }
        if url.isEmpty { showBlank() } else { start.isHidden = true }
    }

    public var title: String {
        if let t = web.title, !t.isEmpty { return t }
        return web.url?.host.map { "\($0):\(web.url?.port ?? 80)" } ?? "Preview"
    }

    public var hasUnsavedChanges: Bool { false }
    public func focus() {
        if let url = pending, view.window != nil {
            pending = nil
            // After this turn of the loop, once the window is on screen.
            DispatchQueue.main.async { [weak self] in self?.load(url) }
        }
        view.window?.makeFirstResponder(address.stringValue.isEmpty ? address as NSView : web)
    }
    public func confirmClose(in window: NSWindow?, then close: @escaping @MainActor () -> Void) { close() }
    public func close() {
        picker.stop()
        agentController?.stop()
        web.stopLoading()
    }

    // MARK: Picking

    /// Hands a picked element over (the app: the agent's terminal or the
    /// clipboard) and says where it went. Nil copies it.
    public var onPickElement: ((PickDelivery) -> PickOutcome)? {
        get { picker.onDeliver }
        set { picker.onDeliver = newValue }
    }

    /// Whether a pick carries a picture of the element (preview.pickScreenshot).
    public var takesPictures: (() -> Bool)? {
        get { picker.reader.takesPictures }
        set { picker.reader.takesPictures = newValue }
    }

    /// The agent driving this tab (PreviewAgent.swift), made on first use;
    /// its marks go over the page.
    public var agent: PreviewAgent {
        if let agentController { return agentController }
        let made = PreviewAgent(document: self)
        let marks = made.marksView
        marks.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(marks, positioned: .above, relativeTo: overlay)
        NSLayoutConstraint.activate([
            marks.topAnchor.constraint(equalTo: canvas.topAnchor), marks.bottomAnchor.constraint(equalTo: canvas.bottomAnchor),
            marks.leadingAnchor.constraint(equalTo: canvas.leadingAnchor), marks.trailingAnchor.constraint(equalTo: canvas.trailingAnchor),
        ])
        agentController = made
        return made
    }
    private(set) var agentController: PreviewAgent?
    /// The key of the terminal whose agent drives this tab (the app sets
    /// it with the agent's first goto).
    public var agentTerminal: String? {
        didSet { if agentTerminal != oldValue { showsHide(); onChange?() } }
    }

    /// The name its agent gave it, when it has more than one (AgentPageKey).
    public var agentPageName = "" {
        didSet { showsHide() }
    }

    public var isAgentActing: Bool { agentController?.acting == true }

    /// Its key among the agents' pages; nil: the owner's page.
    public var agentKey: AgentPageKey? { agentTerminal.map { AgentPageKey(terminal: $0, name: agentPageName) } }

    /// The owner's notes on this page (PreviewNotes.swift), over the page.
    lazy var notes: PreviewNotes = {
        let made = PreviewNotes(web: web)
        let markers = made.view
        markers.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(markers, positioned: .above, relativeTo: overlay)
        NSLayoutConstraint.activate([
            markers.topAnchor.constraint(equalTo: canvas.topAnchor), markers.bottomAnchor.constraint(equalTo: canvas.bottomAnchor),
            markers.leadingAnchor.constraint(equalTo: canvas.leadingAnchor), markers.trailingAnchor.constraint(equalTo: canvas.trailingAnchor),
        ])
        // Kept or given up: picking goes on only if the keyboard is back on the page.
        made.onFinished = { [weak self] backToPage in
            guard let self else { return }
            picker.holdsWhileNoting = false
            if !backToPage { picker.stop() }
        }
        return made
    }()

    public var noteCount: Int { notes.notes.count }
    public func addNote() { picker.startNote() }
    public func clearNotes() { notes.clear() }
    /// preview.send-notes: all the notes, pasted to the agent as the picker does.
    @discardableResult
    public func sendNotes() -> PickOutcome? {
        guard noteCount > 0 else { return nil }
        let driving = agentController?.isAttached == true ? agentTerminal : nil
        let delivery = notes.delivery(agentTerminal: driving)
        return onPickElement?(delivery) ?? PreviewPicker.copy(delivery.text())
    }
    /// `browser_notes`: the notes as the agent reads them.
    public func notesForAgent() -> String { notes.forAgent(relativeTo: nil) }

    public var isPicking: Bool { picker.isPicking }
    public func togglePicking() { picker.toggle() }
    public func stopPicking() { picker.stop() }

    private func showPicking() {
        styleSend(compact: barFit != .full)
    }

    /// Loads an address; without a scheme, http:// for local servers and
    /// https:// for the rest.
    public func load(_ text: String) {
        guard let url = Self.url(from: text) else { return }
        address.stringValue = url.absoluteString
        start.isHidden = true
        web.load(URLRequest(url: url))
    }

    /// The tab of a local server's address; blank tabs never match.
    public static func identity(for url: String) -> String {
        url.isEmpty ? "preview:" + UUID().uuidString : "preview:" + url
    }

    static func url(from text: String) -> URL? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return nil }
        let full = trimmed.contains("://") ? trimmed : (isLocal(trimmed) ? "http://" : "https://") + trimmed
        guard let url = URL(string: full), let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme) else { return nil }
        return url
    }

    /// localhost, 127.x, 0.0.0.0, [::1], *.local and private IPs: dev
    /// servers, which rarely speak https. "bkdg.center" went out as http
    /// and the system refused it (owner, 2026-10-19).
    static func isLocal(_ address: String) -> Bool {
        let host = URL(string: "http://" + address)?.host?.lowercased() ?? ""
        if ["localhost", "0.0.0.0", "::1"].contains(host) || host.hasSuffix(".local") { return true }
        return ["127.", "10.", "192.168."].contains { host.hasPrefix($0) }
    }

    /// Reload with no page asks the servers again (the start view's "reload").
    public func reload() {
        if !start.isHidden && web.url == nil {
            if let url = Self.url(from: address.stringValue) { return load(url.absoluteString) }
            return start.scan()
        }
        // This Mac's server past the disk cache: an edited script served stale from it looked like
        // the change not working (the cache kept since ADR 0047); a site's reload is a normal one.
        if PreviewData.isLocal(web.url) { web.reloadFromOrigin() } else { web.reload() }
    }
    public func goBack() { web.goBack() }
    public func goForward() { web.goForward() }

    // MARK: Navigation

    public func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        if let url = webView.url { address.stringValue = url.absoluteString }
        showDot(loading: false, failed: false)
        onChange?()
        agentController?.navigationEnded(error: nil)
        if noteCount > 0 { notes.refresh() }
    }

    /// A page started showing: an older error no longer applies (it stayed
    /// over the next page, 2026-10-19).
    public func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        start.isHidden = true
        showHasPage(true)
        picker.pageChanged()
        agentController?.pageChanged()
    }

    /// The main document's status and headers, for the agent's network list (PreviewDevtools).
    public func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse,
                        decisionHandler: @escaping @MainActor (WKNavigationResponsePolicy) -> Void) {
        if navigationResponse.isForMainFrame, let http = navigationResponse.response as? HTTPURLResponse {
            agentController?.documentResponse = [
                "url": http.url?.absoluteString ?? "", "status": http.statusCode, "type": http.mimeType ?? "",
                "headers": http.allHeaderFields.reduce(into: [String: String]()) { $0["\($1.key)".lowercased()] = "\($1.value)" },
            ]
        }
        decisionHandler(.allow)
    }

    public func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error) {
        // Cancelled: a new address replaced it, not a failure.
        if (error as NSError).code == NSURLErrorCancelled { return }
        agentController?.navigationEnded(error: "could not load \(address.stringValue): \(error.localizedDescription)")
        showDot(loading: false, failed: true)
        start.showFailure(address.stringValue, error.localizedDescription)
        if web.url == nil { showHasPage(false) }
    }

    public func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) {
        if (error as NSError).code == NSURLErrorCancelled { return }
        agentController?.navigationEnded(error: "the page failed: \(error.localizedDescription)")
    }

    /// The page's web content process ended (killed under memory pressure or crashed): the view
    /// stays blank until a reload, and nothing handled it (found looking for the preview gone
    /// black, 2026-12-14). Reloaded, and an agent waiting on the page told why.
    public func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        agentController?.navigationEnded(error: "the page's process ended; it is reloading")
        webView.reload()
    }

    /// Only http and https stay in the preview; mailto:, file: and other
    /// schemes go to the system.
    public func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                        decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
        guard let url = action.request.url, let scheme = url.scheme?.lowercased() else { return decisionHandler(.cancel) }
        if ["http", "https", "about", "blob", "data"].contains(scheme) { return decisionHandler(.allow) }
        decisionHandler(.cancel)
        // A page the owner does not see opens no app in front of them.
        if scheme != "file", !isHiddenPage { NSWorkspace.shared.open(url) }
    }

    /// A link that opens a new window goes to the browser.
    public func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                        for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        guard let url = action.request.url else { return nil }
        // Hidden, it goes on in the page: the owner's browser would come forward out of nowhere.
        if isHiddenPage { web.load(action.request) } else { NSWorkspace.shared.open(url) }
        return nil
    }

    public func controlTextDidEndEditing(_ notification: Notification) {
        guard (notification.userInfo?["NSTextMovement"] as? Int) == NSTextMovement.return.rawValue else { return }
        load(address.stringValue)
        focus()
    }

    // MARK: View

    private func showProgress(_ value: Double, loading: Bool) {
        progress.doubleValue = value * 100
        progress.isHidden = !loading
        if loading { showDot(loading: true, failed: false) }
    }
}
