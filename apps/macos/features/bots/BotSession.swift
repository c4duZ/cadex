import Foundation

/// A part of the conversation, kept by its place in the file.
public struct BotLine: Equatable, Sendable {
    public let at: Date
    public let span: BotSpan
}

/// A step that waited a minute or more to be sent.
public struct BotLate: Equatable, Sendable {
    public static let from: TimeInterval = 60
    public let at: Date
    public let delay: BotDelay
}

/// A session the robot runs on the Grok Bot's machine, as its events tell it.
public struct BotSession: Equatable, Sendable, Identifiable {
    public enum State: Equatable, Sendable { case running, needs, done, failed }

    public let id: String
    public internal(set) var bot: String
    public internal(set) var company: String
    public internal(set) var repository: String
    public internal(set) var account: String
    public internal(set) var phase: String
    public internal(set) var target: String
    public internal(set) var task: String
    public internal(set) var reason = ""
    public internal(set) var state: State = .running
    public internal(set) var started: Date
    public internal(set) var ended: Date?
    public internal(set) var lastStepAt: Date
    public internal(set) var lastStep = ""
    public internal(set) var ending: BotEvent.Ending?
    /// The newest event's.
    public internal(set) var delay = BotDelay()
    /// The robot takes up a session that fell under the same id: the times it ran before this one,
    /// without their conversation (it is one, whole, in the last).
    public internal(set) var earlier: [BotSession] = []
    /// The conversation, in the order it happened: where each part is in the receiver's file.
    public internal(set) var lines: [BotLine] = []
    /// The steps that waited to be sent.
    public internal(set) var late: [BotLate] = []

    /// Every time it ran, the oldest first.
    var runs: [BotSession] { earlier + [self] }
    /// One of its times, apart from the others.
    var run: String { id + " " + String(started.timeIntervalSince1970) }

    /// After its end a line stays in the sidebar this long.
    public static let lingers: TimeInterval = 5 * 60
    /// The robot kills a session at 3 hours: past it an end that never came is not waited for.
    public static let ceiling: TimeInterval = 3 * 3600
    /// Without a new step for this long the line says since when: a long command and a lost network
    /// look the same from here, so it does not guess.
    public static let quietAfter: TimeInterval = 10 * 60

    /// "APP-18 · loop-akt"; on a pull request, "APP-18 · PR #35 · qa-pr"; "Faxina · clean-board".
    public var name: String { parts.joined(separator: " · ") }
    var parts: [String] {
        let pull = !target.isEmpty && target.allSatisfy(\.isNumber)
        // The robot's daily cleanup is of no task, and says what it is.
        if target.isEmpty, task.isEmpty, Self.cleanup.contains(phase) { return ["Faxina", phase] }
        return [pull ? task : "", pull ? "PR #" + target : target, phase].filter { !$0.isEmpty }
    }

    private static let cleanup: Set<String> = ["clean-board", "memory-review"]

    /// The lines of one task stay together; a session of no task is its own.
    var group: String { !task.isEmpty ? task : !target.isEmpty ? target : id }

    public func isRunning(_ now: Date) -> Bool { state == .running && now.timeIntervalSince(started) < Self.ceiling }
    public func isQuiet(_ now: Date) -> Bool { isRunning(now) && now.timeIntervalSince(lastStepAt) >= Self.quietAfter }
    /// Taken off the list after this very end: one that runs again, or ended again, is news.
    func isCleared(_ cleared: [String: Date]) -> Bool { ended.map { cleared[id] == $0 } ?? false }
    public func shows(_ now: Date) -> Bool { isRunning(now) || ended.map { now.timeIntervalSince($0) < Self.lingers } ?? false }
}

/// A bot's lines in the sidebar, under the project of its repository.
public struct BotGroup: Equatable, Sendable {
    public let bot: String
    public let repository: String
    public let account: String
    public let running: Int
    /// The robot's limit of sessions at once; nil until it says.
    public let limit: Int?
    public let sessions: [BotSession]
    /// The last thing handed to it.
    public let last: BotReply?
}
