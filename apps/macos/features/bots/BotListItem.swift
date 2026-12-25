import Foundation
import StateGlyph

/// A line of the bot's list (docs/spec/bots.md): what runs now, then each round, the newest first.
enum BotListItem: Equatable, Sendable {
    case heading(String)
    case row(Row)

    struct Row: Equatable, Sendable {
        let id: String
        let target: BotTarget?
        /// nil: the robot's own icon, for what it handed over.
        let state: GlyphState?
        let name: String
        let rest: String
        /// "7:12 · 14 min", "ao vivo".
        let time: String
        /// The second line.
        let says: String
        let at: Date
    }
}

extension BotBoard {
    func list(of bot: String, now: Date) -> [BotListItem] {
        let rounds = self.rounds(of: bot, now: now)
        let running = rounds.flatMap(\.sessions).filter { $0.isRunning(now) }.sorted { $0.started > $1.started }
        var items: [BotListItem] = running.isEmpty ? [] : [.heading("Rodando agora")] + running.map { .row(Self.row($0, now: now)) }
        for (index, round) in rounds.enumerated() {
            var rows = round.sessions.filter { !$0.isRunning(now) }.map { Self.row($0, now: now) }
            rows += round.replies.map { Self.row($0, of: round) }
            if let last = round.lacksReport(now, later: rounds.prefix(index).contains { $0.delivered != nil }) {
                rows.append(.init(id: round.id + " missing", target: nil, state: .failed, name: "Sem relatório", rest: "", time: "",
                                  says: "nenhuma entrega desta rodada chegou aqui; a última sessão acabou às " + BotWords.clock(last), at: .distantFuture))
            }
            guard !rows.isEmpty else { continue }
            let only = round.sessions.isEmpty && !round.replies.contains(where: \.isReport)
            items.append(.heading(BotWords.day(round.start, now: now) + (only ? ", " : ", rodada das ") + BotWords.clock(only ? rows[0].at : round.start)))
            items += rows.sorted { ($0.at, $0.id) > ($1.at, $1.id) }.map { .row($0) }
        }
        return items
    }

    private static func row(_ session: BotSession, now: Date) -> BotListItem.Row {
        let running = session.isRunning(now), length = (session.ended ?? session.lastStepAt).timeIntervalSince(session.started)
        return .init(id: session.run, target: .session(session.id), state: BotWords.glyph(session, now: now), name: session.parts.first ?? "",
                     rest: session.parts.dropFirst().joined(separator: " · "),
                     time: running ? "ao vivo" : BotWords.clock(session.started) + " · " + BotWords.long(length), says: BotWords.says(session, now: now), at: session.started)
    }

    private static func row(_ reply: BotReply, of round: BotRound) -> BotListItem.Row {
        let late = BotWords.late(round)
        return .init(id: reply.id, target: .reply(reply.id), state: nil, name: reply.title, rest: "", time: BotWords.clock(reply.at),
                     says: reply.isReport ? "o que foi entregue ao " + reply.bot + (late.isEmpty ? "" : " · " + late) : "o que o robô respondeu", at: reply.at)
    }
}
