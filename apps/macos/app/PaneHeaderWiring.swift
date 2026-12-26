import AppKit
import Agents
import Darwin
import Orchestration
import Sidebar
import StateGlyph
import Strings
import Tabs
import Terminal

/// What each pane's header says beyond its name (plan 28 phase B; the Pane and Terminals
/// mockups): for an agent's terminal, the conversation, the project and its branch, and on the right
/// how long it has run or since when it waits; the model, the account and the cost in the card of
/// the name (the owner, 2026-12-26). Worked out when an agent of this window
/// changes and once a minute while one runs, and kept: the header only reads it, so typing never
/// reads a file (the plan's rule).
extension WindowSession {
    func startPaneHeaders() {
        TabsController.paneDetail = { terminal in PaneDetails.shared.byTerminal[ObjectIdentifier(terminal)] }
        paneHeaderObserver = NotificationCenter.default.addObserver(forName: TerminalView.agentDidChange, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshPaneDetails() }
        }
        let clock = Timer(timeInterval: 60, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.refreshPaneDetails() } }
        RunLoop.main.add(clock, forMode: .common)
        paneHeaderClock = clock
        refreshPaneDetails()
    }

    /// The details of this window's agent terminals again, and the headers redrawn when one changed.
    func refreshPaneDetails() {
        guard let projects else { return }
        var changed = false
        for project in projects.projects {
            for terminal in project.tabs.allTerminals {
                let next = paneDetail(of: terminal, project: project.name)
                if PaneDetails.shared.byTerminal[ObjectIdentifier(terminal)] != next {
                    PaneDetails.shared.byTerminal[ObjectIdentifier(terminal)] = next
                    changed = true
                }
            }
        }
        if changed { for project in projects.projects { project.tabs.refreshPaneHeaders() } }
        refreshLimitCards()
        refreshTitleAccount()
    }

    private func paneDetail(of terminal: TerminalView, project: String) -> PaneDetail? {
        PaneDetails.shared.usage[ObjectIdentifier(terminal)] = nil
        // A race's lane says the race's numbers (RaceLanesWiring.swift).
        if let lane = laneDetail(terminal) { return lane }
        guard terminal.agentStatus != nil,
              let session = AgentsController.shared.sessions.first(where: { self.terminal(of: $0)?.terminal === terminal }) else { return nil }
        let place = TitleBarView.location(of: terminal.currentDirectory ?? "")
        let usage = PaneDetails.usage(session: session.id)
        PaneDetails.shared.usage[ObjectIdentifier(terminal)] = usage
        let branch = PaneDetails.branch(of: terminal.currentDirectory ?? session.cwd) ?? place.task
        let detail = [project, branch ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
        let time = PaneDetails.started(pid: session.pid).map { PaneDetails.duration(since: $0) }
        var facts = [PaneFact(T("Project", "Projeto"), detail)]
        if let model = usage.model { facts.append(PaneFact(T("Model", "Modelo"), model)) }
        facts.append(PaneFact(T("Account", "Conta"), session.account.name))
        if let cost = usage.cost { facts.append(PaneFact(T("Cost", "Custo"), String(format: "US$ %.2f", cost))) }
        if let time { facts.append(PaneFact(T("Time", "Tempo"), time)) }
        return PaneDetail(title: AppDelegate.conversationName(terminal), detail: detail, trailing: Self.paneAge(terminal) ?? time ?? "", facts: facts,
                          accountSwitch: session.account.provider == .claude)
    }

    /// "Needs you", "Finished 4m ago", in the tree's words; nil while it works (its time says it).
    private static func paneAge(_ terminal: TerminalView) -> String? {
        let state = treeRow(terminal).state
        guard let state, state != .working else { return nil }
        let since = terminal.agentStateSince.flatMap { Date().timeIntervalSince($0) < 60 ? nil : age(since: $0) }
        return WorkSays.text(state, message: "", ask: "", age: since ?? "")
    }
}

/// A session's numbers as Claude Code gave them to the status line; nil: it did not.
struct SessionUsage: Equatable {
    var session: String
    var model: String?
    var cost: Double?
    /// How full the context is, 0 to 100.
    var context: Int?
    var added: Int?
    var removed: Int?
}

/// The details by terminal, for every window (a header asks by its terminal), and how they are read.
@MainActor
final class PaneDetails {
    static let shared = PaneDetails()
    var byTerminal: [ObjectIdentifier: PaneDetail] = [:]

    /// What each terminal's session spent, from the reading its header already does: the board's cards
    /// say it, and read nothing (2026-12-23).
    var usage: [ObjectIdentifier: SessionUsage] = [:]

    /// The file the kit's status line keeps for the session (usage/sessions/<id>.json).
    static func usage(session: String) -> SessionUsage {
        guard !session.contains("/"),
              let data = FileManager.default.contents(atPath: SessionCost.usageFolder + "/sessions/" + session + ".json"),
              let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return SessionUsage(session: session) }
        let cost = root["cost"] as? [String: Any], context = root["context_window"] as? [String: Any]
        return SessionUsage(session: session, model: (root["model"] as? [String: Any])?["display_name"] as? String,
                            cost: (cost?["total_cost_usd"] as? NSNumber)?.doubleValue,
                            context: (context?["used_percentage"] as? NSNumber).map { min(max(Int($0.doubleValue.rounded()), 0), 100) },
                            added: (cost?["total_lines_added"] as? NSNumber)?.intValue, removed: (cost?["total_lines_removed"] as? NSNumber)?.intValue)
    }

    /// The branch a folder is on, from git's own HEAD file (no `git` run); nil: no repository, or no branch.
    static func branch(of folder: String) -> String? {
        var place = URL(fileURLWithPath: folder)
        while place.path != "/" {
            var git = place.appendingPathComponent(".git")
            // A worktree's .git is a file that says where its own folder is.
            if let text = try? String(contentsOf: git, encoding: .utf8), text.hasPrefix("gitdir: ") {
                git = URL(fileURLWithPath: text.dropFirst(8).trimmingCharacters(in: .whitespacesAndNewlines), relativeTo: place)
            }
            if let head = try? String(contentsOf: git.appendingPathComponent("HEAD"), encoding: .utf8) {
                let start = "ref: refs/heads/"
                return head.hasPrefix(start) ? head.dropFirst(start.count).trimmingCharacters(in: .whitespacesAndNewlines) : nil
            }
            place.deleteLastPathComponent()
        }
        return nil
    }

    /// When the process started, from the kernel (no `ps`).
    static func started(pid: Int32) -> Date? {
        guard pid > 0 else { return nil }
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.size
        var name: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
        guard sysctl(&name, 4, &info, &size, nil, 0) == 0, size > 0 else { return nil }
        let start = info.kp_proc.p_un.__p_starttime
        return Date(timeIntervalSince1970: TimeInterval(start.tv_sec) + TimeInterval(start.tv_usec) / 1_000_000)
    }

    /// "now", "4 min", "1 h 5 min": the mockup's time on the right.
    static func duration(since start: Date, now: Date = Date()) -> String {
        let minutes = max(0, Int(now.timeIntervalSince(start)) / 60)
        if minutes < 1 { return T("now", "agora") }
        if minutes < 60 { return "\(minutes) min" }
        return minutes % 60 == 0 ? "\(minutes / 60) h" : "\(minutes / 60) h \(minutes % 60) min"
    }
}
