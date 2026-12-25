import Foundation

/// How much of a conversation a reader keeps: the Mac's tab a glance, the phone's Leitura enough
/// to read it there (plan 44 B, the owner, 2026-12-24: the page cut what the agent said).
public struct AgentTranscriptLimits: Sendable {
    let text: Int
    let prompt: Int
    let preview: Int
    /// Lines of each side of an edit.
    let diff: Int
    let line: Int

    public static let tab = AgentTranscriptLimits(text: 4000, prompt: 4000, preview: 3, diff: 8, line: 160)
    /// A robot's session: its words whole, its tools as short as the tab's (the owner, 2026-12-25).
    public static let robot = AgentTranscriptLimits(text: 20_000, prompt: 65_536, preview: 3, diff: 8, line: 160)
    /// About 20 KB of a reply; a message of the owner whole (64 KB, the page's limit).
    public static let web = AgentTranscriptLimits(text: 20_000, prompt: 65_536, preview: 20, diff: 30, line: 400)
}

/// An entry with what only the phone uses: the reply it came in (message.id), the call it is or
/// answers (tool_use_id), when; also a turn's duration and a background task that ended, which the
/// tab never shows.
public struct AgentTranscriptDetail: Sendable, Equatable {
    public let entry: AgentTranscriptEntry?
    public let message: String?
    public let use: String?
    public let at: Date?
    /// Seconds Claude Code says the turn took (`turn_duration`).
    public let turn: Double?
    /// The call whose task sent a `<task-notification>`.
    public let ended: String?

    init(entry: AgentTranscriptEntry? = nil, message: String? = nil, use: String? = nil, at: Date? = nil, turn: Double? = nil,
         ended: String? = nil) {
        (self.entry, self.message, self.use, self.at, self.turn, self.ended) = (entry, message, use, at, turn, ended)
    }

    /// The page's JSON (docs/spec/web.md, Leitura); nil for what only the app reads.
    public var json: [String: Any]? {
        var out: [String: Any]
        switch entry {
        case .prompt(let text): out = ["k": "me", "text": text]
        case .reply(let text): out = ["k": "say", "text": text]
        case .tool(let name, let subject, let diff, let note):
            let lines = diff.prefix(60).map { [$0.added ? 1 : 0, $0.text] as [Any] }
            out = ["k": "tool", "name": name, "subject": subject, "note": note, "diff": lines,
                   "added": diff.filter(\.added).count, "removed": diff.filter { !$0.added }.count]
        case .result(let lines, let more, let failed): out = ["k": "result", "lines": lines, "more": more, "failed": failed]
        case nil:
            guard let turn else { return nil }
            out = ["k": "turn", "seconds": turn.rounded()]
        }
        if let message { out["msg"] = message }
        if let use { out["use"] = use }
        if let at { out["t"] = at.timeIntervalSince1970 }
        return out
    }
}

extension AgentTranscriptParse {
    /// "2026-12-24T10:00:00.500Z".
    static func date(_ text: String) -> Date? {
        (try? Date(text, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)))
            ?? (try? Date(text, strategy: Date.ISO8601FormatStyle()))
    }

    /// The tool_use_id of a background task's notice, which Claude Code writes as the owner.
    static func endedTask(_ text: String) -> String? {
        guard text.hasPrefix("<task-notification>"), let open = text.range(of: "<tool-use-id>"),
              let close = text.range(of: "</tool-use-id>", range: open.upperBound..<text.endIndex) else { return nil }
        return String(text[open.upperBound..<close.lowerBound])
    }

    /// A long result's preview with its call (in the line's start) and its time (near its end).
    static func longDetail(head: Data, tail: Data.SubSequence, newlines: Int, limits: AgentTranscriptLimits) -> AgentTranscriptDetail {
        func value(_ key: String, in data: Data, backwards: Bool = false) -> String? {
            guard let found = data.range(of: Data("\"\(key)\":\"".utf8), options: backwards ? .backwards : []),
                  let end = data[found.upperBound...].firstIndex(of: UInt8(ascii: "\"")) else { return nil }
            return String(decoding: data[found.upperBound..<end], as: UTF8.self)
        }
        let at = value("timestamp", in: Data(tail.suffix(4096)), backwards: true).flatMap(date)
        return AgentTranscriptDetail(entry: longResult(head: head, newlines: newlines, limits: limits),
                                     use: value("tool_use_id", in: head), at: at)
    }
}
