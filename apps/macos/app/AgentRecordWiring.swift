import Agents
import AppKit
import Terminal

/// Claude Code's session files (AgentsController) given to the terminals their agents run in: what
/// a terminal shows of a Claude that does not report by OSC 7501 (TerminalView.noteAgentRecord;
/// docs/spec/agents.md, Estado exato).
extension AppDelegate {
    func startAgentRecords() {
        _ = AgentsController.shared.watch { [weak self] in self?.noteAgentRecords() }
    }

    private func noteAgentRecords() {
        var byGroup: [Int32: AgentSession] = [:]
        // A remote session's pid is another machine's; a parked background one has none.
        for session in AgentsController.shared.sessions where session.machine == nil && session.pid > 0 && !session.word.isEmpty {
            byGroup[getpgid(session.pid)] = session
        }
        var changed = false
        for window in sessions {
            for terminal in (window.projects?.projects ?? []).flatMap({ $0.tabs.allTerminals }) {
                let had = terminal.agentStatus != nil
                let group = terminal.foregroundGroup
                terminal.noteAgentRecord(group > 0 ? byGroup[group].flatMap(Self.recordStatus) : nil)
                if had != (terminal.agentStatus != nil) { changed = true }
            }
        }
        // A pane is saved with its conversation only while its agent is known.
        if changed { saveProjectsSoon() }
    }

    /// The file's word as the terminal's state; nil for one this version does not know.
    static func recordStatus(_ session: AgentSession) -> TerminalAgentStatus? {
        let waits = session.waitingFor ?? ""
        let (state, kind): (TerminalAgentStatus.State, TerminalAgentStatus.Kind)
        switch session.word {
        case "busy": (state, kind) = (.working, .none)
        case "idle": (state, kind) = (.idle, .none)
        // A finished turn with a shell left in the background.
        case "shell": (state, kind) = (.done, .none)
        case "waiting": (state, kind) = (.blocked, waits.contains("permission") ? .permission : .question)
        default: return nil
        }
        return TerminalAgentStatus(state: state, kind: kind, app: "claude-code", message: state == .blocked ? waits : "")
    }
}
