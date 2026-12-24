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
    private lazy var note = words("", LineLook.soft)
    private var token: UUID?
    private var clock: Timer?
    /// What each round on the page was drawn from: a round is drawn again only when its own changes, so
    /// a report being selected stays and a step costs nothing (30 full rounds took 850 ms, 2026-12-24).
    private var sections: [String: (drawn: Drawn, view: BotRoundSection)] = [:]
    private var waiting = false
    /// Drawn in one go at most; the rest right after, so opening a long one never holds the app.
    static let atOnce = 3
    /// The rows whose text the owner opened or closed; a report starts open.
    private var turned: Set<String> = []
    private var sleeps: [DateInterval] = []
    private var askingSleep = false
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
        let kept = Array(rounds.prefix(Self.most))
        askSleep(kept)
        draw(kept, of: rounds.count, limit: board.limit(of: bot), now: now)
    }

    /// All a round is drawn from.
    private struct Drawn: Equatable {
        let round: BotRound
        let limit: Int?
        let sleeps: [DateInterval]
        let turned: Set<String>
        let day: Date
        let summary: String
        let glyphs: [String]
    }

    private func drawn(_ round: BotRound, limit: Int?, now: Date) -> Drawn {
        var still = round
        still.sessions = round.sessions.map { $0.still(now) }
        still.rows = round.rows.map { row in
            switch row.kind {
            case .started(let session): BotRow(id: row.id, at: row.at, kind: .started(session.still(now)), delay: row.delay, back: row.back)
            case .ended(let session): BotRow(id: row.id, at: row.at, kind: .ended(session.still(now)), delay: row.delay, back: row.back)
            default: row
            }
        }
        return Drawn(round: still, limit: limit, sleeps: sleeps.filter { $0.end > round.start && $0.start < round.delivered ?? now }, turned: turned.intersection(round.rows.map(\.id)),
                     day: Calendar.current.startOfDay(for: now), summary: BotWords.summary(round, now: now), glyphs: round.sessions.map { "\(BotWords.glyph($0, now: now))" })
    }

    private func draw(_ rounds: [BotRound], of count: Int, limit: Int?, now: Date) {
        var left = Self.atOnce, more = false, views: [NSView] = []
        for round in rounds {
            let new = drawn(round, limit: limit, now: now)
            if let have = sections[round.id], have.drawn == new {
                have.view.lanes?.grow(now)
                views.append(have.view)
            } else if left > 0 {
                left -= 1
                let view = section(round, limit: limit, now: now)
                sections[round.id] = (new, view)
                views.append(view)
            } else {
                more = true
                if let old = sections[round.id] { views.append(old.view) }
            }
        }
        let ids = Set(rounds.map(\.id))
        sections = sections.filter { ids.contains($0.key) }
        let words = rounds.isEmpty ? (controller.isRead ? T("No event from the robot has arrived yet.", "Nenhum evento do robô chegou ainda.") : T("Reading…", "Lendo…"))
            : count > rounds.count ? T("The newest \(rounds.count) of \(count) rounds.", "As \(rounds.count) rodadas mais novas de \(count).") : ""
        if note.stringValue != words { note.stringValue = words }
        if !words.isEmpty { views.append(note) }
        place(views)
        guard more, !waiting else { return }
        waiting = true
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated {
                self?.waiting = false
                if self?.token != nil { self?.refresh() }
            }
        }
    }

    /// Only what changed place comes out or goes in.
    private func place(_ views: [NSView]) {
        for old in column.arrangedSubviews where !views.contains(where: { $0 === old }) { old.removeFromSuperview() }
        for (index, view) in views.enumerated() where index >= column.arrangedSubviews.count || column.arrangedSubviews[index] !== view {
            column.insertArrangedSubview(view, at: index)
            view.widthAnchor.constraint(equalTo: column.widthAnchor).isActive = true
        }
    }

    private func section(_ round: BotRound, limit: Int?, now: Date) -> BotRoundSection {
        let section = BotRoundSection()
        let only = round.sessions.isEmpty && round.called == nil
        section.add(words((only ? T("Asked at ", "Pedido das ") : T("Round of ", "Rodada das ")) + BotWords.time(round.start, now: now), DesignTokens.Color.textPrimary, strong: true),
                    after: DesignTokens.Project.Row.textGap)
        if !only { section.add(words(BotWords.summary(round, now: now), LineLook.soft), after: DesignTokens.Project.Row.gap) }
        if !round.sessions.isEmpty {
            let lanes = BotLanesView(round, limit: limit, sleeps: sleeps, now: now, open: openSession)
            section.lanes = lanes
            section.add(lanes, after: DesignTokens.Radius.tag)
        }
        section.add(BotRowView(time: T("Time", "Hora"), title: T("What happened", "O que houve"), text: "", open: nil, strong: false, wait: T("Wait until sent", "Espera até enviar"),
                               network: T("Network", "Rede"), late: false, head: true), after: 0)
        for row in round.rows { section.add(line(row, now: now), after: 0) }
        return section
    }

    private func line(_ row: BotRow, now: Date) -> NSView {
        let said = BotWords.row(row, bot: bot)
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
        refresh()
    }

    /// The system's log, once per new late thing.
    private func askSleep(_ rounds: [BotRound]) {
        guard !askingSleep, let newest = rounds.flatMap(\.rows).filter({ $0.delay.wait >= BotLate.from }).map(\.at).max(), askedSleep.map({ $0 < newest }) ?? true else { return }
        (askedSleep, askingSleep) = (newest, true)
        let read = sleepLog
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let found = read()
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self, self.token != nil else { return }
                    (self.sleeps, self.askingSleep) = (found, false)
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
        column.spacing = UILooks.pt(DesignTokens.Project.gap)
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

/// One round on the page: its words, its places and its table.
@MainActor
final class BotRoundSection: NSStackView {
    var lanes: BotLanesView?

    init() {
        super.init(frame: .zero)
        orientation = .vertical
        alignment = .leading
        spacing = 0
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("BotRoundSection is created in code") }

    func add(_ view: NSView, after gap: CGFloat) {
        addArrangedSubview(view)
        view.widthAnchor.constraint(equalTo: widthAnchor).isActive = true
        setCustomSpacing(UILooks.pt(gap), after: view)
    }
}

private final class BotFlipped: NSView {
    override var isFlipped: Bool { true }
}
