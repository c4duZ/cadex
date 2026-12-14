import AppKit
import Menus
import Agents
import Icons
import SourceControl
import StatusBar
import Strings
import UILooks

/// The status bar items of the new frame (plan 26 phase B; docs/spec/status-bar.md;
/// docs/design/work-frame/screens.md, StatusBar): Project, Agents in two counts, Memory,
/// keep-awake and the update, the last two moved from the title bar. Every click runs a command
/// by id (ADR 0005); an item with a card on hover has no click, its card's buttons act (a click
/// opened a page when you only meant to read the card, the owner, 2026-11-20).
extension WindowSession {
    /// "cadex · main ↑3": the project and its branch. Shown or not, the branch comes from the
    /// status the Changes panel already reads.
    func makeProjectItem() -> StatusItem {
        let label = StatusLabel(icon: nil, tip: T("The project and its branch", "O projeto e o branch dele"))
        // Room for two tab titles: a long branch is cut, not pushing the bar (owner, 2026-10-22).
        label.maxTextWidth = UILooks.pt(DesignTokens.Tab.maxTitle) * 2
        attachCard(to: label) { [weak self] close in self?.projectCard(close: close) ?? NSView() }
        projectLabel = label
        return StatusItem(id: "project", title: T("Project", "Projeto"),
                          subtitle: T("The project, its branch, commits to push ↑ and to pull ↓", "O projeto, o branch, commits a enviar ↑ e a receber ↓"),
                          icon: .folder, side: .left, view: label)
    }

    /// The project's name and the branch line, as either changes: the branch from git, the name
    /// when the folder changes (showLocation), with the branch last read.
    func showProject(branch: SourceControlController.Branch?) {
        lastBranch = branch
        let project = TitleBarView.location(of: folder.root).project
        projectLabel?.text = [project, branch.map(Self.branchText)].compactMap { $0 }.joined(separator: " · ")
    }

    /// "● 3 working": the blue of the state glyph, nothing when it is zero; read only while shown.
    /// The requests are not counted here: their home is the sidebar's queue (ADR 0039).
    func makeAgentsItem() -> StatusItem {
        let working = StatusLabel(icon: nil, tip: T("Agents working", "Agentes trabalhando"))
        working.dot = DesignTokens.Color.stateWorking
        // Nothing until the first count, and a zero count shows nothing (a bare dot said nothing).
        working.isHidden = true
        let row = NSStackView(views: [working])
        row.isHidden = true
        attachCard(to: row) { [weak self] close in self?.agentsCard(close: close) ?? NSView() }
        let item = StatusItem(id: "agents", title: T("Agents", "Agentes"),
                              subtitle: T("How many agents work", "Quantos agentes trabalham"),
                              icon: .sparkle, side: .left, view: row)
        var token: UUID?
        var attention: UUID?
        let show = { [weak working, weak row] in
            let busy = AgentsController.shared.counts.working
            working?.text = T("\(busy) working", "\(busy) trabalhando")
            working?.isHidden = busy == 0
            // Zero: the item takes no room, or the bar showed a double gap.
            row?.isHidden = busy == 0
        }
        item.onVisible = { visible in
            if visible {
                token = AgentsController.shared.watch { show() }
                attention = AgentAttention.shared.watch { show() }
            } else {
                if let id = token { AgentsController.shared.stop(id) }
                if let id = attention { AgentAttention.shared.stop(id) }
                token = nil
                attention = nil
            }
        }
        return item
    }

    /// "Memory": opens the project's memory (memory.show). The page count of the mockup waits for
    /// a cheap way to read it (the wiki is not read with the item alone).
    func makeMemoryItem() -> StatusItem {
        let label = StatusLabel(icon: nil, tip: T("The project's memory", "A memória do projeto"))
        label.text = T("Memory", "Memória")
        attachCard(to: label) { [weak self] close in self?.memoryCard(close: close) ?? NSView() }
        return StatusItem(id: "memory", title: T("Memory", "Memória"),
                          subtitle: T("Opens the project's memory", "Abre a memória do projeto"),
                          icon: .memory, side: .right, view: label)
    }

    /// The coffee, always in sight as it was in the title bar: filled while on (power.toggle).
    func makeKeepAwakeItem() -> StatusItem {
        let label = StatusLabel(icon: .coffee, tip: T("Keep awake", "Manter acordado"))
        label.onClick = { [weak self] in _ = self?.commands.run("power.toggle") }
        label.rightMenu = { [weak self] in self?.keepAwakeMenu() ?? [] }
        keepAwakeLabel = label
        return StatusItem(id: "keepAwake", title: T("Keep awake", "Manter acordado"),
                          subtitle: T("The coffee: keeps the computer awake", "O café: mantém o computador acordado"),
                          icon: .coffee, side: .right, view: label)
    }

    /// The coffee's right click (the owner, 2026-12-14): the click turns on the default; here the
    /// other ways now, and the screen and the lid on battery, which stay as chosen. ✓ what holds.
    func keepAwakeMenu() -> [MenuEntry] {
        let power = app.power, prefs = app.settings.store.settings.power
        func entry(_ title: String, _ on: Bool, _ id: String) -> MenuEntry {
            MenuEntry(title, icon: on ? .check : nil) { [weak self] in _ = self?.commands.run(id) }
        }
        var entries = [
            entry(T("Keep Awake Always", "Manter acordado sempre"), power.mode == .always && power.until == nil, "power.keep-awake"),
            entry(T("Keep Awake While a Program Runs", "Manter acordado com programa rodando"), power.mode == .running, "power.keep-awake-while-running"),
            entry(T("Keep Awake for 1 Hour", "Manter acordado por 1 hora"), power.until != nil, "power.keep-awake-hour"),
        ]
        if power.mode != .off { entries.append(entry(T("Turn Off", "Desligar"), false, "power.allow-sleep")) }
        entries += [.separator,
                    entry(T("Screen On", "Tela acesa"), prefs.keepDisplayOn, "power.toggle-display"),
                    entry(T("Keep Running with the Lid Closed on Battery", "Continuar rodando com a tampa fechada na bateria"), prefs.lidOnBattery, "power.toggle-lid-on-battery"),
                    .separator,
                    entry(T("Keep Awake Settings…", "Configurações do manter acordado…"), false, "settings.open-power")]
        return entries
    }

    /// "Update to 2.6", in the accent, only while there is one (app.check-for-updates).
    func makeUpdateItem() -> StatusItem {
        let label = StatusLabel(icon: .arrowCircleUp, tip: "")
        label.tint = DesignTokens.Color.stateWorking
        label.onClick = { [weak self] in _ = self?.commands.run("app.check-for-updates") }
        label.isHidden = true
        updateLabel = label
        return StatusItem(id: "update", title: T("Update", "Atualização"),
                          subtitle: T("Shows only when there is a new Cadex", "Só aparece com um Cadex novo"),
                          icon: .arrowCircleUp, side: .right, view: label)
    }

    /// Keep-awake's state: the coffee filled while on; the tip says the state.
    func showPower() {
        keepAwakeLabel?.setIcon(.coffee, filled: app.power.mode != .off)
        keepAwakeLabel?.setTip(app.powerTip)
    }

    /// The update item, only while there is one to install or finish.
    func showUpdate() {
        updateLabel?.isHidden = !app.updates.showsButton
        updateLabel?.text = app.updates.buttonTip
        updateLabel?.setTip(app.updates.buttonTip)
    }
}
