import AppKit
import Checks
import Foundation
import Icons
@testable import Agents

// Tests of the agents feature, on a fake home folder laid out the way
// Claude Code keeps its files (the proof of concept, 2026-10-21). Run with
// `make macos-test` (see shared/checks/Checks.swift for why this is an executable).

nonisolated(unsafe) let fm = FileManager.default

func write(_ path: String, _ text: String) {
    try? fm.createDirectory(atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
    fm.createFile(atPath: path, contents: Data(text.utf8))
}

/// Claude Code's folder name for a path up to 200 characters, written apart
/// from the code under test: every character not an ASCII letter or digit
/// becomes "-" (seen with Claude Code 2.1.325, 2026-11-14).
func claudeFolder(_ cwd: String) -> String {
    cwd.replacingOccurrences(of: "[^A-Za-z0-9]", with: "-", options: .regularExpression)
}

/// A home with the default account and two others; one live session in a
/// repository, one waiting in a worktree, a dead one and a broken file.
func fakeHome() -> String {
    let home = NSTemporaryDirectory() + "cadex-agents-\(UUID().uuidString)"
    let me = ProcessInfo.processInfo.processIdentifier
    write(home + "/.claude.json", #"{"oauthAccount":{"organizationName":"Team Default"}}"#)
    write(home + "/.claude/sessions/1.json", #"{"pid":\#(me),"sessionId":"s1","cwd":"\#(home)/repo/sub","name":"repo-1","status":"busy","statusUpdatedAt":1792000000000}"#)
    write(home + "/.claude-work/.claude.json", #"{"oauthAccount":{"organizationName":"Liderhub"}}"#)
    write(home + "/.claude-work/sessions/2.json", #"{"pid":\#(me),"sessionId":"s2","cwd":"\#(home)/tree","name":"tree-2","status":"idle","statusUpdatedAt":1792000100000}"#)
    write(home + "/.claude-work/sessions/3.json", #"{"pid":999999,"sessionId":"s3","cwd":"\#(home)/repo","name":"dead","status":"busy"}"#)
    write(home + "/.claude-work/sessions/4.json", "{not json")
    write(home + "/.claude-band/.claude.json", #"{"oauthAccount":{"organizationName":"a@b.c's Organization"}}"#)
    write(home + "/.claude-nologin/sessions/x.json", "{}")
    write(home + "/repo/.git/HEAD", "ref: refs/heads/main\n")
    write(home + "/repo/sub/file.txt", "")
    write(home + "/gitdirs/tree/HEAD", "ref: refs/heads/feature/x\n")
    write(home + "/tree/.git", "gitdir: \(home)/gitdirs/tree\n")
    let sub = home + "/.claude/projects/" + claudeFolder(home + "/repo/sub") + "/s1/subagents"
    write(sub + "/agent-a.meta.json", #"{"agentType":"general-purpose","description":"Mover Kakashi"}"#)
    write(sub + "/agent-a.jsonl", "{}\n")
    write(sub + "/agent-b.meta.json", #"{"agentType":"Explore","description":"Achar o bug"}"#)
    write(sub + "/agent-b.jsonl", "{}\n")
    try? fm.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -600)], ofItemAtPath: sub + "/agent-b.jsonl")
    return home
}

let folderExit = await Checks.run(folderChecks)
let webExit = await Checks.run(webChecks)
let linesExit = await Checks.run(linesChecks)
let exitCode = await Checks.run([
    ("accounts: ~/.claude and each ~/.claude-* with a login, named by organization or folder", {
        let home = fakeHome()
        defer { try? fm.removeItem(atPath: home) }
        let accounts = AgentAccount.find(home: home)
        expect(accounts.map(\.name) == ["Team Default", "band", "Liderhub"], "\(accounts.map(\.name))")
        expect(accounts.first?.isDefault == true && accounts.count == 3, "a folder without .claude.json is not an account")
        let twins = AgentAccount.distinct([AgentAccount(dir: "/h/.claude", name: "BKDG", isDefault: true),
                                           AgentAccount(dir: "/h/.claude-bkdg", name: "BKDG", isDefault: false),
                                           AgentAccount(dir: "/h/.claude-x", name: "X", isDefault: false)])
        expect(twins.map(\.name) == ["BKDG · default", "BKDG · bkdg", "X"], "\(twins.map(\.name))")
    }),
    ("an account's file is parsed again only when it changes", {
        let home = fakeHome()
        defer { try? fm.removeItem(atPath: home) }
        _ = AgentAccount.find(home: home)
        let before = AgentAccountNames.parsed
        _ = AgentAccount.find(home: home)
        expect(AgentAccountNames.parsed == before, "parsed \(AgentAccountNames.parsed - before) again")
        write(home + "/.claude.json", #"{"oauthAccount":{"organizationName":"Renamed Team"}}"#)
        expect(AgentAccount.find(home: home).first?.name == "Renamed Team")
        expect(AgentAccountNames.parsed == before + 1)
    }),
    ("sessions: the live ones, in their status; a dead pid and a broken file are left out", {
        let home = fakeHome()
        defer { try? fm.removeItem(atPath: home) }
        let work = AgentAccount.find(home: home).first { $0.name == "Liderhub" }!
        let read = AgentSession.read(work)
        expect(read.sessions.map(\.name) == ["tree-2"] && read.sessions.first?.status == .waiting, "\(read.sessions)")
        expect(read.unreadable == 1, "the broken file is counted, not fatal")
        expect(AgentSession.parse(["pid": 1, "sessionId": "x", "cwd": "/", "status": "thinking"], account: work)?.status == .other("thinking"))
        expect(AgentSession.parse(["pid": 1, "sessionId": "x", "cwd": "/", "status": "waiting"], account: work)?.status == .waiting)
        expect(AgentSession.parse(["pid": 1, "sessionId": "x", "cwd": "/", "status": "shell"], account: work)?.status == .waiting, "a turn that just ended")
        let asks = AgentSession.parse(["pid": 1, "sessionId": "x", "cwd": "/", "status": "waiting", "waitingFor": "permission prompt"], account: work)
        expect(asks?.word == "waiting" && asks?.waitingFor == "permission prompt", "the file's own words are kept")
        expect(AgentSession.parse(["sessionId": "x"], account: work) == nil, "no pid, no session")
    }),
    ("projects: the repository above the folder and its branch, a worktree too", {
        let home = fakeHome()
        defer { try? fm.removeItem(atPath: home) }
        let repo = AgentProject.of(home + "/repo/sub")
        expect(repo.root == home + "/repo" && repo.name == "repo" && repo.branch == "main", "\(repo)")
        let tree = AgentProject.of(home + "/tree")
        expect(tree.branch == "feature/x", "\(tree)")
        expect(AgentProject.of(home + "/nowhere").branch == nil)
    }),
    ("subagents: described, newest first, running only if written in the last 30 s", {
        let home = fakeHome()
        defer { try? fm.removeItem(atPath: home) }
        let session = AgentSession.read(AgentAccount.find(home: home)[0]).sessions[0]
        let subagents = AgentSubagent.read(session)
        expect(subagents.map(\.description) == ["Mover Kakashi", "Achar o bug"], "\(subagents)")
        expect(subagents.map(\.isRunning) == [true, false])
    }),
    ("nothing off or unwatched reads: no stream, no timer", {
        let home = fakeHome()
        defer { try? fm.removeItem(atPath: home) }
        let controller = AgentsController.shared
        controller.home = home
        controller.claude = nil  // no real `claude agents --json` in tests
        expect(!controller.isRunning, "nobody watching")
        var changes = 0
        let token = controller.watch { changes += 1 }
        expect(controller.isRunning && controller.sessions.count == 2 && changes >= 1, "\(controller.sessions.map(\.name))")
        expect(controller.counts.working == 1 && controller.counts.waiting == 1)
        controller.toggle("s1")
        expect(controller.subagents.count == 2)
        controller.isEnabled = false
        expect(!controller.isRunning && controller.sessions.isEmpty, "agents.sessions off reads nothing")
        controller.isEnabled = true
        controller.stop(token)
        expect(!controller.isRunning, "the last watcher gone: nothing")
    }),
    ("a new session file shows up by itself", {
        let home = fakeHome()
        defer { try? fm.removeItem(atPath: home) }
        let controller = AgentsController.shared
        controller.home = home
        controller.claude = nil  // no real `claude agents --json` in tests
        let token = controller.watch {}
        let me = ProcessInfo.processInfo.processIdentifier
        write(home + "/.claude-work/sessions/9.json", #"{"pid":\#(me),"sessionId":"s9","cwd":"\#(home)","name":"new-9","status":"busy"}"#)
        let seen = await eventually { controller.sessions.contains { $0.id == "s9" } }
        expect(seen, "FSEvents brought it in")
        controller.stop(token)
    }),
    ("why it stopped, from the end of its log", {
        func line(_ object: [String: Any]) -> String { String(decoding: try! JSONSerialization.data(withJSONObject: object), as: UTF8.self) }
        func assistant(_ content: [[String: Any]], stop: String) -> String { line(["type": "assistant", "message": ["stop_reason": stop, "content": content]]) }
        let bash = assistant([["type": "tool_use", "id": "t1", "name": "Bash", "input": ["command": "npm test"]]], stop: "tool_use")
        let result = line(["type": "user", "message": ["content": [["type": "tool_result", "tool_use_id": "t1"]]]])
        let done = assistant([["type": "text", "text": "\n**Pronto**: os testes passam.\nDetalhes"]], stop: "end_turn")
        let meta = line(["type": "system", "subtype": "turn_duration"])
        expect(AgentStop.classify([assistant([["type": "thinking"]], stop: "tool_use"), bash]) == .permission(tool: "Bash", subject: "npm test"))
        let ask = ["type": "tool_use", "id": "q", "name": "AskUserQuestion", "input": ["questions": [["question": "Qual branch?"]]]] as [String: Any]
        expect(AgentStop.classify([assistant([ask], stop: "tool_use")]) == .question("Qual branch?"))
        if case .question(let plan) = AgentStop.classify([assistant([["type": "tool_use", "id": "p", "name": "ExitPlanMode"]], stop: "tool_use")]) {
            expect(!plan.isEmpty, "a plan to approve")
        } else { expect(false, "a plan is a question") }
        expect(AgentStop.classify([bash, result, done, meta]) == .finished("Pronto: os testes passam."), "\(AgentStop.classify([bash, result, done, meta]))")
        expect(AgentStop.classify([bash, result]) == .unknown, "answered: working, not waiting")
        expect(AgentStop.classify([done, line(["type": "user", "message": ["content": "e agora?"]])]) == .unknown, "you wrote after it")
        expect(AgentStop.classify(["not json", meta]) == .unknown)
        // Esc: Claude Code's mark, after a tool asked or mid-answer, notifies nothing.
        let esc = line(["type": "user", "message": ["content": [["type": "text", "text": "[Request interrupted by user for tool use]"]]]])
        expect(AgentStop.classify([bash, esc]) == .interrupted)
        expect(AgentStop.classify([done, line(["type": "user", "message": ["content": "[Request interrupted by user]"]])]) == .interrupted)
        expect(!AgentNotifier.shared.wants(.interrupted))
    }),
    ("a notification's place finds its terminal, after Cadex opens again too, and never another's", {
        let place = AgentNoticePlace(terminal: "12", kept: "k", session: "s")
        expect(AgentNoticePlace(info: place.info) == place)
        expect(place.matches(kept: "k", key: "99") && !place.matches(kept: "other", key: "12"))
        let unkept = AgentNoticePlace(terminal: "12")
        expect(unkept.matches(kept: nil, key: "12") && !unkept.matches(kept: nil, key: "13"))
        let old = AgentNoticePlace(info: ["terminal": "12", "launch": "another run"])
        expect(!old.matches(kept: nil, key: "12"), "an address of another run")
        expect(AgentNoticePlace(terminal: "").isEmpty && !AgentNoticePlace(session: "s").isEmpty && !AgentNoticePlace(session: "s").namesTerminal)
    }),
    ("a notification only when a working agent starts waiting, by kind, and not while you look", {
        let home = fakeHome()
        defer { try? fm.removeItem(atPath: home) }
        let controller = AgentsController.shared
        controller.home = home
        controller.claude = nil  // no real `claude agents --json` in tests
        let notifier = AgentNotifier(controller: controller)
        notifier.stopDelay = 0
        var stops: [String] = []
        notifier.didStop = { session, _ in stops.append(session.name) }
        var posted = 0
        notifier.didPost = { _, _ in posted += 1 }
        notifier.kinds = .init(permission: false, question: true, finished: true)
        let me = ProcessInfo.processInfo.processIdentifier
        let file = home + "/.claude/sessions/1.json"
        let log = AgentStop.log(of: AgentSession.read(AgentAccount.find(home: home)[0]).sessions[0])
        write(log, #"{"type":"assistant","message":{"stop_reason":"end_turn","content":[{"type":"text","text":"ok"}]}}"#)
        write(file, #"{"pid":\#(me),"sessionId":"s1","cwd":"\#(home)/repo/sub","name":"repo-1","status":"idle","statusUpdatedAt":1792000200000}"#)
        controller.reload()
        notifier.changed()
        expect(stops == ["repo-1"], "working → waiting, finished: \(stops)")
        notifier.changed()
        expect(stops == ["repo-1"], "still waiting: once")
        write(file, #"{"pid":\#(me),"sessionId":"s1","cwd":"\#(home)/repo/sub","name":"repo-1","status":"busy","statusUpdatedAt":1792000300000}"#)
        controller.reload()
        notifier.changed()
        notifier.isLooking = { _ in true }
        write(file, #"{"pid":\#(me),"sessionId":"s1","cwd":"\#(home)/repo/sub","name":"repo-1","status":"idle","statusUpdatedAt":1792000400000}"#)
        controller.reload()
        notifier.changed()
        expect(stops == ["repo-1"], "you were looking: none")
        expect(posted == 1, "posted once: \(posted)")
        // In Cadex, another tab: the finished turn notifies as usual (2026-11-24).
        notifier.isLooking = { _ in false }
        write(file, #"{"pid":\#(me),"sessionId":"s1","cwd":"\#(home)/repo/sub","name":"repo-1","status":"busy","statusUpdatedAt":1792000500000}"#)
        controller.reload()
        notifier.changed()
        write(file, #"{"pid":\#(me),"sessionId":"s1","cwd":"\#(home)/repo/sub","name":"repo-1","status":"idle","statusUpdatedAt":1792000600000}"#)
        controller.reload()
        notifier.changed()
        expect(posted == 2, "looking elsewhere: posted: \(posted)")
        expect(!notifier.wants(.permission(tool: "Bash", subject: "")) && notifier.wants(.question("")) && notifier.wants(.finished("")))
        notifier.kinds = .init(permission: false, question: false, finished: false)
        expect(!controller.isRunning, "all three off: it stops reading")
    }),
    ("a notification says its kind in the title, where in the subtitle, the detail in the body", {
        let run = AgentNotifyText.make(.permission(tool: "Bash", subject: "npm test"), agent: "Claude", project: "cadex", session: "cadex-95", account: "bhband")
        expect(run.title == "Claude Wants to Run a Command" && run.subtitle == "cadex · cadex-95 · bhband" && run.body == "npm test", "\(run)")
        expect(AgentNotifyText.make(.permission(tool: "Edit", subject: "App.swift"), agent: "Codex", project: "p", session: "s", account: "").title == "Codex Wants to Edit a File")
        expect(AgentNotifyText.make(.permission(tool: "WebFetch", subject: ""), agent: "Claude", project: "p", session: "s", account: "a").body == "WebFetch")
        expect(AgentNotifyText.make(.question("Qual branch?"), agent: "Claude", project: "p", session: "s", account: "a").body == "Qual branch?")
        let done = AgentNotifyText.make(.finished(""), agent: "Claude", project: "p", session: "s", account: "a")
        expect(done.title == "Claude Finished" && !done.body.isEmpty)
        expect(AgentNotifyText.kind(of: .finished("x")) == .finished && AgentNotifyText.kind(of: .unknown) == .question)
    }),
    ("each kind's sound: none, default, a macOS sound or a file, copied once to ~/Library/Sounds", {
        let home = NSTemporaryDirectory() + "cadex-sounds-\(UUID().uuidString)"
        defer { try? fm.removeItem(atPath: home) }
        expect(AgentNotifySound.sound("none", kind: .finished, home: home) == nil)
        expect(AgentNotifySound.sound("default", kind: .finished, home: home) == .default)
        expect(AgentNotifySound.sound("Nope-not-a-sound", kind: .finished, home: home) == .default, "a missing sound falls back to the default")
        guard AgentNotifySound.file("Glass") != nil else { return }
        _ = AgentNotifySound.sound("Glass", kind: .finished, home: home)
        expect(fm.fileExists(atPath: home + "/Library/Sounds/Cadex Finished.aiff"))
        _ = AgentNotifySound.sound("Ping", kind: .finished, home: home)
        expect(fm.contentsEqual(atPath: home + "/Library/Sounds/Cadex Finished.aiff", andPath: "/System/Library/Sounds/Ping.aiff"), "a new choice replaces the copy")
    }),
    ("a renamed account takes its new name; a hidden one leaves Accounts", {
        let home = fakeHome()
        defer { try? fm.removeItem(atPath: home) }
        let controller = AgentsController.shared
        controller.home = home
        controller.claude = nil  // no real `claude agents --json` in tests
        let token = controller.watch {}
        controller.names = [home + "/.claude-work": "Liderhub"]
        controller.hidden = [home + "/.claude-band"]
        expect(controller.accounts.map(\.name) == ["Team Default", "band", "Liderhub"], "\(controller.accounts.map(\.name))")
        expect(controller.shownAccounts.map(\.name) == ["Team Default", "Liderhub"])
        expect(controller.sessions.first { $0.id == "s2" }?.account.name == "Liderhub", "its sessions carry the new name")
        controller.names = [:]
        controller.hidden = []
        controller.stop(token)
    }),
    ("Codex: its accounts by the login's email, and the limits its own logs carry", {
        let home = NSTemporaryDirectory() + "cadex-codex-\(UUID().uuidString)"
        defer { try? fm.removeItem(atPath: home) }
        let claims = Data(#"{"email":"me@x.com"}"#.utf8).base64EncodedString().replacingOccurrences(of: "=", with: "")
        write(home + "/.codex/auth.json", #"{"tokens":{"id_token":"h.\#(claims).s"}}"#)
        let soon = Date().timeIntervalSince1970 + 3600
        write(home + "/.codex/sessions/2026/10/20/rollout-a.jsonl", #"{"type":"event_msg","payload":{"type":"token_count","rate_limits":{"primary":{"used_percent":12.0,"window_minutes":300,"resets_at":1},"secondary":{"used_percent":46.0,"window_minutes":10080,"resets_at":\#(soon)},"plan_type":"plus"}}}"#)
        write(home + "/.codex/sessions/2026/09/01/rollout-old.jsonl", "{}")
        let accounts = CodexUsage.accounts(home: home)
        expect(accounts.map(\.name) == ["me@x.com"] && accounts.first?.provider == .codex && accounts.first?.logo == .openai)
        let read = CodexUsage.read(accounts[0])
        expect(read?.usage.session?.percent == 0, "the 5 h window reset since: 0%")
        expect(read?.usage.week?.percent == 46 && read?.plan == "plus", "\(String(describing: read))")
    }),
    ("the usage item shows the focused terminal's account, else the last one", {
        let usage = AgentUsageController.shared
        let a = AgentAccount(dir: "/a", name: "A", isDefault: false)
        var b = AgentAccount(dir: "/b", name: "B", isDefault: false)
        b.provider = .codex
        usage.accounts = { [a, b] }
        usage.states["/b"] = .ready(AgentUsage(session: .init(percent: 10, resets: nil), week: nil, sonnetWeek: nil), Date())
        let strip = AgentUsageStrip()
        expect(strip.shown()?.dir == "/b", "none focused: the first with numbers")
        strip.focused = "/a"
        expect(strip.shown()?.dir == "/a")
        strip.focused = nil
        expect(strip.shown()?.dir == "/a", "no agent in the terminal: the last one")
        // The line names both windows (the owner, 2026-12-15): who, the 5 hour session and the week,
        // each labeled; amber only when one is almost used up (90 %, 2026-12-25).
        expect(AgentUsageStrip.line(for: b).text == "Codex B · 5h 10%" && !AgentUsageStrip.line(for: b).warn, AgentUsageStrip.line(for: b).text)
        usage.states["/b"] = .ready(AgentUsage(session: .init(percent: 69, resets: nil), week: .init(percent: 40, resets: nil), sonnetWeek: nil), Date())
        let both = AgentUsageStrip.line(for: b).text
        expect(!AgentUsageStrip.line(for: b).warn && both.hasPrefix("Codex B · 5h 69% · ") && both.hasSuffix(" 40%"), both)
        usage.states["/b"] = .ready(AgentUsage(session: .init(percent: 12, resets: nil), week: .init(percent: 77, resets: nil), sonnetWeek: nil), Date())
        expect(!AgentUsageStrip.line(for: b).warn, "a week at 77% is an ordinary day")
        usage.states["/b"] = .ready(AgentUsage(session: .init(percent: 12, resets: nil), week: .init(percent: 91, resets: nil), sonnetWeek: nil), Date())
        expect(AgentUsageStrip.line(for: b).warn, "a week at 91% warns though the session is low")
        expect(AgentUsageStrip.line(for: nil).text == "Account")
        if let dir = ProcessInfo.processInfo.environment["CADEX_SNAPSHOT_DIR"] {
            usage.plans["/a"] = "team"
            usage.states["/a"] = .ready(AgentUsage(session: .init(percent: 19, resets: Date().addingTimeInterval(4000)),
                                                   week: .init(percent: 97, resets: Date().addingTimeInterval(200_000)), sonnetWeek: nil), Date())
            usage.plans["/b"] = "plus"
            let card = AgentAccountsCard.make(launch: { _ in }, run: { _ in }, close: {})
            let view = NSView()
            view.wantsLayer = true
            view.layer?.backgroundColor = NSColor(white: 0.12, alpha: 1).cgColor
            card.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(card)
            NSLayoutConstraint.activate([card.topAnchor.constraint(equalTo: view.topAnchor, constant: 14), card.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 14),
                                         card.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -14), card.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -14)])
            view.layoutSubtreeIfNeeded()
            view.frame = NSRect(origin: .zero, size: view.fittingSize)
            view.layoutSubtreeIfNeeded()
            if let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
                view.cacheDisplay(in: view.bounds, to: bitmap)
                try? bitmap.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: dir + "/usage-popover.png"))
            }
        }
    }),
    ("a subagent's log reads as task, replies and tools; results, thinking and Esc marks stay out", {
        func line(_ object: [String: Any]) -> String { String(decoding: try! JSONSerialization.data(withJSONObject: object), as: UTF8.self) }
        let lines = [
            line(["type": "user", "message": ["role": "user", "content": "Find the bug in render.zig"]]),
            line(["type": "attachment", "attachment": ["x": 1]]),
            line(["type": "assistant", "message": ["content": [["type": "thinking", "thinking": "hmm"]]]]),
            line(["type": "assistant", "message": ["content": [["type": "tool_use", "id": "t", "name": "Read", "input": ["file_path": "/a/b/render.zig"]]]]]),
            line(["type": "user", "message": ["content": [["type": "tool_result", "tool_use_id": "t", "content": String(repeating: "x", count: 50_000)]]]]),
            line(["type": "assistant", "message": ["content": [["type": "text", "text": "  Found it.  "]]]]),
            line(["type": "user", "message": ["content": [["type": "text", "text": "[Request interrupted by user]"]]]]),
            line(["type": "user", "message": ["content": [["type": "text", "text": "Now fix it"]]]]),
            line(["type": "assistant", "message": ["content": [["type": "tool_use", "id": "b", "name": "Bash", "input": ["command": "make test\necho done"]]]]]),
        ]
        let path = NSTemporaryDirectory() + "agent-\(UUID().uuidString).jsonl"
        defer { try? fm.removeItem(atPath: path) }
        // The last line comes in two writes, as a subagent still writing it.
        let all = lines.joined(separator: "\n") + "\n"
        let split = all.index(all.endIndex, offsetBy: -20)
        try! String(all[..<split]).write(toFile: path, atomically: false, encoding: .utf8)
        let reader = AgentTranscriptReader(path: path)
        let first = reader.readNew()
        let cut = String(repeating: "x", count: 160) + "…"
        expect(first == [.prompt("Find the bug in render.zig"), .tool(name: "Read", subject: "render.zig", diff: []),
                         .result(lines: [cut], more: 0, failed: false), .reply("Found it."), .prompt("Now fix it")], "\(first)")
        let handle = FileHandle(forWritingAtPath: path)!
        handle.seekToEndOfFile()
        handle.write(Data(all[split...].utf8))
        try? handle.close()
        expect(reader.readNew() == [.tool(name: "Bash", subject: "make test", diff: [])], "only the new line, whole")
        expect(reader.readNew().isEmpty)
        expect(AgentTranscriptReader.entries(Data("{broken".utf8)).isEmpty)
        // A long result: its first lines and how many more, never parsed whole.
        let rows = (1...100).map { "line \($0) " + String(repeating: "é", count: 600) }.joined(separator: "\n")
        let long = line(["type": "user", "message": ["content": [["tool_use_id": "t", "type": "tool_result", "content": rows]]]])
        guard case .result(let shown, let more, false) = AgentTranscriptReader.entries(Data(long.utf8)).first else { return expect(false, "no preview") }
        expect(shown.count == 3 && shown[0].hasPrefix("line 1 éé") && more == 97, "\(shown.map { $0.prefix(10) }) +\(more)")
        // The same line read in pieces, as from a log on disk.
        try! (long + "\n" + lines[5] + "\n").write(toFile: path, atomically: true, encoding: .utf8)
        let pieces = AgentTranscriptReader(path: path).readNew()
        expect(pieces.count == 2 && pieces.last == .reply("Found it."), "\(pieces.count)")
        if case .result(_, let more, _) = pieces.first { expect(more == 97, "\(more)") } else { expect(false, "no preview in pieces") }
        // An edit shows its lines out and in.
        let edit = line(["type": "assistant", "message": ["content": [["type": "tool_use", "id": "e", "name": "Edit",
                         "input": ["file_path": "/a/App.swift", "old_string": "let a = 1", "new_string": "let a = 2\nlet b = 3"]]]]])
        expect(AgentTranscriptReader.entries(Data(edit.utf8)) == [.tool(name: "Edit", subject: "App.swift", diff: [
            AgentDiffLine(added: false, text: "let a = 1"), AgentDiffLine(added: true, text: "let a = 2"), AgentDiffLine(added: true, text: "let b = 3")])])
        // A command's description goes as its note; the subject stays the command (the phone's Leitura).
        let described = line(["type": "assistant", "message": ["content": [["type": "tool_use", "id": "d", "name": "Bash",
                              "input": ["command": "sed -i '' 's/a/b/' x.md", "description": "Update the plan's status"]]]]])
        expect(AgentTranscriptReader.entries(Data(described.utf8)) == [.tool(name: "Bash", subject: "sed -i '' 's/a/b/' x.md", diff: [],
                                                                          note: "Update the plan's status")])
        // A main session's own lines are not the owner's words (the phone's Leitura, plan 43 E).
        for skipped in [line(["type": "user", "isMeta": true, "message": ["content": "Stop hook feedback: …"]]),
                        line(["type": "user", "isCompactSummary": true, "message": ["content": "This session is being continued…"]]),
                        line(["type": "user", "message": ["content": "<command-name>/usage</command-name>"]]),
                        line(["type": "user", "message": ["content": [["type": "text", "text": "<task-notification> done"]]]])] {
            expect(AgentTranscriptReader.entries(Data(skipped.utf8)).isEmpty, skipped)
        }
        expect(AgentTranscriptReader.entries(Data(line(["type": "user", "message": ["content": "segue pra D"]]).utf8)) == [.prompt("segue pra D")])
        let markdown = AgentMarkdown.render("## Found\n- **bold** and `code`", font: .systemFont(ofSize: 12), bold: .boldSystemFont(ofSize: 12), colors: AgentColors())
        expect(markdown.string == "Found\n• bold and code", markdown.string)
    }),
    ("the conversation tab's weight on a real log, with CADEX_TRANSCRIPT_LOG", {
        guard let path = ProcessInfo.processInfo.environment["CADEX_TRANSCRIPT_LOG"] else { return }
        func footprint() -> Double {
            var info = task_vm_info_data_t()
            var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
            _ = withUnsafeMutablePointer(to: &info) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) } }
            return Double(info.phys_footprint) / 1_048_576
        }
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 720, height: 900), styleMask: [.borderless], backing: .buffered, defer: false)
        // The window's own cost out of the count: one empty page laid out first.
        let empty = AgentTranscriptDocument(path: "/nonexistent", title: "", detail: "", colors: AgentColors())
        window.contentView = empty.view
        empty.view.layoutSubtreeIfNeeded()
        try? await Task.sleep(nanoseconds: 200_000_000)
        let before = footprint()
        if ProcessInfo.processInfo.environment["CADEX_TRANSCRIPT_REPEAT"] != nil {
            for round in 1...5 {
                let t = Date()
                let entries = AgentTranscriptReader(path: path).readNew()
                let again = AgentTranscriptDocument(path: path, title: "x", detail: "y", colors: AgentColors())
                window.contentView = again.view
                _ = await eventually { !again.drawnText.contains("Reading…") }
                again.view.layoutSubtreeIfNeeded()
                again.close()
                window.contentView = empty.view
                print(String(format: "round %d: %d entries, reader %.0f ms, footprint %.1f MB", round, entries.count, Date().timeIntervalSince(t) * 1000, footprint()))
            }
        }
        let start = Date()
        var document: AgentTranscriptDocument? = AgentTranscriptDocument(path: path, title: "Biggest log", detail: "general-purpose", colors: AgentColors(text: .white, secondary: NSColor(white: 0.62, alpha: 1), accent: .orange, fill: NSColor(white: 0.2, alpha: 1), border: NSColor(white: 0.3, alpha: 1)))
        window.appearance = NSAppearance(named: .darkAqua)
        window.backgroundColor = NSColor(white: 0.1, alpha: 1)
        window.contentView = document!.view
        _ = await eventually { !(document?.drawnText.contains("Reading…") ?? true) }
        document!.view.layoutSubtreeIfNeeded()
        let open = footprint()
        let took = Date().timeIntervalSince(start)
        if let dir = ProcessInfo.processInfo.environment["CADEX_SNAPSHOT_DIR"], let page = document?.view {
            let view = NSView(frame: page.bounds)
            view.wantsLayer = true
            view.layer?.backgroundColor = NSColor(white: 0.1, alpha: 1).cgColor
            page.removeFromSuperview()
            view.addSubview(page)
            window.contentView = view
            view.layoutSubtreeIfNeeded()
            let scrollTo = Double(ProcessInfo.processInfo.environment["CADEX_TRANSCRIPT_AT"] ?? "0") ?? 0
            if let document = (page.subviews.first as? NSScrollView)?.documentView { document.scroll(NSPoint(x: 0, y: document.frame.height * scrollTo)) }
            guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
            view.cacheDisplay(in: view.bounds, to: bitmap)
            try? bitmap.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: dir + "/subagent-conversation.png"))
        }
        document?.close()
        window.contentView = nil
        document = nil
        try? await Task.sleep(nanoseconds: 300_000_000)
        print(String(format: "transcript: before %.1f MB, open %.1f MB (+%.1f), closed %.1f MB, %.0f ms", before, open, open - before, footprint(), took * 1000))
    }),
])

@MainActor func eventually(_ condition: () -> Bool) async -> Bool {
    for _ in 0..<60 {
        if condition() { return true }
        try? await Task.sleep(nanoseconds: 100_000_000)
    }
    return condition()
}
let usageExit = await Checks.run(usageChecks)
let accountExit = await Checks.run(accountChecks)
let historyExit = await Checks.run(historyChecks)
let attentionExit = await Checks.run(attentionChecks)
let resumeExit = await Checks.run(resumeChecks)
let remoteExit = await Checks.run(remoteChecks)
let switchExit = await Checks.run(switchChecks)
exit([folderExit, webExit, linesExit, usageExit, accountExit, historyExit, attentionExit, resumeExit, remoteExit, switchExit, exitCode].first { $0 != 0 } ?? 0)

/// A launch command without the kit's `--settings <file>`: the kit always writes one since it sets
/// CLAUDE_CODE_DISABLE_ALTERNATE_SCREEN (3.0.1), so the tests compare the rest.
func noSettings(_ command: String) -> String {
    command.replacingOccurrences(of: #" --settings \S+"#, with: "", options: .regularExpression)
}
