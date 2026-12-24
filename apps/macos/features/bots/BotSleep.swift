import Foundation

/// When this Mac slept, from the system's own log: a wait that fell there is this Mac's, not the
/// Grok's. Asked only by a page with something late to explain (the log takes 3 s to read).
public enum BotSleep {
    /// The sleeps the log keeps, read off the main thread.
    static func read() -> [DateInterval] {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/sh")
        task.arguments = ["-c", "/usr/bin/pmset -g log | /usr/bin/grep -E ' (Sleep|Wake|DarkWake)  '"]
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = FileHandle.nullDevice
        guard (try? task.run()) != nil else { return [] }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit()
        return intervals(String(decoding: data, as: UTF8.self))
    }

    /// "2026-12-24 09:31:49 -0300 Sleep  Entering Sleep state…" up to the next Wake or DarkWake.
    static func intervals(_ log: String) -> [DateInterval] {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = "yyyy-MM-dd HH:mm:ss Z"
        var found: [DateInterval] = [], since: Date?
        for line in log.split(separator: "\n") {
            let parts = line.split(separator: " ", maxSplits: 4, omittingEmptySubsequences: true)
            guard parts.count >= 4, let at = format.date(from: parts[0...2].joined(separator: " ")) else { continue }
            if parts[3] == "Sleep" { since = since ?? at } else if let start = since {
                if at > start { found.append(DateInterval(start: start, end: at)) }
                since = nil
            }
        }
        return found
    }

    /// The Mac slept through most of this wait (it wakes for seconds in the middle of a sleep).
    static func explains(_ sleeps: [DateInterval], from: Date, wait: TimeInterval) -> Bool {
        guard wait > 0 else { return false }
        let gap = DateInterval(start: from, duration: wait)
        return sleeps.compactMap { $0.intersection(with: gap)?.duration }.reduce(0, +) >= wait / 2
    }
}
