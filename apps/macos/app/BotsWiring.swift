import Agents
import AppKit
import Bots
import CommandPalette
import Icons
import Sidebar
import StateGlyph
import Strings
import Tabs

/// The robot's sessions in this window (docs/spec/bots.md, ADR 0051): their lines under the project of
/// their repository, made here because the sidebar knows no robot, and the pages a click opens. The
/// file is read only while the list can be seen or a page is open.
extension WindowSession {
    /// The sidebar's list came into sight or left it.
    func watchBots(_ seen: Bool) {
        if let botsWatch { BotsController.shared.stop(botsWatch) }
        botsWatch = seen ? BotsController.shared.watch { [weak self] in self?.refreshTree() } : nil
        // What was read before is back at once: the watch only tells of something new.
        if seen, BotsController.shared.isRead { DispatchQueue.main.async { [weak self] in self?.refreshTree() } }
    }

    /// Each group with the project it goes under; nil: none of the window's has its repository. By the
    /// repository the session runs in, never by the task's code (the owner, 2026-12-24).
    func botGroups(now: Date = Date()) -> [(project: String?, group: BotGroup)] {
        guard botsWatch != nil else { return [] }
        let folders = (projects?.projects ?? []).map(\.folder)
        return BotsController.shared.groups(now).map { group in
            (group.repository.isEmpty ? nil : folders.first { treeRepositories[$0] == group.repository }, group)
        }
    }

    /// The list with the bots' lines after each project's terminals, and those of no project at the end.
    func withBots(_ list: [WorkProject], now: Date = Date()) -> [WorkProject] {
        let groups = botGroups(now: now)
        guard !groups.isEmpty else { return list }
        var list = list
        for (folder, group) in groups {
            let places = Self.botPlaces(group, account: Self.botAccount(group.account), now: now)
            if let index = list.firstIndex(where: { $0.id == folder }) {
                list[index].places += places
            } else {
                let id = Self.botProject + group.repository + " " + group.bot
                let name = group.repository.isEmpty ? group.bot : (group.repository as NSString).lastPathComponent
                list.append(WorkProject(id: id, name: name, expanded: !foldedBots.contains(id), places: places, pinned: false))
            }
        }
        return list
    }

    static let botProject = "bot-project:"

    static func botPlaces(_ group: BotGroup, account: String, now: Date) -> [WorkPlace] {
        let tip = "conta " + account
        // Always there, saying the last thing handed to it (the owner, 2026-12-25).
        let head = WorkPlace(id: BotTimelineDocument.identity(for: group.bot), name: group.bot, isMain: true, says: BotWords.last(group.last, now: now), icon: .robot,
                             note: group.running == 0 ? "" : BotWords.running(group.running, of: group.limit), tip: tip,
                             clear: group.sessions.contains { $0.ended != nil } ? T("Clear", "Limpar") : "")
        return [head] + group.sessions.map { session in
            WorkPlace(id: BotSessionDocument.identity(for: session.id), name: session.name, isMain: true, state: BotWords.glyph(session, now: now),
                      says: BotWords.sidebar(session, now: now), tip: tip,
                      clear: session.ended == nil ? "" : T("Take off the sidebar", "Tirar da barra"))
        }
    }

    /// The account of the same folder name here: the robot's machine enters by token and knows no other
    /// name (".claude-acme", seen in the first real event, 2026-12-24).
    static func botAccount(_ folder: String) -> String {
        AgentsController.shared.accounts.first { ($0.dir as NSString).lastPathComponent == folder }?.name ?? folder
    }

    /// A bot's line clicked, or its command: false when the id is no bot's.
    func pickBot(_ place: String) -> Bool {
        let bot = BotTimelineDocument.identity(for: ""), session = BotSessionDocument.identity(for: "")
        if place.hasPrefix(session) { openBotSession(String(place.dropFirst(session.count))) }
        else if place.hasPrefix(bot) { openBotTimeline(String(place.dropFirst(bot.count))) }
        else { return false }
        return true
    }

    /// A line's ✕, or the line pulled away; on the bot's, "Clear".
    func clearBotLine(_ place: String) {
        let bot = BotTimelineDocument.identity(for: ""), session = BotSessionDocument.identity(for: "")
        if place.hasPrefix(session) { runBots("bots.clear-session", "session", String(place.dropFirst(session.count))) }
        else if place.hasPrefix(bot) { runBots("bots.clear-finished", "bot", String(place.dropFirst(bot.count))) }
    }

    func openBotSession(_ id: String) {
        openBotPage(BotSessionDocument.identity(for: id), of: BotsController.shared.board.sessions[id]?.bot) {
            BotSessionDocument(session: id, conversation: BotTranscript(colors: Self.agentColors()), accountName: Self.botAccount) { [weak self] in self?.runBots("bots.show-timeline", "bot", $0) }
        }
    }

    /// A report or an answer the robot handed to the bot.
    func openBotReply(_ id: String) {
        openBotPage(BotReplyDocument.identity(for: id), of: BotsController.shared.board.commands.first { $0.id == id }?.bot) {
            BotReplyDocument(reply: id, conversation: BotTranscript(colors: Self.agentColors())) { [weak self] in self?.runBots("bots.show-timeline", "bot", $0) }
        }
    }

    func openBotTimeline(_ bot: String) {
        openBotPage(BotTimelineDocument.identity(for: bot), of: bot) {
            BotTimelineDocument(bot: bot, actions: BotPageActions(openSession: { [weak self] in self?.runBots("bots.show-session", "session", $0) },
                                                                  openReply: { [weak self] in self?.runBots("bots.show-reply", "reply", $0) },
                                                                  switchView: { [weak self] in _ = self?.commands.run("bots.switch-view") }))
        }
    }

    /// The bots' commands, and their pages in ⌘K by the bot's own name.
    func botCommands(palette: CommandPaletteController) -> [Command] {
        palette.addNamed(BotCommands.byName { [weak self] in self?.runBots("bots.show-timeline", "bot", $0) })
        return BotCommands.all(palette: palette, actions: .init(
            openSession: { [weak self] in self?.openBotSession($0) }, openReply: { [weak self] in self?.openBotReply($0) },
            openBot: { [weak self] in self?.openBotTimeline($0) }, page: { [weak self] in self?.tabs?.activeDocument as? BotTimelineDocument }))
    }

    private func runBots(_ command: String, _ argument: String, _ value: String) {
        _ = commands.run(command, request: CommandRequest(arguments: [argument: value], folder: ""))
    }

    /// The page opens among the tabs of the project the bot is under, and never twice: each reads the
    /// file from its birth to its close, and the one there is where the owner left it.
    private func openBotPage(_ identity: String, of bot: String?, make: () -> TabDocument) {
        if let folder = botGroups().first(where: { $0.group.bot == bot })?.project, let index = projects?.projects.firstIndex(where: { $0.folder == folder }) { projects?.select(index) }
        if tabs?.reveal(identity: identity) != true { tabs?.open(make()) }
    }

    /// The page in the center is a bot's: the line lit is the session's while it has one, or the bot's.
    var botPlaceShown: String? {
        let document = tabs?.activeDocument
        if let page = document as? BotSessionDocument {
            return botGroups().contains { $0.group.sessions.contains { $0.id == page.session } } ? page.identity : BotTimelineDocument.identity(for: page.bot)
        }
        return (document as? BotTimelineDocument)?.identity ?? (document as? BotReplyDocument).map { BotTimelineDocument.identity(for: $0.bot) }
    }
}

/// The agents' drawing of a conversation, for the bots' page.
@MainActor
final class BotTranscript: BotConversation {
    private let lines: AgentTranscriptLines

    init(colors: AgentColors) { lines = AgentTranscriptLines(colors: colors) }

    var view: NSView { lines.view }
    func frame(before: [BotPassage], after: [BotPassage]) { lines.frame(before: before.map(Self.part), after: after.map(Self.part)) }
    func append(_ passages: [BotPassage]) { lines.append(passages.map(Self.part)) }
    private static func part(_ passage: BotPassage) -> AgentTranscriptLines.Part {
        switch passage {
        case .line(let data): .line(data)
        case .step(let words): .step(words)
        case .prompt(let text): .prompt(text)
        case .reply(let text): .reply(text)
        }
    }
    func clear() { lines.clear() }
    func focus() { lines.focus() }
}
