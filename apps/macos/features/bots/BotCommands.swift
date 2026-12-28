import CommandPalette
import Foundation
import Icons
import Strings

/// The bots' commands (ADR 0005): a bot's page, a session's conversation and what was handed over,
/// from lists in ⌘K with the last 7 days, running or not.
@MainActor
public enum BotCommands {
    public struct Actions {
        let openSession: @MainActor (String) -> Void
        let openReply: @MainActor (String) -> Void
        let openBot: @MainActor (String) -> Void
        /// The bot's page in front, if one is.
        let page: @MainActor () -> BotTimelineDocument?

        public init(openSession: @escaping @MainActor (String) -> Void, openReply: @escaping @MainActor (String) -> Void,
                    openBot: @escaping @MainActor (String) -> Void, page: @escaping @MainActor () -> BotTimelineDocument?) {
            (self.openSession, self.openReply, self.openBot, self.page) = (openSession, openReply, openBot, page)
        }
    }

    public static func all(palette: CommandPaletteController, actions: Actions) -> [Command] {
        [
            opening("bots.show-session", T("Show a Robot's Session…", "Ver uma sessão do robô…"), ["session", "conversation", "sessão", "conversa"],
                    argument: "session", help: "the session's id", palette, BotSource(.sessions, choose: actions.openSession), actions.openSession),
            opening("bots.show-reply", T("Show What the Robot Handed Over…", "Ver o que o robô entregou…"), ["report", "answer", "relatório", "entrega", "resposta"],
                    argument: "reply", help: "the reply's id", palette, BotSource(.replies, choose: actions.openReply), actions.openReply),
            opening("bots.show-timeline", T("Show a Bot's Timeline…", "Ver a linha do tempo de um bot…"), ["timeline", "report", "round", "relatório", "rodada", "entrega"],
                    argument: "bot", help: "the bot's name", palette, BotSource(.bots, choose: actions.openBot), actions.openBot),
            opening("bots.clear-session", T("Take a Robot's Session Off the Sidebar…", "Tirar uma sessão do robô da barra…"), ["clear", "hide", "dismiss", "limpar", "esconder"],
                    argument: "session", help: "the id of a session that ended", palette, BotSource(.finished) { BotsController.shared.clear(session: $0) }) {
                        BotsController.shared.clear(session: $0)
                    },
            Command(id: "bots.clear-finished", title: T("Clear the Robot's Finished Sessions", "Limpar as sessões do robô que terminaram"),
                    keywords: ["robot", "bot", "sidebar", "hide", "dismiss", "robô", "barra", "limpar"], category: .view, action: .run { BotsController.shared.clear() },
                    unavailableReason: { BotsController.shared.finished(Date()).isEmpty ? T("No finished session on the sidebar", "Nenhuma sessão terminada na barra") : nil })
                .accepting("[bot=<the bot's name>]") { .ok("cleared \(BotsController.shared.clear(bot: $0["bot"]))") },
            Command(id: "bots.switch-view", title: T("Switch a Bot's Page Between List and Timeline", "Alternar a página do bot entre lista e linha do tempo"),
                    keywords: ["robot", "bot", "list", "timeline", "robô", "lista"], category: .view, action: .run { actions.page()?.switchView() },
                    unavailableReason: { actions.page() == nil ? T("Open a bot's page first", "Abra a página de um bot antes") : nil }),
        ]
    }

    private static func opening(_ id: String, _ title: String, _ words: [String], argument: String, help: String, _ palette: CommandPaletteController,
                                _ source: BotSource, _ open: @escaping @MainActor (String) -> Void) -> Command {
        Command(id: id, title: title, keywords: ["robot", "bot", "grok", "robô", "esteira"] + words, category: .view, action: .run { palette.open(source) })
            .accepting("\(argument)=<\(help)>") { request in
                guard let value = request[argument], !value.isEmpty else { return .failed("\(argument) is \(help)") }
                open(value)
                return .ok("opened \(value)")
            }
    }

    /// Each bot's page, found in ⌘K by the bot's own name.
    public static func byName(open: @escaping @MainActor (String) -> Void) -> PaletteSource { BotSource(.names, choose: open) }
}

/// ⌘K's list, read while it is open.
@MainActor
final class BotSource: PaletteSource {
    enum Kind { case sessions, finished, replies, bots, names }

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

    var placeholder: String { kind == .bots ? T("Which bot", "Qual bot") : kind == .replies ? T("Which report or answer", "Qual relatório ou resposta") : T("Which session", "Qual sessão") }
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
        case .names:
            board.bots.map { PaletteItem(id: $0, title: "Linha do tempo: " + $0, detail: BotWords.last(board.replies(of: $0).last, now: now), icon: .robot) }
        case .replies:
            board.bots.flatMap(board.replies).sorted { $0.at > $1.at }.map {
                PaletteItem(id: $0.id, title: $0.title, detail: $0.bot + " · " + BotWords.time($0.at, now: now), icon: .robot)
            }
        case .bots:
            board.bots.map { bot in
                let running = board.sessions.values.filter { $0.bot == bot && $0.isRunning(now) }.count
                return PaletteItem(id: bot, title: bot, detail: running == 0 ? "" : T("\(running) running", "\(running) rodando"), icon: .robot)
            }
        case .sessions, .finished:
            (kind == .finished ? controller.finished(now) : Array(board.sessions.values)).sorted { $0.started > $1.started }.map {
                PaletteItem(id: $0.id, title: $0.name, detail: $0.bot + " · " + BotWords.time($0.started, now: now) + " · " + BotWords.state($0, now: now), icon: .robot)
            }
        }
        if kind == .names { return Self.named(query, all) }
        let words = query.lowercased().split(separator: " ").map(String.init)
        return all.filter { item in words.allSatisfy { (item.title + " " + (item.detail ?? "")).lowercased().contains($0) } }
    }

    /// Among all the commands, a bot answers only to its own name, from its third letter: before that
    /// it would take the first place from what was meant.
    private static func named(_ query: String, _ all: [PaletteItem]) -> [PaletteItem] {
        func plain(_ text: String) -> String { text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil) }
        let typed = plain(query).trimmingCharacters(in: .whitespaces)
        return typed.count < 3 ? [] : all.filter { plain($0.id).hasPrefix(typed) }
    }

    func choose(_ item: PaletteItem) { choose(item.id) }

    func stop() {
        if let token { controller.stop(token) }
        token = nil
        again = nil
    }
}
