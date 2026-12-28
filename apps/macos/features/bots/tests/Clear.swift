import Checks
import Foundation
@testable import Bots

// A session that ended, taken off the sidebar before its 5 minutes (the owner, 2026-12-28).

@MainActor private func ran(_ minutes: Double, _ id: String, _ state: String, target: String, _ more: [String: Any] = [:]) -> String {
    line(minutes, session(id, state, target: target, task: target, more))
}

@MainActor let clearChecks: [(name: String, body: Checks.Body)] = [
    ("a cleared session leaves the sidebar only; what runs stays; ended again, it is back", {
        let path = temporary() + "/log.jsonl"
        try! Data().write(to: URL(fileURLWithPath: path))
        append([ran(0, "a", "começou", target: "APP-1"), ran(0, "b", "começou", target: "APP-2"), ran(0, "c", "começou", target: "APP-3"),
                ran(1, "a", "terminou", target: "APP-1"), ran(1, "b", "falhou", target: "APP-2")], to: path)
        let controller = BotsController(path: path)
        var told = 0
        let token = controller.watch { told += 1 }
        defer { controller.stop(token) }
        expect(await eventually { controller.board.sessions.count == 3 })
        @MainActor func shown(_ minutes: Double) -> [String] { controller.groups(at(minutes)).flatMap(\.sessions).map(\.id).sorted() }
        expect(shown(2) == ["a", "b", "c"] && controller.finished(at(2)).map(\.id).sorted() == ["a", "b"])
        let before = told
        expect(controller.clear(session: "c", now: at(2)) == 0 && told == before && shown(2).contains("c"), "one that runs stays")
        expect(controller.clear(session: "a", now: at(2)) == 1 && told == before + 1 && shown(2) == ["b", "c"], "\(shown(2))")
        expect(controller.board.sessions["a"] != nil && controller.board.rounds(of: "Alfa", now: at(2)).flatMap(\.sessions).contains { $0.id == "a" }, "the page keeps it")
        expect(controller.clear(bot: "Beta", now: at(2)) == 0 && controller.clear(bot: "Alfa", now: at(2)) == 1 && shown(2) == ["c"])
        append([ran(3, "a", "começou", target: "APP-1")], to: path)
        expect(await eventually { shown(3) == ["a", "c"] }, "taken up again: \(shown(3))")
        append([ran(4, "a", "terminou", target: "APP-1")], to: path)
        expect(await eventually { controller.board.sessions["a"]?.ended == at(4) } && shown(4) == ["a", "c"], "ended again: \(shown(4))")
    }),
]
