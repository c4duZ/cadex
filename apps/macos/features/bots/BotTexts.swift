import Foundation

/// What stands around a session's conversation, in the conversation's own drawing: what was asked
/// before it, and after it how it ended when its last words do not already say so.
enum BotTexts {
    static func before(_ session: BotSession, request: BotCommand?) -> [BotPassage] {
        let command = "/" + [session.phase, session.target].filter { !$0.isEmpty }.joined(separator: " ")
        return [request.map { .prompt($0.line) }, .prompt(command)].compactMap { $0 }
    }

    /// `said`: the last words of the conversation. A session taken up again keeps how it ended the
    /// times before.
    static func after(_ session: BotSession, said: String?) -> [BotPassage] {
        let runs = session.runs
        return runs.enumerated().compactMap { index, run in
            guard let ending = run.ending, let ended = run.ended else { return nil }
            let result = BotWords.tidy(ending.result), last = index == runs.count - 1
            var parts: [String] = []
            if !last { parts.append("**\(index + 1)ª vez: \(ending.failed ? "falhou" : "terminou") às \(BotWords.clock(ended))**") }
            let known = last && said.map { same($0, ending.result) } ?? false
            if !known { parts.append(result.isEmpty ? "O robô não mandou texto." : result) }
            let missing = ending.needs.filter { !ending.result.contains($0) }.map { $0.hasPrefix("Precisa de você") ? $0 : "Precisa de você: " + $0 }
            parts += missing
            return parts.isEmpty ? nil : .reply(parts.joined(separator: "\n\n"))
        }
    }

    private static func same(_ one: String, _ other: String) -> Bool {
        one.trimmingCharacters(in: .whitespacesAndNewlines) == other.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
