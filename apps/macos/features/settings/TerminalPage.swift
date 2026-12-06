import AppKit
import Strings

/// The "Terminal" page: the shell and the questions before closing or
/// pasting (in General before 2026-10-20), the text and cursor, history
/// and keyboard.
@MainActor
enum TerminalPage {
    static func make(_ store: SettingsStore) -> NSView {
        SettingsPage.make(title: "Terminal", subtitle: T("The shell, the questions before closing or pasting, the text and the keyboard.",
                                                          "O shell, as perguntas antes de fechar ou colar, o texto e o teclado."),
                          rows: rows(store))
    }

    static func rows(_ store: SettingsStore) -> [NSView] {
        let g = store.settings.general
        let t = store.settings.terminal
        let fonts = ["SF Mono"] + NSFontManager.shared.availableFontFamilies.filter { family in
            NSFont(name: family, size: 12)?.isFixedPitch == true && family != "SF Mono"
        }
        return [
                SettingsPage.section("Shell"),
                SettingsPage.row("Shell",
                                 T("The program each new terminal runs. Empty uses your login shell.",
                                   "O programa que cada terminal novo roda. Vazio usa o shell do seu usuário."),
                                 control: SettingsPage.text(g.shell, placeholder: "/bin/zsh") { value in
                                     store.update { $0.general.shell = value.trimmingCharacters(in: .whitespaces) }
                                 }),
                SettingsPage.row(T("Notifications from programs", "Notificações dos programas"),
                                 T("A program in a terminal can ask for a notification (OSC 777 or OSC 9: a long build saying it ended). It shows as one from macOS; a click goes to that terminal. Not while you look at it.",
                                   "Um programa no terminal pode pedir uma notificação (OSC 777 ou OSC 9: um build longo avisando que acabou). Ela aparece como uma do macOS; o clique leva àquele terminal. Não enquanto você olha para ele."),
                                 control: SettingsPage.toggle(store.settings.terminal.programNotifications) { on in
                                     store.update { $0.terminal.programNotifications = on }
                                 }),
                SettingsPage.row(T("Keep terminals when Cadex quits", "Manter os terminais quando o Cadex fecha"),
                                 T("The main window's shells and agents run in a process of their own: quitting, a crash or an update leaves them running, and reopening shows them again with their history. After the Mac restarts, the history comes back in new shells. For terminals opened from now on.",
                                   "Os shells e agentes da janela principal rodam num processo à parte: fechar, travar ou atualizar o Cadex os deixa rodando, e reabrir os mostra de novo com o histórico. Depois de reiniciar o Mac, o histórico volta em shells novos. Vale para os terminais abertos daqui em diante."),
                                 control: SettingsPage.toggle(store.settings.terminal.keepSessions) { on in
                                     store.update { $0.terminal.keepSessions = on }
                                 }),
                SettingsPage.row(T("New terminal with ⌘D", "Terminal novo com ⌘D"),
                                 T("Mosaic lays the tab out by itself: one main pane on the left and the others stacked on the right, so from the third on the new one goes below. Beside always splits the focused pane to the right; ⇧⌘D splits it down.",
                                   "Mosaico arruma a aba sozinho: um painel principal à esquerda e os outros empilhados à direita, então do terceiro em diante o novo vai para baixo. Ao lado sempre divide o painel com foco para a direita; ⇧⌘D divide para baixo."),
                                 control: SettingsPage.popup([(T("Mosaic", "Mosaico"), "mosaic"), (T("Beside", "Ao lado"), "beside")],
                                                             selected: store.settings.terminal.newPane) { value in
                                     store.update { $0.terminal.newPane = value }
                                 }),
                SettingsPage.row(T("Ask before closing a running program", "Perguntar antes de fechar um programa rodando"),
                                 T("Closing a pane, tab or window where a program is running, such as a server or an agent, asks first.",
                                   "Fechar um painel, aba ou janela com um programa rodando, como um servidor ou um agente, pergunta antes."),
                                 control: SettingsPage.toggle(g.confirmClose) { on in store.update { $0.general.confirmClose = on } }),
                SettingsPage.row(T("Ask before pasting several lines", "Perguntar antes de colar várias linhas"),
                                 T("Where the program does not protect pastes, each line would run as a command. Asks first.",
                                   "Onde o programa não protege a colagem, cada linha rodaria como um comando. Pergunta antes."),
                                 control: SettingsPage.toggle(g.confirmMultilinePaste) { on in
                                     store.update { $0.general.confirmMultilinePaste = on }
                                 }),

                SettingsPage.section(T("Text and cursor", "Texto e cursor")),
                SettingsPage.row(T("Font", "Fonte"), T("Fixed-width fonts installed on this Mac.", "As fontes de largura fixa instaladas neste Mac."),
                                 control: SettingsPage.popup(fonts.map { ($0, $0) }, selected: t.fontFamily) { family in
                                     store.update { $0.terminal.fontFamily = family }
                                 }),
                SettingsPage.row(T("Size", "Tamanho"), T("From 8 to 32 points.", "De 8 a 32 pontos."),
                                 control: SettingsPage.number(t.fontSize, range: Settings.fontSizes, step: 1, format: "%.0f pt") { size in
                                     store.update { $0.terminal.fontSize = size }
                                 }),
                SettingsPage.row(T("Cursor", "Cursor"),
                                 T("Programs such as vim may pick another one while they run.",
                                   "Programas como o vim podem escolher outro enquanto rodam."),
                                 control: SettingsPage.popup([(T("Bar", "Barra"), "bar"), (T("Block", "Bloco"), "block"),
                                                              (T("Underline", "Sublinhado"), "underline")],
                                                             selected: t.cursor) { value in store.update { $0.terminal.cursor = value } }),
                SettingsPage.row(T("Blinking cursor", "Cursor piscando"), nil,
                                 control: SettingsPage.toggle(t.cursorBlink) { on in store.update { $0.terminal.cursorBlink = on } }),
            ] + TerminalTextRows.make(store) + [

                SettingsPage.section(T("History and keyboard", "Histórico e teclado")),
                SettingsPage.row(T("History lines", "Linhas de histórico"),
                                 T("How far back you can scroll, up to 100,000 lines. Counts for new terminals.",
                                   "Até onde dá para rolar para trás, até 100 mil linhas. Vale para terminais novos."),
                                 control: SettingsPage.number(Double(t.historyLines), range: 1_000...100_000, step: 1_000, format: "%.0f") { lines in
                                     store.update { $0.terminal.historyLines = Int(lines) }
                                 }),
                SettingsPage.row(T("Left Option as Meta", "Option esquerdo como Meta"),
                                 T("Option+B reaches the shell as Meta+B (back one word) instead of typing ∫.",
                                   "Option+B chega ao shell como Meta+B (volta uma palavra) em vez de digitar ∫."),
                                 control: SettingsPage.toggle(t.optionAsMeta) { on in store.update { $0.terminal.optionAsMeta = on } }),
                SettingsPage.row(T("Copy on select", "Copiar ao selecionar"),
                                 T("Selecting text copies it. Off, only ⌘C copies.", "Selecionar um texto já copia. Desligado, só o ⌘C copia."),
                                 control: SettingsPage.toggle(t.copyOnSelect) { on in store.update { $0.terminal.copyOnSelect = on } }),
            ]
    }
}
