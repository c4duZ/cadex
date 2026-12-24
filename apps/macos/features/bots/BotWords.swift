import Foundation
import StateGlyph
import Strings

/// The words of the bots' pages, in the interface's language: times, waits, states.
public enum BotWords {
    /// "10:42"; on another day, "23/12 10:42".
    static func time(_ date: Date, now: Date = Date()) -> String {
        let clock = date.formatted(date: .omitted, time: .shortened)
        return Calendar.current.isDate(date, inSameDayAs: now) ? clock : date.formatted(.dateTime.day(.twoDigits).month(.twoDigits)) + " " + clock
    }

    /// "40 s", "7 min", "1 h 12 min".
    static func long(_ seconds: TimeInterval) -> String {
        let whole = Int(max(0, seconds).rounded())
        if whole < 60 { return "\(whole) s" }
        let minutes = whole / 60
        return minutes < 60 ? "\(minutes) min" : "\(minutes / 60) h" + (minutes % 60 == 0 ? "" : " \(minutes % 60) min")
    }

    static func wait(_ seconds: TimeInterval) -> String { seconds < 1 ? T("under 1 s", "menos de 1 s") : long(seconds) }

    static func cost(_ value: Double) -> String { "US$ " + value.formatted(.number.precision(.fractionLength(2))) }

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
            !session.isRunning(now) ? T("its end never came", "o fim não chegou")
                : session.isQuiet(now) ? T("no new step for ", "sem passo novo há ") + long(now.timeIntervalSince(session.lastStepAt)) : T("live", "ao vivo")
        case .needs: T("needs you", "precisa de você")
        case .done: T("finished", "terminou")
        case .failed: T("failed", "falhou")
        }
    }

    static func origin(_ origin: String) -> String {
        switch origin {
        case "": ""
        case "aviso": T("a notice came", "chegou um aviso")
        case "faxina": T("the cleanup", "a faxina")
        default: origin
        }
    }

    /// A row of the table; `long`: it has a text to show under it.
    static func row(_ row: BotRow, bot: String) -> (title: String, text: String) {
        switch row.kind {
        case .called(let call):
            return (T("From the Grok to the robot: ", "Do Grok para o robô: ") + origin(call.origin)
                    + (call.waits ? "" : T(" (another routine already waits)", " (outra rotina já espera)")), "")
        case .started(let session): return (session.name + T(" started", " começou"), "")
        case .ended(let session):
            let how = session.state == .failed ? T(" failed", " falhou") : session.state == .needs ? T(" finished and needs you", " terminou e precisa de você") : T(" finished", " terminou")
            return (session.name + how + (session.ending?.cost.map { " · " + cost($0) } ?? ""), "")
        case .command(let command):
            if command.isDelivery { return (T("Handed to \(bot) to send", "Entregue ao \(bot) para mandar"), command.text) }
            let word = command.word.isEmpty ? "" : " · " + command.word
            let back = row.back.flatMap { $0 >= BotLate.from ? T(" · the Grok came back after ", " · o Grok voltou depois de ") + long($0) : nil } ?? ""
            return (command.line + word + back, command.text)
        case .late(let steps, let sessions):
            return (steps == 1 ? T("1 step", "1 passo") : T("\(steps) steps of \(sessions == 1 ? "1 session" : "\(sessions) sessions")",
                                                           "\(steps) passos de \(sessions == 1 ? "1 sessão" : "\(sessions) sessões")"), "")
        }
    }

    /// Whose the time until the report was: the Grok's, until it came back, or the robot's (the CI…).
    private static func blame(_ round: BotRound) -> String {
        guard let whole = round.untilDelivery, let grok = round.grokDelay, whole >= BotLate.from else { return "" }
        return T(" (the Grok \(long(grok)), the robot \(long(whole - grok)))", " (o Grok \(long(grok)), o robô \(long(whole - grok)))")
    }

    /// "Report handed over at 11:08 · 1 min from the notice to the first session · …".
    static func summary(_ round: BotRound, now: Date) -> String {
        let how = round.delivered.map { T("Report handed over at ", "Relatório entregue às ") + time($0, now: now) }
            ?? (round.closed ? T("Nothing to send", "Nada para mandar") : round.sessions.contains { $0.isRunning(now) } ? T("In progress", "Em andamento") : T("No report yet", "Sem relatório ainda"))
        return [how, round.untilFirst.map { long($0) + T(" from the notice to the first session", " do aviso até a primeira sessão") },
                round.untilDelivery.map { long($0) + T(" from the last end to the report", " do último fim até o relatório") + blame(round) }].compactMap { $0 }.joined(separator: " · ")
    }
}
