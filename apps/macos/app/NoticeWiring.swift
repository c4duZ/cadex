import Agents
import AppKit
import Strings
import Terminal

/// A click on one of Cadex's notifications always ends somewhere the owner sees (the owner,
/// 2026-12-24: "elas sempre têm que me levar pro terminal"): the terminal it came from, in whichever
/// window, project, tab or drawer it is; the agent, for one outside Cadex; else words that say the
/// terminal closed.
extension AppDelegate {
    /// A click can open Cadex itself: its terminals come back a moment later.
    private static let noticeTries = 20
    private static let noticeRetry: TimeInterval = 0.25

    func noticePlace(_ terminal: TerminalView, session: String? = nil) -> AgentNoticePlace {
        AgentNoticePlace(terminal: Self.key(terminal), kept: terminal.keptID, session: session)
    }

    /// The same from a terminal's key; a key of no terminal goes nowhere.
    func noticePlace(key: String) -> AgentNoticePlace {
        webTerminal(key).map { noticePlace($0) } ?? AgentNoticePlace(terminal: key)
    }

    func openNotice(_ place: AgentNoticePlace, tries: Int = 0) {
        NSApp.activate(ignoringOtherApps: true)
        if let terminal = sessions.lazy.flatMap(\.everyTerminal).first(where: { place.matches(kept: $0.keptID, key: Self.key($0)) }) {
            return goToAgent(key: Self.key(terminal), pid: 0)
        }
        // The session goes on in another terminal of Cadex, or runs outside it.
        let session = place.session.flatMap { id in AgentsController.shared.sessions.first { $0.id == id } }
        if let session, let window = sessions.first,
           !place.namesTerminal || sessions.contains(where: { $0.terminal(of: session) != nil }) {
            return window.openAgent(session)
        }
        // An automation's: the app in front is all it asks.
        guard !place.isEmpty else { return }
        if tries < Self.noticeTries, ProcessInfo.processInfo.systemUptime - Self.startedAt < 30 {
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.noticeRetry) { [weak self] in
                MainActor.assumeIsolated { self?.openNotice(place, tries: tries + 1) }
            }
            return
        }
        guard let window = sessions.first(where: { $0.window.isKeyWindow }) ?? sessions.first else { return }
        window.say(T("That Terminal Is Closed", "Esse terminal já fechou"),
                   T("The notification came from a terminal that is no longer open.", "A notificação veio de um terminal que não está mais aberto."))
    }

    /// When this run of the app began, by the Mac's uptime (first read as the notifications start).
    static let startedAt = ProcessInfo.processInfo.systemUptime
}
