import AppKit
import Checks
@testable import Bots
import Strings

// What an independent review found on 2026-12-24: sequences the robot makes on an ordinary day
// (esteira.py b95dc04: cmd_vez, cmd_pedido, AoVivo, vigia_da_rotina) that the timeline told wrong.

@MainActor private func ended(_ minutes: Double, _ id: String, _ state: String = "terminou", target: String = "APP-18", _ result: String = "ok", wait: Double = 0) -> String {
    line(minutes, session(id, state, target: target, task: target, ["precisa_de_voce": [], "resultado": result]), wait: wait)
}
@MainActor private func began(_ minutes: Double, _ id: String, target: String = "APP-18", reason: String = "aviso", limit: Int = 4) -> String {
    line(minutes, session(id, "começou", target: target, task: target, ["motivo": reason, "paralelo_max": limit]))
}
private let leaves = "sai: outra rotina já espera"

@MainActor private func resumed(_ more: [String] = []) -> BotBoard {
    func step(_ minutes: Double, _ uuid: String) -> String { line(minutes, session("a", "passo", ["passo": "p" + uuid, "linha": #"{"input":{"uuid":"same"},"uuid":"\#(uuid)"}"#])) }
    let big = session("a", "passo", ["passo": "Write: big"])
    return board([call(0), began(1, "a"), step(2, "1"), step(3, "2"), line(4, big), ended(60, "a", "falhou", "caiu"), received(12, 60.5, "vez acme --seguir", "MANDE", "a caiu", sessions: ["a"]),
                  call(61), began(61, "a"), step(61.1, "1"), step(61.1, "2"), line(61.1, big), step(62, "3")] + more)
}

@MainActor let auditChecks: [(name: String, body: Checks.Body)] = [
    ("a routine that only tells and leaves closes nothing, with no session running", {
        let all = board([call(0), call(0.5, leaves), received(0.5, 0.6, "vez acme", "FIM"), began(1, "a"), received(0, 12, "vez acme", "DE NOVO"), ended(20, "a"),
                         call(21, leaves), received(21, 21.1, "vez acme", "FIM"), began(22, "b", target: "APP-2"), ended(30, "b", target: "APP-2"),
                         received(12.1, 31, "vez acme --seguir", "MANDE", "tudo", sessions: ["a", "b"])])
        let rounds = all.rounds(of: "Alfa", now: at(40))
        expect(rounds.count == 1 && rounds[0].sessions.map(\.id) == ["a", "b"] && rounds[0].delivered == at(31) && rounds[0].untilFirst == 60, "\(rounds.map { ($0.start, $0.sessions.map(\.id)) })")
        let waiter = board([call(0), received(0, 1, "vez acme", "FIM"), received(9, 9, "vez acme", "FIM")]).rounds(of: "Alfa", now: at(10))
        expect(waiter.count == 2 && waiter[1].closed, "the FIM of who waits ends it")
    }),
    ("what was asked is of this session's own task, by what the robot answered; never a refused one", {
        let all = board([received(0, 0.1, #"pedido acme APP-7 "pode mesclar""#, "FIM", "vou rodar /loop-akt APP-7: pronta\npara cancelar antes de começar: cancelar acme APP-7"),
                         received(1, 1.1, "pedido acme APP-7 de novo", "MANDE", "recusado: vou rodar /loop-akt APP-7"),
                         began(2, "a", target: "APP-7", reason: "pedido no chat"), began(16, "b", target: "APP-21", reason: "etiqueta nova"), began(17, "c", target: "APP-9", reason: "pedido no chat")])
        expect(all.ask(of: all.sessions["a"]!)?.line == #"pedido acme APP-7 "pode mesclar""#, "\(String(describing: all.ask(of: all.sessions["a"]!)))")
        expect(all.ask(of: all.sessions["b"]!) == nil && all.ask(of: all.sessions["c"]!) == nil)
        let before = BotTexts.before(all.sessions["b"]!, ask: nil, why: all.why(all.sessions["b"]!, ask: nil), now: at(20)).string
        expect(before.contains("etiqueta nova") && !before.contains("mesclar"), before)
    }),
    ("a session taken up again: its lines once, both times told, the old report only of the old time", {
        let all = resumed(), one = all.sessions["a"]!
        expect(one.lines.count == 4 && one.lastStep == "p3", "\(one.lines.count) \(one.lastStep)")
        expect(all.delivery(of: one) == nil && all.delivery(of: one.earlier[0])?.entry.value.text == "a caiu")
        let rounds = all.rounds(of: "Alfa", now: at(63))
        expect(rounds.count == 2 && rounds[1].untilFirst == 60 && rounds[1].sessions[0].state == .failed && rounds[0].sessions[0].state == .running && rounds[0].untilFirst == 0, "\(rounds.map(\.untilFirst))")
        expect(Set(rounds.flatMap(\.rows).map(\.id)).count == rounds.flatMap(\.rows).count)
        let done = resumed([ended(70, "a", "terminou", "pronto"), received(61, 71, "vez acme", "MANDE", "a pronta", sessions: ["a"])])
        let after = BotTexts.after(done.sessions["a"]!, board: done, now: at(80)).string
        expect(after.contains("caiu") && after.contains("a caiu") && after.contains("pronto") && after.contains("a pronta"), after)
    }),
    ("the time until the report is told apart: the Grok that did not come back, or the robot at work", {
        @MainActor func gap(_ back: Double) -> BotRound {
            board([call(0), began(1, "a"), ended(10, "a"), received(0, 12, "vez acme", "DE NOVO"), received(back, 36, "vez acme --seguir", "MANDE", "r", sessions: ["a"])]).rounds(of: "Alfa", now: at(40))[0]
        }
        let grok = gap(35), robot = gap(12)
        expect(grok.untilDelivery == 26 * 60 && grok.grokDelay == 23 * 60 && robot.untilDelivery == 26 * 60 && robot.grokDelay == 0, "\(String(describing: grok.grokDelay))")
        expect(BotWords.summary(grok, now: at(40)).contains("23 min") && BotWords.summary(grok, now: at(40)).contains("3 min"))
        expect(BotWords.summary(grok, now: at(40)) != BotWords.summary(robot, now: at(40)))
        expect(grok.rows.last?.back == 23 * 60, "\(String(describing: grok.rows.last))")
    }),
    ("a routine the Grok cut: the next one's report closes the same round", {
        let fell = [call(0), began(1, "a"), received(0, 12, "vez acme", "DE NOVO"), ended(20, "a"), call(30), began(31, "b", target: "APP-2"), ended(35, "b", target: "APP-2")]
        let rounds = board(fell + [received(30, 36, "vez acme", "MANDE", "r", sessions: ["a", "b"])]).rounds(of: "Alfa", now: at(40))
        expect(rounds.count == 1 && rounds[0].sessions.map(\.id) == ["a", "b"] && rounds[0].called == at(0) && rounds[0].delivered == at(36), "\(rounds.count)")
        expect(board(fell + [received(30, 36, "vez acme", "MANDE", "r", sessions: ["b"])]).rounds(of: "Alfa", now: at(40)).count == 2, "a report that names none of it is another round")
        let thrice = [call(0), began(1, "a"), ended(2, "a"), call(10), call(20), received(20, 21, "vez acme", "MANDE", "r", sessions: ["a"])]
        expect(board(thrice).rounds(of: "Alfa", now: at(40)).count == 1)
    }),
    ("a question asked hours before is not the round that comes after it", {
        let rounds = board([received(0, 0, "explicar acme APP-18", "MANDE", "Tarefa"), received(300, 300, "pedido acme APP-18 vai", "DE NOVO", "vou rodar /loop-akt APP-18: x"),
                            began(301, "a", reason: "pedido no chat")]).rounds(of: "Alfa", now: at(302))
        expect(rounds.map(\.start) == [at(300), at(0)], "\(rounds.map(\.start))")
    }),
    ("in a burst the routine that came first may be the one that leaves: its FIM closes nothing", {
        let rounds = board([call(0.1), call(0.2, leaves), received(0, 0.25, "vez acme", "FIM"), began(1, "a"), ended(5, "a"), received(0.05, 6, "vez acme", "MANDE", "r", sessions: ["a"])]).rounds(of: "Alfa", now: at(9))
        expect(rounds.count == 1 && !rounds[0].closed && rounds[0].untilFirst == 54, "\(rounds.count) \(String(describing: rounds.first?.untilFirst))")
    }),
    ("the Grok that never came back is the slow one; what no event tells blames no one", {
        let told = [call(0), began(1, "a"), received(0, 12, "vez acme", "DE NOVO"), ended(14, "a")]
        let last = [call(74), received(74, 75, "vez acme", "MANDE", "r", sessions: ["a"])]
        let gone = board(told + last).rounds(of: "Alfa", now: at(80))
        expect(gone.count == 1 && gone[0].untilDelivery == 61 * 60 && gone[0].grokDelay == 3600, "\(String(describing: gone[0].grokDelay))")
        let asked = told.dropLast() + [received(20, 20.1, "pedido acme APP-18 vai", "DE NOVO", "vou rodar /loop-akt APP-18: x"), ended(40, "a"), received(20.2, 60, "vez acme --seguir", "MANDE", "r", sessions: ["a"])]
        for day in [[], [call(1440)]] {
            let round = board(asked + day).rounds(of: "Alfa", now: at(1450)).last!
            expect(round.untilDelivery == 1200 && round.grokDelay == 0, "a request took the wait: \(String(describing: round.grokDelay))")
        }
        let lost = board([told[0], told[1], told[3]] + last).rounds(of: "Alfa", now: at(80))[0]
        expect(lost.grokDelay == nil && !BotWords.summary(lost, now: at(80)).contains("("), BotWords.summary(lost, now: at(80)))
    }),
    ("what the Grok asked is of the session's own round, and the cleanup is not a request of the owner's", {
        let all = board([call(-1440), began(-1439, "y"), ended(-1430, "y"), received(-1440, -1429, "vez acme", "MANDE", "r", sessions: ["y"]),
                         received(0, 0.1, "pedido acme APP-7 vai", "DE NOVO", "vou rodar /loop-akt APP-7: x"), began(1, "a", target: "APP-7", reason: "pedido no chat"),
                         line(20, session("q", "começou", target: "35", phase: "qa-pr", ["motivo": "PR pronto"]))])
        expect(all.ask(of: all.sessions["q"]!) == nil && all.ask(of: all.sessions["a"]!)?.line == "pedido acme APP-7 vai")
        let clean = board([line(0, ["tipo": "robo", "evento": "x", "origem": "faxina", "rotina": "espera as sessões"]), line(1, session("c", "começou", target: "", phase: "clean-board", task: nil, ["motivo": "pedido no chat"])),
                           received(0, 12, "vez acme --faxina", "DE NOVO")])
        let ask = clean.ask(of: clean.sessions["c"]!)
        expect(ask?.line == "vez acme --faxina" && clean.why(clean.sessions["c"]!, ask: ask) == "faxina", "\(String(describing: ask))")
    }),
    ("after a session taken up again catches up, a big step with old words is a new one", {
        let all = resumed([line(63, session("a", "passo", ["passo": "Write: big"]))])
        expect(all.sessions["a"]?.lines.count == 5 && all.sessions["a"]?.lastStepAt == at(63), "\(all.sessions["a"]?.lines.count ?? 0)")
    }),
    ("a hostile number or date draws a page of the usual size", {
        let all = board([line(1, session("b", "começou", start)).replacingOccurrences(of: stamp(at(1)), with: "0001-01-01T00:00:00Z"), began(0, "a", limit: 2_000_000_000)])
        expect(all.limit(of: "Alfa") == BotEvent.mostPlaces)
        for span in [60, 86_400, 63_000_000_000.0] { expect(span / BotLanesView.step(span) <= 6.01, "\(span)") }
        let round = all.rounds(of: "Alfa", now: at(2))[0], view = BotLanesView(round, limit: all.limit(of: "Alfa"), sleeps: [], now: at(2)) { _ in }
        view.frame = NSRect(x: 0, y: 0, width: 800, height: 400)
        let image = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
        let before = Date()
        view.cacheDisplay(in: view.bounds, to: image)
        expect(Date().timeIntervalSince(before) < 1)
    }),
    ("a step draws no round again, and a bar still grows; a new report leaves the others as they are", {
        let path = temporary() + "/log.jsonl"
        FileManager.default.createFile(atPath: path, contents: Data())
        // By the clock of the page, which draws by itself when the file grows.
        let t = (Date().timeIntervalSince(base) / 60).rounded(.down)
        append([call(t - 9), began(t - 8, "y"), ended(t - 7, "y"), received(t - 9, t - 6, "vez acme", "MANDE", "r", sessions: ["y"]), call(t - 4), began(t - 3, "z"), line(t - 2, session("z", "passo", ["passo": "one"]))], to: path)
        let controller = BotsController(path: path)
        let page = BotTimelineDocument(bot: "Alfa", controller: controller, accountName: { $0 }, openSession: { _ in }) { [] }
        page.view.frame = NSRect(x: 0, y: 0, width: 860, height: 900)
        @MainActor func sections() -> [BotRoundSection] { page.view.subviewsDeep.compactMap { $0 as? BotRoundSection } }
        expect(await eventually { controller.isRead && sections().count == 2 })
        page.view.layoutSubtreeIfNeeded()
        let before = sections()
        append([line(t - 1, session("z", "passo", ["passo": "two"]))], to: path)
        expect(await eventually { controller.board.sessions["z"]?.lastStep == "two" })
        expect(sections().count == 2 && sections().map(ObjectIdentifier.init) == before.map(ObjectIdentifier.init), "a step")
        append([ended(t - 0.5, "z")], to: path)
        expect(await eventually { controller.board.sessions["z"]?.state == .done })
        expect(sections().count == 2 && Set(sections().map(ObjectIdentifier.init)).intersection(before.map(ObjectIdentifier.init)).count == 1, "only its own round")
        page.close()
    }),
]

private extension NSView {
    var subviewsDeep: [NSView] { subviews.flatMap { [$0] + $0.subviewsDeep } }
}
