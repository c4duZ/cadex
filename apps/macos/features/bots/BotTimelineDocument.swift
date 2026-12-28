import AppKit
import Tabs
import UILooks

/// What a bot's page asks the app: each is a command there (ADR 0005).
@MainActor
public struct BotPageActions {
    var openSession: (String) -> Void
    var openReply: (String) -> Void
    /// "Lista | Linha do tempo".
    var switchView: () -> Void

    public init(openSession: @escaping (String) -> Void, openReply: @escaping (String) -> Void, switchView: @escaping () -> Void) {
        (self.openSession, self.openReply, self.switchView) = (openSession, openReply, switchView)
    }

    func open(_ target: BotTarget) {
        switch target { case .session(let id): openSession(id); case .reply(let id): openReply(id) }
    }
}

/// A bot's page in a tab, read only: what it did in the last seven days, as a list or along the time
/// (docs/spec/bots.md; docs/design/bots/linha-do-tempo.html).
@MainActor
public final class BotTimelineDocument: TabDocument {
    /// The way the owner last saw a bot's page: the next one opens so.
    static let key = "bots.view"

    public let bot: String
    public var onChange: (() -> Void)?
    private let controller: BotsController
    private let actions: BotPageActions
    private let defaults: UserDefaults
    private let tabs: BotSwitch
    private let head: BotHead
    private let page: BotPage
    private(set) lazy var list = BotListView { [actions] in actions.open($0) }
    private(set) lazy var timeline = BotStripPage { [actions] in actions.open($0) }
    private let note = LineLook.label(UILooks.font(DesignTokens.FontSize.body))
    private lazy var empty = NSView()
    private var token: UUID?
    private var clock: Timer?

    public convenience init(bot: String, actions: BotPageActions) { self.init(bot: bot, controller: .shared, actions: actions) }

    init(bot: String, controller: BotsController, actions: BotPageActions, defaults: UserDefaults = .standard) {
        self.bot = bot
        self.controller = controller
        self.actions = actions
        self.defaults = defaults
        tabs = BotSwitch(press: actions.switchView)
        head = BotHead(trailing: tabs)
        page = BotPage(head: head)
        shown = defaults.string(forKey: Self.key).flatMap(BotView.init) ?? .timeline
        tabs.select(shown)
        layOutNote()
        token = controller.watch { [weak self] in self?.refresh() }
        // A bar that runs grows, and a day turns, with no event.
        let clock = Timer(timeInterval: 30, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.refresh() } }
        clock.tolerance = 5
        RunLoop.main.add(clock, forMode: .common)
        self.clock = clock
        refresh()
    }

    public static func identity(for bot: String) -> String { "bot:" + bot }
    public var identity: String { Self.identity(for: bot) }
    public var title: String { bot }
    public var view: NSView { page }
    public var hasUnsavedChanges: Bool { false }
    public var isPage: Bool { true }
    public func focus() { page.window?.makeFirstResponder(page) }
    public func confirmClose(in window: NSWindow?, then close: @escaping @MainActor () -> Void) { close() }
    public func close() {
        if let token { controller.stop(token) }
        token = nil
        clock?.invalidate()
    }

    private(set) var shown: BotView
    public func switchView() {
        shown = shown == .list ? .timeline : .list
        defaults.set(shown.rawValue, forKey: Self.key)
        tabs.select(shown)
        refresh()
    }

    /// For tests.
    var headSaid: [String] { head.said }
    var noteSaid: String? { page.body === empty ? note.stringValue : nil }

    func refresh(now: Date = Date()) {
        let board = controller.board
        let running = board.sessions.values.filter { $0.bot == bot && $0.isRunning(now) }.count
        head.show(name: bot, facts: [[running == 0 ? .init(text: "nada rodando agora") : .init(text: BotWords.running(running, of: board.limit(of: bot)) + " rodando agora", tone: .strong),
                                      .init(text: "só leitura"), .init(text: "guarda 7 dias")]])
        // Only the view on screen is worked out: each one goes through all the rounds.
        switch shown {
        case .list:
            let items = board.list(of: bot, now: now)
            guard !items.isEmpty else { return showNote() }
            list.show(items)
            page.show(list)
        case .timeline:
            // Whole half minutes: a step between them moves nothing on the timeline.
            let tick = Date(timeIntervalSinceReferenceDate: (now.timeIntervalSinceReferenceDate / 30).rounded(.up) * 30)
            let work = board.activities(of: bot, now: tick)
            guard !work.isEmpty else { return showNote() }
            timeline.show(BotStrip(work, now: tick, scale: BotLook.strip, measure: Self.width), now: tick)
            page.show(timeline)
        }
    }

    private func showNote() {
        note.stringValue = controller.isRead ? "Nada do robô chegou ainda." : "Lendo…"
        page.show(empty)
    }

    private static func width(_ name: String, _ rest: String?) -> Double {
        Double(ceil((rest.map { BotLook.words(name, $0) } ?? BotLook.title(name)).size().width))
    }

    private func layOutNote() {
        note.textColor = LineLook.soft
        note.translatesAutoresizingMaskIntoConstraints = false
        empty.addSubview(note)
        NSLayoutConstraint.activate([note.centerXAnchor.constraint(equalTo: empty.centerXAnchor), note.centerYAnchor.constraint(equalTo: empty.centerYAnchor)])
    }
}
