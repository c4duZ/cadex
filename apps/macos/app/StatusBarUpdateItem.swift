import AppKit
import Icons
import Menus
import StatusBar
import Strings
import UILooks
import Updates

/// The Update item, in the bar only while Cadex, Claude Code or Codex has a new version
/// (docs/spec/updates.md); its card updates each one in place.
extension WindowSession {
    func makeUpdateItem() -> StatusItem {
        let label = StatusLabel(icon: .arrowCircleUp, tip: T("Updates", "Atualizações"))
        label.iconTint = { DesignTokens.Color.stateWorking }
        label.isHidden = true
        let card = attachCard(to: label) { [weak self] close in self?.updateCard(close: close) ?? NSView() }
        updateWorker.onChange = { [weak card] in card?.refresh() }
        card.onOpenChange = { [weak self] open in
            guard !open else { return }
            self?.updateWorker.forgetProblem()
            self?.app.updates.tools.forgetDone()
        }
        updateCard = card
        updateLabel = label
        return StatusItem(id: "update", title: T("Update", "Atualização"),
                          subtitle: T("Shows only with a new Cadex, Claude Code or Codex", "Só aparece com um Cadex, um Claude Code ou um Codex novo"),
                          icon: .arrowCircleUp, side: .right, view: label)
    }

    /// The item, only while there is something to install or finish.
    func showUpdate() {
        let updates = app.updates
        let shows = updates.showsCadex || !updates.tools.pending.isEmpty
        updateLabel?.isHidden = !shows
        updateLabel?.text = !updates.showsCadex ? T("Updates", "Atualizações") : updates.buttonTip
        updateLabel?.setTip(updateLabel?.text)
        if shows { updateCard?.refresh() } else { updateCard?.close() }
    }

    private func updateCard(close: @escaping () -> Void) -> NSView {
        let updates = app.updates
        var blocks: [StatusCard.Block] = [.header(T("Updates", "Atualizações"))]
        var actions: [StatusCard.Action] = []
        if updates.showsCadex {
            let version = updates.pendingVersion.map { "Cadex " + $0 } ?? "Cadex"
            switch updates.state {
            case .installed:
                blocks.append(.say(T("\(version) is in place. Reopen to use it.", "O \(version) já está no lugar. Reabra para usar.")))
                actions.append(.init(T("Reopen now", "Reabrir agora"), primary: true, run: act("app.install-update")))
            case .downloading:
                blocks.append(.say(updates.buttonTip))
                var busy = StatusCard.Action(T("Downloading…", "Baixando…"), stays: true) {}
                busy.phase = .running(busy.title)
                actions.append(busy)
            default:
                blocks.append(.say(T("\(version) is out. You have \(updates.currentVersion).", "\(version) saiu. Você tem a \(updates.currentVersion).")))
                if case .available(let release) = updates.state { blocks.append(.rows(Self.highlights(release.notes).map { .init($0, icon: .check) })) }
                actions = [updateWorker.action(T("Update Cadex", "Atualizar o Cadex"), key: "cadex", primary: true, running: T("Downloading…", "Baixando…"),
                                               done: T("Downloaded", "Baixada"), again: T("Try again", "Tentar de novo")) { [weak self] in await self?.app.updates.installInPlace() },
                           .init(T("Skip this version", "Pular esta versão"), stays: true, run: act("app.skip-update"))]
            }
        }
        let tools = updates.tools.pending
        if !tools.isEmpty {
            if !updates.showsCadex {
                blocks.append(.say(tools.count == 1 ? T("\(tools[0].name) has a new version.", "O \(tools[0].name) tem versão nova.")
                    : T("The agents have new versions.", "Os agentes têm versão nova.")))
            }
            blocks += [.section(T("Agents", "Agentes")), .rows(tools.map(toolRow))]
        }
        if !actions.isEmpty { blocks.append(.actions(actions)) }
        return StatusCard.build(blocks, close: close)
    }

    private func toolRow(_ tool: ToolUpdates.Tool) -> StatusCard.Row {
        var row = StatusCard.Row(tool.name, detail: tool.installed + " → " + tool.latest, icon: .terminal)
        let update = StatusCard.RowButton(.arrowCircleUp, tip: T("Update \(tool.name)", "Atualizar o \(tool.name)")) { [weak self] in
            _ = self?.app.updates.tools.update(tool.id)
        }
        switch tool.phase {
        case .waiting: row.buttons = [update]
        case .updating: row.value = T("updating…", "atualizando…")
        case .done:
            row.detail = nil
            row.value = T("up to date, ", "em dia, ") + tool.installed
        case .failed(let words):
            row.detail = words.isEmpty ? nil : Self.cut(words, 60)
            row.value = T("not updated", "não atualizou")
            row.warn = true
            row.buttons = [update]
        }
        return row
    }

    /// The first items of the notes, each in a line: "**A slim header** on each pane…" → "A slim header".
    static func highlights(_ notes: String) -> [String] {
        notes.split(separator: "\n").map(String.init).filter { $0.hasPrefix("- ") }.prefix(4).map { line in
            let text = String(line.dropFirst(2)).replacingOccurrences(of: "`", with: "")
            let bold = text.components(separatedBy: "**")
            // "**Fix:** the rest" says nothing by its bold alone.
            if bold.count > 2, bold[0].isEmpty, !bold[1].hasSuffix(":") { return bold[1].trimmingCharacters(in: CharacterSet(charactersIn: " .:")) }
            return text.replacingOccurrences(of: "**", with: "")
        }
    }
}
