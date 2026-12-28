import Foundation

/// The robot's events made into sessions and commands (docs/spec/bots.md): repeats told once, and
/// what comes late put in the order it happened. Pure; the reader feeds it, the app reads it.
public struct BotBoard: Sendable {
    public private(set) var sessions: [String: BotSession] = [:]
    public private(set) var commands: [Entry<BotCommand>] = []
    public private(set) var calls: [Entry<BotCall>] = []
    private var seen: Set<String> = []
    /// The lines each session already has, by the lines' own ids, or by the words of one too long to come.
    private var known: [String: Set<String>] = [:]
    /// The sessions being sent again from their first line, until a line not known yet.
    private var again: Set<String> = []
    private var limits: [String: Int] = [:]
    /// The repository each company's events name: the events from before the robot sent it take it.
    private var repositories: [String: String] = [:]

    /// What happened outside a session, and when.
    public struct Entry<Value: Equatable & Sendable>: Equatable, Sendable {
        public let id: String
        public let bot: String
        public let company: String
        public let account: String
        public let at: Date
        public let delay: BotDelay
        public let value: Value
    }

    public init() {}

    /// False: a repeat, nothing changed.
    @discardableResult
    public mutating func add(_ event: BotEvent) -> Bool {
        guard seen.insert(event.key).inserted else { return false }
        if !event.repository.isEmpty { repositories[event.company] = event.repository }
        switch event.kind {
        case .command(let command): Self.insert(entry(event, command), into: &commands)
        case .called(let call): Self.insert(entry(event, call), into: &calls)
        default: addToSession(event)
        }
        return true
    }

    private func entry<Value>(_ event: BotEvent, _ value: Value) -> Entry<Value> {
        Entry(id: event.key, bot: event.bot, company: event.company, account: event.account, at: event.at, delay: event.delay, value: value)
    }

    /// In the order it happened; nearly always at the end.
    private static func insert<Value>(_ entry: Entry<Value>, into list: inout [Entry<Value>]) {
        let index = (list.lastIndex { $0.at <= entry.at } ?? -1) + 1
        list.insert(entry, at: index)
    }

    /// The robot sends a session it took up again from its first line, dated now: what is known is
    /// not a new step (AoVivo of the robot, b95dc04).
    private mutating func isTold(_ event: BotEvent) -> Bool {
        guard event.isPassage else { return false }
        if let line = event.lineID {
            let new = known[event.session, default: []].insert(line).inserted
            if new { again.remove(event.session) }
            return !new
        }
        guard case .step(let words) = event.kind else { return false }
        let new = known[event.session, default: []].insert("step " + words).inserted
        return !new && again.contains(event.session)
    }

    private mutating func addToSession(_ event: BotEvent) {
        guard !isTold(event) else { return }
        let new = sessions[event.session] == nil
        var session = sessions[event.session] ?? BotSession(
            id: event.session, bot: event.bot, company: event.company, repository: event.repository, account: event.account, phase: event.phase,
            target: event.target, task: event.task, started: event.at, lastStepAt: event.at)
        if !event.repository.isEmpty { session.repository = event.repository }
        if !event.task.isEmpty { session.task = event.task }
        // The newest event says how late the news of this session comes.
        if new || event.at >= session.lastStepAt { session.delay = event.delay }
        if event.isPassage {
            // Nearly always at the end; a late one goes to its place.
            let index = (session.lines.lastIndex { $0.at <= event.at } ?? -1) + 1
            session.lines.insert(BotLine(at: event.at, span: event.span), at: index)
            if event.delay.wait >= BotLate.from { session.late.append(BotLate(at: event.at, delay: event.delay)) }
        }
        switch event.kind {
        case .started(let reason, let limit):
            if let limit { limits[event.bot] = limit }
            // The same session again (the robot resumes a /loop-akt that fell): it runs once more.
            // An old start that comes late does not reopen one that ended.
            if let ended = session.ended, event.at >= ended {
                var before = session
                (before.lines, before.earlier) = ([], [])
                session.earlier.append(before)
                session.late = []
                again.insert(event.session)
                (session.state, session.ended, session.ending, session.lastStep) = (.running, nil, nil, "")
                session.started = event.at
            } else {
                session.started = min(session.started, event.at)
            }
            session.reason = reason
            session.lastStepAt = max(session.lastStepAt, event.at)
        case .step(let text):
            if event.at >= session.lastStepAt || session.lastStep.isEmpty { session.lastStep = text }
            session.lastStepAt = max(session.lastStepAt, event.at)
        case .toolResult:
            session.lastStepAt = max(session.lastStepAt, event.at)
        case .ended(let ending) where event.at >= session.started:
            session.state = ending.failed ? .failed : ending.needs.isEmpty ? .done : .needs
            session.ended = event.at
            session.ending = ending
        default: break
        }
        sessions[event.session] = session
    }

    /// The sidebar's lines at `now`: a group per bot and repository while the file keeps anything of
    /// it, also with nothing running (the owner, 2026-12-25), and the sessions that run or just ended.
    /// `cleared`: the sessions the owner took off the list, each with the end it had then.
    public func groups(_ now: Date, cleared: [String: Date] = [:]) -> [BotGroup] {
        var found: [String: [String: [BotSession]]] = [:], accounts: [String: String] = [:]
        for entry in commands {
            found[entry.bot, default: [:]][repositories[entry.company] ?? "", default: []] += []
            accounts[entry.bot] = entry.account
        }
        for session in sessions.values.map(placed) {
            found[session.bot, default: [:]][session.repository, default: []] += session.shows(now) && !session.isCleared(cleared) ? [session] : []
            accounts[session.bot] = accounts[session.bot] ?? session.account
        }
        return found.flatMap { bot, places in
            // What no event gave a repository is of the bot's known one.
            places.filter { !$0.key.isEmpty || places.count == 1 }.map { repository, sessions in
                BotGroup(bot: bot, repository: repository, account: sessions.first?.account ?? accounts[bot] ?? "", running: sessions.filter { $0.isRunning(now) }.count,
                         limit: limits[bot], sessions: Self.together(sessions), last: lastReply(of: bot))
            }
        }.sorted { ($0.repository, $0.bot) < ($1.repository, $1.bot) }
    }

    /// What was handed to the bot, the oldest first: its reports and the answers to what it asked.
    public func replies(of bot: String) -> [BotReply] { commands.filter { $0.bot == bot }.compactMap(BotReply.init) }
    /// Looked for from the end: the sidebar asks at each redraw and each click, and reading 7 days of
    /// commands for it showed in the app's busy moments (the owner's app, 2026-12-28).
    public func lastReply(of bot: String) -> BotReply? {
        for entry in commands.reversed() where entry.bot == bot { if let reply = BotReply(entry) { return reply } }
        return nil
    }
    func reply(_ id: String) -> BotReply? { commands.first { $0.id == id }.flatMap(BotReply.init) }

    /// A session with its repository, by its company when its events came before the robot sent it.
    private func placed(_ session: BotSession) -> BotSession {
        guard session.repository.isEmpty, let known = repositories[session.company] else { return session }
        var session = session
        session.repository = known
        return session
    }

    /// The oldest task first and its sessions in a row, so a new one never shuffles the others.
    static func together(_ sessions: [BotSession]) -> [BotSession] {
        let sorted = sessions.sorted { ($0.started, $0.id) < ($1.started, $1.id) }
        var order: [String] = []
        for session in sorted where !order.contains(session.group) { order.append(session.group) }
        return order.flatMap { group in sorted.filter { $0.group == group } }
    }

    /// The report that covers a session: the one that names it; from a robot that does not say, the
    /// first of its bot after it ended, `exact` false.
    public func delivery(of session: BotSession) -> (entry: Entry<BotCommand>, exact: Bool)? {
        // Before its end no report covers it: an older one that names it told of the time before.
        guard let ended = session.ended else { return nil }
        let reports = commands.filter { $0.value.isDelivery && $0.bot == session.bot && $0.at >= ended }
        if let named = reports.first(where: { $0.value.sessions?.contains(session.id) == true }) { return (named, true) }
        return reports.first { $0.value.sessions == nil }.map { ($0, false) }
    }

    public func limit(of bot: String) -> Int? { limits[bot] }
}
