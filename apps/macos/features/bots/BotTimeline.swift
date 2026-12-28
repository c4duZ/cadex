import Foundation

/// One of the bot's rounds, from what woke the robot to the report it handed over: where a report
/// that came late was held (docs/spec/bots.md). Pure.
public struct BotRound: Equatable, Sendable, Identifiable {
    public let id: String
    public internal(set) var start: Date
    /// When the bot's routine called; nil: it began by a request or by what was left to run.
    public internal(set) var called: Date?
    /// The report handed to the bot.
    public internal(set) var delivered: Date?
    /// It ended with nothing to send.
    public internal(set) var closed = false
    /// Every time a session ran: one taken up again is here twice.
    public internal(set) var sessions: [BotSession] = []
    /// What was handed to the bot in it: the report and the answers to what it asked.
    public internal(set) var replies: [BotReply] = []
    /// Each time the robot said DE NOVO, until the Grok came back.
    public internal(set) var away: [DateInterval] = []
    /// While a command of the bot's was with the robot, which waited for the round.
    public internal(set) var held: [DateInterval] = []

    /// From the last session's end to the report, whoever was slow.
    public var untilDelivery: TimeInterval? { gap?.duration }

    /// The part of it in which the robot waited for the Grok to come back; the rest is the robot's own
    /// (the CI, the main's watch). nil when the events do not tell a minute or more of it: a lost
    /// event or a command the Grok cut must not blame either one.
    public var grokDelay: TimeInterval? {
        guard let gap else { return nil }
        let grok = away.compactMap { $0.intersection(with: gap)?.duration }.reduce(0, +)
        var told: TimeInterval = 0, end = gap.start
        for part in (away + held).compactMap({ $0.intersection(with: gap) }).sorted(by: { $0.start < $1.start }) where part.end > end {
            told += part.end.timeIntervalSince(max(part.start, end))
            end = part.end
        }
        return gap.duration - told < BotLate.from ? min(grok, gap.duration) : nil
    }

    /// Its sessions ended and no report came: said after a while, or when a later one was handed over.
    /// What is known is only that word of it did not reach this Mac.
    static let waitsForReport: TimeInterval = 30 * 60
    func lacksReport(_ now: Date, later: Bool) -> Date? {
        guard delivered == nil, !closed, !sessions.contains(where: { $0.isRunning(now) }), let last = sessions.compactMap(\.ended).max() else { return nil }
        return later || now.timeIntervalSince(last) >= Self.waitsForReport ? last : nil
    }

    var gap: DateInterval? {
        guard let delivered, let last = sessions.compactMap(\.ended).filter({ $0 <= delivered }).max() else { return nil }
        return DateInterval(start: last, end: delivered)
    }
}

/// What begins, holds or ends a round, in the order it happened.
private struct BotMark {
    enum Kind {
        case called(BotCall)
        case started(BotSession)
        case command(BotCommand)
    }
    let id: String
    let at: Date
    let kind: Kind
}

extension BotBoard {
    /// The bot's rounds, the newest first. A round begins with the first thing after the last one
    /// ended, or when a routine takes the wait; it ends at the report, or at the FIM of who waits.
    public func rounds(of bot: String, now: Date) -> [BotRound] {
        let sessions = self.sessions.values.filter { $0.bot == bot }.flatMap(\.runs).map(\.told)
        let commands = self.commands.filter { $0.bot == bot }, calls = self.calls.filter { $0.bot == bot }
        let aways = Self.aways(commands, calls: calls), left = Self.left(commands, calls: calls)
        var marks = calls.map { BotMark(id: $0.id, at: $0.at, kind: .called($0.value)) }
        marks += commands.map { BotMark(id: $0.id, at: $0.at, kind: .command($0.value)) }
        marks += sessions.map { BotMark(id: $0.run + " start", at: $0.started, kind: .started($0)) }
        marks.sort { ($0.at, $0.id) < ($1.at, $1.id) }
        let replies = Dictionary(self.replies(of: bot).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })

        var rounds: [BotRound] = []
        var open = false
        for row in marks {
            var begins = !open
            if case .called(let call) = row.kind, call.waits { begins = true }
            if begins { rounds.append(BotRound(id: row.id, start: row.at)) }
            let last = rounds.count - 1
            if let reply = replies[row.id] { rounds[last].replies.append(reply) }
            if let away = aways[row.id] { rounds[last].away.append(away) }
            if case .command(let command) = row.kind, command.waits, !left.contains(row.id) {
                rounds[last].held.append(DateInterval(start: min(command.received, command.answered), end: command.answered))
            }
            switch row.kind {
            case .called(let call):
                if call.waits { rounds[last].called = row.at }
                open = true
            case .started(let session):
                rounds[last].sessions.append(session)
                open = true
            case .command(let command) where command.isDelivery:
                rounds[last].delivered = row.at
                open = false
            case .command(let command) where command.verb == "vez" && command.word == "FIM":
                if !left.contains(row.id) && !sessions.contains(where: { $0.started <= row.at && ($0.ended.map { $0 > row.at } ?? $0.isRunning(row.at)) }) {
                    rounds[last].closed = true
                    open = false
                }
            // A question or a refused request leads to nothing: what comes later is not its round.
            case .command(let command): open = open || command.verb == "vez" || (command.isRequest && !command.isRefused)
            }
        }
        return Self.takenOver(rounds).reversed()
    }

    /// The FIMs of routines that only told the robot and left, because another one waits (`cmd_vez` of
    /// the robot): each such call has its own, printed right after it. By the call and not by the
    /// command's time: in a burst the one that came first may be the one that leaves.
    private static func left(_ commands: [Entry<BotCommand>], calls: [Entry<BotCall>]) -> Set<String> {
        var found: Set<String> = []
        for call in calls where !call.value.waits {
            // The commands are in order: only the minute after the call is looked at, not days of them.
            var (low, high) = (0, commands.count)
            while low < high {
                let middle = (low + high) / 2
                if commands[middle].at < call.at { low = middle + 1 } else { high = middle }
            }
            let own = commands[low...].prefix { $0.at.timeIntervalSince(call.at) < 60 }.first {
                $0.value.verb == "vez" && $0.value.word == "FIM" && !$0.value.comesBack && $0.company == call.company && !found.contains($0.id)
                    && $0.value.received <= call.at
            }
            if let own { found.insert(own.id) }
        }
        return found
    }

    /// Who waits, told DE NOVO, comes back with `--seguir`: the time between is the Grok's, by the id of
    /// the command it came back with. One that never came back is the Grok's until a routine or a
    /// request takes the wait again, by the id of the DE NOVO.
    private static func aways(_ commands: [Entry<BotCommand>], calls: [Entry<BotCall>]) -> [String: DateInterval] {
        var found: [String: DateInterval] = [:], told = commands.filter { $0.value.word == "DE NOVO" }
        for back in commands where back.value.comesBack {
            guard let index = told.lastIndex(where: { $0.company == back.company && $0.id != back.id && $0.value.answered <= back.value.received }) else { continue }
            found[back.id] = DateInterval(start: told.remove(at: index).value.answered, end: back.value.received)
        }
        for lost in told where found[lost.id] == nil {
            let answered = lost.value.answered
            let call = calls.first { $0.company == lost.company && $0.value.waits && $0.at >= answered }?.at
            // A request takes the wait too, and tells of no call.
            let taken = commands.filter { $0.company == lost.company && $0.value.waits && !$0.value.comesBack && $0.value.word != "FIM" && $0.value.received >= answered }
                .map(\.value.received).min()
            guard let end = [call, taken].compactMap({ $0 }).min() else { continue }
            found[lost.id] = DateInterval(start: answered, end: end)
        }
        return found
    }

    /// A routine the Grok cut leaves its round without a report, and the next one hands it over: a
    /// round whose sessions the next report names is the same round.
    private static func takenOver(_ rounds: [BotRound]) -> [BotRound] {
        var whole: [BotRound] = []
        for round in rounds {
            whole.append(round)
            guard let delivered = round.delivered else { continue }
            let named = Set(round.replies.filter(\.isReport).flatMap { $0.sessions ?? [] })
            let left = whole.dropLast().reversed().prefix { $0.delivered == nil && !$0.closed }
            guard let far = left.lastIndex(where: { $0.sessions.contains { session in named.contains(session.id) && session.ended.map { $0 <= delivered } ?? false } }) else { continue }
            let from = far.base - 1
            var first = whole[from]
            for next in whole[(from + 1)...] {
                first.called = first.called ?? next.called
                first.delivered = next.delivered
                first.sessions += next.sessions
                first.replies += next.replies
                first.away += next.away
                first.held += next.held
            }
            whole.replaceSubrange(from..., with: [first])
        }
        return whole
    }

    /// The bots seen in the file, by name.
    public var bots: [String] { Set(sessions.values.map(\.bot) + commands.map(\.bot) + calls.map(\.bot)).sorted() }

    /// What the owner asked in the chat that led to this session: the request the robot answered with
    /// this very one, never another task's.
    func request(of session: BotSession) -> Entry<BotCommand>? {
        guard session.reason == BotSession.asked else { return nil }
        let start = session.started.addingTimeInterval(1)
        return commands.last { $0.bot == session.bot && $0.value.received <= start && $0.value.launches(session) }
    }
}

extension BotSession {
    /// The reason the robot gives a session the owner asked for (`rodada` of the robot).
    static let asked = "pedido no chat"

    /// Only what the rounds tell of it.
    var told: BotSession {
        var session = self
        (session.lines, session.earlier, session.delay) = ([], [], BotDelay())
        return session
    }
}
