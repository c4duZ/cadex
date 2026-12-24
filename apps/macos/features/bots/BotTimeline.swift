import Foundation

/// One of the bot's rounds, from what woke the robot to the report it handed over: where a report
/// that came late was held (docs/spec/bots.md, the timeline). Pure.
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
    public internal(set) var rows: [BotRow] = []
    /// Each time the robot said DE NOVO, until the Grok came back.
    public internal(set) var away: [DateInterval] = []
    /// While a command of the bot's was with the robot, which waited for the round.
    public internal(set) var held: [DateInterval] = []

    /// The sessions in the robot's places: two that ran together are never in the same one.
    public var lanes: [[BotSession]] {
        var lanes: [[BotSession]] = []
        for session in sessions {
            let free = lanes.firstIndex { lane in lane.last?.ended.map { $0 <= session.started } ?? false }
            if let free { lanes[free].append(session) } else { lanes.append([session]) }
        }
        return lanes
    }

    /// From the call to the first session.
    public var untilFirst: TimeInterval? {
        called.flatMap { called in sessions.first.map { max(0, $0.started.timeIntervalSince(called)) } }
    }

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

    private var gap: DateInterval? {
        guard let delivered, let last = sessions.compactMap(\.ended).filter({ $0 <= delivered }).max() else { return nil }
        return DateInterval(start: last, end: delivered)
    }
}

/// A line of a round's table.
public struct BotRow: Equatable, Sendable, Identifiable {
    public enum Kind: Equatable, Sendable {
        case called(BotCall)
        case started(BotSession)
        case ended(BotSession)
        case command(BotCommand)
        /// Steps that came late together: how many, of how many sessions.
        case late(steps: Int, sessions: Int)
    }

    public let id: String
    public let at: Date
    public let kind: Kind
    public let delay: BotDelay
    /// A `--seguir`: how long the Grok took to come back after the DE NOVO.
    public internal(set) var back: TimeInterval?
}

extension BotBoard {
    /// The bot's rounds, the newest first. A round begins with the first thing after the last one
    /// ended, or when a routine takes the wait; it ends at the report, or at the FIM of who waits.
    public func rounds(of bot: String, now: Date) -> [BotRound] {
        let sessions = self.sessions.values.filter { $0.bot == bot }.flatMap(\.runs).map(\.told)
        let commands = self.commands.filter { $0.bot == bot }, calls = self.calls.filter { $0.bot == bot }
        let aways = Self.aways(commands, calls: calls), left = Self.left(commands, calls: calls)
        var rows: [BotRow] = calls.map { BotRow(id: $0.id, at: $0.at, kind: .called($0.value), delay: $0.delay) }
        rows += commands.map { BotRow(id: $0.id, at: $0.at, kind: .command($0.value), delay: $0.delay, back: $0.value.comesBack ? aways[$0.id]?.duration : nil) }
        rows += sessions.map { BotRow(id: $0.run + " start", at: $0.started, kind: .started($0), delay: $0.startDelay) }
        rows.sort { ($0.at, $0.id) < ($1.at, $1.id) }

        var rounds: [BotRound] = []
        var open = false
        for row in rows {
            var begins = !open
            if case .called(let call) = row.kind, call.waits { begins = true }
            if begins { rounds.append(BotRound(id: row.id, start: row.at)) }
            let last = rounds.count - 1
            rounds[last].rows.append(row)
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
            case .ended, .late: break
            }
        }
        rounds = Self.takenOver(rounds)
        for index in rounds.indices {
            let own = rounds[index].sessions
            rounds[index].rows += own.compactMap { session in
                session.ended.map { BotRow(id: session.run + " end", at: $0, kind: .ended(session), delay: session.endDelay) }
            } + Self.late(own)
            rounds[index].rows.sort { ($0.at, $0.id) < ($1.at, $1.id) }
        }
        return rounds.reversed()
    }

    /// The FIMs of routines that only told the robot and left, because another one waits (`cmd_vez` of
    /// the robot): each such call has its own, printed right after it. By the call and not by the
    /// command's time: in a burst the one that came first may be the one that leaves.
    private static func left(_ commands: [Entry<BotCommand>], calls: [Entry<BotCall>]) -> Set<String> {
        var found: Set<String> = []
        for call in calls where !call.value.waits {
            let own = commands.first {
                $0.value.verb == "vez" && $0.value.word == "FIM" && !$0.value.comesBack && $0.company == call.company && !found.contains($0.id)
                    && $0.value.received <= call.at && $0.at >= call.at && $0.at.timeIntervalSince(call.at) < 60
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
            let named = Set(round.rows.flatMap { row -> [String] in if case .command(let command) = row.kind, command.isDelivery { command.sessions ?? [] } else { [] } })
            let left = whole.dropLast().reversed().prefix { $0.delivered == nil && !$0.closed }
            guard let far = left.lastIndex(where: { $0.sessions.contains { session in named.contains(session.id) && session.ended.map { $0 <= delivered } ?? false } }) else { continue }
            let from = far.base - 1
            var first = whole[from]
            for next in whole[(from + 1)...] {
                first.called = first.called ?? next.called
                first.delivered = next.delivered
                first.sessions += next.sessions
                first.rows += next.rows
                first.away += next.away
                first.held += next.held
            }
            whole.replaceSubrange(from..., with: [first])
        }
        return whole
    }

    /// The late steps in one line per time they were sent: they all come when the way is back.
    private static func late(_ sessions: [BotSession]) -> [BotRow] {
        let steps = sessions.flatMap { session in session.late.map { (session: session.id, step: $0) } }.sorted { $0.step.sent < $1.step.sent }
        var groups: [[(session: String, step: BotLate)]] = []
        for item in steps {
            if let last = groups.last?.last, item.step.sent.timeIntervalSince(last.step.sent) < 60 { groups[groups.count - 1].append(item) } else { groups.append([item]) }
        }
        return groups.compactMap { group in
            guard let first = group.min(by: { $0.step.at < $1.step.at }) else { return nil }
            return BotRow(id: first.session + " late \(first.step.at.timeIntervalSince1970)", at: first.step.at,
                          kind: .late(steps: group.count, sessions: Set(group.map(\.session)).count), delay: first.step.delay)
        }
    }

    /// The bots seen in the file, by name.
    public var bots: [String] { Set(sessions.values.map(\.bot) + commands.map(\.bot) + calls.map(\.bot)).sorted() }

    /// What the Grok asked that led to this session, in its own round. One asked in the chat: the
    /// request the robot answered with this very session, or nothing, never another task's. Else the
    /// round's `vez`, or the routine's call while the command itself has not answered yet.
    public func ask(of session: BotSession, now: Date = Date()) -> BotAsk? {
        let start = session.started.addingTimeInterval(1)
        if session.reason == BotSession.asked {
            if let own = commands.last(where: { $0.bot == session.bot && $0.value.received <= start && $0.value.launches(session) }) {
                return BotAsk(at: own.value.received, line: own.value.line, origin: "")
            }
            guard BotSession.cleanup.contains(session.phase) else { return nil }
        }
        guard let round = rounds(of: session.bot, now: now).first(where: { $0.sessions.contains { $0.run == session.run } }) else { return nil }
        var call: (at: Date, value: BotCall)?, command: BotCommand?
        for row in round.rows {
            if case .called(let value) = row.kind, row.at <= start { call = (row.at, value) }
            if case .command(let value) = row.kind, value.verb == "vez", !value.comesBack, value.received <= start, command.map({ $0.received < value.received }) ?? true { command = value }
        }
        if session.reason == BotSession.asked, call?.value.origin != "faxina" { return nil }
        if let command, call.map({ $0.at <= command.answered }) ?? true {
            return BotAsk(at: command.received, line: command.line, origin: call.flatMap { $0.at >= command.received ? $0.value.origin : nil } ?? "")
        }
        return call.map { BotAsk(at: $0.at, line: "", origin: $0.value.origin) }
    }

    /// Why the robot started it. The cleanup goes by the same queue as the chat's requests, and the
    /// robot says "pedido no chat" of both.
    public func why(_ session: BotSession, ask: BotAsk?) -> String {
        guard session.reason == BotSession.asked, BotSession.cleanup.contains(session.phase) else { return session.reason }
        return ask.map { $0.line.contains("--faxina") || $0.origin == "faxina" ? "faxina" : session.reason } ?? ""
    }
}

extension BotSession {
    /// The reason the robot gives a session the owner asked for (`rodada` of the robot).
    static let asked = "pedido no chat"
    /// What the daily cleanup asks for (`pedir_faxina` of the robot).
    static let cleanup: Set<String> = ["clean-board", "memory-review"]

    /// Only what the timeline tells of it.
    var told: BotSession {
        var session = self
        (session.lines, session.earlier, session.lastStep, session.delay) = ([], [], "", BotDelay())
        return session
    }

    /// The same between two steps, so the timeline is not drawn again at each one: the last step's
    /// hour counts only in a session that went quiet or whose end never came.
    func still(_ now: Date) -> BotSession {
        guard ended != nil || (isRunning(now) && !isQuiet(now)) else { return self }
        var session = self
        session.lastStepAt = started
        return session
    }
}

/// What the Grok asked: when, the command as it came, and what woke its routine.
public struct BotAsk: Equatable, Sendable {
    public let at: Date
    public let line: String
    public let origin: String
}
