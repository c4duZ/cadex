import AppKit
import SSH
import Strings
import UILooks

/// The host form of the SSH card and ⌘K (docs/spec/ssh.md, Editar os hosts): read the block, show
/// it, check it, write ~/.ssh/config (SSHConfigEdit, SSHConfigFile). A host from a file the config
/// includes opens that file instead: the form writes only the config.
extension WindowSession {
    /// ssh.add-host (nil) and ssh.edit-host; `fields` and `problem` bring the form back as it was
    /// with what was wrong.
    func editSSHHost(_ alias: String?, fields given: SSHHostFields? = nil, problem: String? = nil) {
        let path = SSHConfigFile.path
        if let alias, let host = sshHost(alias), host.file != path { return openSSHFile(host.file) }
        let text = SSHConfigFile.text(at: path)
        guard let fields = given ?? (alias.map { SSHConfigEdit.fields(of: $0, in: text) } ?? SSHHostFields()) else {
            return openSSHFile(path)
        }
        var sheet: FrameSheet?
        let form = SSHHostForm(fields, problem: problem,
                               onRemove: alias.map { alias in { [weak self] in sheet?.finish(false); self?.removeSSHHost(alias) } },
                               onOpenFile: alias.map { _ in { [weak self] in sheet?.finish(false); self?.openSSHFile(path) } })
        form.widthAnchor.constraint(equalToConstant: 440).isActive = true
        let title = alias == nil ? T("Add SSH Host", "Adicionar host SSH") : T("Edit SSH Host", "Editar host SSH")
        sheet = FrameSheet.show(in: window, title: title, text: (path as NSString).abbreviatingWithTildeInPath, body: form,
                                primary: alias == nil ? T("Add", "Adicionar") : T("Save", "Salvar"),
                                cancel: T("Cancel", "Cancelar"), first: form.nameField) { [weak self] ok in
            guard ok else { return }
            self?.saveSSHHost(alias, form.fields)
        }
        if let sheet { perfAnswer(sheet, title: title, text: path, accept: false) }
    }

    /// The form's answer into the file, read again now (it may have changed while the form showed).
    private func saveSSHHost(_ alias: String?, _ fields: SSHHostFields) {
        let path = SSHConfigFile.path
        let text = SSHConfigFile.text(at: path)
        let own = Set(alias.flatMap { SSHConfigEdit.fields(of: $0, in: text) }?.names ?? [])
        let taken = Set(SSHController.shared.readHosts().flatMap { [$0.alias] + $0.otherNames }).subtracting(own)
        if let problem = SSHConfigEdit.problem(fields, taken: taken) { return editSSHHost(alias, fields: fields, problem: problem) }
        guard let new = alias.map({ SSHConfigEdit.replacing($0, with: fields, in: text) }) ?? SSHConfigEdit.adding(fields, to: text) else {
            return editSSHHost(nil, fields: fields, problem: T("The host is no longer in the file: it will be added.",
                                                              "O host não está mais no arquivo: ele será adicionado."))
        }
        writeSSHConfig(new)
    }

    /// ssh.remove-host: asked first, then the block and the comments right above it go.
    func removeSSHHost(_ alias: String) {
        let path = SSHConfigFile.path
        if let host = sshHost(alias), host.file != path { return openSSHFile(host.file) }
        let alert = NSAlert()
        alert.messageText = T("Remove \(alias) from ~/.ssh/config?", "Remover \(alias) do ~/.ssh/config?")
        alert.informativeText = T("Its block and the comments right above it go. The file as it was stays in ~/.ssh/config.cadex-backup.",
                                  "O bloco dele e os comentários logo acima saem. O arquivo como estava fica em ~/.ssh/config.cadex-backup.")
        alert.addButton(withTitle: T("Remove", "Remover"))
        alert.addButton(withTitle: T("Cancel", "Cancelar")).keyEquivalent = "\u{1b}"
        alert.beginSheetModal(for: window) { [weak self] response in
            MainActor.assumeIsolated {
                guard response == .alertFirstButtonReturn,
                      let new = SSHConfigEdit.removing(alias, from: SSHConfigFile.text(at: path)) else { return }
                self?.writeSSHConfig(new)
            }
        }
    }

    private func writeSSHConfig(_ text: String) {
        do {
            try SSHConfigFile.write(text, to: SSHConfigFile.path)
            SSHController.shared.reload()
        } catch {
            let alert = NSAlert()
            alert.messageText = T("Could not write ~/.ssh/config", "Não deu para gravar o ~/.ssh/config")
            alert.informativeText = error.localizedDescription
            alert.beginSheetModal(for: window)
        }
    }

    /// The host named `alias` (its name or an alias), wherever it is written.
    private func sshHost(_ alias: String) -> SSHHost? {
        SSHController.shared.readHosts().first { $0.alias == alias || $0.otherNames.contains(alias) }
    }

    func openSSHFile(_ path: String) { opener?.open(path) }
}
