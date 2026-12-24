import Checks
import Foundation
@testable import Agents

// What the phone's Leitura reads that the Mac's tab does not (plan 44 B, the owner, 2026-12-24).

private func logLine(_ object: [String: Any]) -> String { String(decoding: try! JSONSerialization.data(withJSONObject: object), as: UTF8.self) }

private let stamp = "2026-12-24T10:00:00.500Z"
private let epoch = 1798106400.5

private func write(_ lines: [String], to path: String) {
    try! (lines.joined(separator: "\n") + "\n").write(toFile: path, atomically: true, encoding: .utf8)
}

@MainActor
let webChecks: [(name: String, body: Checks.Body)] = [
    ("the phone's entries carry the reply, the call, the time, the turn; the Mac's tab stays short", {
        let path = NSTemporaryDirectory() + "web-\(UUID().uuidString).jsonl"
        defer { try? FileManager.default.removeItem(atPath: path) }
        let long = String(repeating: "b", count: 30_000)
        let output = (1...40).map { "out \($0)" }.joined(separator: "\n")
        write([
            line(["type": "user", "timestamp": stamp, "message": ["content": "go"]]),
            line(["type": "assistant", "timestamp": stamp, "message": ["id": "msg_1", "content": [["type": "text", "text": long]]]]),
            line(["type": "assistant", "timestamp": stamp, "message": ["id": "msg_1", "content": [["type": "tool_use", "id": "toolu_1", "name": "Bash", "input": ["command": "ls"]]]]]),
            line(["type": "user", "timestamp": stamp, "message": ["content": [["type": "tool_result", "tool_use_id": "toolu_1", "content": output]]]]),
            line(["type": "system", "subtype": "turn_duration", "durationMs": 92_000, "timestamp": stamp]),
            line(["type": "user", "message": ["content": "<task-notification>\n<task-id>x</task-id>\n<tool-use-id>toolu_9</tool-use-id>\n<status>completed</status>"]]),
        ], to: path)
        let phone = AgentTranscriptReader(path: path, limits: .web).readDetailed()
        let json = phone.compactMap(\.json)
        expect(json.map { $0["k"] as? String } == ["me", "say", "tool", "result", "turn"], "\(json.map { $0["k"] as? String ?? "?" })")
        expect(json[0]["t"] as? Double == epoch && json[1]["msg"] as? String == "msg_1" && json[2]["msg"] as? String == "msg_1")
        expect(json[2]["use"] as? String == "toolu_1" && json[3]["use"] as? String == "toolu_1")
        expect((json[1]["text"] as? String)?.count == 20_001)
        expect((json[3]["lines"] as? [String])?.count == 20 && json[3]["more"] as? Int == 20)
        expect(json[4]["seconds"] as? Double == 92)
        expect(phone.contains { $0.ended == "toolu_9" })
        let mac = AgentTranscriptReader(path: path).readNew()
        expect(mac.count == 4, "\(mac.count)")
        if case .reply(let text) = mac[1] { expect(text.count == 4001) } else { expect(false) }
        if case .result(let lines, let more, _) = mac[3] { expect(lines.count == 3 && more == 37) } else { expect(false) }
    }),
    ("a result too long to parse still says its call and time", {
        let rows = (1...100).map { "line \($0) " + String(repeating: "x", count: 900) }.joined(separator: "\n")
        // By hand, in the order Claude Code writes it: the call before the text (266 of 266 real long
        // results, 2026-12-24). A dictionary's order is drawn at each run, and half of them failed.
        let content = String(decoding: try! JSONEncoder().encode(rows), as: UTF8.self)
        let full = #"{"type":"user","message":{"role":"user","content":[{"tool_use_id":"toolu_2","type":"tool_result","content":"# + content
            + #"}]},"timestamp":""# + stamp + #""}"#
        let path = NSTemporaryDirectory() + "web-\(UUID().uuidString).jsonl"
        defer { try? FileManager.default.removeItem(atPath: path) }
        write([full], to: path)
        let json = AgentTranscriptReader(path: path, limits: .web).readDetailed().compactMap(\.json)
        expect(json.first?["use"] as? String == "toolu_2" && json.first?["t"] as? Double == epoch, "\(json.first?.keys.sorted() ?? [])")
    }),
    ("the subagents of a log: type, task, running, tools, how long; its log by id only", {
        let folder = NSTemporaryDirectory() + "web-\(UUID().uuidString)"
        let dir = folder + "/s1/subagents"
        try! FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(atPath: folder) }
        for (id, finished) in [("agent-a", false), ("agent-b", true)] {
            write([line(["agentType": "fixer", "description": "Fix " + id, "toolUseId": "toolu_" + id, "spawnDepth": 1]
                        .merging(finished ? ["finished": true] : [:]) { $1 })], to: dir + "/\(id).meta.json")
            write([line(["type": "user", "timestamp": stamp, "message": ["content": "do it"]]),
                   line(["type": "assistant", "message": ["content": [["type": "tool_use", "id": "t", "name": "Read", "input": ["file_path": "/a"]]]]])],
                  to: dir + "/\(id).jsonl")
        }
        let watch = AgentSubagentWatch(log: folder + "/s1.jsonl")
        var list = watch.list()
        let by = { (id: String) in list.first { $0["id"] as? String == id } }
        expect(list.count == 2 && by("agent-a")?["running"] as? Bool == true && by("agent-b")?["running"] as? Bool == false, "\(list)")
        expect(by("agent-a")?["toolUseId"] as? String == "toolu_agent-a" && by("agent-a")?["type"] as? String == "fixer")
        expect(by("agent-a")?["description"] as? String == "Fix agent-a" && by("agent-a")?["tools"] as? Int == 1)
        expect(by("agent-a")?["started"] as? Double == epoch.rounded() && by("agent-a")?["duration"] == nil)
        expect(by("agent-b")?["duration"] != nil)
        watch.ended("toolu_agent-a", at: Date())
        list = watch.list()
        expect(by("agent-a")?["running"] as? Bool == false, "a task notice ends it")
        expect(watch.log(of: "agent-a") == dir + "/agent-a.jsonl" && watch.log(of: "../../s1") == nil)
    }),
]
