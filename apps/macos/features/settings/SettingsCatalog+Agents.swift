import AppKit
import Strings
import UILooks

/// Accounts, Permissions, Many agents, Memory and Notifications.
extension SettingsCatalog {
    func accountsPage() -> [SettingsGroup] {
        let rows = accounts().map { account in
            SettingsItem(title: account.name, detail: { account.state }, words: "account conta login",
                         help: T("The switch: whether it shows in the account card and in New Task.", "A chave: se ela aparece no cartão das contas e em Nova tarefa."),
                         picture: account.logo?.image(size: UILooks.pt(DesignTokens.SettingsWindow.Nav.Row.icon)),
                         control: {
                             let shown = SettingsPage.toggle(account.isShown, account.show)
                             guard let inUse = account.inUse else { return shown }
                             let use = SettingsPage.button(inUse ? T("In Use", "Em uso") : T("Use", "Usar"), account.use)
                             use.isEnabled = !inUse
                             let both = NSStackView(views: [use, shown])
                             both.spacing = UILooks.pt(DesignTokens.SettingsWindow.Row.gap)
                             return both
                         })
        }
        return [
            SettingsGroup(nil, rows + [
                .button(T("Add an account", "Adicionar conta"), nil, T("Log In…", "Entrar…"), words: "account conta login") { [weak self] in self?.run("agents.add-account") },
            ]),
            .more([
                .toggle(store, T("Read plan usage", "Ler o uso dos planos"), nil, \.agents.accounts, words: "limit limite session sessão",
                        help: T("As Claude Code tells it to the sessions Cadex opens. Cadex never reads a login or token.",
                                "Como o Claude Code conta às sessões que o Cadex abre. O Cadex nunca lê login nem token.")),
                .toggle(store, T("Read agent sessions", "Ler as sessões dos agentes"), T("Without it, the sidebar shows no agents", "Sem isto, a barra lateral não mostra os agentes"),
                        \.agents.sessions),
                .toggle(store, T("Follow a conversation after /clear", "Acompanhar a conversa depois de /clear"), nil, \.agents.stateHooks, words: "hooks session resume"),
                .toggle(store, T("Search old conversations", "Buscar nas conversas antigas"), nil, \.agents.history, words: "history histórico index indexar archive arquivo"),
            ]),
        ]
    }

    func permissions() -> [SettingsGroup] {
        let store = store
        return [SettingsGroup(T("What the agents can do", "O que os agentes podem"), [
            .toggle(store, T("Act without asking first", "Agir sem perguntar antes"), nil, \.agents.launchSkipPermissions, words: "skip permissions permissões dangerously",
                    help: T("Every claude Cadex opens or you type in a tab runs with --dangerously-skip-permissions (codex: --dangerously-bypass-approvals-and-sandbox).",
                            "Todo claude que o Cadex abre ou que você digita numa aba roda com --dangerously-skip-permissions (codex: --dangerously-bypass-approvals-and-sandbox).")),
            .toggle(store, T("Use Cadex", "Usar o Cadex"), T("Open files and pages, notify you", "Abrir arquivos e páginas, avisar você"), \.agentTools.enabled, words: "mcp tools ferramentas",
                    help: T("Nothing of it can close, delete or change a setting.", "Nada disso fecha, apaga ou muda configuração.")),
            browser(),
            agentPages(),
            SettingsItem(title: T("Use other apps of this Mac", "Usar outros apps do Mac"), detail: { Self.allowedApps(store) }, words: "computer use accessibility acessibilidade",
                         help: T("By accessibility, asking you app by app the first time. Never password fields, System Settings, Keychain Access, Terminal or Cadex itself.",
                                 "Pela acessibilidade, pedindo a você app por app na primeira vez. Nunca campos de senha, Ajustes do Sistema, Acesso às Chaves, Terminal nem o próprio Cadex."),
                         value: { [AnyHashable(store.settings.computerUse.enabled), AnyHashable(store.settings.computerUse.allowedApps)] },
                         changed: { store.settings.computerUse.enabled }, reset: { store.update { $0.computerUse.enabled = false } },
                         control: {
                             let toggle = SettingsPage.toggle(store.settings.computerUse.enabled) { on in SettingsItem.save(store) { $0.computerUse.enabled = on } }
                             guard !store.settings.computerUse.allowedApps.isEmpty else { return toggle }
                             let both = NSStackView(views: [SettingsPage.button(T("Forget Apps", "Esquecer apps")) { store.update { $0.computerUse.allowedApps = [] } }, toggle])
                             both.spacing = UILooks.pt(DesignTokens.SettingsWindow.Row.gap)
                             return both
                         }),
            .button(T("macOS's permissions", "Permissões do macOS"), T("Accessibility and Screen Recording", "Acessibilidade e Gravação de Tela"), T("Open…", "Abrir…"), words: "privacy privacidade") {
                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy") { NSWorkspace.shared.open(url) }
            },
        ])]
    }

    /// The browser the agents use, and whether they get Cadex's at all: two rows until 2026-12-26.
    private func browser() -> SettingsItem {
        let store = store
        let now: @MainActor () -> String = { store.settings.agentTools.browser ? store.settings.agentTools.webBrowser : "off" }
        return SettingsItem(title: T("Browser", "Navegador"), words: "browser web preview chrome playwright",
                            help: T("What new sessions are told to use for anything in a browser.", "O que as sessões novas são orientadas a usar para tudo de navegador."),
                            value: { now() }, changed: { now() != "cadex" },
                            reset: { store.update { ($0.agentTools.browser, $0.agentTools.webBrowser) = (true, "cadex") } },
                            control: {
                                SettingsPage.popup([(T("Cadex's preview", "Preview do Cadex"), "cadex"), ("Claude in Chrome", "chrome"),
                                                    (T("Claude in Chrome and Playwright", "Claude in Chrome e Playwright"), "chromeAndPlaywright"),
                                                    (T("The agent chooses", "O agente escolhe"), "none"), (T("Not Cadex's", "Sem o do Cadex"), "off")], selected: now()) { value in
                                    SettingsItem.save(store) {
                                        $0.agentTools.browser = value != "off"
                                        if value != "off" { $0.agentTools.webBrowser = value }
                                    }
                                }
                            })
    }

    private func agentPages() -> SettingsItem {
        let store = store
        return SettingsItem(title: T("The agent's page", "A página do agente"), words: "preview hidden panel escondido painel navegador browser",
                            help: T("Hidden, it is a line under the agent in the sidebar: point to peek, click to open.", "Escondida, ela é uma linha embaixo do agente na barra lateral: o mouse espia, o clique abre."),
                            value: { store.settings.preview.agentPages }, changed: { store.settings.preview.agentPages != "hidden" },
                            reset: { store.update { $0.preview.agentPages = "hidden" } },
                            control: {
                                SettingsPage.popup([(T("Hidden until there is something to show", "Escondida até ter algo para mostrar"), "hidden"),
                                                    (T("Always beside the terminal", "Sempre ao lado do terminal"), "visible")], selected: store.settings.preview.agentPages) { value in
                                    SettingsItem.save(store) { $0.preview.agentPages = value }
                                }
                            })
    }

    /// "Asks app by app", or the apps already allowed.
    static func allowedApps(_ store: SettingsStore) -> String {
        let names = store.settings.computerUse.allowedApps.map { id in
            NSWorkspace.shared.urlForApplication(withBundleIdentifier: id).map { FileManager.default.displayName(atPath: $0.path) } ?? id
        }
        return names.isEmpty ? T("Asks you app by app", "Pergunta app por app") : T("Allowed: ", "Permitidos: ") + names.sorted().joined(separator: ", ")
    }

    func orchestration() -> [SettingsGroup] {
        [
            SettingsGroup(nil, [
                .toggle(store, T("Races and runs", "Corridas e execuções"), T("The same task in several agents", "A mesma tarefa em vários agentes"), \.orchestration.enabled,
                        words: "race run orchestration orquestração",
                        help: T("You see what will run, where, on which account and with which cap before it starts; each agent spends that account's usage.",
                                "Você vê o que vai rodar, onde, em qual conta e com qual teto antes de começar; cada agente gasta o uso daquela conta.")),
                .toggle(store, T("Scheduled automations", "Automações agendadas"), T("They run even with Cadex closed", "Rodam até com o Cadex fechado"), \.orchestration.automations,
                        words: "automation schedule horário",
                        help: T("Anthropic's Consumer Terms (§3.7) restrict automated use of a subscription: each automation suggests an API key set in the account's Claude Code, and using the subscription is your choice.",
                                "Os Termos de Consumidor da Anthropic (§3.7) restringem o uso automatizado de uma assinatura: cada automação sugere uma chave de API configurada no Claude Code da conta, e usar a assinatura é escolha sua.")),
            ]),
            SettingsGroup(T("Limits", "Limites"), [
                .number(store, T("Spending per run", "Gasto por execução"), T("Past it, the agent stops", "Passou dele, o agente para"), \.orchestration.defaultBudgetUsd,
                        [0.5, 1, 2, 5, 10, 20, 50, 100], words: "cap teto budget") { String(format: "US$ %.2f", $0) },
                .count(store, T("Time per run", "Tempo por execução"), nil, \.orchestration.defaultMaxMinutes, [5, 15, 30, 60, 120, 240, 480], words: "cap teto") { "\($0) min" },
                .count(store, T("Agents at once", "Agentes ao mesmo tempo"), nil, \.orchestration.maxAgents, [1, 2, 3, 4, 6, 8, 10, 15, 20]) { "\($0)" },
            ]),
            .more([
                .count(store, T("Sub-task levels", "Níveis de sub-tarefas"), nil, \.orchestration.maxDepth, Array(0...5), words: "depth profundidade") { "\($0)" },
                .count(store, T("Stalled after", "Parado depois de"), T("With no sign of life", "Sem sinal de vida"), \.orchestration.heartbeatMinutes, [1, 5, 10, 20, 30, 60, 120]) { "\($0) min" },
            ]),
        ]
    }

    func memory() -> [SettingsGroup] {
        [
            SettingsGroup(T("Projects", "Projetos"), [
                .toggle(store, T("Remember what the agents did", "Lembrar o que os agentes fizeram"), T("The next session starts knowing it", "A próxima sessão começa sabendo"), \.memory.enabled,
                        words: "project memory memória do projeto", help: T("Kept per repository on this Mac. Off, sessions get none of it; what is kept stays.",
                                                                            "Fica guardado por repositório neste Mac. Desligado, as sessões não recebem nada; o que já está guardado fica.")),
                .toggle(store, T("Share across accounts", "Compartilhar entre contas"), nil, \.memory.shareAcrossAccounts,
                        help: T("Off, each account keeps its own, for clients' accounts that must not see each other's work.",
                                "Desligado, cada conta tem a sua, para contas de clientes que não podem ver o trabalho uma da outra.")),
            ]),
            SettingsGroup(T("Memory agent", "Agente de memória"), [
                .toggle(store, T("Organize by itself", "Organizar sozinho"), T("Uses your Claude account", "Usa a sua conta do Claude"), \.memory.backgroundAgent,
                        words: "background agent fundo consolidate consolidar",
                        help: T("Runs `claude -p` on your account, with no tools. Anthropic's Consumer Terms (§3.7) restrict automated use of a subscription: an API key set in the account's Claude Code is the alternative; Cadex never stores or reads it.",
                                "Roda `claude -p` na sua conta, sem ferramentas. Os Termos de Consumidor da Anthropic (§3.7) restringem o uso automatizado de uma assinatura: uma chave de API configurada no Claude Code da conta é a alternativa; o Cadex nunca a guarda nem lê.")),
                .number(store, T("Daily cap", "Teto por dia"), nil, \.memory.dailyBudgetUsd, [0, 0.5, 1, 2, 5, 10, 20], words: "cap teto budget") { $0 > 0 ? String(format: "US$ %.2f", $0) : T("No cap", "Sem teto") },
                .toggle(store, T("Approve new rules first", "Aprovar regras novas antes"), nil, \.memory.requireApproval, words: "proposals propostas approval"),
            ]),
            .more([
                .toggle(store, T("Save during the session", "Guardar no meio da sessão"), nil, \.memory.consolidateInSession, words: "consolidate consolidar milestone marco",
                        help: T("At a milestone the agent is asked, when it finishes its answer, to write the session's decisions and lessons. The request shows in the conversation as a message from you.",
                                "Num marco, o agente recebe, ao terminar a resposta, o pedido de escrever as decisões e lições da sessão. O pedido aparece na conversa como uma mensagem sua.")),
                .count(store, T("When the context reaches", "Quando o contexto chegar a"), nil, \.memory.consolidateAtContext, Array(stride(from: 10, through: 95, by: 5)), words: "consolidate consolidar") { "\($0)%" },
            ]),
        ]
    }

    func notifications() -> [SettingsGroup] {
        let store = store
        return [
            SettingsGroup(T("When an agent", "Quando um agente"), [
                NoticeSound.item(store, T("Asks permission", "Pede permissão"), \.agents.notifyPermission, \.agents.soundPermission),
                NoticeSound.item(store, T("Asks a question", "Faz uma pergunta"), \.agents.notifyQuestion, \.agents.soundQuestion),
                NoticeSound.item(store, T("Finishes", "Termina"), \.agents.notifyFinished, \.agents.soundFinished),
            ]),
            SettingsGroup(T("Others", "Outros"), [
                .toggle(store, T("Programs in the terminal", "Programas do terminal"), T("A build that says it ended", "Um build que avisa que acabou"), \.terminal.programNotifications, words: "osc"),
                .toggle(store, T("Number on the Dock", "Número no Dock"), nil, \.agents.dockBadge),
                SettingsItem(title: T("Mute this Mac's agents", "Silenciar os agentes deste Mac"), words: "mute silenciar",
                             value: { store.settings.agents.mutedMachines }, changed: { store.settings.agents.mutedMachines.contains("local") },
                             reset: { store.update { $0.agents.mutedMachines.removeAll { $0 == "local" } } },
                             control: {
                                 SettingsPage.toggle(store.settings.agents.mutedMachines.contains("local")) { on in
                                     SettingsItem.save(store) { s in
                                         s.agents.mutedMachines.removeAll { $0 == "local" }
                                         if on { s.agents.mutedMachines.append("local") }
                                     }
                                 }
                             }),
            ]),
        ]
    }
}
