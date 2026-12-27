import AppKit
import Strings

/// General, Appearance and About.
extension SettingsCatalog {
    func general() -> [SettingsGroup] {
        // Counted when Cadex opens: a change asks to reopen.
        let reopen: @MainActor (Any) -> Void = { [weak self] _ in self?.askRelaunch(nil) }
        return [
            SettingsGroup(nil, [
                .choice(store, T("Language", "Idioma"), nil, \.general.language, { [("English", "en"), ("Português", "pt")] },
                        words: "language idioma english português", after: { [weak self] in self?.askRelaunch($0) }),
                .toggle(store, T("Hold ⌘Q to quit", "Segurar ⌘Q para sair"), T("A tap does not close Cadex", "Um toque não fecha o Cadex"), \.general.holdToQuit,
                        words: "quit sair fechar close"),
            ]),
            SettingsGroup(T("Interface", "Interface"), [
                .number(store, T("Size", "Tamanho"), T("Everything but the terminal", "Tudo menos o terminal"), \.appearance.uiZoom,
                        [0.8, 0.9, 1, 1.1, 1.25, 1.5], words: "zoom size tamanho", after: reopen) { "\(Int(($0 * 100).rounded()))%" },
                .choice(store, T("Density", "Densidade"), nil, \.appearance.density,
                        { [(T("Normal", "Normal"), "normal"), (T("Compact", "Compacta"), "compact")] }, after: reopen),
                interfaceFont(),
            ]),
            SettingsGroup(T("Keep awake", "Manter acordado"), [
                .choice(store, T("When", "Quando"), nil, \.power.mode,
                        { [(T("Always", "Sempre"), "always"), (T("While a program runs", "Com programa rodando"), "running")] },
                        words: "mode modo sleep dormir coffee café"),
                .toggle(store, T("Turn on when Cadex opens", "Ligar ao abrir o Cadex"), nil, \.power.onAtLaunch),
                .toggle(store, T("Keep the screen on", "Manter a tela acesa"), nil, \.power.keepDisplayOn),
                .toggle(store, T("With the lid closed on battery", "Com a tampa fechada na bateria"), T("Asks for the Mac's password once", "Pede a senha do Mac uma vez"),
                        \.power.lidOnBattery, words: "lid tampa battery bateria"),
            ]),
            .more([
                .count(store, T("Lowest battery with the lid closed", "Bateria mínima com a tampa fechada"), T("Under it, the Mac sleeps again", "Abaixo dela, o Mac volta a dormir"),
                       \.power.minBattery, [5, 10, 15, 20, 30, 40, 50]) { "\($0)%" },
            ]),
        ]
    }

    private func interfaceFont() -> SettingsItem {
        let store = store
        return font(T("Font", "Fonte"), \.appearance.uiFont, name: { $0.isEmpty ? T("System", "Do sistema") : $0 },
                    all: { [""] + NSFontManager.shared.availableFontFamilies }, after: { [weak self] in self?.askRelaunch(nil) }, store)
    }

    /// A font's popup: its list is made when it opens (every font of the Mac).
    func font(_ title: String, _ path: SettingPath<String>, name: @escaping (String) -> String, all: @escaping () -> [String],
              after: @escaping @MainActor () -> Void = {}, _ store: SettingsStore) -> SettingsItem {
        var item = SettingsItem.choice(store, title, nil, path, { [] }, words: "font fonte", after: { _ in after() })
        item.control = {
            let now = store.settings[keyPath: path]
            return SettingsPage.longPopup((name(now), now), { all().map { (name($0), $0) } }) { value in
                guard value != store.settings[keyPath: path] else { return }
                SettingsItem.save(store) { $0[keyPath: path] = value }
                after()
            }
        }
        return item
    }

    func appearance() -> [SettingsGroup] {
        let store = store
        return [
            SettingsGroup(T("Theme", "Tema")) { [themes] in themes.few() },
            SettingsGroup(nil, [
                .link(T("All themes", "Todos os temas"), nil, words: "theme tema") { [weak self] in self?.open(.themes) },
                .choice(store, T("Mode", "Modo"), nil, \.appearance.mode,
                        { [(T("Follow the system", "Seguir o sistema"), "system"), (T("Dark", "Escuro"), "dark"), (T("Light", "Claro"), "light")] },
                        words: "dark light escuro claro"),
                ThemesPage.accent(store),
            ]),
            SettingsGroup(T("Window", "Janela"), [
                .slider(store, T("Opacity", "Opacidade"), T("Below 100% it turns into glass", "Abaixo de 100% vira vidro"), \.appearance.windowOpacity,
                        Settings.windowOpacityRange, format: "%.0f%%", times: 100, step: 0.05, words: "window glass vidro janela translucent"),
                .choice(store, T("Pane borders", "Bordas dos painéis"), nil, \.appearance.paneBorder,
                        { [(T("Line", "Linha"), "line"), (T("Glow", "Brilho"), "glow")] }),
                fullScreen(),
                .link(T("Status bar's items", "Itens da barra de status"), nil, words: "status bar barra items itens arrange organizar") { [weak self] in self?.open(.statusBar) },
            ]),
            SettingsGroup(T("Background image", "Imagem de fundo"), [
                themes.image(),
                .slider(store, T("Image opacity", "Opacidade da imagem"), nil, \.appearance.backgroundOpacity, 0...1, format: "%.0f%%", times: 100, step: 0.01),
                .slider(store, T("Image blur", "Desfoque da imagem"), nil, \.appearance.backgroundBlur, 0...50, format: "%.0f", step: 1),
            ]),
            .more([
                .toggle(store, T("High contrast", "Alto contraste"), T("Also turns on with macOS's", "Também liga com o do macOS"), \.appearance.highContrast),
                ThemesPage.pair(store),
            ]),
        ]
    }

    private func fullScreen() -> SettingsItem {
        let store = store
        // "auto" and "system" are both the system's since 2026-11-27; one row for them.
        var item = SettingsItem.choice(store, T("Full screen", "Tela cheia"), nil, \.appearance.fullScreen, { [] }, words: "full screen tela cheia",
                                       help: T("The system's gives the window a screen of its own. Cadex's covers the screen over your desktop, with the menu bar and the Dock at the edges.",
                                               "A do sistema dá à janela uma tela só dela. A do Cadex cobre a tela sobre a sua mesa, com a barra de menus e o Dock nas bordas."))
        item.changed = { store.settings.appearance.fullScreen == "cadex" }
        item.control = {
            SettingsPage.popup([(T("System", "Do sistema"), "auto"), ("Cadex", "cadex")],
                               selected: store.settings.appearance.fullScreen == "cadex" ? "cadex" : "auto") { value in
                SettingsItem.save(store) { $0.appearance.fullScreen = value }
            }
        }
        return item
    }

    /// The version with the update that fits it, then the links, each one a command.
    func about() -> [SettingsGroup] {
        let update = aboutUpdate().map { update in
            update.button.map { button in SettingsItem.button(update.status, nil, button.title, words: "update atualizar version versão") { [weak self] in self?.run(button.command) } }
                ?? SettingsItem(title: update.status)
        }
        return [
            SettingsGroup(nil, update.map { [$0] } ?? []),
            SettingsGroup(nil, AboutLinks.all.map { link in
                .link(link.title, link.detail, words: link.keywords.joined(separator: " "), outside: true) { [weak self] in self?.run(link.id) }
            }),
        ]
    }
}

/// What the About page says about updates, given by the app (the settings feature does not know
/// the updates one): a line, and a button that runs a command by its id.
public struct AboutUpdate {
    public let status: String
    public let button: (title: String, command: String)?

    public init(status: String, button: (title: String, command: String)?) {
        self.status = status
        self.button = button
    }
}
