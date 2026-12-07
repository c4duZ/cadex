import AppKit
import Strings
import UILooks

/// The host form (docs/spec/ssh.md, Editar os hosts): the name, the aliases, the address, the user,
/// the port, the key and the jump host of one `Host` block. The app shows it in the frame's sheet and
/// writes what it says through SSHConfigEdit; `problem` brings the sheet back with what was wrong.
@MainActor
public final class SSHHostForm: NSView {
    typealias NT = DesignTokens.NewTask
    public let nameField = NSTextField()
    private let aliasesField = NSTextField()
    private let addressField = NSTextField()
    private let userField = NSTextField()
    private let portField = NSTextField()
    private let keyField = NSTextField()
    private let jumpField = NSTextField()
    private let problemLabel = FrameField.wrapping("", color: DesignTokens.Color.accentRedText)

    /// `onRemove`, `onOpenFile`: an existing host's buttons (nil when adding one).
    public init(_ fields: SSHHostFields, problem: String? = nil, onRemove: (() -> Void)? = nil, onOpenFile: (() -> Void)? = nil) {
        super.init(frame: .zero)
        nameField.stringValue = fields.names.first ?? ""
        aliasesField.stringValue = fields.names.dropFirst().joined(separator: " ")
        addressField.stringValue = fields.hostName
        userField.stringValue = fields.user
        portField.stringValue = fields.port
        keyField.stringValue = fields.identityFile
        jumpField.stringValue = fields.proxyJump
        nameField.placeholderString = "vps-fba"
        aliasesField.placeholderString = T("Other names, separated by spaces", "Outros nomes, separados por espaço")
        addressField.placeholderString = T("IP or domain, like 31.97.161.201", "IP ou domínio, como 31.97.161.201")
        userField.placeholderString = "root"
        portField.placeholderString = "22"
        keyField.placeholderString = T("Your default key", "A sua chave padrão")
        jumpField.placeholderString = T("Another host to go through (optional)", "Outro host para passar (opcional)")
        problemLabel.stringValue = problem ?? ""
        problemLabel.isHidden = problem == nil
        let choose = DesignButton.make(T("Choose…", "Escolher…"), .secondary) { [weak self] in self?.chooseKey() }
        var rows: [NSView] = [
            problemLabel,
            FrameField.row([FrameField.labeled(T("Name", "Nome"), FrameField.field(nameField)),
                            FrameField.labeled(T("Aliases", "Apelidos"), FrameField.field(aliasesField))]),
            FrameField.labeled(T("Address", "Endereço"), FrameField.field(addressField)),
            FrameField.row([FrameField.labeled(T("User", "Usuário"), FrameField.field(userField)),
                            FrameField.labeled(T("Port", "Porta"), FrameField.field(portField))]),
            FrameField.labeled(T("Key", "Chave"), line([FrameField.field(keyField), choose])),
            FrameField.labeled(T("Go through", "Passar por"), FrameField.field(jumpField)),
        ]
        var buttons: [NSView] = []
        if let onOpenFile { buttons.append(DesignButton.make(T("Open the File", "Abrir o arquivo"), .secondary) { onOpenFile() }) }
        if let onRemove { buttons.append(DesignButton.make(T("Remove This Host…", "Remover este host…"), .secondary) { onRemove() }) }
        if !buttons.isEmpty { rows.append(line(buttons + [NSView()])) }
        let column = FrameField.column(rows, gap: NT.Frame.labelTop)
        addSubview(column)
        NSLayoutConstraint.activate([
            column.topAnchor.constraint(equalTo: topAnchor), column.bottomAnchor.constraint(equalTo: bottomAnchor),
            column.leadingAnchor.constraint(equalTo: leadingAnchor), column.trailingAnchor.constraint(equalTo: trailingAnchor),
        ])
        for row in rows { row.widthAnchor.constraint(equalTo: column.widthAnchor).isActive = true }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("SSHHostForm is created in code") }

    /// What the form says now.
    public var fields: SSHHostFields {
        var fields = SSHHostFields()
        fields.names = SSHConfigEdit.names(from: nameField.stringValue) + SSHConfigEdit.names(from: aliasesField.stringValue)
        fields.hostName = addressField.stringValue.trimmingCharacters(in: .whitespaces)
        fields.user = userField.stringValue.trimmingCharacters(in: .whitespaces)
        fields.port = portField.stringValue.trimmingCharacters(in: .whitespaces)
        fields.identityFile = keyField.stringValue.trimmingCharacters(in: .whitespaces)
        fields.proxyJump = jumpField.stringValue.trimmingCharacters(in: .whitespaces)
        return fields
    }

    private func line(_ views: [NSView]) -> NSView {
        let stack = NSStackView(views: views)
        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = UILooks.pt(NT.Option.gap)
        return stack
    }

    /// A key file, from ~/.ssh first; written with ~ as ssh reads it.
    private func chooseKey() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.showsHiddenFiles = true
        panel.directoryURL = URL(fileURLWithPath: NSHomeDirectory() + "/.ssh")
        guard let window else { return }
        panel.beginSheetModal(for: window) { [weak self] response in
            MainActor.assumeIsolated {
                guard response == .OK, let path = panel.url?.path else { return }
                self?.keyField.stringValue = (path as NSString).abbreviatingWithTildeInPath
            }
        }
    }
}
