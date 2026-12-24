import AppKit
import Agents
import Strings
import Terminal
import Web

/// Each stop of an agent in a Cadex terminal (what it reported, OSC 7501, as the attention's feed
/// lines) decided once, a second after it, for the Mac and the phone (docs/spec/agents.md,
/// Notificações; the owner, 2026-12-15). The Mac read the status files and the phone the reports:
/// stops the status file missed (two permissions in a row, a read in the middle of a write) reached
/// only the phone, and the phone heard of everything at once, the owner at the Mac or not.
/// - The Mac: every stop of a terminal the owner does not look at (OwnerPresence).
/// - The phone: at once when the owner is away from the Mac; else a request still waiting after
///   `phoneRequestAfter` and any other stop still unseen after `phoneStopAfter` (the agent that
///   finished two minutes after the owner left is not lost). Never the terminal a phone shows.
extension AppDelegate {
    static let phoneRequestAfter: TimeInterval = 30
    static let phoneStopAfter: TimeInterval = 120
    /// The stops reported right after Cadex opens are the restored terminals' old ones: none told.
    static let quietAfterLaunch: TimeInterval = 15

    func startStopRouter() {
        OwnerPresence.start()
        TerminalView.ownerAway = { OwnerPresence.away }
        var seen = Date()
        let opened = Date()
        _ = AgentAttention.shared.watch { [weak self] in
            let fresh = AgentAttention.shared.feed.filter { $0.at > seen }
            guard let self, let newest = fresh.first?.at else { return }
            seen = newest
            guard Date().timeIntervalSince(opened) > Self.quietAfterLaunch else { return }
            for entry in fresh.prefix(3).reversed() where [.permission, .question, .finished, .failed].contains(entry.kind) {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
                    MainActor.assumeIsolated { self?.route(entry) }
                }
            }
        }
    }

    /// A second after the stop: told only if the agent still waits.
    private func route(_ entry: AgentFeedEntry) {
        guard let key = entry.key, let terminal = webTerminal(key) else {
            return notifyPhone(entry, title: nil, body: nil)
        }
        guard let status = terminal.agentStatus, status.state != .working else { return }
        let session = AgentsController.shared.sessions.first { $0.pid > 0 && getpgid($0.pid) == terminal.foregroundGroup }
        let agent = session?.account.provider == .codex ? "Codex" : "Claude"
        let stop = Self.stop(of: status, session: session)
        if case .finished(let reply) = stop, !reply.isEmpty {
            AgentLastWords.shared.keep(reply, of: terminal)
            sessions.forEach { $0.refreshTree() }
        }
        if !ownerLooks(at: terminal), let stop { postMac(entry, stop: stop, session: session, agent: agent, key: key) }
        // The phone says what the Mac says (the owner, 2026-12-15: "Finished · bkdg-center · 1 shell
        // still running" told nothing): what happened, in which conversation, and its words.
        let words = Self.phoneWords(entry, stop: stop, agent: agent)
        if OwnerPresence.away { return notifyPhone(entry, title: words.title, body: words.body) }
        let request = entry.kind == .permission || entry.kind == .question
        DispatchQueue.main.asyncAfter(deadline: .now() + (request ? Self.phoneRequestAfter : Self.phoneStopAfter)) { [weak self, weak terminal] in
            MainActor.assumeIsolated {
                guard let self, let terminal, let now = terminal.agentStatus, !self.ownerLooks(at: terminal) || OwnerPresence.away else { return }
                // Still the same stop: the request unanswered, the end not seen.
                let same = request ? now.state == .blocked && now.message == status.message : terminal.agentFinishedUnseen || now.state == .failed
                if same { self.notifyPhone(entry, title: words.title, body: words.body) }
            }
        }
    }

    /// Why it stopped: its report, and for a finished turn the first line of its last reply, read
    /// from its log as the Mac's notice always did (the report says only "1 shell still running").
    static func stop(of status: TerminalAgentStatus, session: AgentSession?) -> AgentStop? {
        let reported = AgentStop.fromReport(state: "\(status.state)", kind: "\(status.kind)", message: status.message)
        if case .finished = reported, let session, case .finished(let reply) = AgentStop.read(session), !reply.isEmpty {
            return .finished(reply)
        }
        if case .finished = reported { return .finished("") }
        return reported
    }

    static func phoneWords(_ entry: AgentFeedEntry, stop: AgentStop?, agent: String) -> (title: String, body: String) {
        let text: (title: String, body: String)
        if entry.kind == .failed {
            text = (T("\(agent) Failed", "\(agent) falhou"), entry.text)
        } else {
            let made = AgentNotifyText.make(stop ?? .unknown, agent: agent, project: "", session: "", account: "")
            text = (made.title, made.body)
        }
        let title = entry.session.isEmpty ? text.title : text.title + " · " + entry.session
        let body = [text.body, entry.project].filter { !$0.isEmpty }.joined(separator: " · ")
        return (title, body)
    }

    private func postMac(_ entry: AgentFeedEntry, stop: AgentStop, session: AgentSession?, agent: String, key: String) {
        guard entry.kind != .failed, !AgentNotifier.shared.mutedMachines.contains("local"), AgentNotifier.shared.wants(stop) else { return }
        var place = noticePlace(key: key)
        place.session = session?.id
        AgentNotifier.shared.postStop(id: session?.id ?? "terminal-" + key, place: place, agent: agent, project: entry.project,
                                      account: entry.account, name: entry.session, stop)
    }

    /// `title` and `body` nil: the feed line's own words (a permission from the hook, no terminal).
    private func notifyPhone(_ entry: AgentFeedEntry, title: String?, body: String?) {
        guard settings.store.settings.web.https, WebWiring.enabled else { return }
        guard let title, let body else { return Self.notifyPhones(entry, store: Self.webPushStore) }
        if let key = entry.key, WebMirror.shared.isWatched(key) { return }
        WebPushSender.send(title: title, body: body, terminal: entry.key, kept: entry.key.flatMap(webTerminal)?.keptID, store: Self.webPushStore,
                           waiting: AgentAttention.shared.cards.count)
    }
}

/// What each agent said when it finished, the first line of its last reply: read once per stop for the
/// notice above and, until 2026-12-23, thrown away; the board says it on the card. Nothing is read for it.
@MainActor
final class AgentLastWords {
    static let shared = AgentLastWords()
    private final class Words {
        let since: Date?
        let text: String
        init(since: Date?, text: String) { (self.since, self.text) = (since, text) }
    }
    /// By terminal, gone with it.
    private let kept = NSMapTable<TerminalView, Words>.weakToStrongObjects()

    func keep(_ text: String, of terminal: TerminalView) {
        kept.setObject(Words(since: terminal.agentStateSince, text: text), forKey: terminal)
    }

    /// Only while it is the same end: an agent that worked again and finished says the new one, or nothing.
    func said(by terminal: TerminalView) -> String {
        guard terminal.agentStatus?.state == .done, let words = kept.object(forKey: terminal), words.since == terminal.agentStateSince else { return "" }
        return words.text
    }
}
