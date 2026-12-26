import AppKit
import Strings

/// Terminal, Files, Web preview, Tasks and Git.
extension SettingsCatalog {
    func terminal() -> [SettingsGroup] {
        [
            SettingsGroup(T("Text", "Texto"), [
                font(T("Font", "Fonte"), \.terminal.fontFamily, name: { $0 }, all: TerminalText.fixedWidthFonts, store),
                .number(store, T("Size", "Tamanho"), nil, \.terminal.fontSize, (8...32).map(Double.init), words: "font fonte size") { "\(Int($0.rounded())) pt" },
                .number(store, T("Line height", "Altura da linha"), nil, \.terminal.lineHeight, stride(from: 0.8, through: 2.0, by: 0.05).map { ($0 * 100).rounded() / 100 }) {
                    String(format: "%.2f×", $0)
                },
                .choice(store, T("Cursor", "Cursor"), nil, \.terminal.cursor,
                        { [(T("Bar", "Barra"), "bar"), (T("Block", "Bloco"), "block"), (T("Underline", "Sublinhado"), "underline")] }),
                .toggle(store, T("Blinking cursor", "Cursor piscando"), nil, \.terminal.cursorBlink),
            ]),
            SettingsGroup(T("Behavior", "Comportamento"), [
                .choice(store, T("⌘D opens the terminal", "⌘D abre o terminal"), nil, \.terminal.newPane,
                        { [(T("In a mosaic", "Em mosaico"), "mosaic"), (T("Beside", "Ao lado"), "beside")] }, words: "new terminal novo split dividir mosaic mosaico",
                        help: T("A mosaic keeps one main pane on the left and stacks the others on the right. Beside always splits the focused pane.",
                                "O mosaico deixa um painel principal à esquerda e empilha os outros à direita. Ao lado sempre divide o painel com foco.")),
                .toggle(store, T("Keep terminals when Cadex quits", "Manter os terminais ao fechar o Cadex"),
                        T("They go on running and come back as they were", "Continuam rodando e voltam como estavam"), \.terminal.keepSessions,
                        words: "sessions sessões restore phone celular", help: T("For terminals opened from now on. The phone's SSH needs it.",
                                                                                  "Vale para os terminais abertos daqui em diante. O celular por SSH precisa disto.")),
                .toggle(store, T("Ask before closing a running program", "Perguntar antes de fechar um programa"), nil, \.general.confirmClose),
                .toggle(store, T("Ask before pasting several lines", "Perguntar antes de colar várias linhas"), nil, \.general.confirmMultilinePaste),
                .toggle(store, T("Copy on select", "Copiar ao selecionar"), nil, \.terminal.copyOnSelect),
            ]),
            .more([
                .text(store, "Shell", T("Empty: your user's", "Vazio: o do seu usuário"), \.general.shell, placeholder: "/bin/zsh"),
                .count(store, T("History lines", "Linhas de histórico"), T("For new terminals", "Para terminais novos"), \.terminal.historyLines,
                       [1_000, 5_000, 10_000, 25_000, 50_000, 100_000], words: "scrollback") { $0.formatted() },
                .toggle(store, T("Left Option as Meta", "Option esquerdo como Meta"), nil, \.terminal.optionAsMeta),
                .number(store, T("Minimum contrast", "Contraste mínimo"), T("Fixes text too close to the background", "Conserta texto perto demais da cor do fundo"),
                        \.terminal.minimumContrast, [1, 3, 4.5, 7]) { $0 <= 1 ? T("Off", "Desligado") : String(format: "%g:1", $0) },
                .number(store, T("Letter spacing", "Espaço entre letras"), nil, \.terminal.letterSpacing, stride(from: -1.0, through: 4.0, by: 0.25).map { $0 }) {
                    String(format: "%g pt", $0)
                },
                TerminalText.ligaturesItem(store),
                TerminalText.featuresItem(store),
            ]),
        ]
    }

    func files() -> [SettingsGroup] {
        [
            SettingsGroup(T("Opening", "Abrir"), [
                .choice(store, T("Open files", "Abrir arquivos"), nil, \.general.openFiles,
                        { [(T("Beside", "Ao lado"), "beside"), (T("In a new tab", "Em nova aba"), "tab")] }),
                .choice(store, T("Side", "Lado"), T("Of a file opened beside", "Do arquivo aberto ao lado"), \.tabs.documentSide,
                        { [(T("Right", "Direita"), "right"), (T("Left", "Esquerda"), "left")] }),
                .choice(store, "Markdown", nil, \.markdown.openAs, { [(T("Source", "Código"), "source"), (T("Rendered", "Renderizado"), "rendered")] }, words: "notes notas"),
            ]),
            SettingsGroup(T("File tree", "Árvore de arquivos"), [
                .toggle(store, T("Follow the terminal", "Seguir o terminal"), nil, \.explorer.followTerminal),
                .toggle(store, T("Show hidden files", "Mostrar arquivos ocultos"), "⇧⌘.", \.explorer.showHidden),
            ]),
        ]
    }

    func web() -> [SettingsGroup] {
        let store = store
        return [
            SettingsGroup(T("Page", "Página"), [
                .choice(store, T("Size when it opens", "Tamanho ao abrir"), nil, \.preview.defaultSize,
                        { [(T("The pane's", "O do painel"), "fit"), (T("Phone", "Celular"), "phone"), (T("Browser", "Navegador"), "browser")] }),
                .choice(store, T("Browser's screen", "Tela do navegador"), nil, \.preview.browserSize, {
                    let now = store.settings.preview.browserSize
                    return (Settings.browserSizes.contains(now) ? Settings.browserSizes : Settings.browserSizes + [now])
                        .map { ($0.replacingOccurrences(of: "x", with: " × "), $0) }
                }, words: "1920 1080 resolution resolução"),
                .toggle(store, T("Keep sites' logins", "Manter logins dos sites"), T("The agents browse as you", "Os agentes navegam como você"), \.preview.keepData,
                        words: "data dados cookies",
                        help: T("A site's token goes to an agent only if you allow it, each time. ⌘K › Clear the Preview's Site Data logs out of everything.",
                                "O token de um site só vai para um agente se você permitir, a cada vez. ⌘K › Limpar os dados dos sites do preview sai de tudo.")),
            ]),
            SettingsGroup(T("Picking an element (⌘⇧C)", "Escolher um elemento (⌘⇧C)"), [
                .choice(store, T("It goes to", "Vai para"), nil, \.preview.pickTarget,
                        { [(T("The agent", "O agente"), "terminal"), (T("The clipboard", "A área de transferência"), "clipboard")] }, words: "picked element elemento"),
                .toggle(store, T("With a picture of it", "Mandar um print junto"), nil, \.preview.pickScreenshot, words: "screenshot picture"),
            ]),
        ]
    }

    func git() -> [SettingsGroup] {
        [SettingsGroup(nil, [
            .text(store, T("Tasks' folder", "Pasta das tarefas"), nil, \.worktrees.root, placeholder: T("Beside the repository", "Ao lado do repositório"), words: "worktrees"),
            .toggle(store, T("Mark the lines agents write", "Marcar as linhas dos agentes"), T("In a task's review", "Na revisão de uma tarefa"), \.review.authorship,
                    words: "review revisão authorship"),
        ])]
    }
}

/// The terminal font's list and its OpenType features.
@MainActor
enum TerminalText {
    static let ligatures = ["calt", "liga"]

    /// The fixed-width families, from each one's traits: opening the 179 fonts of the owner's Mac to
    /// ask them took 614 ms, the traits 61, for the same list (2026-12-26).
    static func fixedWidthFonts() -> [String] {
        let manager = NSFontManager.shared
        return ["SF Mono"] + manager.availableFontFamilies.filter { family in
            guard family != "SF Mono", let traits = manager.availableMembers(ofFontFamily: family)?.first?.last as? UInt else { return false }
            return NSFontTraitMask(rawValue: traits).contains(.fixedPitchFontMask)
        }
    }

    static func ligaturesItem(_ store: SettingsStore) -> SettingsItem {
        let on: @MainActor () -> Bool = { ligatures.allSatisfy(store.settings.terminal.fontFeatures.contains) }
        return SettingsItem(title: T("Ligatures", "Ligaduras"), detail: { T("With a font that has them", "Com uma fonte que as tem") }, words: "fira code font fonte",
                            value: { on() }, changed: on, reset: { store.update { $0.terminal.fontFeatures = setLigatures(false, in: $0.terminal.fontFeatures) } },
                            control: { SettingsPage.toggle(on()) { on in SettingsItem.save(store) { $0.terminal.fontFeatures = setLigatures(on, in: $0.terminal.fontFeatures) } } })
    }

    static func featuresItem(_ store: SettingsStore) -> SettingsItem {
        let others: @MainActor () -> [String] = { store.settings.terminal.fontFeatures.filter { !ligatures.contains($0) } }
        func set(_ list: [String]) { SettingsItem.save(store) { $0.terminal.fontFeatures = $0.terminal.fontFeatures.filter(ligatures.contains) + list } }
        return SettingsItem(title: T("Font features", "Recursos da fonte"), detail: { T("OpenType, separated by commas", "OpenType, separados por vírgula") }, words: "opentype",
                            value: { others() }, changed: { !others().isEmpty },
                            reset: { store.update { $0.terminal.fontFeatures = $0.terminal.fontFeatures.filter(ligatures.contains) } },
                            control: {
                                SettingsPage.text(others().joined(separator: ", "), placeholder: "ss01, zero") { text in
                                    set(text.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter(Settings.isFontFeature))
                                }
                            })
    }

    static func setLigatures(_ on: Bool, in features: [String]) -> [String] {
        let rest = features.filter { !ligatures.contains($0) }
        return on ? ligatures + rest : rest
    }
}
