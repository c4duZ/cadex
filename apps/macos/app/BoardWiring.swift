import Agents
import AppKit
import Menus
import SourceControl
import CommandPalette
import Orchestration
import Sidebar
import StateGlyph
import Strings
import Terminal
import Worktrees

/// The board in this window (plan 30 B, done with plan 29's review; docs/spec/orchestration.md):
/// view.board and the title bar's board button open it as the page "Board", the title bar saying
/// "All projects". Its cards are the tree's tasks of every project here, each with what its agent
/// does or waits for, and the race, run or automation it belongs to (from the orchestration's
/// records by worktree).
extension WindowSession {
    func boardCommands() -> [Command] {
        [Command(id: "view.board", title: T("Show the Board", "Mostrar o quadro"),
                 keywords: ["board", "kanban", "tasks", "all projects", "quadro", "tarefas", "todos os projetos"], category: .view,
                 action: .run { [weak self] in self?.openBoard() })]
    }

    /// The board's button and view.board open the board, and shut it when it shows: back to the
    /// tab used before (it opened as a page over the whole center, and the button only opened it,
    /// so there was no way out; the owner, 2026-11-18). Esc on the board does the same.
    func openBoard() {
        if tabs?.activeDocument?.identity == BoardDocument.identity { return tabs?.leavePage() ?? () }
        if let open = tabs?.document(identity: BoardDocument.identity) { return tabs?.open(open) ?? () }
        tabs?.open(makeBoard())
    }

    func makeBoard() -> BoardDocument {
        var actions = BoardActions()
        actions.newRace = { [weak self] in _ = self?.commands.run("worktrees.new-race") }
        actions.newTask = { [weak self] in _ = self?.commands.run("worktrees.new-task") }
        actions.open = { [weak self] id in
            if id.hasPrefix(Self.boardTerminal) { self?.pickInTree(.terminal(String(id.dropFirst(Self.boardTerminal.count)))) }
            else { self?.pickInTree(.task(id)) }
        }
        actions.menu = { [weak self] id in
            guard let self else { return [] }
            return id.hasPrefix(Self.boardTerminal) ? self.boardMenu(terminal: String(id.dropFirst(Self.boardTerminal.count))) : self.treeMenu(task: id)
        }
        actions.answer = { ask, reply in Self.answerBoard(ask, reply) }
        actions.load = { [weak self] show in show(self?.boardCards() ?? []) }
        actions.back = { [weak self] in self?.tabs?.leavePage() }
        return BoardDocument(actions: actions)
    }

    /// A card of a project's own agent (not a task's): its id is the terminal's, after this.
    static let boardTerminal = "terminal:"

    /// "approve Bash: make perf" as the mockup's card says it: "Wants to run Bash: make perf".
    static func waitingText(_ waiting: String) -> String {
        guard waiting.hasPrefix("approve ") else { return waiting }
        return T("Wants to run ", "Quer rodar ") + waiting.dropFirst("approve ".count)
    }

    var boardShown: Bool { tabs?.activeDocument?.identity == BoardDocument.identity }

    /// The right click on an agent of a project's own folder: a task's card has the task's menu, and this
    /// one had none (2026-12-23).
    private func boardMenu(terminal key: String) -> [MenuEntry] {
        var entries = [MenuEntry(T("Go to Tab", "Ir à aba"), icon: .terminalWindow) { [weak self] in self?.pickInTree(.terminal(key)) }]
        let terminal = (projects?.projects ?? []).flatMap(\.tabs.allTerminals).first { AppDelegate.key($0) == key }
        if let terminal, terminal.agentStatus?.state == .done, !terminal.agentFinishedUnseen {
            entries.append(MenuEntry(T("Mark as Unread", "Marcar como não lido"), icon: .eye) { AgentAttention.shared.markUnread(key) })
        }
        return entries
    }

    /// The owner's click on a card, by the bell's paths (docs/adr/0023-answer-agent-permissions.md,
    /// docs/adr/0036-owner-words-reach-the-agent.md). The request goes with the click, and is answered only if
    /// it is still open as it was read: answered in the terminal, or another in its place, nothing is
    /// sent. Says whether it was.
    static func answerBoard(_ ask: BoardAsk, _ reply: BoardReply) -> Bool {
        let attention = AgentAttention.shared
        func open() -> AgentRequest? { attention.cards.first { $0.id == ask.id && $0.message == ask.message && askParts($0).body == ask.body } }
        guard let request = open() else { return false }
        switch reply {
        case .allow, .deny:
            guard request.canAnswer else { return false }
            if reply == .allow { attention.approve(request.id) } else { attention.deny(request.id) }
        case .option(let index):
            // It checks the agent's terminal again before each key (AgentsAttention.answer).
            attention.answerQuestion(request.id, asked: ask.message, .option(index))
        }
        return open() == nil
    }
}
