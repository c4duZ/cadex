import Foundation

/// The home lost nothing (plan 44 A, the owner, 2026-12-24: agents of a second window, of the
/// drawer and ones that needed the owner without a card were missing from the phone).
extension WebHome {
    /// The projects of every window and the drawer: one per folder, each terminal once; `last`
    /// (the terminals of no project) at the end.
    public static func merged(_ projects: [WebProject], last: String? = nil) -> [WebProject] {
        var out: [WebProject] = []
        var seen: Set<String> = []
        for project in projects {
            var fresh = project
            fresh.terminals = project.terminals.filter { seen.insert($0.id).inserted }
            if let index = out.firstIndex(where: { $0.id == project.id }) {
                out[index].terminals += fresh.terminals
            } else {
                out.append(fresh)
            }
        }
        return out.filter { $0.id != last } + out.filter { $0.id == last }
    }

    /// "Precisa de você" also has every terminal that needs the owner with no card to answer: it
    /// opens the terminal.
    public func addingBlocked() -> WebHome {
        var home = self
        let carded = Set(waiting.compactMap(\.terminal))
        for project in projects {
            for terminal in project.terminals where terminal.state == "needs" && !carded.contains(terminal.id) {
                let ask = !terminal.ask.isEmpty ? terminal.ask : !terminal.doing.isEmpty ? terminal.doing : "Esperando você"
                home.waiting.append(WebWaiting(id: "blocked:" + terminal.id, terminal: terminal.id, who: terminal.name,
                                               project: project.name, ask: ask, since: terminal.since ?? 0, kind: "blocked"))
            }
        }
        return home
    }
}
