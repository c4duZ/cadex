import AppKit
import CommandPalette
import Strings

/// The preview's commands (ADR 0005). Reload, back and forward act on the
/// preview of the active tab; without one, ⌘R goes on to the focused view.
public enum PreviewCommands {
    @MainActor
    /// open: a preview for the address ("" a blank one), beside (true), in
    /// a new tab (false) or where the setting says (nil).
    public static func all(open: @escaping @MainActor (String, Bool?) -> Void,
                           agentPages: AgentPageActions = AgentPageActions(),
                           active: @escaping @MainActor () -> PreviewDocument?) -> [Command] {
        func needsPreview() -> String? { active() == nil ? T("No preview open", "Nenhum preview aberto") : nil }
        func needsHidden() -> String? { HiddenPages.shared.inUse.isEmpty ? T("No agent is using a hidden page", "Nenhum agente está usando uma página escondida") : nil }
        // Shown or hidden: with the only page in front, asking for a hidden one refused the sidebar's
        // click on its line, and its ✕ (the owner, 2026-12-28).
        func needsAgentPage() -> String? { agentPages.all().isEmpty ? T("No agent has a page open", "Nenhum agente está com uma página aberta") : nil }
        func anyPage() -> AgentPageKey? { HiddenPages.shared.inUse.first?.key ?? agentPages.all().first }
        func needsNotes() -> String? { (active()?.noteCount ?? 0) > 0 ? nil : T("No notes on this page", "Nenhuma nota nesta página") }
        func needsPages() -> String? { (active()?.deck?.pages.count ?? 0) > 1 ? nil : T("The preview has one page", "O preview tem uma página só") }
        func needsPicking() -> String? { active()?.isPicking == true ? nil : T("Not picking an element", "Não está escolhendo elemento") }
        return [
            // Logs out of every site at once (ADR 0047: the logins are kept on disk), asked first.
            Command(id: "preview.clear-data", title: T("Clear the Preview's Site Data", "Limpar os dados dos sites do preview"),
                    keywords: ["cookies", "logout", "sair", "login", "cache", "dados", "data", "limpar", "clear"], category: .view,
                    action: .run { confirmClearData() }),
            // ⇧⌘P, P of preview: ⇧⌘H (from 2026-10-21) never arrived, boringNotch takes it for
            // the whole system (the owner, 2026-12-03).
            Command(id: "preview.open", title: T("Open Web Preview", "Abrir preview web"), keywords: ["browser", "navegador", "localhost", "site"],
                    category: .view, defaultShortcut: "cmd+shift+p", action: .run { open("", nil) }),
            Command(id: "preview.open-in-tab", title: T("Open Web Preview in New Tab", "Abrir preview web em nova aba"),
                    keywords: ["browser", "navegador", "localhost", "site", "aba"], category: .view, action: .run { open("", false) }),
            // The agents' pages (HiddenPages): the sidebar's lines run these with `page=`.
            onAgentPage(Command(id: "preview.show-agent-page", title: T("Show the Page the Agent Uses Hidden", "Mostrar a página que o agente usa escondida"),
                                keywords: ["agent", "hidden", "browser", "agente", "escondido", "navegador"], category: .view,
                                action: .run { anyPage().map(agentPages.show) }, unavailableReason: needsAgentPage), agentPages.show),
            onAgentPage(Command(id: "preview.hide-agent-page", title: T("Hide the Agent's Page (It Goes On)", "Esconder a página do agente (ele continua)"),
                                keywords: ["agent", "hide", "agente", "esconder"], category: .view,
                                action: .run { (active()?.agentKey ?? agentPages.inFront()).map(agentPages.hide) },
                                unavailableReason: { active()?.agentKey == nil && agentPages.inFront() == nil ? T("No agent's page shown", "Nenhuma página de agente à mostra") : nil }), agentPages.hide),
            onAgentPage(Command(id: "preview.close-agent-page", title: T("Close the Page the Agent Uses Hidden", "Fechar a página que o agente usa escondida"),
                                keywords: ["agent", "hidden", "close", "agente", "escondida", "fechar"], category: .view,
                                action: .run { anyPage().map(agentPages.close) }, unavailableReason: needsAgentPage), agentPages.close),
            onAgentPage(Command(id: "preview.stop-hidden-agent", title: T("Stop the Agent on Its Hidden Page", "Parar o agente na página escondida"),
                                keywords: ["agent", "hidden", "stop", "agente", "escondido", "parar"], category: .view,
                                action: .run { HiddenPages.shared.inUse.first.map { HiddenPages.shared.stop($0.key) } }, unavailableReason: needsHidden)) {
                HiddenPages.shared.stop($0)
            },
            Command(id: "preview.reload", title: T("Reload Preview", "Recarregar o preview"), keywords: ["reload", "refresh", "atualizar"], category: .view,
                    defaultShortcut: "cmd+r", action: .run { active()?.reload() }, unavailableReason: needsPreview),
            Command(id: "preview.back", title: T("Go Back in Preview", "Voltar no preview"), keywords: ["back", "previous", "anterior"], category: .view,
                    action: .run { active()?.goBack() }, unavailableReason: needsPreview),
            Command(id: "preview.forward", title: T("Go Forward in Preview", "Avançar no preview"), keywords: ["forward", "next", "próxima"], category: .view,
                    action: .run { active()?.goForward() }, unavailableReason: needsPreview),
            setScreen(active: active, needsPreview: needsPreview),
            // The page's picture to the agent's chat, the bar's Send to Claude (the owner, 2026-12-15).
            Command(id: "preview.send-page", title: T("Send the Page's Picture to Claude", "Enviar o print da página ao Claude"),
                    keywords: ["screenshot", "print", "picture", "send", "claude", "página", "enviar", "captura", "imagem"], category: .view,
                    defaultShortcut: "cmd+alt+p", action: .run { active()?.sendPage() }, unavailableReason: needsPreview),
            // The deck's pages (PreviewDeck: the owner's and one per agent terminal, 2026-12-03).
            Command(id: "preview.new-page", title: T("New Page in Preview", "Nova página no preview"),
                    keywords: ["page", "tab", "new", "página", "aba", "nova"], category: .view,
                    action: .run { active()?.deck?.newPage() }, unavailableReason: needsPreview),
            Command(id: "preview.next-page", title: T("Next Page in Preview", "Próxima página no preview"),
                    keywords: ["page", "tab", "agent", "página", "aba", "agente"], category: .view,
                    action: .run { active()?.deck?.step(1) }, unavailableReason: needsPages),
            Command(id: "preview.previous-page", title: T("Previous Page in Preview", "Página anterior no preview"),
                    keywords: ["page", "tab", "agent", "página", "aba", "agente"], category: .view,
                    action: .run { active()?.deck?.step(-1) }, unavailableReason: needsPages),
            Command(id: "preview.close-page", title: T("Close the Page in Preview", "Fechar a página no preview"),
                    keywords: ["page", "tab", "close", "página", "aba", "fechar"], category: .view,
                    action: .run { if let page = active() { page.deck?.closePage(page) } }, unavailableReason: needsPreview),
            Command(id: "preview.fit-size", title: T("Show the Page at the Pane's Size", "Mostrar a página no tamanho do painel"),
                    keywords: ["fit", "size", "width", "pane", "tamanho", "largura", "painel", "padrão"], category: .view,
                    action: .run { active()?.setSize(.fit) }, unavailableReason: needsPreview),
            Command(id: "preview.phone-size", title: T("Show the Page at Phone Size (390 × 844)", "Mostrar a página no tamanho de celular (390 × 844)"),
                    keywords: ["phone", "mobile", "iphone", "celular", "size", "width", "tamanho", "largura"], category: .view,
                    action: .run { active()?.setSize(.phone) }, unavailableReason: needsPreview),
            Command(id: "preview.browser-size", title: T("Show the Page at Browser Size (1920 × 1080)", "Mostrar a página no tamanho de navegador (1920 × 1080)"),
                    keywords: ["browser", "desktop", "1080", "full hd", "navegador", "size", "tamanho", "largura"], category: .view,
                    action: .run { active()?.setSize(.browser) }, unavailableReason: needsPreview),
            // Mac only for now (docs/adr/0018-element-picker.md).
            Command(id: "preview.pick-element", title: T("Pick Element in Preview", "Escolher elemento no preview"),
                    keywords: ["inspect", "inspecionar", "select", "selecionar", "element", "elemento", "agent", "agente", "copy", "copiar"],
                    category: .view, defaultShortcut: "cmd+shift+c", action: .run { active()?.togglePicking() },
                    unavailableReason: needsPreview),
            // Notes for the agent (plan 20, Design Mode).
            Command(id: "preview.add-note", title: T("Add a Note to the Page", "Pôr uma nota na página"),
                    keywords: ["note", "agent", "design", "nota", "agente"], category: .view,
                    action: .run { active()?.addNote() }, unavailableReason: needsPreview),
            Command(id: "preview.send-notes", title: T("Send the Page's Notes to the Agent", "Mandar as notas da página ao agente"),
                    keywords: ["notes", "agent", "send", "notas", "agente", "mandar"], category: .view,
                    action: .run { active()?.sendNotes() }, unavailableReason: needsNotes),
            Command(id: "preview.clear-notes", title: T("Clear the Page's Notes", "Apagar as notas da página"),
                    keywords: ["notes", "clear", "notas", "apagar"], category: .view,
                    action: .run { active()?.clearNotes() }, unavailableReason: needsNotes),
            Command(id: "preview.stop-picking", title: T("Stop Picking", "Parar de escolher"), keywords: ["element", "elemento", "esc"],
                    category: .view, defaultShortcut: "escape", action: .run { active()?.stopPicking() }, unavailableReason: needsPicking),
        ]
    }

    /// The command also on one agent's page, by its key (a line of the sidebar), not only the last used.
    @MainActor
    static func onAgentPage(_ command: Command, _ act: @escaping @MainActor (AgentPageKey) -> Void) -> Command {
        var command = command
        command.withArguments = { request in
            guard let key = request["page"].flatMap(AgentPageKey.init(id:)) ?? HiddenPages.shared.inUse.first?.key else { return .failed("no hidden page") }
            act(key)
            return .ok("done")
        }
        return command
    }

    /// One question, then everything sites stored (logins, storage, cache) gone.
    @MainActor static func confirmClearData() {
        let alert = NSAlert()
        alert.messageText = T("Clear the preview's site data?", "Limpar os dados dos sites do preview?")
        alert.informativeText = T("Every site's logins, cookies, storage and cache in the preview, the agents' pages too. Open pages are logged out at their next request.",
                                  "Logins, cookies, armazenamento e cache de todos os sites no preview, as páginas dos agentes também. As páginas abertas saem na próxima requisição.")
        alert.addButton(withTitle: T("Clear", "Limpar"))
        alert.addButton(withTitle: T("Cancel", "Cancelar"))
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        PreviewData.clear()
    }

    /// preview.set-screen: `kind=` browser or phone and `size=` 1440x900 make it that button's screen
    /// and show the page at it (the bar's right-click menu, 2026-12-15); without `size`, or from ⌘K,
    /// it asks for one (the browser's from ⌘K).
    @MainActor
    static func setScreen(active: @escaping @MainActor () -> PreviewDocument?, needsPreview: @escaping @MainActor () -> String?) -> Command {
        var command = Command(id: "preview.set-screen", title: T("Choose the Preview's Screen Size…", "Escolher o tamanho de tela do preview…"),
                              keywords: ["resolution", "screen", "size", "width", "resolução", "tela", "tamanho", "largura", "celular", "navegador"],
                              category: .view, action: .run { active()?.askScreen(.browser) }, unavailableReason: needsPreview)
        command.withArguments = { request in
            guard let page = active() else { return .failed("no preview open") }
            let kind: PreviewSize = request["kind"] == "phone" ? .phone : .browser
            if let size = request["size"], PreviewSize.screen(size) == nil { return .failed("size: WIDTHxHEIGHT, 320x240 to 7680x4320") }
            page.setScreen(kind, size: request["size"])
            return .ok("done")
        }
        return command
    }
}

/// What the owner does to an agent's page, wherever it is: the app knows the panes and the terminals.
public struct AgentPageActions {
    public var show: @MainActor (AgentPageKey) -> Void
    public var hide: @MainActor (AgentPageKey) -> Void
    public var close: @MainActor (AgentPageKey) -> Void

    /// Every agent's page, shown or hidden; and the one in front of the owner.
    public var all: @MainActor () -> [AgentPageKey]
    public var inFront: @MainActor () -> AgentPageKey?

    public init(show: @escaping @MainActor (AgentPageKey) -> Void = { _ in }, hide: @escaping @MainActor (AgentPageKey) -> Void = { _ in },
                close: @escaping @MainActor (AgentPageKey) -> Void = { _ in },
                all: @escaping @MainActor () -> [AgentPageKey] = { [] }, inFront: @escaping @MainActor () -> AgentPageKey? = { nil }) {
        self.all = all
        self.inFront = inFront
        self.show = show
        self.hide = hide
        self.close = close
    }
}
