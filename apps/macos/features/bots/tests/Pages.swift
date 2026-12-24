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
    ("a round goes from the call to the report, with the two gaps that say who was slow", {
        let rounds = board(round).rounds(of: "Alfa", now: at(30))
        expect(rounds.count == 1, "\(rounds.count)")
        expect(rounds[0].called == at(0) && rounds[0].delivered == at(23) && rounds[0].untilFirst == 60 && rounds[0].untilDelivery == 180)
        expect(rounds[0].rows.map(\.at) == rounds[0].rows.map(\.at).sorted() && rounds[0].rows.count == 9, "\(rounds[0].rows.count)")
    }),
    ("sessions that ran together take different places; a free one is used again", {
        let lanes = board(round).rounds(of: "Alfa", now: at(30))[0].lanes.map { $0.map(\.id) }
        expect(lanes == [["a", "c"], ["b"]], "\(lanes)")
    }),
    ("the next round is another one, first in the list; a second routine's FIM ends nothing", {
        let all = board(round + [call(40), line(41, session("d", "começou", start)), call(42, "sai: outra rotina já espera"), received(42, 42.1, "vez acme", "FIM"),
                                 line(50, session("d", "terminou", ["precisa_de_voce": []])), received(43, 51, "vez acme --seguir", "FIM"), received(90, 90, "explicar acme APP-18", "MANDE", "Tarefa")])
        let rounds = all.rounds(of: "Alfa", now: at(95))
        expect(rounds.map(\.start) == [at(90), at(40), at(0)], "\(rounds.map(\.start))")
        expect(rounds[1].closed && rounds[1].sessions.map(\.id) == ["d"] && rounds[1].delivered == nil && rounds[1].rows.count == 6, "\(rounds[1].rows.count)")
        expect(all.rounds(of: "Beta", now: at(95)).isEmpty)
    }),
    ("steps that came late together are one line; the wait is this Mac's only when it slept through it", {
        let late = [line(0, session("a", "começou", start)), line(2, session("a", "passo", ["passo": "x"]), wait: 420), line(4, session("a", "passo", ["passo": "y"]), wait: 300)]
        let row = board(late).rounds(of: "Alfa", now: at(10))[0].rows.last
        expect(row?.kind == .late(steps: 2, sessions: 1) && row?.at == at(2) && row?.delay.wait == 420, "\(String(describing: row))")
        let log = "2026-12-24 11:02:30 -0300 Sleep               \tEntering Sleep state due to 'Clamshell Sleep' 137 secs\n"
            + "2026-12-24 11:05:00 -0300 DarkWake            \tDarkWake from Deep Idle\n2026-12-24 11:05:05 -0300 Sleep               \tEntering Sleep state\n"
            + "2026-12-24 11:08:55 -0300 Wake                \tWake from Deep Idle\n"
        let sleeps = BotSleep.intervals(log)
        expect(sleeps.count == 2 && BotSleep.explains(sleeps, from: at(2), wait: 420), "\(sleeps)")
        expect(!BotSleep.explains(sleeps, from: at(20), wait: 420) && !BotSleep.explains([], from: at(2), wait: 420))
    }),
    ("what the Grok asked before a session: its command, or the routine's call while it has not answered", {
        let all = board(round)
        expect(all.ask(of: all.sessions["a"]!) == BotAsk(at: at(0), line: "vez acme", origin: "aviso"), "\(String(describing: all.ask(of: all.sessions["a"]!)))")
        let early = board([call(0), line(1, session("a", "começou", start))])
        expect(early.ask(of: early.sessions["a"]!) == BotAsk(at: at(0), line: "", origin: "aviso"))
        let asked = board([received(3, 3.1, "pedido acme APP-18 \"usa o foco\"", "FIM", "vou rodar /loop-akt APP-18: pronta"), line(4, session("a", "começou", ["motivo": "pedido no chat"]))])
        expect(asked.ask(of: asked.sessions["a"]!)?.line == "pedido acme APP-18 \"usa o foco\"")
    }),
]

@MainActor
private final class FakeConversation: BotConversation {
    let view = NSView()
    var before = "", after = "", passages: [BotPassage] = []
    func frame(before: NSAttributedString, after: NSAttributedString) { (self.before, self.after) = (before.string, after.string) }
    func append(_ passages: [BotPassage]) { self.passages += passages }
    func clear() { (before, after, passages) = ("", "", []) }
    func focus() {}
}

private func file(_ lines: [String]) -> String {
    let path = temporary() + "/log.jsonl"
    FileManager.default.createFile(atPath: path, contents: Data((lines.joined(separator: "\n") + "\n").utf8))
    return path
}

@MainActor
private func picture(_ view: NSView, _ name: String, height: CGFloat = 640) {
    view.frame = NSRect(x: 0, y: 0, width: 860, height: height)
    let window = NSWindow(contentRect: view.frame, styleMask: [.borderless], backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    window.contentView = view
    view.layoutSubtreeIfNeeded()
    guard let folder = ProcessInfo.processInfo.environment["CADEX_SNAPSHOT_DIR"], let image = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
    view.cacheDisplay(in: view.bounds, to: image)
    try? image.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: folder + "/bots-\(name).png"))
}

@MainActor let pageChecks: [(name: String, body: Checks.Body)] = [
    ("the conversation: the account, what the Grok asked, the parts in order, then live; a too long line in words", {
        let path = file([call(0), line(1, session("a", "começou", start)), line(2, session("a", "passo", ["passo": "Read: x", "linha": #"{"uuid":"1"}"#])), line(3, session("a", "passo", ["passo": "Write: big"]))])
        let controller = BotsController(path: path), drawn = FakeConversation()
        let page = BotSessionDocument(session: "a", controller: controller, conversation: drawn) { $0 == ".claude-acme" ? "Acme" : $0 }
        expect(await eventually { drawn.passages.count == 2 }, "\(drawn.passages)")
        expect(drawn.passages == [.line(Data(#"{"uuid":"1"}"#.utf8)), .step("Write: big")])
        page.refresh(now: at(4))
        expect(page.title == "APP-18 · loop-akt" && page.headSaid[0].contains("Acme") && page.headSaid[0].contains("1") && page.headSaid.count == 2, "\(page.headSaid)")
        expect(drawn.before.contains("> /loop-akt APP-18") && drawn.after.isEmpty, drawn.before)
        append([received(0, 4, "vez acme", "DE NOVO"), line(5, session("a", "passo", ["passo": "Bash: y"])), line(6, session("a", "terminou", ["custo": 1.5, "precisa_de_voce": [], "resultado": "Tudo certo."]))], to: path)
        expect(await eventually { drawn.passages.count == 3 }, "it grows: \(drawn.passages.count)")
        expect(drawn.before.contains("vez acme") && drawn.after.contains("Tudo certo.") && !drawn.after.contains("APP-18: pronta"), drawn.after)
        append([received(5, 8, "vez acme --seguir", "MANDE", "APP-18: pronta.\n\nSegunda parte.", sessions: ["a"])], to: path)
        expect(await eventually { drawn.after.contains("APP-18: pronta.\u{2028}\u{2028}Segunda parte.") }, "the report whole: \(drawn.after)")
        page.close()
        expect(!controller.isWatching && drawn.passages.isEmpty)
    }),
    ("the file swapped under an open conversation: read again, nothing twice", {
        let keep = [line(1, session("a", "começou", start)), line(2, session("a", "passo", ["passo": "one"]))]
        let path = file([line(0, session("velha", "começou", start))] + keep)
        let controller = BotsController(path: path), drawn = FakeConversation()
        let page = BotSessionDocument(session: "a", controller: controller, conversation: drawn) { $0 }
        expect(await eventually { drawn.passages == [.step("one")] })
        try! Data((keep.joined(separator: "\n") + "\n").utf8).write(to: URL(fileURLWithPath: path), options: .atomic)
        expect(await eventually { controller.board.sessions.count == 1 })
        append([line(3, session("a", "passo", ["passo": "two"]))], to: path)
        expect(await eventually { drawn.passages == [.step("one"), .step("two")] }, "\(drawn.passages)")
        page.close()
    }),
    ("the timeline says the report whole and the Mac's sleep; the bars never leave the page", {
        let path = file(round + [line(30, session("e", "começou", start)), line(31, session("e", "passo", ["passo": "x"]), wait: 420)])
        let controller = BotsController(path: path)
        let page = BotTimelineDocument(bot: "Alfa", controller: controller, accountName: { _ in "Acme" }, openSession: { _ in }) { [DateInterval(start: at(30), end: at(39))] }
        expect(await eventually { page.texts.contains { $0.contains("APP-18: correção no PR #35.\nPrecisa de você.") } }, "\(page.texts)")
        let asleep = await eventually { page.texts.contains { $0.contains("7 min · ") } }
        expect(asleep, "\(page.texts)")
        picture(page.view, "timeline", height: 1000)
        let lanes = page.view.everyView.compactMap { $0 as? BotLanesView }
        expect(lanes.count == 2 && lanes.allSatisfy { view in view.frames.allSatisfy { $0.minX >= 0 && $0.maxX <= view.bounds.width + 0.5 && $0.width > 0 } }, "\(lanes.map(\.frames))")
        page.close()
        expect(!controller.isWatching)
    }),
    ("with no file the timeline says so", {
        let page = BotTimelineDocument(bot: "Alfa", controller: BotsController(path: temporary() + "/none"), accountName: { $0 }, openSession: { _ in }) { [] }
        expect(await eventually { page.texts == [T("No event from the robot has arrived yet.", "Nenhum evento do robô chegou ainda.")] }, "\(page.texts)")
        page.close()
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

private extension NSView {
    var everyView: [NSView] { subviews + subviews.flatMap(\.everyView) }
}
