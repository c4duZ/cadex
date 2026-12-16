import AppKit
import Strings
import UILooks

/// "16:30" today, "Oct 28" another day.
public enum AgentResetTime {
    /// "3 days ago".
    public static func relative(_ date: Date) -> String {
        let f = RelativeDateTimeFormatter()
        f.locale = Locale(identifier: Strings.language == .pt ? "pt_BR" : "en_US")
        return f.localizedString(for: date, relativeTo: Date())
    }

    /// When a window resets, as short as the bars say it (the owner, 2026-12-15: no "resets", the
    /// time alone today, else the weekday and the time): "23:30", "qua 21:10".
    public static func short(_ date: Date, now: Date = Date()) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: Strings.language == .pt ? "pt_BR" : "en_US")
        f.setLocalizedDateFormatFromTemplate(Calendar.current.isDate(date, inSameDayAs: now) ? "Hm" : "EEE Hm")
        // pt_BR writes "qua., 21:10": the dot and the comma only crowd a bar.
        return f.string(from: date).replacingOccurrences(of: ".,", with: "").replacingOccurrences(of: ",", with: "")
    }

    public static func text(_ date: Date, now: Date = Date()) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: Strings.language == .pt ? "pt_BR" : "en_US")
        if Calendar.current.isDate(date, inSameDayAs: now) {
            f.dateStyle = .none
            f.timeStyle = .short
        } else {
            f.setLocalizedDateFormatFromTemplate("MMM d")
        }
        return f.string(from: date)
    }
}
