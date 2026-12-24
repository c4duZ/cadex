import CommandPalette
import Foundation
import Icons
import Strings

/// The bots' commands (ADR 0005): a session's conversation and a bot's timeline, from a list in ⌘K
/// with the last 7 days, running or not.
@MainActor
public enum BotCommands {
    public static func all(palette: CommandPaletteController, openSession: @escaping @MainActor (String) -> Void,
                           openTimeline: @escaping @MainActor (String) -> Void) -> [Command] {
        [
            Command(id: "bots.show-session", title: T("Show a Robot's Session…", "Ver uma sessão do robô…"),
                    keywords: ["robot", "bot", "grok", "session", "conversation", "robô", "esteira", "sessão", "conversa"], category: .view,
                    action: .run { palette.open(BotSource(.sessions, choose: openSession)) })
                .accepting("session=<the session's id>") { request in
                    guard let id = request["session"], !id.isEmpty else { return .failed("session is the session's id") }
                    openSession(id)
                    return .ok("opened \(id)")
                },
            Command(id: "bots.show-timeline", title: T("Show a Bot's Timeline…", "Ver a linha do tempo de um bot…"),
                    keywords: ["robot", "bot", "grok", "timeline", "report", "round", "robô", "esteira", "relatório", "rodada", "entrega"], category: .view,
                    action: .run { palette.open(BotSource(.bots, choose: openTimeline)) })
                .accepting("bot=<the bot's name>") { request in
                    guard let bot = request["bot"], !bot.isEmpty else { return .failed("bot is the bot's name") }
                    openTimeline(bot)
                    return .ok("opened \(bot)")
                },
        ]
    }
}

/// ⌘K's list, read while it is open.
@MainActor
final class BotSource: PaletteSource {
    enum Kind { case sessions, bots }

    private let kind: Kind
    private let controller: BotsController
    private let choose: (String) -> Void
    private var token: UUID?
    private var again: (() -> Void)?

    init(_ kind: Kind, controller: BotsController = .shared, choose: @escaping (String) -> Void) {
        self.kind = kind
        self.controller = controller
        self.choose = choose
    }

    var placeholder: String { kind == .bots ? T("Which bot", "Qual bot") : T("Which session", "Qual sessão") }
    var emptyText: String { controller.isRead ? T("Nothing from the robot by that name", "Nada do robô com esse nome") : T("Reading…", "Lendo…") }
    var icon: Icon { .robot }

    func search(_ query: String, show: @escaping @MainActor ([PaletteItem], String?) -> Void) {
        again = { [weak self] in if let self { show(self.items(query), nil) } }
        if token == nil { token = controller.watch { [weak self] in self?.again?() } }
        show(items(query), nil)
    }

    func items(_ query: String, now: Date = Date()) -> [PaletteItem] {
        let board = controller.board
        let all: [PaletteItem] = switch kind {
        case .bots:
            board.bots.map { bot in
                let running = board.sessions.values.filter { $0.bot == bot && $0.isRunning(now) }.count
                return PaletteItem(id: bot, title: bot, detail: running == 0 ? "" : T("\(running) running", "\(running) rodando"), icon: .robot)
            }
        case .sessions:
            board.sessions.values.sorted { $0.started > $1.started }.map {
                PaletteItem(id: $0.id, title: $0.name, detail: $0.bot + " · " + BotWords.time($0.started, now: now) + " · " + BotWords.state($0, now: now), icon: .robot)
            }
        }
        let words = query.lowercased().split(separator: " ").map(String.init)
        return all.filter { item in words.allSatisfy { (item.title + " " + (item.detail ?? "")).lowercased().contains($0) } }
    }

    func choose(_ item: PaletteItem) { choose(item.id) }

    func stop() {
        if let token { controller.stop(token) }
        token = nil
        again = nil
    }
}
