import CommandPalette
import Strings

/// The Cadex Web's commands (ADR 0005; docs/spec/web.md, Ligar e abrir).
/// The app says whether it is on and does the work: starting the listener
/// needs the machines feature, which this one does not import.
public enum WebCommands {
    public struct Actions {
        public let isOn: @MainActor () -> Bool
        public let toggle: @MainActor () -> Void
        public let showAddress: @MainActor () -> Void

        public init(isOn: @escaping @MainActor () -> Bool, toggle: @escaping @MainActor () -> Void,
                    showAddress: @escaping @MainActor () -> Void) {
            self.isOn = isOn
            self.toggle = toggle
            self.showAddress = showAddress
        }
    }

    @MainActor
    public static func all(_ actions: Actions) -> [Command] {
        let keywords = ["web", "phone", "iphone", "celular", "telefone", "tailscale", "tailnet", "mobile", "qr"]
        return [
            Command(id: "web.toggle", title: T("Turn the Cadex Web On or Off", "Ligar ou desligar o Cadex Web"),
                    keywords: keywords + ["toggle", "ligar", "desligar"], category: .app,
                    action: .run { actions.toggle() }),
            Command(id: "web.show-address", title: T("Show the Cadex Web Address", "Mostrar o endereço do Cadex Web"),
                    keywords: keywords + ["address", "endereço", "link", "url"], category: .app,
                    action: .run { actions.showAddress() },
                    unavailableReason: { actions.isOn() ? nil : T("The Cadex Web is off", "O Cadex Web está desligado") }),
        ]
    }
}
