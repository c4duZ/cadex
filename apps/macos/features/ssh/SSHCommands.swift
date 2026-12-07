import CommandPalette
import Icons
import Strings

/// The SSH commands (ADR 0005): connect to a host from ⌘K (the list of
/// ~/.ssh/config's hosts, each with how it answered), test them again, and edit the file a host at
/// a time (docs/spec/ssh.md, Editar os hosts).
@MainActor
public enum SSHCommands {
    /// `connect` opens a terminal tab running `ssh <alias>` (the app's); `edit` opens the host form
    /// (nil: a new host), `remove` asks and removes, `openFile` opens a file in Cadex.
    public static func all(palette: CommandPaletteController, connect: @escaping @MainActor (String) -> Void,
                           edit: @escaping @MainActor (String?) -> Void, remove: @escaping @MainActor (String) -> Void,
                           openFile: @escaping @MainActor (String) -> Void) -> [Command] {
        let noHosts: @MainActor @Sendable () -> String? = { SSHController.shared.readHosts().isEmpty ? T("No hosts in ~/.ssh/config", "Nenhum host no ~/.ssh/config") : nil }
        return [
            Command(id: "ssh.connect", title: T("Connect with SSH", "Conectar por SSH"),
                    keywords: ["ssh", "server", "vps", "host", "servidor", "conectar"], category: .terminal,
                    action: .run { palette.open(SSHHostSource(T("Connect to a host", "Conectar a um host"), choose: connect)) }),
            Command(id: "ssh.test-again", title: T("Test SSH Hosts Again", "Testar os hosts SSH de novo"),
                    keywords: ["ssh", "ping", "vps", "server", "testar"], category: .terminal,
                    action: .run { SSHController.shared.testNow() },
                    unavailableReason: { SSHController.shared.hosts.isEmpty ? T("No hosts in ~/.ssh/config", "Nenhum host no ~/.ssh/config") : nil }),
            Command(id: "ssh.add-host", title: T("Add SSH Host…", "Adicionar host SSH…"),
                    keywords: ["ssh", "host", "server", "vps", "new", "add", "config", "servidor", "novo", "adicionar"], category: .terminal,
                    action: .run { edit(nil) }),
            Command(id: "ssh.edit-host", title: T("Edit SSH Host…", "Editar host SSH…"),
                    keywords: ["ssh", "host", "server", "vps", "edit", "rename", "alias", "config", "servidor", "editar", "renomear", "apelido"],
                    category: .terminal,
                    action: .run { palette.open(SSHHostSource(T("Edit which host", "Editar qual host"), choose: edit)) },
                    unavailableReason: noHosts),
            Command(id: "ssh.remove-host", title: T("Remove SSH Host…", "Remover host SSH…"),
                    keywords: ["ssh", "host", "server", "vps", "remove", "delete", "config", "servidor", "remover", "apagar"], category: .terminal,
                    action: .run { palette.open(SSHHostSource(T("Remove which host", "Remover qual host"), choose: remove)) },
                    unavailableReason: noHosts),
            Command(id: "ssh.open-config", title: T("Open ~/.ssh/config", "Abrir o ~/.ssh/config"),
                    keywords: ["ssh", "config", "file", "hosts", "edit", "arquivo", "editar"], category: .terminal,
                    action: .run { openFile(SSHConfigFile.path) }),
        ]
    }

    /// "up 20 ms", "down", "via bastion".
    public static func describe(_ reach: SSHController.Reach, host: SSHHost) -> String {
        switch reach {
        case .up(let ms): T("up \(ms) ms", "no ar, \(ms) ms")
        case .down: T("down", "fora do ar")
        case .testing: T("testing…", "testando…")
        case .proxied: T("via ", "via ") + (host.proxy ?? "")
        case .unknown: ""
        }
    }
}

/// ⌘K's list of hosts; choosing one connects, or opens its form, or removes it.
@MainActor
final class SSHHostSource: PaletteSource {
    private let prompt: String
    private let choose: (String) -> Void

    init(_ prompt: String, choose: @escaping (String) -> Void) {
        self.prompt = prompt
        self.choose = choose
    }

    var placeholder: String { prompt }
    var emptyText: String { T("No such host in ~/.ssh/config", "Nenhum host assim no ~/.ssh/config") }
    var icon: Icon { .terminalWindow }

    func search(_ query: String, show: @escaping @MainActor ([PaletteItem], String?) -> Void) {
        // Hosts are listed without testing them: the palette asks nothing of the network.
        let controller = SSHController.shared
        let hosts = controller.hosts.isEmpty ? controller.readHosts() : controller.hosts
        let items = hosts.filter { host in
            query.isEmpty || ([host.alias] + host.otherNames).contains { $0.localizedCaseInsensitiveContains(query) }
        }.map { host in
            PaletteItem(id: host.alias, title: host.alias,
                        detail: SSHCommands.describe(controller.reach[host.alias] ?? .unknown, host: host), icon: .terminalWindow)
        }
        show(items, nil)
    }

    func choose(_ item: PaletteItem) { choose(item.id) }

    func stop() {}
}
