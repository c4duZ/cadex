import AppKit
import Strings
import Tabs
import UILooks

/// A bot's rounds in a tab, the newest first: which sessions ran together, when each thing happened,
/// how late its news came and the text handed to the bot (docs/spec/bots.md). Read only.
@MainActor
public final class BotTimelineDocument: TabDocument {
    /// 7 days of rounds would be thousands of lines: the page says when it leaves some out.
    static let most = 30

    public let bot: String
    public var onChange: (() -> Void)?
    private let controller: BotsController
    private let accountName: (String) -> String
    private let openSession: (String) -> Void
    private let sleepLog: @Sendable () -> [DateInterval]
    private let head = BotHead()
    private let page = NSView()
    private let column = NSStackView()
    private var token: UUID?
    private var clock: Timer?
    private var shown: [BotRound]?
    /// Drawn before the first read ended: "Reading…" goes even when nothing came.
    private var drawnRead = false
    /// The rows whose text the owner opened or closed; a report starts open.
    private var turned: Set<String> = []
    private var sleeps: [DateInterval] = []
    /// The newest late thing the system's log was asked about.
    private var askedSleep: Date?

    public convenience init(bot: String, accountName: @escaping (String) -> String, openSession: @escaping (String) -> Void) {
        self.init(bot: bot, controller: .shared, accountName: accountName, openSession: openSession, sleepLog: { BotSleep.read() })
    }

    init(bot: String, controller: BotsController, accountName: @escaping (String) -> String, openSession: @escaping (String) -> Void,
         sleepLog: @escaping @Sendable () -> [DateInterval]) {
        self.bot = bot
        self.controller = controller
        self.accountName = accountName
        self.openSession = openSession
        self.sleepLog = sleepLog
        layOut()
        token = controller.watch { [weak self] in self?.refresh() }
        let clock = Timer(timeInterval: 60, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.refresh() } }
        clock.tolerance = 10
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

    /// For tests.
    var headSaid: [String] { head.said }
    var texts: [String] { Self.fields(column).map(\.stringValue) }
    private static func fields(_ view: NSView) -> [NSTextField] { view.subviews.flatMap { ($0 as? NSTextField).map { [$0] } ?? fields($0) } }

    func refresh(now: Date = Date()) {
        let board = controller.board, rounds = board.rounds(of: bot, now: now)
        let running = board.sessions.values.filter { $0.bot == bot && $0.isRunning(now) }
        let any = board.sessions.values.first { $0.bot == bot }
        let account = any?.account ?? board.commands.last { $0.bot == bot }?.account ?? ""
        let count = board.limit(of: bot).map { T("\(running.count) of \($0) running now", "\(running.count) de \($0) rodando agora") } ?? T("\(running.count) running now", "\(running.count) rodando agora")
        head.show(state: nil, name: bot, tag: T("read only · kept for 7 days", "só leitura · guarda 7 dias"),
                  lines: [[any.map { BotHead.Fact(text: $0.repository) }, account.isEmpty ? nil : .init(text: T("account ", "conta ") + accountName(account), tone: .strong),
                           .init(text: count, tone: .strong)].compactMap { $0 }.filter { !$0.text.isEmpty }])
        askSleep(rounds)
        // Drawn again only with something new, or while a bar grows.
        guard rounds != shown || !running.isEmpty || drawnRead != controller.isRead else { return }
        (shown, drawnRead) = (rounds, controller.isRead)
        draw(rounds, limit: board.limit(of: bot), now: now)
    }

    private func draw(_ rounds: [BotRound], limit: Int?, now: Date) {
        column.arrangedSubviews.forEach { $0.removeFromSuperview() }
        func add(_ view: NSView, after gap: CGFloat) {
            column.addArrangedSubview(view)
            view.widthAnchor.constraint(equalTo: column.widthAnchor).isActive = true
            column.setCustomSpacing(UILooks.pt(gap), after: view)
        }
        if rounds.isEmpty {
            return add(words(controller.isRead ? T("No event from the robot has arrived yet.", "Nenhum evento do robô chegou ainda.") : T("Reading…", "Lendo…"), LineLook.soft), after: 0)
        }
        for round in rounds.prefix(Self.most) {
            let only = round.sessions.isEmpty && round.called == nil
            add(words((only ? T("Asked at ", "Pedido das ") : T("Round of ", "Rodada das ")) + BotWords.time(round.start, now: now), DesignTokens.Color.textPrimary, strong: true),
                after: DesignTokens.Project.Row.textGap)
            if !only { add(words(BotWords.summary(round, now: now), LineLook.soft), after: DesignTokens.Project.Row.gap) }
            if !round.sessions.isEmpty {
                add(BotLanesView(round, limit: limit, sleeps: sleeps, now: now, open: openSession), after: DesignTokens.Radius.tag)
            }
            add(BotRowView(time: T("Time", "Hora"), title: T("What happened", "O que houve"), text: "", open: nil, strong: false, wait: T("Wait until sent", "Espera até enviar"),
                           network: T("Network", "Rede"), late: false, head: true), after: 0)
            for row in round.rows { add(line(row, now: now), after: row == round.rows.last ? DesignTokens.Project.gap : 0) }
        }
        if rounds.count > Self.most {
            add(words(T("The newest \(Self.most) of \(rounds.count) rounds.", "As \(Self.most) rodadas mais novas de \(rounds.count)."), LineLook.soft), after: 0)
        }
    }

    private func line(_ row: BotRow, now: Date) -> NSView {
        let said = BotWords.row(row.kind, bot: bot)
        var delivery = false, press: (() -> Void)?
        if case .command(let command) = row.kind { delivery = command.isDelivery }
        let open = said.text.isEmpty ? nil : delivery != turned.contains(row.id)
        if open != nil { press = { [weak self] in self?.turn(row.id) } }
        if case .started(let session) = row.kind { press = { [weak self] in self?.openSession(session.id) } }
        if case .ended(let session) = row.kind { press = { [weak self] in self?.openSession(session.id) } }
        let late = row.delay.wait >= BotLate.from
        let asleep = late && BotSleep.explains(sleeps, from: row.at, wait: row.delay.wait)
        return BotRowView(time: BotWords.time(row.at, now: now), title: said.title, text: said.text, open: open, strong: delivery,
                          wait: BotWords.wait(row.delay.wait) + (asleep ? T(" · Mac asleep", " · Mac dormindo") : ""), network: BotWords.wait(row.delay.network), late: late, press: press)
    }

    private func turn(_ id: String) {
        turned.formSymmetricDifference([id])
        shown = nil
        refresh()
    }

    /// The system's log, once per new late thing.
    private func askSleep(_ rounds: [BotRound]) {
        guard let newest = rounds.flatMap(\.rows).filter({ $0.delay.wait >= BotLate.from }).map(\.at).max(), askedSleep.map({ $0 < newest }) ?? true else { return }
        askedSleep = newest
        let read = sleepLog
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let found = read()
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self, self.token != nil else { return }
                    self.sleeps = found
                    self.shown = nil
                    self.refresh()
                }
            }
        }
    }

    private func words(_ text: String, _ color: NSColor, strong: Bool = false) -> NSTextField {
        let label = NSTextField(wrappingLabelWithString: text)
        label.isSelectable = false
        label.font = UILooks.monospacedDigits(strong ? DesignTokens.FontSize.body : DesignTokens.FontSize.meta, weight: strong ? DesignTokens.FontWeight.semibold : .regular)
        label.textColor = color
        label.setContentCompressionResistancePriority(.init(1), for: .horizontal)
        return label
    }

    private func layOut() {
        page.wantsLayer = true
        page.layer?.backgroundColor = DesignTokens.Color.bgWindow.cgColor
        column.orientation = .vertical
        column.alignment = .leading
        column.spacing = 0
        let scroll = NSScrollView(), document = BotFlipped()
        scroll.documentView = document
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        for view in [head, scroll] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            page.addSubview(view)
            NSLayoutConstraint.activate([view.leadingAnchor.constraint(equalTo: page.leadingAnchor), view.trailingAnchor.constraint(equalTo: page.trailingAnchor)])
        }
        document.translatesAutoresizingMaskIntoConstraints = false
        column.translatesAutoresizingMaskIntoConstraints = false
        document.addSubview(column)
        let side = UILooks.pt(DesignTokens.Board.padding.left)
        NSLayoutConstraint.activate([
            head.topAnchor.constraint(equalTo: page.topAnchor), scroll.topAnchor.constraint(equalTo: head.bottomAnchor), scroll.bottomAnchor.constraint(equalTo: page.bottomAnchor),
            document.topAnchor.constraint(equalTo: scroll.contentView.topAnchor), document.leadingAnchor.constraint(equalTo: scroll.contentView.leadingAnchor),
            document.widthAnchor.constraint(equalTo: scroll.contentView.widthAnchor),
            column.topAnchor.constraint(equalTo: document.topAnchor, constant: side), column.bottomAnchor.constraint(equalTo: document.bottomAnchor, constant: -side),
            column.leadingAnchor.constraint(equalTo: document.leadingAnchor, constant: side), column.trailingAnchor.constraint(equalTo: document.trailingAnchor, constant: -side),
        ])
    }
}

private final class BotFlipped: NSView {
    override var isFlipped: Bool { true }
}
