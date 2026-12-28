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
        expect(rounds.count == 1 && rounds[0].sessions.map(\.id) == ["a", "b"] && rounds[0].delivered == at(31) && rounds[0].called == at(0), "\(rounds.map { ($0.start, $0.sessions.map(\.id)) })")
        let waiter = board([call(0), received(0, 1, "vez acme", "FIM"), received(9, 9, "vez acme", "FIM")]).rounds(of: "Alfa", now: at(10))
        expect(waiter.count == 2 && waiter[1].closed, "the FIM of who waits ends it")
    }),
    ("what was asked is of this session's own task, by what the robot answered; never a refused one", {
        let all = board([received(0, 0.1, #"pedido acme APP-7 "pode mesclar""#, "FIM", "vou rodar /loop-akt APP-7: pronta\npara cancelar antes de começar: cancelar acme APP-7"),
                         received(1, 1.1, "pedido acme APP-7 de novo", "MANDE", "recusado: vou rodar /loop-akt APP-7"),
                         began(2, "a", target: "APP-7", reason: "pedido no chat"), began(16, "b", target: "APP-21", reason: "etiqueta nova"), began(17, "c", target: "APP-9", reason: "pedido no chat")])
        expect(all.request(of: all.sessions["a"]!)?.value.line == #"pedido acme APP-7 "pode mesclar""#)
        expect(all.request(of: all.sessions["b"]!) == nil && all.request(of: all.sessions["c"]!) == nil)
    }),
    ("a session taken up again: its lines once, both times told, the old report only of the old time", {
        let all = resumed(), one = all.sessions["a"]!
        expect(one.lines.count == 4 && one.lastStep == "p3", "\(one.lines.count) \(one.lastStep)")
        expect(all.delivery(of: one) == nil && all.delivery(of: one.earlier[0])?.entry.value.text == "a caiu")
        let rounds = all.rounds(of: "Alfa", now: at(63))
        expect(rounds.count == 2 && rounds[1].sessions[0].state == .failed && rounds[0].sessions[0].state == .running, "\(rounds.count)")
        let done = resumed([ended(70, "a", "terminou", "pronto"), received(61, 71, "vez acme", "MANDE", "a pronta", sessions: ["a"])])
        let after = BotTexts.after(done.sessions["a"]!, said: "pronto")
        expect(after == [.reply("**1ª vez: falhou às \(BotWords.clock(at(60)))**\n\ncaiu")], "\(after)")
    }),
    ("the time until the report is told apart: the Grok that did not come back, or the robot at work", {
        @MainActor func gap(_ back: Double) -> BotRound {
            board([call(0), began(1, "a"), ended(10, "a"), received(0, 12, "vez acme", "DE NOVO"), received(back, 36, "vez acme --seguir", "MANDE", "r", sessions: ["a"])]).rounds(of: "Alfa", now: at(40))[0]
        }
        let grok = gap(35), robot = gap(12)
        expect(grok.untilDelivery == 26 * 60 && grok.grokDelay == 23 * 60 && robot.untilDelivery == 26 * 60 && robot.grokDelay == 0, "\(String(describing: grok.grokDelay))")
        expect(BotWords.late(grok) == "26 min depois da última sessão (o Grok 23 min, o robô 3 min)", BotWords.late(grok))
        expect(BotWords.late(robot) == "26 min depois da última sessão, tempo do robô", BotWords.late(robot))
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
        expect(rounds.count == 1 && !rounds[0].closed && rounds[0].called == at(0.1), "\(rounds.count)")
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
        expect(lost.grokDelay == nil && !BotWords.late(lost).contains("("), BotWords.late(lost))
    }),
    ("after a session taken up again catches up, a big step with old words is a new one", {
        let all = resumed([line(63, session("a", "passo", ["passo": "Write: big"]))])
        expect(all.sessions["a"]?.lines.count == 5 && all.sessions["a"]?.lastStepAt == at(63), "\(all.sessions["a"]?.lines.count ?? 0)")
    }),
    ("a hostile number or date draws a page of the usual size", {
        let far = line(2, session("c", "começou", start)).replacingOccurrences(of: stamp(at(2)), with: "9001-01-01T00:00:00Z")
        let all = board([line(1, session("b", "começou", start)).replacingOccurrences(of: stamp(at(1)), with: "0001-01-01T00:00:00Z"), far, began(0, "a", limit: 2_000_000_000)])
        expect(all.limit(of: "Alfa") == BotEvent.mostPlaces)
        let strip = BotStrip(all.activities(of: "Alfa", now: at(2)), now: at(2)) { _, _ in 100 }
        expect(strip.blocks.count == 1 && strip.blocks[0].bars.count == 1 && strip.width < 1000, "\(strip.blocks.count) \(strip.width)")
        expect(!all.list(of: "Alfa", now: at(2)).isEmpty)
    }),
    ("a step moves nothing on the page: no new line, the same timeline", {
        let t = (Date().timeIntervalSince(base) / 60).rounded(.down)
        let path = file([call(t - 9), began(t - 8, "y"), ended(t - 7, "y"), call(t - 4), began(t - 3, "z"), line(t - 2, session("z", "passo", ["passo": "one"]))])
        let log = BotLog(path: path), now = Date()
        expect(log.readNew())
        let before = log.board.activities(of: "Alfa", now: now)
        append([line(t - 1, session("z", "passo", ["passo": "two"]))], to: path)
        expect(log.readNew() && log.board.sessions["z"]?.lastStep == "two" && log.board.activities(of: "Alfa", now: now) == before)
    }),
    ("7 days of a busy bot are worked out without holding the app", {
        // The owner's file on 2026-12-28 (843 commands, 649 calls): 402 ms per round of work, twice per refresh.
        let days = board((0..<800).flatMap { n in
            let t = Double(n) * 10
            return [call(t, n % 2 == 0 ? leaves : "espera as sessões"), received(t, t + 0.1, "vez acme --espera 600 --formato texto", "FIM")]
        })
        let start = Date()
        _ = days.rounds(of: "Alfa", now: at(8001))
        let took = Date().timeIntervalSince(start)
        expect(took < 0.25, "\(took) s")
        let told = board([received(0, 1, "vez acme", "MANDE", "r"), received(2, 3, "explicar acme 33", "FIM", "x"), received(4, 5, "vez acme", "FIM")])
        expect(told.lastReply(of: "Alfa") == told.replies(of: "Alfa").last && told.lastReply(of: "Alfa")?.ask == "explicar 33" && told.lastReply(of: "Beta") == nil)
    }),
]
