import Foundation
import StateGlyph

/// The words of the bots' pages. Always in Portuguese, whatever the interface's language: all the
/// robot sends is, and a page half in each was hard to read (the owner, 2026-12-25: "tudo em
/// português, como o resto do que eu leio aqui"). The commands' titles follow the interface.
public enum BotWords {
    /// "7:05".
    static func clock(_ date: Date) -> String {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        return String(format: "%d:%02d", parts.hour ?? 0, parts.minute ?? 0)
    }

    /// "qua 23".
    private static func weekday(_ date: Date) -> String {
        let parts = Calendar.current.dateComponents([.weekday, .day], from: date)
        return ["dom", "seg", "ter", "qua", "qui", "sex", "sáb"][((parts.weekday ?? 1) - 1) % 7] + " \(parts.day ?? 0)"
    }

    /// "Hoje", "Ontem", "qua 23".
    static func day(_ date: Date, now: Date) -> String {
        if Calendar.current.isDate(date, inSameDayAs: now) { return "Hoje" }
        let before = Calendar.current.date(byAdding: .day, value: -1, to: now) ?? now
        return Calendar.current.isDate(date, inSameDayAs: before) ? "Ontem" : weekday(date)
    }

    /// "10:42"; on another day, "ontem 10:42", "qua 23, 10:42".
    static func time(_ date: Date, now: Date) -> String {
        switch day(date, now: now) {
        case "Hoje": clock(date)
        case "Ontem": "ontem " + clock(date)
        case let day: day + ", " + clock(date)
        }
    }

    /// "40 s", "7 min", "1 h 12 min".
    static func long(_ seconds: TimeInterval) -> String {
        let whole = Int(min(max(0, seconds), 1e9).rounded())
        if whole < 60 { return "\(whole) s" }
        let minutes = whole / 60
        return minutes < 60 ? "\(minutes) min" : "\(minutes / 60) h" + (minutes % 60 == 0 ? "" : " \(minutes % 60) min")
    }

    /// Between two stretches of the timeline: "40 min parado", "3 h parado", "2 dias parado".
    static func idle(_ seconds: TimeInterval) -> String {
        let days = Int((seconds / 86_400).rounded())
        if seconds >= 86_400 { return days == 1 ? "1 dia parado" : "\(days) dias parado" }
        return seconds < 3600 ? "\(Int(seconds / 60)) min parado" : "\(Int((seconds / 3600).rounded())) h parado"
    }

    /// "qua 23 · 5:33 às 6:04", "sex 25 · 14:02 até agora", "qua 23 · 10:51".
    static func stretch(_ from: Date, _ to: Date, runs: Bool) -> String {
        weekday(from) + " · " + clock(from) + (runs ? " até agora" : clock(to) == clock(from) ? "" : " às " + clock(to))
    }

    static func cost(_ value: Double) -> String { "US$ " + String(format: "%.2f", value).replacingOccurrences(of: ".", with: ",") }

    /// A text of the robot's with its long costs rounded: "US$ 1.4974630999999998" came as it is.
    static func tidy(_ text: String) -> String {
        text.replacing(#/US\$ (\d+\.\d{3,})/#) { cost(Double($0.1) ?? 0) }
    }

    /// The first line that says something, without Markdown's marks.
    static func first(_ text: String) -> String {
        let lines = tidy(text).split(whereSeparator: \.isNewline).map { $0.filter { !"`*".contains($0) }.trimmingCharacters(in: CharacterSet(charactersIn: "# ")) }
        return lines.first { !$0.isEmpty } ?? ""
    }

    static func need(_ session: BotSession) -> String {
        let need = first(session.ending?.needs.first ?? "")
        return need.replacing(#/^Precisa de você: /#, with: "")
    }

    public static func glyph(_ session: BotSession, now: Date) -> GlyphState {
        switch session.state {
        case .running: session.isRunning(now) && !session.isQuiet(now) ? .working : .idle
        case .needs: .needs
        case .done: .done
        case .failed: .failed
        }
    }

    static func state(_ session: BotSession, now: Date) -> String {
        switch session.state {
        case .running:
            !session.isRunning(now) ? "o fim não chegou" : session.isQuiet(now) ? "sem passo novo há " + long(now.timeIntervalSince(session.lastStepAt)) : "ao vivo"
        case .needs: "precisa de você"
        case .done: "terminou"
        case .failed: "falhou"
        }
    }

    /// What a session's line says under its name: what it does, what it needs or how it ended.
    static func says(_ session: BotSession, now: Date) -> String {
        switch session.state {
        case .running: session.isQuiet(now) || !session.isRunning(now) ? state(session, now: now) : session.lastStep
        case .needs: need(session)
        case .done, .failed: first(session.ending?.result ?? "")
        }
    }

    /// The same in the sidebar, where one that just ended says since when.
    public static func sidebar(_ session: BotSession, now: Date) -> String {
        guard let ended = session.ended, session.state != .needs else { return says(session, now: now) }
        let since = now.timeIntervalSince(ended)
        return (session.state == .failed ? "Falhou" : "Terminou") + (since < 60 ? " agora" : " há " + long(since))
    }

    /// Under the bot's name: "Entregou 10:51 · explicar".
    public static func last(_ reply: BotReply?, now: Date) -> String {
        guard let reply else { return "Nada entregue ainda" }
        return "Entregou " + time(reply.at, now: now) + " · " + (reply.isReport ? "rodada" : reply.ask.split(separator: " ").first.map(String.init) ?? "")
    }

    public static func running(_ count: Int, of limit: Int?) -> String { limit.map { "\(count) de \($0)" } ?? "\(count)" }

    /// How late the report was, when it was, and whose the time was if the events tell it.
    static func late(_ round: BotRound) -> String {
        guard let whole = round.untilDelivery, whole >= BotLate.from else { return "" }
        let blame = round.grokDelay.map { grok in
            grok < BotLate.from ? ", tempo do robô" : whole - grok < BotLate.from ? ", tempo do Grok" : " (o Grok \(long(grok)), o robô \(long(whole - grok)))"
        } ?? ""
        return long(whole) + " depois da última sessão" + blame
    }
}
