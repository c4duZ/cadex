import AppKit
import AgentTools
import Icons
import Menus
import Preview
import Machines
import SSH
import Strings
import UILooks
import StatusBar
import Terminal

/// The tailnet's machines in this window (docs/spec/machines.md, plan 23):
/// machines.connect's ssh tab (the bar's item is StatusBarMachinesItem.swift).
extension WindowSession {
    /// machines.connect: a new tab typing `ssh '<user>@<machine>'`. The user
    /// is asked the first time on each machine (this Mac's user offered)
    /// and kept in machines.users; `askUser` (⌥↩) asks again.
    func connectMachine(_ machine: Machine, askUser: Bool) {
        let known = settings.store.settings.machines.users[machine.address]
        if let known, !askUser { return openMachineTab(machine, user: known) }
        let field = NSTextField(string: known ?? NSUserName())
        showSheet(T("Connect to ", "Conectar a ") + machine.name,
                  T("With which user? Cadex remembers it for this machine.", "Com que usuário entrar? O Cadex lembra dele para esta máquina."),
                  body: FrameField.labeled(T("User", "Usuário"), FrameField.field(field)), primary: T("Connect", "Conectar"), cancel: T("Cancel", "Cancelar"),
                  first: field) { [weak self] ok in
            let user = field.stringValue.trimmingCharacters(in: .whitespaces)
            guard ok, !user.isEmpty, let self else { return }
            self.settings.store.update { $0.machines.users[machine.address] = user }
            self.openMachineTab(machine, user: user)
        }
    }

    private func openMachineTab(_ machine: Machine, user: String) {
        guard let tabs else { return }
        tabs.newTab()
        let target = user + "@" + machine.address
        let quoted = "'" + target.replacingOccurrences(of: "'", with: "'\\''") + "'"
        tabs.activeTerminal?.typeWhenReady("ssh \(quoted)\n")
    }
}

/// For the whole app: a terminal's `http://ubuntu-dev:3000` is offered in
/// the preview only when it names a machine of the tailnet (plan 23).
extension AppDelegate {
    func startMachines() {
        TerminalView.isOwnHost = { host, answer in MachinesController.shared.isMachine(host, then: answer) }
        // A device of the owner reaching this Mac through the tailnet speaks
        // the app socket's protocol (plan 23, phase F).
        TailnetListener.shared.onAccepted = { AgentToolsServer.shared.serveRemote($0) }
    }
}

/// Sharing the focused preview's local server (plan 23, phase G): the
/// commands, the preview bar's button (it runs machines.share-port by id),
/// the confirmation for the internet and the address shown with copy/open.
extension WindowSession {
    func shareActions() -> ShareActions {
        ShareActions(focusedLocalPort: { [weak self] in
            TailscaleServe.localPort(of: PreviewDeck.shown(in: self?.tabs?.activeDocument)?.currentURL)
        }, confirmPublic: { [weak self] port, then in
            self?.confirm(T("Share localhost:\(port) on the internet?", "Compartilhar localhost:\(port) na internet?"),
                          T("Anyone with the address can open it, not only your devices, until you stop it (Funnel, a Tailscale beta).",
                            "Qualquer pessoa com o endereço abre, não só os seus aparelhos, até você parar (Funnel, um beta do Tailscale)."),
                          button: T("Share Publicly", "Compartilhar em público"), then: then)
        }, shared: { [weak self] url in
            guard let self else { return }
            let link = FrameField.text(url)
            link.isSelectable = true
            let open = DesignButton.make(T("Open in the browser", "Abrir no navegador"), .secondary, compact: true) {
                if let link = URL(string: url) { NSWorkspace.shared.open(link) }
            }
            self.showSheet(T("Shared", "Compartilhado"),
                           T("\"Stop Sharing a Preview\" in ⌘K turns it off.", "\"Parar de compartilhar um preview\" no ⌘K desliga."),
                           body: FrameField.column([link, open], gap: 10), primary: T("Copy link", "Copiar link"), cancel: T("Close", "Fechar")) { ok in
                guard ok else { return }
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(url, forType: .string)
            }
        }, failed: { [weak self] message in
            self?.say(T("Not shared", "Não compartilhado"), message)
        })
    }
}

extension AppDelegate {
    /// The preview bar's sharing button, while machines.tailscale is on: a
    /// menu with the three commands (share on the tailnet, on the internet,
    /// stop), each run by id; the ones that cannot run now are greyed.
    func startPreviewSharing() {
        PreviewDocument.barExtras = { document in
            guard MachinesController.shared.isEnabled else { return [] }
            return [PreviewBarExtra(icon: .globe, tip: T("Share on Tailnet…", "Compartilhar na tailnet…")) { [weak document] in
                let run = { (id: String) in _ = document?.runCommand?(id) }
                let shares = !TailnetShares.shared.all.isEmpty
                return [
                    MenuEntry(T("Share on Tailnet", "Compartilhar na tailnet"), icon: .globe) { run("machines.share-port") },
                    MenuEntry(T("Share Publicly…", "Compartilhar em público…"), icon: .globe,
                              isEnabled: MachinesController.shared.status?.funnelAllowed == true) { run("machines.share-public") },
                    MenuEntry(T("Stop Sharing…", "Parar de compartilhar…"), icon: .x, isEnabled: shares) { run("machines.stop-sharing") },
                ]
            }]
        }
    }
}
