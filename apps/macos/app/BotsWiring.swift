import Agents
import AppKit
import Bots
import CommandPalette
import Icons
import Sidebar
import StateGlyph
import Strings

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
        return BotsController.shared.board.groups(now).map { group in
            (group.repository.isEmpty ? nil : folders.first { treeRepositories[$0] == group.repository }, group)
        }
    }

    /// The list with the bots' lines after each project's terminals, and those of no project at the end.
    func withBots(_ list: [WorkProject], now: Date = Date()) -> [WorkProject] {
        let groups = botGroups(now: now)
        guard !groups.isEmpty else { return list }
        var list = list
        for (folder, group) in groups {
            let places = Self.botPlaces(group, account: Self.botAccount(group.sessions.first?.account ?? ""), now: now)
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
        let count = group.limit.map { T("\(group.running) of \($0)", "\(group.running) de \($0)") } ?? "\(group.running)"
        let head = WorkPlace(id: BotTimelineDocument.identity(for: group.bot), name: group.bot, isMain: true, icon: .robot, note: count,
                             tip: T("account ", "conta ") + account)
        return [head] + group.sessions.map { session in
            WorkPlace(id: BotSessionDocument.identity(for: session.id), name: session.name, isMain: true, state: BotWords.glyph(session, now: now),
                      says: botSays(session, now: now), tip: T("account ", "conta ") + account)
        }
    }

    /// The second line: what it does now, how long it has been quiet, or how it ended.
    static func botSays(_ session: BotSession, now: Date) -> String {
        if session.isQuiet(now) { return T("Last step \(age(since: session.lastStepAt, now: now)) ago", "Último passo há \(age(since: session.lastStepAt, now: now))") }
        let since = session.ended.flatMap { now.timeIntervalSince($0) < 60 ? nil : age(since: $0, now: now) } ?? ""
        return WorkSays.text(BotWords.glyph(session, now: now), message: session.lastStep, ask: session.ending?.needs.first ?? "", age: since)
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

    func openBotSession(_ id: String) {
        goToBotProject { $0.sessions.contains { $0.id == id } }
        // Never a second page of the same one: a page reads the file from its birth to its close.
        if tabs?.reveal(identity: BotSessionDocument.identity(for: id)) == true { return }
        tabs?.open(BotSessionDocument(session: id, conversation: BotTranscript(colors: Self.agentColors()), accountName: Self.botAccount))
    }

    func openBotTimeline(_ bot: String) {
        goToBotProject { $0.bot == bot }
        if tabs?.reveal(identity: BotTimelineDocument.identity(for: bot)) == true { return }
        tabs?.open(BotTimelineDocument(bot: bot, accountName: Self.botAccount) { [weak self] id in
            _ = self?.commands.run("bots.show-session", request: CommandRequest(arguments: ["session": id], folder: ""))
        })
    }

    /// The page opens among the tabs of the project its line is under.
    private func goToBotProject(_ has: (BotGroup) -> Bool) {
        guard let folder = botGroups().first(where: { has($0.group) })?.project,
              let index = projects?.projects.firstIndex(where: { $0.folder == folder }) else { return }
        projects?.select(index)
    }

    /// The page in the center is a bot's: its line is the lit one.
    var botPlaceShown: String? {
        guard let identity = tabs?.activeDocument?.identity else { return nil }
        return tabs?.activeDocument is BotSessionDocument || tabs?.activeDocument is BotTimelineDocument ? identity : nil
    }
}

/// The agents' drawing of a conversation, for the bots' page.
@MainActor
final class BotTranscript: BotConversation {
    private let lines: AgentTranscriptLines

    init(colors: AgentColors) { lines = AgentTranscriptLines(colors: colors) }

    var view: NSView { lines.view }
    func frame(before: NSAttributedString, after: NSAttributedString) { lines.frame(before: before, after: after) }
    func append(_ passages: [BotPassage]) {
        lines.append(passages.map { passage in
            switch passage {
            case .line(let data): .line(data)
            case .step(let words): .step(words)
            }
        })
    }
    func clear() { lines.clear() }
    func focus() { lines.focus() }
}
