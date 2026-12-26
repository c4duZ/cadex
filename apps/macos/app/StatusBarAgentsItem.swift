import Agents
import AppKit
import Icons
import Menus
import StatusBar
import Strings
import Terminal
import UILooks

/// A terminal of Cadex and the name of its place: the project's, or the drawer.
struct OpenTerminal {
    var place: String
    var view: TerminalView
}

/// The Agents item: is one stopped, waiting for me? "1 waits for you" in amber, else "2 working"
/// with the icon in blue; with none, no item.
extension WindowSession {
    func makeAgentsItem() -> StatusItem {
        let label = StatusLabel(icon: .cursorClick, tip: T("The agents", "Os agentes"))
        label.isHidden = true
        let card = attachCard(to: label) { [weak self] close in self?.agentsCard(close: close) ?? NSView() }
        let item = StatusItem(id: "agents", title: T("Agents", "Agentes"),
                              subtitle: T("Who waits for you, or how many work", "Quem espera você, ou quantos trabalham"),
                              icon: .cursorClick, side: .left, view: label)
        let show = { [weak self, weak label, weak card] in
            guard let self, let label else { return }
            let waiting = AgentAttention.shared.cards.count, working = self.app.workingAgents().count
            label.text = waiting > 0 ? (waiting == 1 ? T("1 waits for you", "1 espera você") : T("\(waiting) wait for you", "\(waiting) esperam você"))
                : T("\(working) working", "\(working) trabalhando")
            label.tint = waiting > 0 ? { DesignTokens.Color.accentAmberText } : nil
            label.iconTint = waiting > 0 ? nil : { DesignTokens.Color.stateWorking }
            label.isHidden = waiting + working == 0
            card?.refresh()
        }
        var tokens: (UUID, UUID)?
        item.onVisible = { visible in
            if visible {
                tokens = (AgentsController.shared.watch { show() }, AgentAttention.shared.watch { show() })
                show()
            } else if let (sessions, attention) = tokens {
                AgentsController.shared.stop(sessions)
                AgentAttention.shared.stop(attention)
                tokens = nil
            }
        }
        return item
    }

    func agentsCard(close: @escaping () -> Void) -> NSView {
        let requests = AgentAttention.shared.cards.sorted { $0.at < $1.at }
        var blocks: [StatusCard.Block] = [.header(T("Agents", "Agentes"))]
        if let first = requests.first {
            let more = requests.count > 1 ? T(" And \(requests.count - 1) more.", " E mais \(requests.count - 1).") : ""
            blocks.append(.say(T("\(first.project) has been stopped for \(Self.ago(first.at)): ", "\(first.project) está parado há \(Self.ago(first.at)): ")
                + Self.cut(Self.askWords(first), 110) + "." + more, warn: true))
        } else {
            blocks.append(.say(T("Nobody waits for you.", "Ninguém espera por você.")))
        }
        var rows = requests.map { request in
            StatusCard.Row(request.project, detail: request.kind == .question ? T("asks you", "pergunta") : T("asks permission", "pede permissão"),
                           value: Self.ago(request.at), dot: DesignTokens.Color.stateNeeds) { [weak self] in self?.goToRequest(request.id) }
        }
        rows += app.workingAgents().map { open in
            let key = AppDelegate.key(open.view)
            let pane = PaneDetails.shared.byTerminal[ObjectIdentifier(open.view)]
            return .init(open.place, detail: pane?.detail, value: pane?.trailing.components(separatedBy: " · ").last,
                         dot: DesignTokens.Color.stateWorking) { [weak app] in app?.goToAgent(key: key, pid: 0) }
        }
        if !rows.isEmpty { blocks.append(.rows(rows)) }
        var actions = [StatusCard.Action(T("Open the board", "Abrir o quadro"), run: act("view.board"))]
        if let first = requests.first {
            actions.insert(.init(T("See the request", "Ver o pedido"), primary: true) { [weak self] in self?.goToRequest(first.id) }, at: 0)
        }
        return StatusCard.build(blocks + [.actions(actions)], close: close)
    }

    /// One line of an agent's words, without its last dot (the sentence has its own).
    static func cut(_ text: String, _ length: Int) -> String {
        let line = text.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
        let short = line.count > length ? line.prefix(length).trimmingCharacters(in: .whitespaces) + "…" : line
        return short.hasSuffix(".") ? String(short.dropLast()) : short
    }
}

extension AppDelegate {
    /// Every terminal of every window, the drawers' too.
    func openTerminals() -> [OpenTerminal] {
        sessions.flatMap { window in
            (window.projects?.projects ?? []).flatMap { project in project.tabs.allTerminals.map { OpenTerminal(place: project.name, view: $0) } }
                + (window.drawer?.tabs.allTerminals ?? []).map { OpenTerminal(place: T("drawer", "gaveta"), view: $0) }
        }
    }

    func workingAgents() -> [OpenTerminal] { openTerminals().filter { $0.view.agentStatus?.state == .working } }
}
