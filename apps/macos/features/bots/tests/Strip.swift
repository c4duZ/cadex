import Checks
import Foundation
@testable import Bots

// The timeline laid out (docs/spec/bots.md): stretches of work, idle time collapsed, rows and days.

private func ran(_ id: String, _ from: Double, _ to: Double?) -> BotActivity {
    BotActivity(id: id, target: .session(id), name: id, rest: "", start: at(from), end: to.map(at), kind: to == nil ? .working : .done)
}

private func strip(_ list: [BotActivity], now: Double, label: Double = 10) -> BotStrip { BotStrip(list, now: at(now)) { _, _ in label } }

@MainActor let stripChecks: [(name: String, body: Checks.Body)] = [
    ("work less than twenty minutes apart is one stretch; the idle time between two is only a mark", {
        let made = strip([ran("a", 0, 10), ran("b", 29, 40), ran("c", 220, 230)], now: 300)
        expect(made.blocks.map { $0.bars.count } == [2, 1] && made.gaps.map(\.words) == ["3 h parado"], "\(made.gaps)")
        expect(made.blocks[0].bars[1].x == 29 * 22 && made.blocks[0].bars[1].width == 11 * 22, "the hours inside are real")
        expect(made.blocks[1].x == made.gaps[0].x + 92 && made.width < 61 * 22 + 200, "\(made.width)")
        let long = strip([ran("a", 0, 60), ran("b", 5, 10), ran("c", 70, 80)], now: 300)
        expect(long.blocks.count == 1, "a short one inside a long one does not end the stretch")
    }),
    ("bars that ran together are in different rows, and the words under one keep their room", {
        let made = strip([ran("a", 0, 10), ran("b", 1, 2), ran("c", 11, 12)], now: 300).blocks[0]
        expect(made.bars.map(\.row) == [0, 1, 0] && made.bands == [.init(x: 22, width: 22, count: 2)], "\(made.bars.map(\.row)) \(made.bands)")
        let wide = strip([ran("a", 0, 1), ran("b", 2, 3)], now: 300, label: 100).blocks[0]
        expect(wide.bars.map(\.row) == [0, 1] && wide.width >= 2 * 22 + 100 && wide.bands.isEmpty, "\(wide)")
    }),
    ("one that runs reaches now, and the days count their sessions", {
        let made = strip([ran("y", -1440, -1430), ran("a", 0, nil)], now: 12)
        expect(made.blocks[1].now == 12 * 22 && made.blocks[1].bars[0].width == 12 * 22 && made.blocks[1].title.hasSuffix("até agora"), made.blocks[1].title)
        let days = made.days(at(12))
        expect(days.count == 7 && days.map(\.sessions) == [0, 0, 0, 0, 0, 1, 1] && days[6].mark == .working && days[5].title == "Ontem" && days[5].mark == nil, "\(days)")
        expect(days[5].blocks == 0..<1 && days[6].blocks == 1..<2 && days[0].blocks.isEmpty)
    }),
    ("the report is the wait since the last end; of hours, a moment; with none after a while, said so", {
        let work = board(round).activities(of: "Alfa", now: at(30))
        expect(work.map(\.kind) == [.done, .done, .needs, .wait] && work[3].start == at(20) && work[3].end == at(23) && work[3].rest.hasSuffix("3 min"), "\(work)")
        let ends = [call(0), line(1, session("a", "começou", start)), line(5, session("a", "terminou", ["precisa_de_voce": []]))]
        let hours = board(ends + [received(0, 300, "vez acme", "MANDE", "r", sessions: ["a"])]).activities(of: "Alfa", now: at(310))
        expect(hours[1].start == at(300) && hours[1].rest.hasSuffix("4 h 55 min"), "\(hours)")
        expect(board(ends).activities(of: "Alfa", now: at(20)).count == 1 && board(ends).activities(of: "Alfa", now: at(36)).last?.kind == .missing)
        expect(board(ends + [received(0, 6, "vez acme", "FIM")]).activities(of: "Alfa", now: at(90)).count == 1, "nothing to send is not a missing report")
    }),
]
