import AppKit
import Tabs
import UILooks

/// How a conversation is drawn: the app gives the agents' drawing, so this feature knows none of it.
@MainActor
public protocol BotConversation: AnyObject {
    var view: NSView { get }
    /// What stands before the conversation (what was asked) and after it (the result).
    func frame(before: [BotPassage], after: [BotPassage])
    func append(_ passages: [BotPassage])
    func clear()
    func focus()
}

/// A robot's session in a tab, live and read only (docs/spec/bots.md): nothing typed here goes
/// anywhere. What it shows is read from the receiver's file as it grows, and let go when it closes.
@MainActor
public final class BotSessionDocument: TabDocument {
    public let session: String
    public let bot: String
    public private(set) var title: String
    public var onChange: (() -> Void)?
    private let controller: BotsController
    private let conversation: BotConversation
    private let accountName: (String) -> String
    private let head: BotHead
    private let page: BotPage
    private let sleepLog: @Sendable () -> [DateInterval]
    /// The Mac slept through the longest wait; asked once per wait, and only with one to explain.
    private var asleep = false
    private var askedSleep: BotLate?
    /// The last words read of the conversation.
    private var said: String?
    private var token: UUID?
    private var clock: Timer?
    /// The lines on screen or on their way there.
    private var asked: [BotLine] = []
    /// Another file or an older line put in: what was on its way is dropped.
    private var round = 0

    public convenience init(session: String, conversation: BotConversation, accountName: @escaping (String) -> String, openBot: @escaping (String) -> Void) {
        self.init(session: session, controller: .shared, conversation: conversation, accountName: accountName, openBot: openBot) { BotSleep.read() }
    }

    init(session: String, controller: BotsController, conversation: BotConversation, accountName: @escaping (String) -> String,
         openBot: @escaping (String) -> Void, sleepLog: @escaping @Sendable () -> [DateInterval]) {
        self.session = session
        self.controller = controller
        self.conversation = conversation
        self.accountName = accountName
        self.sleepLog = sleepLog
        let known = controller.board.sessions[session], bot = known?.bot ?? ""
        self.bot = bot
        title = known?.name ?? "Sessão do robô"
        head = BotHead(back: bot.isEmpty ? nil : (bot, { openBot(bot) }))
        page = BotPage(head: head)
        page.show(conversation.view)
        token = controller.watch { [weak self] in self?.refresh() }
        // The duration, and "no new step for 12 min", which no event brings.
        let clock = Timer(timeInterval: 30, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.refresh() } }
        clock.tolerance = 5
        RunLoop.main.add(clock, forMode: .common)
        self.clock = clock
        refresh()
    }

    public static func identity(for session: String) -> String { "bot-session:" + session }
    public var identity: String { Self.identity(for: session) }
    public var view: NSView { page }
    public var hasUnsavedChanges: Bool { false }
    public var isPage: Bool { true }
    public func focus() { conversation.focus() }
    public func confirmClose(in window: NSWindow?, then close: @escaping @MainActor () -> Void) { close() }

    public func close() {
        if let token { controller.stop(token) }
        token = nil
        clock?.invalidate()
        conversation.clear()
    }

    /// For tests.
    var headSaid: [String] { head.said }

    func refresh(now: Date = Date()) {
        guard let session = controller.board.sessions[session] else {
            // Not read yet, or past the 7 days the receiver keeps: what is on screen stays.
            if asked.isEmpty { head.show(name: title, facts: [[.init(text: controller.isRead ? "esta sessão não está mais guardada" : "Lendo…")]]) }
            return
        }
        if title != session.name { title = session.name; onChange?() }
        head.show(name: session.name, facts: [facts(session, now: now)])
        // First: starting over clears what stands around the conversation too.
        load(session.lines)
        frame(session)
    }

    private func frame(_ session: BotSession) {
        conversation.frame(before: BotTexts.before(session, request: controller.board.request(of: session)?.value), after: BotTexts.after(session, said: said))
    }

    private func facts(_ session: BotSession, now: Date) -> [BotHead.Fact] {
        let running = session.isRunning(now), length = (session.ended ?? (running ? now : session.lastStepAt)).timeIntervalSince(session.started)
        let tone: BotHead.Fact.Tone = session.state == .needs || session.state == .failed ? .warn : .strong
        var facts: [BotHead.Fact] = [.init(text: BotWords.state(session, now: now), tone: tone), .init(text: BotWords.time(session.started, now: now)), .init(text: BotWords.long(length))]
        if let cost = session.ending?.cost { facts.append(.init(text: BotWords.cost(cost))) }
        facts.append(.init(text: "conta " + accountName(session.account)))
        // Only the report that names it: a guess would say it was handed over when it was not.
        if let report = controller.board.delivery(of: session), report.exact { facts.append(.init(text: "entregue ao \(session.bot) às " + BotWords.clock(report.entry.at))) }
        // Said only when there was one: a wait of a minute or more until the robot could send.
        if let late = session.late.max(by: { $0.delay.wait < $1.delay.wait }) {
            facts.append(.init(text: "chegou com até " + BotWords.long(late.delay.wait) + " de atraso" + (asleep ? ", este Mac dormia" : ""), tone: .warn))
            askSleep(late)
        }
        return facts + [.init(text: "só leitura")]
    }

    private func askSleep(_ late: BotLate) {
        guard askedSleep != late else { return }
        askedSleep = late
        let read = sleepLog
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let slept = BotSleep.explains(read(), from: late.at, wait: late.delay.wait)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self, self.token != nil, self.askedSleep == late, self.asleep != slept else { return }
                    self.asleep = slept
                    self.refresh()
                }
            }
        }
    }

    /// Only the new lines when they come at the end; else all of them again.
    private func load(_ lines: [BotLine]) {
        guard lines != asked else { return }
        if !lines.starts(with: asked) {
            round += 1
            asked = []
            said = nil
            conversation.clear()
        }
        let new = Array(lines.dropFirst(asked.count)), round = self.round
        asked = lines
        controller.conversation(new.map(\.span)) { [weak self] passages in
            guard let self, self.round == round, self.token != nil else { return }
            self.conversation.append(passages)
            if let last = passages.last(where: { $0.said != nil })?.said { self.said = last }
            // The end may have come before its last lines were read.
            if let session = self.controller.board.sessions[self.session] { self.frame(session) }
        }
    }
}
