import Foundation

/// The subagents of one conversation's log, as the phone's Leitura lists them (plan 44 B): each
/// one's type and task, whether it runs, since when and how many tools it called. Their logs are
/// read only for what they added. Safe from any queue.
public final class AgentSubagentWatch: @unchecked Sendable {
    static let most = 20

    private struct Seen {
        let reader: AgentTranscriptReader
        var tools = 0
        var started: Date?
    }

    /// Where Claude Code keeps them: beside the conversation's log.
    private let folder: String
    private let lock = NSLock()
    private var seen: [String: Seen] = [:]
    /// By the Agent call: when a task's notice said it ended.
    private var notices: [String: Date] = [:]

    public init(log: String) {
        folder = (log as NSString).deletingPathExtension + "/subagents"
    }

    /// A `<task-notification>` in the conversation: that call's task ended then.
    public func ended(_ use: String, at: Date?) {
        lock.lock()
        defer { lock.unlock() }
        notices[use] = at ?? Date()
    }

    /// The log of the subagent `id`, only one the folder lists: the phone never names a path.
    public func log(of id: String) -> String? {
        AgentSubagent.read(folder: folder).contains { $0.id == id } ? folder + "/" + id + ".jsonl" : nil
    }

    /// The newest first: `{id, toolUseId, type, description, running, started, duration, tools}`.
    public func list() -> [[String: Any]] {
        lock.lock()
        defer { lock.unlock() }
        let agents = AgentSubagent.read(folder: folder).sorted { $0.lastWrite > $1.lastWrite }.prefix(Self.most)
        return agents.map { agent in
            var one = seen[agent.id] ?? Seen(reader: AgentTranscriptReader(path: folder + "/" + agent.id + ".jsonl"))
            for detail in one.reader.readDetailed() {
                if one.started == nil { one.started = detail.at }
                if case .tool = detail.entry { one.tools += 1 }
            }
            seen[agent.id] = one
            // It may be sent another message and work again: a notice ends only what was written by then.
            let noticed = notices[agent.toolUseID].map { agent.lastWrite <= $0.addingTimeInterval(5) } ?? false
            let running = agent.isRunning && !noticed
            var out: [String: Any] = ["id": agent.id, "toolUseId": agent.toolUseID, "type": agent.type,
                                      "description": agent.description, "running": running, "tools": one.tools]
            if let started = one.started {
                out["started"] = started.timeIntervalSince1970.rounded()
                if !running { out["duration"] = max(0, agent.lastWrite.timeIntervalSince(started)).rounded() }
            }
            return out
        }
    }
}
