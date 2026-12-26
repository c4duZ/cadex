import AppKit
import Strings

/// Phone and Machines.
extension SettingsCatalog {
    func phone() -> [SettingsGroup] {
        let store = store
        let port = store.settings.web.httpsPort
        // Both count only with what they need on; the line says it instead of a switch that does nothing.
        var web = SettingsItem.toggle(store, T("Cadex on the phone", "Cadex no celular"), nil, \.web.enabled, words: "cadex web page página",
                    help: T("Nothing on the local network or the internet.", "Nada na rede local nem na internet."))
        web.detail = {
            store.settings.machines.tailscale ? T("Only on your devices, by Tailscale", "Só nos seus aparelhos, pelo Tailscale")
                : T("Turn Tailscale on in Machines first", "Ligue antes o Tailscale em Máquinas")
        }
        var notices = SettingsItem.toggle(store, T("Notices on the phone", "Avisos no celular"), nil, \.web.https, words: "https notifications notificações serve",
                    help: T("By your Tailscale's Serve, at https://<this Mac>.ts.net:\(port). Serve must be on for your tailnet once (Tailscale's admin console).",
                            "Pelo Serve do seu Tailscale, em https://<este Mac>.ts.net:\(port). O Serve precisa estar ligado na sua tailnet uma vez (painel do Tailscale)."))
        notices.detail = {
            store.settings.web.enabled ? T("When an agent asks or finishes", "Quando um agente pede ou termina") : T("With Cadex on the phone on", "Com o Cadex no celular ligado")
        }
        return [SettingsGroup(nil, [
            web, notices,
            .button(T("Connect a phone", "Conectar um celular"), nil, T("Show the Code", "Mostrar QR"), words: "qr code address endereço") { [weak self] in self?.run("web.show-address") },
            .link(T("By SSH", "Usar por SSH"), T("For Termius or Blink", "Para quem usa Termius ou Blink"), words: "termius blink mosh") { [weak self] in self?.open(.phoneSSH) },
        ])]
    }

    /// The phone's terminal way (docs/guides/phone.md): what this Mac needs, and what to type there.
    func phoneSSH() -> [SettingsGroup] {
        [
            SettingsGroup(T("On this Mac, once", "Neste Mac, uma vez"), [
                .button(T("Remote Login", "Login Remoto"), T("Only for your user", "Só para o seu usuário"), T("Open Sharing", "Abrir Compartilhamento")) {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.Sharing-Settings.extension") { NSWorkspace.shared.open(url) }
                },
                PhoneSSH.command(),
                .link(T("Keep terminals when Cadex quits", "Manter os terminais ao fechar o Cadex"), T("The phone needs it; in Terminal", "O celular precisa disto; em Terminal")) { [weak self] in self?.open(.terminal) },
            ]),
            SettingsGroup(T("On the phone", "No celular"), [
                PhoneSSH.copy(T("Connect", "Conectar"), "ssh \(NSUserName())@\(PhoneSSH.macName)",
                              help: T("With Tailscale on in the phone, add this Mac as a host in its terminal app.", "Com o Tailscale ligado no celular, cadastre este Mac como host no app de terminal dele.")),
                PhoneSSH.copy(T("The open tabs", "As abas abertas"), "cadex",
                              help: T("A number joins a tab live (Ctrl+\\ d leaves); n opens a terminal and c Claude in a project.", "Um número entra numa aba ao vivo (Ctrl+\\ d sai); n abre um terminal e c o Claude num projeto.")),
                PhoneSSH.copy(T("Claude in a project", "O Claude num projeto"), "cadex new cadex claude", help: T("By the project's name or the start of it.", "Pelo nome do projeto ou o começo dele.")),
                PhoneSSH.copy(T("See what the agent made", "Ver o que o agente fez"), "cadex share index.html",
                              help: T("A link for an hour on your tailnet, opened in Safari.", "Um link por uma hora na sua tailnet, aberto no Safari.")),
                .link(T("The whole guide", "O guia completo"), nil, outside: true) {
                    if let url = URL(string: "https://github.com/c4duZ/cadex/blob/main/docs/guides/phone.md") { NSWorkspace.shared.open(url) }
                },
            ]),
        ]
    }

    func machines() -> [SettingsGroup] {
        [SettingsGroup(nil, [
            .toggle(store, T("Show Tailscale's machines", "Mostrar as do Tailscale"), nil, \.machines.tailscale, words: "tailnet machines máquinas",
                    help: T("Cadex reads the list from your Tailscale and never changes its settings.", "O Cadex lê a lista do seu Tailscale e nunca muda a configuração dele.")),
            .toggle(store, T("Test the SSH servers", "Testar os servidores SSH"), T("The ping in the Machines card", "O ping do cartão Máquinas"), \.ssh.ping, words: "hosts ping",
                    help: T("A connection to each host's port, with no login and no command.", "Uma conexão na porta de cada host, sem login e sem comando.")),
        ])]
    }
}

/// The phone by SSH: this Mac's name, the `cadex` command an SSH session finds, what to copy.
@MainActor
enum PhoneSSH {
    /// This Mac's name as Tailscale names it by default: the computer's name, lowercase, with dashes.
    /// Asked once: the search reads it at each letter.
    static let macName: String = {
        let name = (Host.current().localizedName ?? ProcessInfo.processInfo.hostName).lowercased()
        let dashed = name.map { $0.isLetter || $0.isNumber ? $0 : "-" }
        return String(dashed).split(separator: "-").joined(separator: "-")
    }()

    /// What to type on the phone, with Copy beside it.
    static func copy(_ title: String, _ command: String, help: String) -> SettingsItem {
        .button(title, command, T("Copy", "Copiar"), help: help) {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(command, forType: .string)
        }
    }

    /// The `cadex` command in ~/.local/bin, the PATH an SSH session has: a link to the one inside the
    /// app (CADEX_TOOLS), made here instead of typed (the guide's step 3).
    static func command() -> SettingsItem {
        let link = FileManager.default.homeDirectoryForCurrentUser.path + "/.local/bin/cadex"
        let tools = ProcessInfo.processInfo.environment["CADEX_TOOLS"] ?? ""
        let installed = (try? FileManager.default.destinationOfSymbolicLink(atPath: link)) == tools && !tools.isEmpty
        return SettingsItem(title: T("The cadex command", "O comando cadex"), detail: { installed ? T("Installed in ~/.local/bin", "Instalado em ~/.local/bin") : T("A link in ~/.local/bin", "Um link em ~/.local/bin") },
                            control: {
                                let button = SettingsPage.button(installed ? T("Installed", "Instalado") : T("Install", "Instalar")) { install(link: link, tools: tools) }
                                button.isEnabled = !installed && !tools.isEmpty
                                return button
                            })
    }

    /// The link made (an old link replaced, a real file never).
    private static func install(link: String, tools: String) {
        let fm = FileManager.default
        try? fm.createDirectory(atPath: (link as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        if (try? fm.destinationOfSymbolicLink(atPath: link)) != nil { try? fm.removeItem(atPath: link) }
        guard !fm.fileExists(atPath: link) else { return NSSound.beep() }
        do { try fm.createSymbolicLink(atPath: link, withDestinationPath: tools) } catch { NSSound.beep() }
    }
}
