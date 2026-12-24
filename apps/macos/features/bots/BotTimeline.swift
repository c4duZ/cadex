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
    public internal(set) var sessions: [BotSession] = []
    public internal(set) var rows: [BotRow] = []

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

    /// From the last session's end to the report: the Grok took this long to come back for it.
    public var untilDelivery: TimeInterval? {
        guard let delivered, let last = sessions.compactMap(\.ended).filter({ $0 <= delivered }).max() else { return nil }
        return delivered.timeIntervalSince(last)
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
}

extension BotBoard {
    /// The bot's rounds, the newest first. A round begins with the first thing after the last one
    /// ended, or when a routine takes the wait; it ends at the report, or at a FIM with nothing running
    /// (a second routine's FIM, with the first still waiting, ends nothing).
    public func rounds(of bot: String, now: Date) -> [BotRound] {
        let sessions = self.sessions.values.filter { $0.bot == bot }
        var rows: [BotRow] = calls.filter { $0.bot == bot }.map { BotRow(id: $0.id, at: $0.at, kind: .called($0.value), delay: $0.delay) }
        rows += commands.filter { $0.bot == bot }.map { BotRow(id: $0.id, at: $0.at, kind: .command($0.value), delay: $0.delay) }
        rows += sessions.map { BotRow(id: $0.id + " start", at: $0.started, kind: .started($0), delay: $0.startDelay) }
        rows.sort { ($0.at, $0.id) < ($1.at, $1.id) }

        var rounds: [BotRound] = []
        var open = false
        for row in rows {
            var begins = !open
            if case .called(let call) = row.kind, call.waits { begins = true }
            if begins { rounds.append(BotRound(id: row.id, start: row.at)) }
            open = true
            let last = rounds.count - 1
            rounds[last].rows.append(row)
            switch row.kind {
            case .called(let call) where call.waits: rounds[last].called = row.at
            case .started(let session): rounds[last].sessions.append(session)
            case .command(let command) where command.isDelivery:
                rounds[last].delivered = row.at
                open = false
            case .command(let command) where command.verb == "vez" && command.word == "FIM":
                if !sessions.contains(where: { $0.started <= row.at && ($0.ended.map { $0 > row.at } ?? $0.isRunning(row.at)) }) {
                    rounds[last].closed = true
                    open = false
                }
            default: break
            }
        }
        for index in rounds.indices {
            let own = rounds[index].sessions
            rounds[index].rows += own.compactMap { session in
                session.ended.map { BotRow(id: session.id + " end", at: $0, kind: .ended(session), delay: session.endDelay) }
            } + Self.late(own)
            rounds[index].rows.sort { ($0.at, $0.id) < ($1.at, $1.id) }
        }
        return rounds.reversed()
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

    /// What the Grok asked that led to this session: the last thing it ran, or the routine's call
    /// while the command itself has not answered yet.
    public func ask(of session: BotSession) -> BotAsk? {
        let start = session.started.addingTimeInterval(1)
        let asks: Set<String> = ["vez", "pedido", "rodar", "responder"]
        let command = commands.filter { $0.bot == session.bot && asks.contains($0.value.verb) && !$0.value.line.contains("--seguir") && $0.value.received <= start }
            .max { $0.value.received < $1.value.received }
        let call = calls.last { $0.bot == session.bot && $0.at <= start }
        if let command, call.map({ $0.at <= command.value.answered }) ?? true {
            return BotAsk(at: command.value.received, line: command.value.line, origin: call.flatMap { $0.at >= command.value.received ? $0.value.origin : nil } ?? "")
        }
        return call.map { BotAsk(at: $0.at, line: "", origin: $0.value.origin) }
    }
}

/// What the Grok asked: when, the command as it came, and what woke its routine.
public struct BotAsk: Equatable, Sendable {
    public let at: Date
    public let line: String
    public let origin: String
}
