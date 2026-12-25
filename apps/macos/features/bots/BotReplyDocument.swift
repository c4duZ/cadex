import AppKit
import Tabs

/// What the robot handed to the bot, whole, in a tab: a round's report or an answer, drawn as a
/// conversation (docs/spec/bots.md). Read only.
@MainActor
public final class BotReplyDocument: TabDocument {
    public let bot: String
    public private(set) var title: String
    public var onChange: (() -> Void)?
    private let id: String
    private let controller: BotsController
    private let conversation: BotConversation
    private let head: BotHead
    private let page: BotPage
    private var token: UUID?
    private var drawn = false

    public convenience init(reply: String, conversation: BotConversation, openBot: @escaping (String) -> Void) {
        self.init(reply: reply, controller: .shared, conversation: conversation, openBot: openBot)
    }

    init(reply id: String, controller: BotsController, conversation: BotConversation, openBot: @escaping (String) -> Void) {
        (self.id, self.controller, self.conversation) = (id, controller, conversation)
        let reply = controller.board.reply(id), bot = reply?.bot ?? ""
        self.bot = bot
        title = reply?.title ?? "Entrega do robô"
        head = BotHead(back: bot.isEmpty ? nil : (bot, { openBot(bot) }))
        page = BotPage(head: head)
        page.show(conversation.view)
        token = controller.watch { [weak self] in self?.refresh() }
        refresh()
    }

    public static func identity(for id: String) -> String { "bot-reply:" + id }
    public var identity: String { Self.identity(for: id) }
    public var view: NSView { page }
    public var hasUnsavedChanges: Bool { false }
    public var isPage: Bool { true }
    public func focus() { conversation.focus() }
    public func confirmClose(in window: NSWindow?, then close: @escaping @MainActor () -> Void) { close() }
    public func close() {
        if let token { controller.stop(token) }
        token = nil
        conversation.clear()
    }

    /// For tests.
    var headSaid: [String] { head.said }

    /// Written once: what was handed over never changes, and one past the seven days stays on screen.
    func refresh(now: Date = Date()) {
        guard !drawn else { return }
        guard let reply = controller.board.reply(id) else {
            return head.show(name: title, facts: [[.init(text: controller.isRead ? "isto não está mais guardado" : "Lendo…")]])
        }
        drawn = true
        if title != reply.title { title = reply.title; onChange?() }
        let round = reply.isReport ? controller.board.rounds(of: reply.bot, now: now).first { $0.replies.contains(reply) } : nil
        let late = round.map(BotWords.late) ?? ""
        head.show(name: reply.title, facts: [[.init(text: (reply.isReport ? "entregue ao \(reply.bot) às " : "respondido às ") + BotWords.clock(reply.at) + " · " + BotWords.day(reply.at, now: now).lowercased())]
                                             + (late.isEmpty ? [] : [.init(text: late, tone: .warn)]) + [.init(text: "só leitura")]])
        conversation.frame(before: [.prompt(reply.ask)], after: [.reply(BotWords.tidy(reply.text))])
    }
}
