import CommandPalette
import Darwin
import Foundation
import Icons
import StatusBar
import Strings
import Terminal

/// ports.stop: the ports the programs in this window's terminals listen on, in ⌘K; the chosen one's
/// process gets SIGTERM; and the servers left behind by a closed terminal, as in the This Mac card. The bar's Ports item left on 2026-12-25 (a list of ports said nothing to do;
/// a server left behind is in the This Mac card); the command stays, read when it runs.
extension WindowSession {
    func stopPortCommand() -> Command {
        Command(id: "ports.stop", title: T("Stop a Listening Port", "Parar uma porta ouvindo"),
                keywords: ["port", "porta", "kill", "stop", "parar", "server", "servidor", "localhost"], category: .terminal,
                action: .run { [weak self] in self?.chooseStopPort() })
    }

    private func chooseStopPort() {
        let groups = everyTerminal.map(\.foregroundGroup).filter { $0 > 0 }
        let items = ListeningPorts.listeners(inGroups: groups).map { listener in
            PaletteItem(id: "\(listener.pid)", title: "localhost:\(listener.port)",
                        detail: ProcessTable.name(listener.pid) + " · pid \(listener.pid)")
        }
        + ForgottenServer.now().map { server in
            PaletteItem(id: "\(server.pid)", title: "localhost:\(server.port)",
                        detail: T("forgotten, its terminal is closed", "esquecido, o terminal dele já fechou") + " · \(server.folder) · pid \(server.pid)")
        }
        palette?.open(ChoiceSource(placeholder: T("Stop which port?", "Parar qual porta?"), empty: T("No program is listening", "Nenhum programa ouvindo"),
                                  icon: .plug, items: items) { id in
            guard let pid = Int32(id), pid > 0 else { return }
            kill(pid, SIGTERM)
        })
    }
}

/// A plain list for ⌘K: titles and details, choosing one runs `choose` with its id.
@MainActor
final class ChoiceSource: PaletteSource {
    private let items: [PaletteItem]
    private let pick: (String) -> Void
    let placeholder: String
    let emptyText: String
    let icon: Icon

    init(placeholder: String, empty: String, icon: Icon, items: [PaletteItem], pick: @escaping (String) -> Void) {
        self.placeholder = placeholder
        self.emptyText = empty
        self.icon = icon
        self.items = items
        self.pick = pick
    }

    func search(_ query: String, show: @escaping @MainActor ([PaletteItem], String?) -> Void) {
        show(items.filter { query.isEmpty || $0.title.localizedCaseInsensitiveContains(query) || ($0.detail ?? "").localizedCaseInsensitiveContains(query) }, nil)
    }

    func choose(_ item: PaletteItem) { pick(item.id) }
    func stop() {}
    var width: CGFloat? { nil }
    var showsFooter: Bool { true }
}
