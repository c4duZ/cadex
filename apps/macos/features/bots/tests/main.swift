import Checks
import Foundation
@testable import Bots

// Tests of the bots feature. Run with `make macos-test` (see shared/checks/Checks.swift for why this
// is an executable). The events are the robot's format (version b95dc04), with made-up content.

let base = try! Date("2026-12-24T14:00:00Z", strategy: .iso8601)
func at(_ minutes: Double) -> Date { base.addingTimeInterval(minutes * 60) }
func stamp(_ date: Date) -> String { date.formatted(.iso8601) }

func line(_ minutes: Double, _ fields: [String: Any], bot: String = "Alfa", company: String = "acme", repository: String? = "acme/portfolio",
          wait: Double = 0, network: Double = 1, id: String? = UUID().uuidString) -> String {
    var all: [String: Any] = ["empresa": company, "bot": bot, "conta": ".claude-" + company, "quando": stamp(at(minutes)),
                              "enviado_em": stamp(at(minutes).addingTimeInterval(wait)), "chegou_em": stamp(at(minutes).addingTimeInterval(wait + network))]
    all["repositorio"] = repository
    all["id"] = id
    all.merge(fields) { $1 }
    return String(decoding: try! JSONSerialization.data(withJSONObject: all, options: .sortedKeys), as: UTF8.self)
}

func session(_ id: String, _ state: String, target: String = "APP-18", phase: String = "loop-akt", task: String? = "APP-18", _ more: [String: Any] = [:]) -> [String: Any] {
    var fields: [String: Any] = ["tipo": "sessao", "sessao": id, "estado": state, "alvo": target, "fase": phase]
    fields["tarefa"] = task
    return fields.merging(more) { $1 }
}

func command(_ line: String, _ word: String, _ text: String, sessions: [String]? = nil) -> [String: Any] {
    var fields: [String: Any] = ["tipo": "robo", "evento": "o bot chamou", "comando": line, "palavra": word, "texto": text, "recebido_em": stamp(base)]
    fields["sessoes"] = sessions
    return fields
}

func board(_ lines: [String]) -> BotBoard {
    var board = BotBoard()
    for text in lines { if let event = BotEvent(Data(text.utf8), span: BotSpan(offset: 0, length: text.utf8.count)) { board.add(event) } }
    return board
}

@MainActor func eventually(_ condition: () -> Bool) async -> Bool {
    for _ in 0..<100 {
        if condition() { return true }
        try? await Task.sleep(nanoseconds: 30_000_000)
    }
    return condition()
}

func temporary() -> String {
    let folder = NSTemporaryDirectory() + "cadex-bots-\(UUID().uuidString)"
    try! FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
    return folder
}

func append(_ lines: [String], to path: String) {
    let handle = FileHandle(forWritingAtPath: path)!
    handle.seekToEndOfFile()
    handle.write(Data((lines.joined(separator: "\n") + "\n").utf8))
    try! handle.close()
}

let start: [String: Any] = ["motivo": "aviso", "paralelo_max": 4, "rodando_juntas": 1]

let modelChecks: [(name: String, body: Checks.Body)] = [
    ("a session that starts shows under its repository, with what it does and the limit", {
        let all = board([line(0, session("a", "começou", start)), line(1, session("a", "passo", ["passo": "Bash: make check-pr"]))])
        let groups = all.groups(at(2))
        expect(groups.count == 1 && groups[0].bot == "Alfa" && groups[0].repository == "acme/portfolio", "\(groups)")
        expect(groups[0].running == 1 && groups[0].limit == 4)
        expect(groups[0].sessions[0].name == "APP-18 · loop-akt" && groups[0].sessions[0].lastStep == "Bash: make check-pr")
        expect(groups[0].sessions[0].account == ".claude-acme")
    }),
    ("a pull request's session says its task and comes right after the task's own", {
        let all = board([line(0, session("a", "começou", start)), line(1, session("x", "começou", target: "APP-21", task: "APP-21", start)),
                         line(2, session("b", "começou", target: "35", phase: "qa-pr", start)),
                         line(3, session("c", "começou", target: "", phase: "clean-board", task: nil, start))])
        expect(all.groups(at(4))[0].sessions.map(\.name) == ["APP-18 · loop-akt", "APP-18 · PR #35 · qa-pr", "APP-21 · loop-akt", "Faxina · clean-board"],
               "\(all.groups(at(4))[0].sessions.map(\.name))")
    }),
    ("the three ends, five minutes in the list, and out of the count", {
        let all = board([line(0, session("a", "começou", start)), line(0, session("b", "começou", target: "APP-2", task: "APP-2", start)),
                         line(0, session("c", "começou", target: "APP-3", task: "APP-3", start)),
                         line(10, session("a", "terminou", ["custo": 2.1, "minutos": 10, "precisa_de_voce": [], "resultado": "ok", "rc": 0])),
                         line(10, session("b", "terminou", ["precisa_de_voce": ["Qual corte?"], "resultado": "x", "rc": 0])),
                         line(10, session("c", "falhou", ["rc": 124, "custo": NSNull(), "resultado": ""]))])
        let group = all.groups(at(14.9))[0]
        expect(group.sessions.map(\.state) == [.done, .needs, .failed] && group.running == 0, "\(group.sessions.map(\.state))")
        expect(group.sessions[0].ending?.cost == 2.1 && group.sessions[1].ending?.needs == ["Qual corte?"] && group.sessions[2].ending?.cost == nil)
        expect(all.groups(at(15.1)).map { $0.sessions.count } == [0], "gone after five minutes, and the bot stays")
        expect(all.sessions.count == 3, "still in the timeline")
    }),
    ("a repeated event counts once, with an id or without", {
        let step = line(1, session("a", "passo", ["passo": "x", "linha": #"{"uuid":"1"}"#])), old = line(2, session("a", "passo", ["passo": "y", "linha": #"{"uuid":"2"}"#]), id: nil)
        let all = board([line(0, session("a", "começou", start)), step, old, step, old])
        expect(all.sessions["a"]?.lines.count == 2, "\(all.sessions["a"]?.lines.count ?? -1)")
    }),
    ("late events take their place: an old step or start changes nothing newer", {
        let all = board([line(0, session("a", "começou", start)), line(5, session("a", "passo", ["passo": "new"])), line(3, session("a", "passo", ["passo": "old"]), wait: 400),
                         line(8, session("a", "terminou", ["precisa_de_voce": []])), line(7, session("a", "passo", ["passo": "late"]), wait: 400),
                         line(6, session("a", "começou", start), wait: 400)])
        expect(all.sessions["a"]?.lastStep == "late" && all.sessions["a"]?.state == .done && all.sessions["a"]?.started == at(0), "\(all.sessions["a"]!)")
        let only = board([line(5, session("b", "passo", ["passo": "new"])), line(3, session("b", "passo", ["passo": "old"]))])
        expect(only.sessions["b"]?.lastStep == "new" && only.sessions["b"]?.state == .running, "a session whose start never came")
    }),
    ("a session taken up again runs on the same line", {
        let all = board([line(0, session("a", "começou", start)), line(5, session("a", "falhou", ["rc": 1])), line(20, session("a", "começou", start)),
                         line(21, session("a", "passo", ["passo": "de novo"]))])
        expect(all.sessions.count == 1 && all.sessions["a"]?.state == .running && all.sessions["a"]?.ended == nil && all.groups(at(22))[0].running == 1)
    }),
    ("an end that never came: gone at three hours; no new step for ten minutes: quiet", {
        let all = board([line(0, session("a", "começou", start)), line(1, session("a", "passo", ["passo": "Bash: make"]))])
        let one = all.sessions["a"]!
        expect(!one.isQuiet(at(10)) && one.isQuiet(at(11)) && !one.isQuiet(at(181)))
        expect(!all.groups(at(179)).isEmpty && all.groups(at(181))[0].sessions.isEmpty)
    }),
    ("a tool's result keeps the step on the line and joins the conversation", {
        let all = board([line(1, session("a", "passo", ["passo": "Bash: make", "linha": "{}"])), line(2, session("a", "resultado", ["linha": "{}"]))])
        expect(all.sessions["a"]?.lastStep == "Bash: make" && all.sessions["a"]?.lines.count == 2 && all.sessions["a"]?.lastStepAt == at(2))
    }),
    ("the wait and the network, and a clock ahead is never negative", {
        let all = board([line(1, session("a", "passo", ["passo": "x"]), wait: 420, network: 2)])
        expect(all.sessions["a"]?.delay == BotDelay(wait: 420, network: 2), "\(all.sessions["a"]!.delay)")
        let ahead = board([line(1, session("a", "passo", ["passo": "x"]), wait: 0, network: -8)])
        expect(ahead.sessions["a"]?.delay == BotDelay())
    }),
    ("the delivery: the report that names the session, else the first after its end, said as such", {
        let ends = [line(0, session("a", "começou", start)), line(5, session("a", "terminou", ["precisa_de_voce": []]))]
        let named = board(ends + [line(6, command("vez acme --seguir", "MANDE", "outro", sessions: ["z"])), line(7, command("vez acme --seguir", "MANDE", "APP-18: ok", sessions: ["a"]))])
        let found = named.delivery(of: named.sessions["a"]!)
        expect(found?.exact == true && found?.entry.value.text == "APP-18: ok")
        let unnamed = board(ends + [line(4, command("vez acme", "MANDE", "antes")), line(6, command("explicar acme APP-18", "MANDE", "não é entrega")), line(7, command("vez acme", "MANDE", "depois"))])
        let guess = unnamed.delivery(of: unnamed.sessions["a"]!)
        expect(guess?.exact == false && guess?.entry.value.text == "depois", "\(String(describing: guess))")
        expect(named.commands.map(\.value.isDelivery) == [true, true] && board([line(1, command("vez acme", "FIM", ""))]).commands[0].value.isDelivery == false)
    }),
    ("the first real event's shape (no id, no repository) is a command; what is broken or unknown is skipped", {
        let real = line(39, command("explicar acme APP-18", "MANDE", "Tarefa APP-18: Em andamento"), repository: nil, id: nil)
        expect(board([real]).commands.first?.value.verb == "explicar")
        expect(board(["{", "[]", #"{"tipo":"robo"}"#, line(1, ["tipo": "outro"]), line(1, session("", "passo")), line(1, session("a", "novo estado"))]).sessions.isEmpty)
    }),
    ("the bot stays with nothing running, under the repository its company has, with the last thing handed to it", {
        let asked = line(9, command("explicar acme 33", "MANDE", "Tarefa 33"), repository: nil)
        let all = board([line(0, session("a", "começou", start)), line(5, session("a", "terminou", ["precisa_de_voce": []])), line(6, command("vez acme --seguir", "MANDE", "ok", sessions: ["a"])),
                         line(7, command("vez acme", "FIM", "nada")), asked])
        let group = all.groups(at(600))
        expect(group.count == 1 && group[0].repository == "acme/portfolio" && group[0].sessions.isEmpty && group[0].account == ".claude-acme", "\(group)")
        expect(group[0].last?.ask == "explicar 33" && BotWords.last(group[0].last, now: at(10)) == "Entregou " + BotWords.clock(at(9)) + " · explicar", BotWords.last(group[0].last, now: at(10)))
        expect(all.replies(of: "Alfa").map(\.title) == ["Relatório da rodada", "explicar 33"], "no FIM among them: \(all.replies(of: "Alfa").map(\.title))")
    }),
    ("events from before the robot said its repository take the company's", {
        let all = board([line(0, session("a", "começou", start), repository: nil), line(1, command("vez acme", "FIM", ""))])
        expect(all.groups(at(2))[0].repository == "acme/portfolio")
    }),
]

let fileChecks: [(name: String, body: Checks.Body)] = [
    ("only what the file grew is read; a line cut in half waits for its end", {
        let path = temporary() + "/log.jsonl"
        FileManager.default.createFile(atPath: path, contents: Data())
        let log = BotLog(path: path)
        expect(!log.readNew())
        append([line(0, session("a", "começou", start))], to: path)
        expect(log.readNew() && log.board.sessions.count == 1 && !log.readNew())
        let whole = Data((line(1, session("a", "passo", ["passo": "é aqui", "linha": #"{"uuid":"1","type":"assistant"}"#])) + "\n").utf8)
        let handle = FileHandle(forWritingAtPath: path)!
        handle.seekToEndOfFile()
        handle.write(whole.prefix(60))
        expect(!log.readNew())
        handle.write(whole.dropFirst(60))
        expect(log.readNew() && log.board.sessions["a"]?.lastStep == "é aqui")
        let lines = BotLog.conversation(log.board.sessions["a"]!.lines.map(\.span), in: path)
        expect(lines == [.line(Data(#"{"uuid":"1","type":"assistant"}"#.utf8))], "\(lines)")
    }),
    ("the receiver's cleanup swaps the file: read again, with the lines where they are now", {
        let path = temporary() + "/log.jsonl"
        let old = line(0, session("velha", "começou", start)), new = line(9, session("a", "passo", ["passo": "x", "linha": #"{"uuid":"9"}"#]))
        FileManager.default.createFile(atPath: path, contents: Data((old + "\n" + new + "\n").utf8))
        let log = BotLog(path: path)
        expect(log.readNew() && log.board.sessions.count == 2)
        try! Data((new + "\n").utf8).write(to: URL(fileURLWithPath: path), options: .atomic)
        expect(log.readNew() && log.board.sessions.keys.sorted() == ["a"])
        expect(BotLog.conversation(log.board.sessions["a"]!.lines.map(\.span), in: path) == [.line(Data(#"{"uuid":"9"}"#.utf8))])
    }),
    ("many long lines are read across the pieces", {
        let path = temporary() + "/log.jsonl", long = String(repeating: "x", count: 59_000)
        let lines = (0..<40).map { line(Double($0), session("a", "passo", ["passo": "p\($0)", "linha": #"{"uuid":"\#($0)","t":"\#(long)"}"#])) }
        FileManager.default.createFile(atPath: path, contents: Data((lines.joined(separator: "\n") + "\n").utf8))
        let log = BotLog(path: path)
        expect(log.readNew() && log.board.sessions["a"]?.lines.count == 40 && log.board.sessions["a"]?.lastStep == "p39")
        expect(BotLog.conversation(log.board.sessions["a"]!.lines.map(\.span), in: path).filter { if case .line(let data) = $0 { data.count > 59_000 } else { false } }.count == 40)
    }),
    ("read only while watched: a new event tells, a swapped file is followed, stopped is silent", {
        let path = temporary() + "/log.jsonl"
        FileManager.default.createFile(atPath: path, contents: Data())
        let controller = BotsController(path: path)
        append([line(0, session("a", "começou", start))], to: path)
        expect(!controller.isWatching && controller.board.sessions.isEmpty)
        var told = 0
        let token = controller.watch { told += 1 }
        expect(await eventually { controller.board.sessions.count == 1 }, "the first read")
        append([line(1, session("b", "começou", start))], to: path)
        expect(await eventually { controller.board.sessions.count == 2 }, "grew")
        try! Data((line(2, session("c", "começou", start)) + "\n").utf8).write(to: URL(fileURLWithPath: path), options: .atomic)
        expect(await eventually { controller.board.sessions.keys.sorted() == ["c"] }, "swapped: \(controller.board.sessions.keys)")
        append([line(3, session("d", "começou", start))], to: path)
        expect(await eventually { controller.board.sessions.count == 2 }, "the new file is watched")
        controller.stop(token)
        let before = told
        append([line(4, session("e", "começou", start))], to: path)
        try? await Task.sleep(nanoseconds: 300_000_000)
        expect(!controller.isWatching && told == before && controller.board.sessions.count == 2, "nothing read with no one watching")
    }),
    ("no receiver's file: nothing, and no error", {
        let controller = BotsController(path: temporary() + "/none.jsonl")
        let token = controller.watch {}
        expect(await eventually { controller.isRead } && controller.board.groups(at(0)).isEmpty)
        controller.stop(token)
        expect(!controller.isWatching)
    }),
    ("the repository of a folder, of a worktree, and none", {
        let folder = temporary()
        try! FileManager.default.createDirectory(atPath: folder + "/repo/.git/worktrees/kite", withIntermediateDirectories: true)
        try! "[core]\n\turl = no\n[remote \"upstream\"]\n\turl = https://github.com/x/y\n[remote \"origin\"]\n\turl = https://github.com/Owner/Web.git\n"
            .write(toFile: folder + "/repo/.git/config", atomically: true, encoding: .utf8)
        try! FileManager.default.createDirectory(atPath: folder + "/kite", withIntermediateDirectories: true)
        try! "gitdir: \(folder)/repo/.git/worktrees/kite\n".write(toFile: folder + "/kite/.git", atomically: true, encoding: .utf8)
        expect(BotRepository.of(folder + "/repo") == "owner/web", "\(BotRepository.of(folder + "/repo") ?? "nil")")
        expect(BotRepository.of(folder + "/kite") == "owner/web")
        expect(BotRepository.of(folder) == nil)
        expect(BotRepository.slug("git@github.com:acme/portfolio.git") == "acme/portfolio" && BotRepository.slug("host-alias:Owner/tool") == "owner/tool")
    }),
]

exit(await Checks.run(clearChecks + modelChecks + fileChecks + timelineChecks + stripChecks + pageChecks + auditChecks))
