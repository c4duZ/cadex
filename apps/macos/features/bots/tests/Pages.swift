import AppKit
import Checks
@testable import Bots
import Strings
import UILooks

// The bots' timeline and the pages (docs/spec/bots.md): rounds, places, delays, what each one says.

@MainActor func call(_ minutes: Double, _ routine: String = "espera as sessões") -> String {
    line(minutes, ["tipo": "robo", "evento": "a rotina do bot chamou o robô", "origem": "aviso", "rotina": routine])
}

@MainActor func received(_ minutes: Double, _ answered: Double, _ words: String, _ word: String, _ text: String = "", sessions: [String]? = nil) -> String {
    var fields = command(words, word, text, sessions: sessions)
    fields["recebido_em"] = stamp(at(minutes))
    return line(answered, fields)
}

/// A round: two sessions together, then a third in a place that got free, then the report.
@MainActor let round = [
    call(0), line(1, session("a", "começou", start)), line(2, session("b", "começou", target: "34", phase: "qa-pr", task: "APP-21", start)),
    received(0, 5, "vez acme", "DE NOVO"), line(10, session("a", "terminou", ["custo": 2.1, "precisa_de_voce": [], "resultado": "PR #35 aberto"])),
    line(12, session("c", "começou", target: "35", phase: "qa-pr", start)), line(18, session("b", "terminou", target: "34", phase: "qa-pr", task: "APP-21", ["precisa_de_voce": []])),
    line(20, session("c", "terminou", ["precisa_de_voce": ["Qual corte?"], "resultado": "ok"])),
    received(5, 23, "vez acme --seguir", "MANDE", "APP-18: correção no PR #35.\nPrecisa de você.", sessions: ["a", "b", "c"]),
]

@MainActor let timelineChecks: [(name: String, body: Checks.Body)] = [
    ("a round goes from the call to the report, and says how long the report took", {
        let rounds = board(round).rounds(of: "Alfa", now: at(30))
        expect(rounds.count == 1, "\(rounds.count)")
        expect(rounds[0].called == at(0) && rounds[0].delivered == at(23) && rounds[0].untilDelivery == 180 && rounds[0].replies.map(\.isReport) == [true])
    }),
    ("the next round is another one, first in the list; a second routine's FIM ends nothing", {
        let all = board(round + [call(40), line(41, session("d", "começou", start)), call(42, "sai: outra rotina já espera"), received(42, 42.1, "vez acme", "FIM"),
                                 line(50, session("d", "terminou", ["precisa_de_voce": []])), received(43, 51, "vez acme --seguir", "FIM"), received(90, 90, "explicar acme APP-18", "MANDE", "Tarefa")])
        let rounds = all.rounds(of: "Alfa", now: at(95))
        expect(rounds.map(\.start) == [at(90), at(40), at(0)], "\(rounds.map(\.start))")
        expect(rounds[1].closed && rounds[1].sessions.map(\.id) == ["d"] && rounds[1].delivered == nil)
        expect(all.rounds(of: "Beta", now: at(95)).isEmpty)
    }),
    ("a wait is this Mac's only when it slept through it", {
        let log = "2026-12-24 11:02:30 -0300 Sleep               \tEntering Sleep state due to 'Clamshell Sleep' 137 secs\n"
            + "2026-12-24 11:05:00 -0300 DarkWake            \tDarkWake from Deep Idle\n2026-12-24 11:05:05 -0300 Sleep               \tEntering Sleep state\n"
            + "2026-12-24 11:08:55 -0300 Wake                \tWake from Deep Idle\n"
        let sleeps = BotSleep.intervals(log)
        expect(sleeps.count == 2 && BotSleep.explains(sleeps, from: at(2), wait: 420), "\(sleeps)")
        expect(!BotSleep.explains(sleeps, from: at(20), wait: 420) && !BotSleep.explains([], from: at(2), wait: 420))
    }),
]

@MainActor
private final class FakeConversation: BotConversation {
    let view = NSView()
    var before: [BotPassage] = [], after: [BotPassage] = [], passages: [BotPassage] = []
    func frame(before: [BotPassage], after: [BotPassage]) { (self.before, self.after) = (before, after) }
    func append(_ passages: [BotPassage]) { self.passages += passages }
    func clear() { (before, after, passages) = ([], [], []) }
    func focus() {}
}

/// What a page asked the app to do.
@MainActor
private final class Asked {
    var opened: [String] = []
    var actions: BotPageActions { BotPageActions(openSession: { self.opened.append("session " + $0) }, openReply: { self.opened.append("reply " + $0) }, switchView: { self.opened.append("switch") }) }
}

private func fresh() -> UserDefaults { UserDefaults(suiteName: "cadex-bots-\(UUID().uuidString)")! }

func file(_ lines: [String]) -> String {
    let path = temporary() + "/log.jsonl"
    FileManager.default.createFile(atPath: path, contents: Data((lines.joined(separator: "\n") + "\n").utf8))
    return path
}

@MainActor
private func picture(_ view: NSView, _ name: String, height: CGFloat = 640) {
    view.frame = NSRect(x: 0, y: 0, width: 1000, height: height)
    let window = NSWindow(contentRect: view.frame, styleMask: [.borderless], backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    window.contentView = view
    view.layoutSubtreeIfNeeded()
    guard let folder = ProcessInfo.processInfo.environment["CADEX_SNAPSHOT_DIR"], let image = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
    view.cacheDisplay(in: view.bounds, to: image)
    try? image.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: folder + "/bots-\(name).png"))
}

/// A week of made-up work up to the page's own clock.
@MainActor private func week() -> [String] {
    let t = Date().timeIntervalSince(base) / 60
    var lines: [String] = []
    func ran(_ id: String, _ from: Double, _ length: Double, _ task: String, _ phase: String, _ end: [String: Any] = ["precisa_de_voce": [], "resultado": "Tudo certo, com os testes verdes."], state: String = "terminou") {
        lines.append(line(from, session(id, "começou", target: task, phase: phase, task: task, start)))
        lines.append(line(from + length, session(id, state, target: task, phase: phase, task: task, end)))
    }
    for day in [5.0, 3, 2] {
        let from = t - day * 1440
        lines.append(call(from))
        ran("t\(day)", from + 1, 3, "APP-21", "triage")
        ran("l\(day)", from + 1.5, 26, "APP-18", "loop-akt")
        ran("q\(day)", from + 5, 9, "APP-30", "qa-pr", day == 3 ? ["rc": 1, "resultado": "A CI não respondeu."] : ["precisa_de_voce": ["Precisa de você: qual corte da foto?"], "resultado": "ok"], state: day == 3 ? "falhou" : "terminou")
        lines.append(received(from, from + 34, "vez acme", "MANDE", "APP-18: pronta, custou US$ 1.4974630999999998.", sessions: ["l\(day)"]))
    }
    lines.append(received(t - 200, t - 199.9, "explicar acme 33", "MANDE", "A **tarefa 33** troca a foto da capa."))
    lines += [call(t - 13), line(t - 12, session("r1", "começou", target: "APP-40", phase: "loop-akt", task: "APP-40", start)), line(t - 9, session("r2", "começou", target: "APP-41", phase: "qa-audit", task: "APP-41", start)),
              line(t - 1, session("r1", "passo", target: "APP-40", phase: "loop-akt", task: "APP-40", ["passo": "Bash: make check"])), line(t - 1, session("r2", "passo", target: "APP-41", phase: "qa-audit", task: "APP-41", ["passo": "Lendo o comentário do QA"]))]
    return lines
}

@MainActor let pageChecks: [(name: String, body: Checks.Body)] = [
    ("the conversation: what was asked, the parts in order, then live; its end once", {
        let result = #"{"type":"assistant","uuid":"9","message":{"content":[{"type":"text","text":"Tudo certo."}]}}"#
        let path = file([call(0), line(1, session("a", "começou", start)), line(2, session("a", "passo", ["passo": "Read: x", "linha": #"{"uuid":"1"}"#])), line(3, session("a", "passo", ["passo": "Write: big"]))])
        let controller = BotsController(path: path), drawn = FakeConversation()
        let page = BotSessionDocument(session: "a", controller: controller, conversation: drawn, accountName: { $0 == ".claude-acme" ? "Acme" : $0 }, openBot: { _ in }) { [] }
        expect(await eventually { drawn.passages.count == 2 }, "\(drawn.passages)")
        expect(drawn.passages == [.line(Data(#"{"uuid":"1"}"#.utf8)), .step("Write: big")])
        page.refresh(now: at(4))
        expect(page.title == "APP-18 · loop-akt" && page.headSaid[0].contains("conta Acme") && page.headSaid[0].contains("ao vivo") && !page.headSaid[0].contains("atraso"), "\(page.headSaid)")
        expect(drawn.before == [.prompt("/loop-akt APP-18")] && drawn.after.isEmpty, "\(drawn.before)")
        append([line(5, session("a", "passo", ["passo": "Tudo certo.", "linha": result])), line(6, session("a", "terminou", ["custo": 1.5, "precisa_de_voce": [], "resultado": "Tudo certo."]))], to: path)
        expect(await eventually { drawn.passages.count == 3 && drawn.after.isEmpty }, "said once: \(drawn.after)")
        expect(page.headSaid[0].contains("US$ 1,50") && page.headSaid[0].contains("terminou"), "\(page.headSaid)")
        append([received(5, 8, "vez acme --seguir", "MANDE", "APP-18: pronta.", sessions: ["a"])], to: path)
        expect(await eventually { page.headSaid[0].contains("entregue ao Alfa às " + BotWords.clock(at(8))) }, "\(page.headSaid)")
        page.close()
        expect(!controller.isWatching && drawn.passages.isEmpty)
    }),
    ("an end its last words do not say is written after them, with what it needs, and the delay only when there was one", {
        let path = file([line(1, session("a", "começou", start)), line(2, session("a", "passo", ["passo": "x"]), wait: 420),
                         line(6, session("a", "terminou", ["precisa_de_voce": ["Qual corte?"], "resultado": "Custou US$ 1.4974630999999998."]))])
        let controller = BotsController(path: path), drawn = FakeConversation()
        let page = BotSessionDocument(session: "a", controller: controller, conversation: drawn, accountName: { $0 }, openBot: { _ in }) { [DateInterval(start: at(2), end: at(9))] }
        expect(await eventually { drawn.after == [.reply("Custou US$ 1,50.\n\nPrecisa de você: Qual corte?")] }, "\(drawn.after)")
        expect(await eventually { page.headSaid[0].contains("até 7 min de atraso, este Mac dormia") }, "\(page.headSaid)")
        page.close()
    }),
    ("the file swapped under an open conversation: read again, nothing twice", {
        let keep = [line(1, session("a", "começou", start)), line(2, session("a", "passo", ["passo": "one"]))]
        let path = file([line(0, session("velha", "começou", start))] + keep)
        let controller = BotsController(path: path), drawn = FakeConversation()
        let page = BotSessionDocument(session: "a", controller: controller, conversation: drawn, accountName: { $0 }, openBot: { _ in }) { [] }
        expect(await eventually { drawn.passages == [.step("one")] })
        try! Data((keep.joined(separator: "\n") + "\n").utf8).write(to: URL(fileURLWithPath: path), options: .atomic)
        expect(await eventually { controller.board.sessions.count == 1 })
        append([line(3, session("a", "passo", ["passo": "two"]))], to: path)
        expect(await eventually { drawn.passages == [.step("one"), .step("two")] }, "\(drawn.passages)")
        page.close()
    }),
    ("a report opens whole, as a conversation, and says how late it was", {
        let controller = BotsController(path: file(round)), token = controller.watch {}
        expect(await eventually { controller.isRead })
        let drawn = FakeConversation(), id = controller.board.replies(of: "Alfa")[0].id
        let page = BotReplyDocument(reply: id, controller: controller, conversation: drawn) { _ in }
        expect(drawn.before == [.prompt("vez")] && drawn.after == [.reply("APP-18: correção no PR #35.\nPrecisa de você.")], "\(drawn.before) \(drawn.after)")
        expect(page.title == "Relatório da rodada" && page.bot == "Alfa" && page.headSaid[0].contains("3 min depois da última sessão"), "\(page.headSaid)")
        page.close()
        controller.stop(token)
        expect(!controller.isWatching)
    }),
    ("the page opens at the newest of the timeline, a day takes there, and the place stays", {
        let controller = BotsController(path: file(week())), asked = Asked()
        let page = BotTimelineDocument(bot: "Alfa", controller: controller, actions: asked.actions, defaults: fresh())
        expect(await eventually { page.timeline.strip.strip?.blocks.count == 5 }, "\(page.timeline.strip.strip?.blocks.map(\.title) ?? [])")
        picture(page.view, "timeline")
        let clip = page.timeline.scroll.contentView
        expect(abs(clip.bounds.maxX - page.timeline.strip.frame.width) < 1 && page.timeline.days.lit.contains(6), "\(clip.bounds) \(page.timeline.strip.frame) \(page.timeline.days.lit)")
        expect(page.headSaid[0].hasPrefix("2 de 4 rodando agora"), "\(page.headSaid)")
        page.timeline.go(toDay: 1)
        let there = clip.bounds.minX
        expect(page.timeline.days.lit.contains(1) && there < 200, "\(there) \(page.timeline.days.lit)")
        picture(page.view, "timeline-day")
        page.refresh(now: Date().addingTimeInterval(60))
        expect(abs(clip.bounds.minX - there) < 1, "a bar that grows moves nothing: \(clip.bounds.minX)")
        page.close()
        expect(!controller.isWatching)
    }),
    ("the list: what runs, then each round with its report; the way chosen is the next page's too", {
        let controller = BotsController(path: file(week())), asked = Asked(), defaults = fresh()
        let page = BotTimelineDocument(bot: "Alfa", controller: controller, actions: asked.actions, defaults: defaults)
        page.switchView()
        expect(await eventually { !page.list.items.isEmpty })
        picture(page.view, "list")
        let words = page.list.items.map { item in switch item { case .heading(let words): words; case .row(let row): row.name } }
        expect(Array(words.prefix(5)) == ["Rodando agora", "APP-41", "APP-40", words[3], "explicar 33"], "\(words)")
        expect(Array(words[6...9]) == ["Relatório da rodada", "APP-30", "APP-18", "APP-21"], "\(words)")
        page.close()
        expect(BotTimelineDocument(bot: "Alfa", controller: controller, actions: asked.actions, defaults: defaults).shown == .list)
    }),
    ("with no file the page says so", {
        let page = BotTimelineDocument(bot: "Alfa", controller: BotsController(path: temporary() + "/none"), actions: Asked().actions, defaults: fresh())
        expect(await eventually { page.noteSaid == "Nada do robô chegou ainda." }, "\(page.noteSaid ?? "")")
        page.close()
    }),
    ("a bot's page is found by its own name, from the third letter", {
        let controller = BotsController(path: file(round)), token = controller.watch {}, source = BotSource(.names, controller: controller) { _ in }
        expect(await eventually { controller.isRead })
        expect(source.items("alf").map(\.title) == ["Linha do tempo: Alfa"] && source.items("ÁLFA").count == 1 && source.items("al").isEmpty && source.items("linha").isEmpty)
        expect(BotSource(.replies, controller: controller) { _ in }.items("").map(\.title) == ["Relatório da rodada"])
        controller.stop(token)
    }),
    ("⌘K lists the sessions, the newest first, and the bots, with nothing running", {
        let controller = BotsController(path: file(round)), sessions = BotSource(.sessions, controller: controller) { _ in }, bots = BotSource(.bots, controller: controller) { _ in }
        var rows: [String] = []
        sessions.search("") { items, _ in rows = items.map(\.title) }
        expect(await eventually { rows == ["APP-18 · PR #35 · qa-pr", "APP-21 · PR #34 · qa-pr", "APP-18 · loop-akt"] }, "\(rows)")
        expect(bots.items("alf").map(\.id) == ["Alfa"] && sessions.items("app-21").map(\.id) == ["b"])
        sessions.stop()
        expect(!controller.isWatching)
    }),
]
