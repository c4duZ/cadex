import Foundation

/// A text the robot handed to the bot: a round's report, or the answer to what the bot asked
/// (`explicar`, `pedido`). Pure; the rest of the protocol (`FIM`, `DE NOVO`) is no reply.
public struct BotReply: Equatable, Sendable, Identifiable {
    public let id: String
    public let bot: String
    public let account: String
    public let at: Date
    /// "explicar 33": what was asked, without the company, which is the bot's own.
    public let ask: String
    public let text: String
    /// The round's report, which nobody asked for by name.
    public let isReport: Bool
    let sessions: [String]?

    init?(_ entry: BotBoard.Entry<BotCommand>) {
        let command = entry.value
        guard !command.text.isEmpty, command.isDelivery || command.verb != "vez" else { return nil }
        (id, bot, account, at) = (entry.id, entry.bot, entry.account, entry.at)
        var words = command.line.split(whereSeparator: \.isWhitespace).map(String.init).filter { $0 != "--seguir" }
        if words.count > 1, words[1] == entry.company { words.remove(at: 1) }
        ask = words.joined(separator: " ")
        (text, isReport, sessions) = (command.text, command.isDelivery, command.sessions)
    }

    /// "Relatório da rodada", or what was asked.
    var title: String { isReport ? "Relatório da rodada" : ask }
}
