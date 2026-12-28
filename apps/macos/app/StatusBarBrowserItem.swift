import AppKit
import Icons
import Menus
import Preview
import StatusBar
import Strings
import UILooks

/// The Browser item: is an agent using a page I do not see? "Agent in the browser: localhost:3000",
/// a click shows it; with none, no item. The page has the owner's logins, so it is always said
/// (docs/adr/0054-agent-page-hidden.md).
extension WindowSession {
    func makeBrowserItem() -> StatusItem {
        let label = StatusLabel(icon: .globe, tip: T("The page an agent uses hidden", "A página que um agente usa escondida"))
        label.isHidden = true
        label.maxTextWidth = UILooks.pt(DesignTokens.Tab.maxTitle) * 2
        let card = attachCard(to: label, clicks: false) { [weak self] close in self?.browserCard(close: close) ?? NSView() }
        // One page: the click shows it. More: the card, to choose.
        label.onClick = { [weak self, weak card] in
            if HiddenPages.shared.inUse.count == 1 { _ = self?.commands.run("preview.show-agent-page") } else { card?.click() }
        }
        let item = StatusItem(id: "browser", title: T("Agent's browser", "Navegador do agente"),
                              subtitle: T("The page an agent uses without showing it", "A página que um agente usa sem mostrar"),
                              icon: .globe, side: .left, view: label)
        let show = { [weak label, weak card] in
            let pages = HiddenPages.shared.inUse
            label?.isHidden = pages.isEmpty
            if let first = pages.first {
                label?.text = pages.count == 1 ? T("Agent in the browser: \(first.place)", "Agente no navegador: \(first.place)")
                    : T("\(pages.count) agents in the browser", "\(pages.count) agentes no navegador")
            }
            card?.refresh()
        }
        var token: UUID?
        item.onVisible = { visible in
            if visible {
                token = HiddenPages.shared.watch { show() }
                show()
            } else if let held = token {
                HiddenPages.shared.unwatch(held)
                token = nil
            }
        }
        return item
    }

    private func browserCard(close: @escaping () -> Void) -> NSView {
        let pages = HiddenPages.shared.inUse
        let rows = pages.map { page in
            StatusCard.Row(page.place, detail: PreviewDeck.agentName?(page.terminal), value: page.isClean ? T("no logins", "sem logins") : nil,
                           dot: page.isActing ? DesignTokens.Color.stateWorking : DesignTokens.Color.stateDone,
                           buttons: [.init(.hand, tip: T("Stop the agent on this page", "Parar o agente nesta página")) { [weak self] in
                               _ = self?.opener?.runCommandWith?("preview.stop-hidden-agent", ["terminal": page.terminal])
                           }]) { [weak self] in _ = self?.opener?.runCommandWith?("preview.show-agent-page", ["terminal": page.terminal]) }
        }
        let said = pages.isEmpty ? T("No agent is using a hidden page.", "Nenhum agente está usando uma página escondida.")
            : T("In use without a panel. Click to see it as it is.", "Em uso sem abrir o painel. Clique para ver como está.")
        return StatusCard.build([.header(T("Agent's browser", "Navegador do agente")), .say(said)] + (rows.isEmpty ? [] : [.rows(rows)]), close: close)
    }
}
