import Foundation
import Strings

/// Will an account's week last until it resets (docs/spec/agents.md, O cartão das contas): the pace
/// since the week began, carried on. The card's first sentence (the owner, 2026-12-25: each item of
/// the bar answers a question).
struct AgentForecast: Equatable {
    enum Answer: Equatable {
        /// Nothing read, or nothing used this week.
        case unused
        /// Lasts until the reset (nil: the reading did not say when).
        case lasts(until: Date?)
        case runsOut(at: Date, resets: Date)
        /// Already at the limit: the 5 hour session, or the week.
        case over(week: Bool, resets: Date?)
    }

    static let week: TimeInterval = 7 * 86_400
    /// Before this much of the week the pace says nothing: one long session on Monday is no pace.
    static let least: TimeInterval = 12 * 3600

    static func of(_ usage: AgentUsage?, now: Date = Date()) -> Answer {
        guard let usage, usage.session != nil || usage.week != nil else { return .unused }
        if let week = usage.week, week.percent >= 99.5 { return .over(week: true, resets: week.resets) }
        if let session = usage.session, session.percent >= 90 { return .over(week: false, resets: session.resets) }
        guard let week = usage.week, week.percent > 0 else { return usage.session?.percent ?? 0 > 0 ? .lasts(until: usage.week?.resets) : .unused }
        guard let resets = week.resets else { return .lasts(until: nil) }
        let start = resets.addingTimeInterval(-self.week)
        let gone = now.timeIntervalSince(start)
        guard gone > least else { return .lasts(until: resets) }
        let end = start.addingTimeInterval(gone * 100 / week.percent)
        return end < resets.addingTimeInterval(-3600) ? .runsOut(at: end, resets: resets) : .lasts(until: resets)
    }

    /// Whether to change account now: its week ends before it resets, or it is at the limit.
    static func isShort(_ answer: Answer) -> Bool {
        switch answer {
        case .runsOut, .over: true
        default: false
        }
    }

    /// One that can take the work: read, not short, and with room in both windows.
    static func hasRoom(_ usage: AgentUsage?, now: Date = Date()) -> Bool {
        guard let usage else { return false }
        return !isShort(of(usage, now: now)) && (usage.week?.percent ?? 0) < 70 && (usage.session?.percent ?? 0) < 70
    }

    static func sentence(_ name: String, _ answer: Answer, other: String?, now: Date = Date()) -> String {
        let room = other.map { T(" \($0) has room.", " A \($0) tem folga.") } ?? ""
        switch answer {
        case .unused: return T("\(name) has not been used this week.", "A \(name) ainda não foi usada nesta semana.")
        case .lasts(let until):
            return T("\(name) lasts until it resets", "A \(name) aguenta até reiniciar") + (until.map { ", " + day($0, now: now) } ?? "") + "."
        case .runsOut(let at, let resets):
            return T("At this pace, \(name)'s week ends \(day(at, now: now)), \(gap(from: at, to: resets)) before it resets.",
                     "Neste ritmo, a semana da \(name) acaba \(day(at, now: now)), \(gap(from: at, to: resets)) antes de reiniciar.") + room
        case .over(let week, let resets):
            let when = resets.map { T(" It resets \(day($0, now: now)).", " Reinicia \(day($0, now: now)).") } ?? ""
            return (week ? T("\(name)'s week is used up.", "A semana da \(name) acabou.")
                         : T("\(name)'s 5 hour session is almost used up.", "A sessão de 5 h da \(name) está quase no fim.")) + when + room
        }
    }

    /// "today at 23:30", "tuesday night".
    static func day(_ date: Date, now: Date) -> String {
        let calendar = Calendar.current
        let hour = calendar.component(.hour, from: date)
        let time = String(format: "%d:%02d", hour, calendar.component(.minute, from: date))
        if calendar.isDate(date, inSameDayAs: now) { return T("today at \(time)", "hoje às \(time)") }
        let part = hour < 5 ? T("before dawn", "de madrugada") : hour < 12 ? T("morning", "de manhã") : hour < 18 ? T("afternoon", "à tarde") : T("night", "à noite")
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now), calendar.isDate(date, inSameDayAs: tomorrow) {
            return T("tomorrow", "amanhã") + " " + part
        }
        let f = DateFormatter()
        f.locale = Locale(identifier: Strings.language == .pt ? "pt_BR" : "en_US")
        f.dateFormat = "EEEE"
        return f.string(from: date).replacingOccurrences(of: "-feira", with: "") + " " + part
    }

    static func gap(from: Date, to: Date) -> String {
        let hours = max(Int((to.timeIntervalSince(from) / 3600).rounded()), 1)
        guard hours >= 24 else { return hours == 1 ? T("one hour", "uma hora") : T("\(hours) hours", "\(hours) horas") }
        let days = Int((Double(hours) / 24).rounded())
        return days == 1 ? T("one day", "um dia") : T("\(days) days", "\(days) dias")
    }
}
