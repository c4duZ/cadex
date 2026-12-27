import AgentTools
import Agents
import AppKit
import Strings
import Tabs
import Terminal

/// What brings an agent back (docs/spec/agents.md, Retomar): the hooks tell each terminal its
/// conversation; reopening the app types `claude --resume <id>` by the kit in each pane that ran
/// one, and an agent that quit on its own gets "Restart". Cadex never ends an agent for being
/// quiet: hibernation went away (the owner, 2026-12-23: "claudes abertos ficam abertos").
extension AppDelegate {
    func startAgentRestore() {
        TabsController.restoreAgent = { [weak self] terminal, agent, running in self?.restoreAgent(terminal, agent, running: running) }
    }

    /// A pane reopened with the Claude it ran (the owner, 2026-11-20: "como se desse /resume, tudo
    /// igual"): the conversation comes back in its account with the flags it was opened with (the
    /// kit session's), typed once the new shell is ready; one whose shell the daemon kept runs on, only known again.
    func restoreAgent(_ terminal: TerminalView, _ agent: TabsSnapshot.PaneAgent, running: Bool) {
        // The folder the conversation began in, not one an agent's `cd` left in projects.json.
        let transcript = AgentResume.findTranscript(sessionID: agent.sessionID, configDir: agent.configDir)
        let folder = transcript.flatMap(AgentResume.launchFolder) ?? agent.folder
        let agent = TabsSnapshot.PaneAgent(sessionID: agent.sessionID, folder: folder, configDir: agent.configDir,
                                           kitSession: agent.kitSession)
        terminal.agentResume = TerminalAgentResume(sessionID: agent.sessionID, folder: agent.folder, configDir: agent.configDir, kitSession: agent.kitSession)
        offerRestartOnEnd(terminal)
        guard !running else { return }
        // A pane that showed a background session (opened there by /resume) gets that session back.
        let attached = AgentAttachedJob.transcript(sessionID: agent.sessionID, folder: agent.folder, configDir: agent.configDir)
        if let job = AgentAttachedJob.job(transcript: attached) {
            return terminal.typeWhenReady(AgentAttachedJob.attachCommand(job: job, folder: agent.folder, configDir: agent.configDir) + "\n")
        }
        // " clear && ": the long command the shell echoes does not stay above the conversation (the
        // owner, 2026-11-20); the leading space keeps it out of a history that ignores those.
        terminal.typeWhenReady(" clear && " + AgentResume.resumeCommand(sessionID: agent.sessionID, folder: agent.folder, configDir: agent.configDir,
                                                                           kitSession: agent.kitSession,
                                                                           skipPermissions: settings.store.settings.agents.launchSkipPermissions) + "\n")
    }

    func saveProjectsSoon() {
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
        if event.event == "SessionEnd", event.reason == "resume" { terminal.leaveConversation() }
        if event.event == "SessionStart" { terminal.conversationStarted(redrawn: ["clear", "compact"].contains(event.source)) }
        let old = terminal.agentResume
        if let id = event.sessionID, !id.isEmpty {
            let configDir = event.transcriptPath.map { AgentResume.configDir(transcript: $0) } ?? old?.configDir
            terminal.agentResume = TerminalAgentResume(sessionID: id, folder: launchFolder(event, old: old, terminal: terminal),
                                                       configDir: configDir, kitSession: event.kitSession ?? old?.kitSession)
        }
        // A new conversation in this pane goes into projects.json now, not only on quitting: a crash
        // kept the conversation from coming back.
        if terminal.agentResume?.sessionID != old?.sessionID { saveProjectsSoon() }
        offerRestartOnEnd(terminal)
        guard event.event == "SessionEnd" else { return }
        // Still running after it (/clear starts a new one): nothing.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak terminal] in
            MainActor.assumeIsolated {
                guard let terminal, !terminal.hasForegroundProcess, terminal.agentResume != nil else { return }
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
        if let first = event.transcriptPath.flatMap(AgentResume.launchFolder) { return first }
        if event.source != "startup", let old { return old.folder }
        return event.cwd ?? old?.folder ?? terminal.currentDirectory ?? NSHomeDirectory()
    }

    /// Types the resume in the terminal, at the shell's prompt.
    @discardableResult
    func relaunch(_ terminal: TerminalView) -> Bool {
        guard let resume = terminal.agentResume, !terminal.hasForegroundProcess else { return false }
        terminal.offerRestart(false)
        sessions.first?.resumeEnvironment(of: terminal.currentDirectory)
        let command = AgentResume.resumeCommand(sessionID: resume.sessionID, folder: resume.folder, configDir: resume.configDir,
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

extension WindowSession {
    /// agents.restart: the focused terminal's agent that quit.
    func restartFocusedAgent() {
        guard let terminal = tabs?.activeTerminal, app.relaunch(terminal) else { return NSSound.beep() }
    }
}
