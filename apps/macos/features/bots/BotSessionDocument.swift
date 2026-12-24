import AppKit
import StateGlyph
import Strings
import Tabs
import UILooks

/// How a conversation is drawn: the app gives the agents' drawing, so this feature knows none of it.
@MainActor
public protocol BotConversation: AnyObject {
    var view: NSView { get }
    /// What stands before the conversation (what the Grok asked) and after it (the result, the report).
    func frame(before: NSAttributedString, after: NSAttributedString)
    func append(_ passages: [BotPassage])
    func clear()
    func focus()
}

/// A robot's session in a tab, live and read only (docs/spec/bots.md): nothing typed here goes
/// anywhere. What it shows is read from the receiver's file as it grows, and let go when it closes.
@MainActor
public final class BotSessionDocument: TabDocument {
    public let session: String
    public private(set) var title: String
    public var onChange: (() -> Void)?
    private let controller: BotsController
    private let conversation: BotConversation
    private let accountName: (String) -> String
    private let head = BotHead()
    private let page = NSView()
    private var token: UUID?
    private var clock: Timer?
    /// The lines on screen or on their way there.
    private var asked: [BotLine] = []
    /// Another file or an older line put in: what was on its way is dropped.
    private var round = 0

    public init(session: String, controller: BotsController = .shared, conversation: BotConversation, accountName: @escaping (String) -> String) {
        self.session = session
        self.controller = controller
        self.conversation = conversation
        self.accountName = accountName
        title = controller.board.sessions[session]?.name ?? T("Robot's session", "Sessão do robô")
        layOut()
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
            if asked.isEmpty { head.show(state: nil, name: title, tag: T("read only", "só leitura"), lines: [[.init(text: controller.isRead ? T("This session is no longer kept", "Esta sessão não está mais guardada") : T("Reading…", "Lendo…"))]]) }
            return
        }
        if title != session.name { title = session.name; onChange?() }
        let board = controller.board
        let running = board.sessions.values.filter { $0.bot == session.bot && $0.isRunning(now) }.count
        let length = (session.ended ?? (session.isRunning(now) ? now : session.lastStepAt)).timeIntervalSince(session.started)
        var facts: [BotHead.Fact] = [.init(text: BotWords.state(session, now: now), tone: .strong), .init(text: session.bot),
                                     .init(text: T("account ", "conta ") + accountName(session.account), tone: .strong),
                                     .init(text: T("started ", "começou ") + BotWords.time(session.started, now: now) + " · " + BotWords.long(length))]
        if let cost = session.ending?.cost { facts.append(.init(text: BotWords.cost(cost))) }
        if session.isRunning(now), let limit = board.limit(of: session.bot) { facts.append(.init(text: T("\(running) of \(limit) together", "\(running) de \(limit) juntas"))) }
        let delay: [BotHead.Fact] = [.init(text: T("wait until sent: ", "espera até enviar: ") + BotWords.wait(session.delay.wait), tone: session.delay.wait >= BotLate.from ? .warn : .quiet),
                                     .init(text: T("network: ", "rede: ") + BotWords.wait(session.delay.network), tone: session.delay.network >= BotLate.from ? .warn : .quiet)]
        head.show(state: BotWords.glyph(session, now: now), name: session.name, tag: T("read only", "só leitura"), lines: [facts, delay])
        // First: starting over clears what stands around the conversation too.
        load(session.lines)
        let ask = board.ask(of: session, now: now)
        conversation.frame(before: BotTexts.before(session, ask: ask, why: board.why(session, ask: ask), now: now),
                           after: BotTexts.after(session, board: board, now: now))
    }

    /// Only the new lines when they come at the end; else all of them again.
    private func load(_ lines: [BotLine]) {
        guard lines != asked else { return }
        if !lines.starts(with: asked) {
            round += 1
            asked = []
            conversation.clear()
        }
        let new = Array(lines.dropFirst(asked.count)), round = self.round
        asked = lines
        controller.conversation(new.map(\.span)) { [weak self] passages in
            guard let self, self.round == round, self.token != nil else { return }
            self.conversation.append(passages)
        }
    }

    private func layOut() {
        page.wantsLayer = true
        page.layer?.backgroundColor = DesignTokens.Color.bgWindow.cgColor
        for view in [head, conversation.view] {
            view.translatesAutoresizingMaskIntoConstraints = false
            page.addSubview(view)
            NSLayoutConstraint.activate([view.leadingAnchor.constraint(equalTo: page.leadingAnchor), view.trailingAnchor.constraint(equalTo: page.trailingAnchor)])
        }
        NSLayoutConstraint.activate([head.topAnchor.constraint(equalTo: page.topAnchor), conversation.view.topAnchor.constraint(equalTo: head.bottomAnchor),
                                     conversation.view.bottomAnchor.constraint(equalTo: page.bottomAnchor)])
    }
}
