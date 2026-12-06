import AgentTools
import Agents
import AppKit
import Strings
import Tabs
import Terminal

/// Hibernation for the whole app (docs/spec/agents.md, Hibernação; plan 19
/// phase F): the hooks tell each terminal what brings its agent back; an
/// agent done or idle and not looked at for agents.hibernateAfterMinutes
/// ends (SIGTERM) and its tab shows it; opening that terminal again types
/// `claude --resume <id>` by the kit; an agent that quit on its own gets
/// "Restart". Only sessions Cadex opened (they have hooks) hibernate.
extension AppDelegate {
    func startHibernation() {
        let center = NotificationCenter.default
        center.addObserver(forName: TerminalView.agentDidChange, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.scheduleHibernation() }
        }
        center.addObserver(forName: TerminalView.didTakeFocus, object: nil, queue: .main) { [weak self] note in
            // The view is read on the main queue it was posted on.
            nonisolated(unsafe) let object = note.object
            MainActor.assumeIsolated { if let terminal = object as? TerminalView { self?.wake(terminal) } }
        }
        TabsController.restoreAgent = { [weak self] terminal, agent, running in self?.restoreAgent(terminal, agent, running: running) }
    }

    /// A pane reopened with the Claude it ran (the owner, 2026-11-20: "como se desse /resume, tudo
    /// igual"): the conversation comes back in its account with the flags it was opened with (the
    /// kit session's), typed once the new shell is ready; a hibernated one stays so until its
    /// terminal is opened; one whose shell the daemon kept runs on, only known again.
    func restoreAgent(_ terminal: TerminalView, _ agent: TabsSnapshot.PaneAgent, running: Bool) {
        // The folder the conversation began in, not one an agent's `cd` left in projects.json.
        let transcript = AgentHibernation.findTranscript(sessionID: agent.sessionID, configDir: agent.configDir)
        let folder = transcript.flatMap(AgentHibernation.launchFolder) ?? agent.folder
        let agent = TabsSnapshot.PaneAgent(sessionID: agent.sessionID, folder: folder, configDir: agent.configDir,
                                           kitSession: agent.kitSession, hibernated: agent.hibernated)
        terminal.agentResume = TerminalAgentResume(sessionID: agent.sessionID, folder: agent.folder, configDir: agent.configDir, kitSession: agent.kitSession)
        offerRestartOnEnd(terminal)
        guard !running else { return }
        if agent.hibernated == true {
            terminal.isHibernated = true
            return
        }
        // A pane that showed a background session (opened there by /resume) gets that session back.
        let transcript = AgentAttachedJob.transcript(sessionID: agent.sessionID, folder: agent.folder, configDir: agent.configDir)
        if let job = AgentAttachedJob.job(transcript: transcript) {
            return terminal.typeWhenReady(AgentAttachedJob.attachCommand(job: job, folder: agent.folder, configDir: agent.configDir) + "\n")
        }
        // " clear && ": the long command the shell echoes does not stay above the conversation (the
        // owner, 2026-11-20); the leading space keeps it out of a history that ignores those.
        terminal.typeWhenReady(" clear && " + AgentHibernation.resumeCommand(sessionID: agent.sessionID, folder: agent.folder, configDir: agent.configDir,
                                                                           kitSession: agent.kitSession,
                                                                           skipPermissions: settings.store.settings.agents.launchSkipPermissions) + "\n")
    }

    private func saveProjectsSoon() {
        sessions.forEach { $0.projects?.scheduleSave() }
    }

    /// Restart, when the agent in `terminal` ends on its own, runs agents.restart there.
    private func offerRestartOnEnd(_ terminal: TerminalView) {
        guard terminal.onRestartAgent == nil else { return }
        terminal.onRestartAgent = { [weak self, weak terminal] in
            guard let terminal else { return }
            terminal.window?.makeFirstResponder(terminal)
            // The command acts on the focused terminal: this one now.
            _ = self?.sessions.first { $0.window === terminal.window }?.commands.run("agents.restart")
        }
    }

    /// A hook from a session Cadex opened: what brings it back, kept on its
    /// terminal; its end with nothing left running offers "Restart".
    func noteAgentEvent(_ event: AgentHookEvent) {
        guard let terminal = terminal(pid: event.pid)?.terminal else { return }
        // A hook may come after the report that made the agent quiet.
        defer { scheduleHibernation() }
        let old = terminal.agentResume
        if let id = event.sessionID, !id.isEmpty {
            let configDir = event.transcriptPath.map { AgentHibernation.configDir(transcript: $0) } ?? old?.configDir
            terminal.agentResume = TerminalAgentResume(sessionID: id, folder: launchFolder(event, old: old, terminal: terminal),
                                                       configDir: configDir, kitSession: event.kitSession ?? old?.kitSession)
        }
        // A new conversation in this pane goes into projects.json now, not only on quitting: a crash
        // kept the conversation from coming back.
        if terminal.agentResume?.sessionID != old?.sessionID { saveProjectsSoon() }
        offerRestartOnEnd(terminal)
        guard event.event == "SessionEnd", !terminal.isHibernated else { return }
        // Still running after it (/clear starts a new one): nothing.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak terminal] in
            MainActor.assumeIsolated {
                guard let terminal, !terminal.isHibernated, !terminal.hasForegroundProcess, terminal.agentResume != nil else { return }
                terminal.offerRestart(true)
            }
        }
    }

    /// Where the conversation comes back: the folder it began in, never the one an agent's `cd`
    /// moved to (CwdChanged and every later hook carry that one; the owner, 2026-12-06). The same
    /// conversation keeps its folder; a new one takes its file's first folder, or the launch's at
    /// "startup", or, after /clear or /resume in the same Claude, the folder the pane already had.
    private func launchFolder(_ event: AgentHookEvent, old: TerminalAgentResume?, terminal: TerminalView) -> String {
        if let old, old.sessionID == event.sessionID { return old.folder }
        if let first = event.transcriptPath.flatMap(AgentHibernation.launchFolder) { return first }
        if event.source != "startup", let old { return old.folder }
        return event.cwd ?? old?.folder ?? terminal.currentDirectory ?? NSHomeDirectory()
    }

    private var hibernateMinutes: Int { settings.store.settings.agents.hibernateAfterMinutes }

    private var everyTerminal: [TerminalView] {
        sessions.flatMap { window in (window.projects?.projects ?? []).flatMap { $0.tabs.allTerminals } }
    }

    /// An agent Cadex opened, running, not hibernated.
    private func canHibernate(_ terminal: TerminalView) -> Bool {
        terminal.agentResume != nil && !terminal.isHibernated && terminal.agentStatus != nil
    }

    /// One timer, for the earliest agent to come due; none while no agent
    /// is quiet. One looked at when due is looked at again a minute later.
    func scheduleHibernation() {
        HibernationClock.timer?.invalidate()
        HibernationClock.timer = nil
        let minutes = hibernateMinutes
        let dues = everyTerminal.filter(canHibernate).compactMap { AgentHibernation.dueAt(quietSince: $0.agentQuietSince, minutes: minutes) }
        guard let first = dues.min() else { return }
        let at = max(first, Date().addingTimeInterval(first <= Date() ? 60 : 0))
        HibernationClock.timer = Timer.scheduledTimer(withTimeInterval: max(at.timeIntervalSinceNow, 1), repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.hibernateDue() }
        }
    }

    private func hibernateDue() {
        let minutes = hibernateMinutes
        for terminal in everyTerminal where canHibernate(terminal)
            && AgentHibernation.isDue(quietSince: terminal.agentQuietSince, lookedAt: terminal.isLookedAt, minutes: minutes) {
            hibernate(terminal)
        }
        scheduleHibernation()
    }

    /// Ends the agent (it keeps its conversation) and marks the terminal.
    @discardableResult
    func hibernate(_ terminal: TerminalView) -> Bool {
        let pid = terminal.foregroundGroup
        guard pid > 0, terminal.agentResume != nil else { return false }
        terminal.isHibernated = true
        kill(pid, SIGTERM)
        saveProjectsSoon()
        // Said in the bell's feed: it happened silently, and a hibernated agent read as finished or
        // gone (UX audit, 2026-11-18). Focusing its terminal brings it back.
        let folder = terminal.currentDirectory ?? ""
        AgentAttention.shared.note(.note, text: T("Hibernated after \(hibernateMinutes) min with nobody looking; it comes back when you open its terminal",
                                                  "Hibernado depois de \(hibernateMinutes) min sem ninguém olhar; volta quando você abrir o terminal dele"),
                                   project: AgentProject.of(folder).name, key: AppDelegate.key(terminal))
        // Its task's environment sleeps with it (plan 23, ADR 0032).
        sessions.first?.followEnvironment(of: terminal.currentDirectory, to: .suspend)
        return true
    }

    /// The terminal was opened: a hibernated agent comes back.
    func wake(_ terminal: TerminalView) {
        guard terminal.isHibernated, !terminal.hasForegroundProcess else { return }
        relaunch(terminal)
    }

    /// Types the resume in the terminal, at the shell's prompt.
    @discardableResult
    func relaunch(_ terminal: TerminalView) -> Bool {
        guard let resume = terminal.agentResume, !terminal.hasForegroundProcess else { return false }
        terminal.offerRestart(false)
        terminal.isHibernated = false
        sessions.first?.followEnvironment(of: terminal.currentDirectory, to: .resume)
        let command = AgentHibernation.resumeCommand(sessionID: resume.sessionID, folder: resume.folder, configDir: resume.configDir,
                                                     kitSession: resume.kitSession, skipPermissions: settings.store.settings.agents.launchSkipPermissions)
        let transcript = AgentAttachedJob.transcript(sessionID: resume.sessionID, folder: resume.folder, configDir: resume.configDir)
        if let job = AgentAttachedJob.job(transcript: transcript) {
            terminal.session?.write(AgentAttachedJob.attachCommand(job: job, folder: resume.folder, configDir: resume.configDir) + "\n")
        } else {
            terminal.session?.write(" clear && " + command + "\n")
        }
        return true
    }
}

/// The hibernation's one timer (an extension cannot keep it on the app).
@MainActor
enum HibernationClock {
    static var timer: Timer?
}

extension WindowSession {
    /// agents.hibernate: the focused terminal's agent, now, unless it works
    /// or waits for you (that would lose the turn).
    func hibernateFocusedAgent() {
        guard let terminal = tabs?.activeTerminal, let status = terminal.agentStatus,
              status.state != .working, status.state != .blocked, app.hibernate(terminal) else { return NSSound.beep() }
    }

    /// agents.restart: the focused terminal's agent that quit or hibernated.
    func restartFocusedAgent() {
        guard let terminal = tabs?.activeTerminal, app.relaunch(terminal) else { return NSSound.beep() }
    }
}
