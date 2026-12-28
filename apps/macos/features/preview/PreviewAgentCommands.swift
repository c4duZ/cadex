import CommandPalette
import Strings

/// The agent's browser as one command, `preview.agent` with `action=`
/// (docs/adr/0025-agent-drives-preview.md): goto, wait, snapshot, click,
/// fill, press, scroll, screenshot. One command, not eight in the owner's
/// ⌘K; the tools of `cadex mcp` and `cadex browser` all come here. And the
/// owner's preview.stop-agent (Esc on the tab).
public enum PreviewAgentCommands {
    /// `tab`: the preview the asking agent drives (nil: none yet);
    /// `open`: a page for its first goto, hidden or beside its terminal (the owner's setting, and
    /// what the agent asks);
    /// `show`: its hidden page to the pane beside its terminal, without the owner's keyboard;
    /// `close`: one page gone; `noPage`: why the request has no page, or may not have one more.
    @MainActor
    public static func all(tab: @escaping @MainActor (CommandRequest) -> PreviewDocument?,
                           open: @escaping @MainActor (CommandRequest) -> PreviewDocument?,
                           show: @escaping @MainActor (CommandRequest) -> CommandReply,
                           close: @escaping @MainActor (PreviewDocument) -> Void,
                           noPage: @escaping @MainActor (CommandRequest) -> String?,
                           enabled: @escaping @MainActor () -> Bool,
                           active: @escaping @MainActor () -> PreviewDocument?) -> [Command] {
        [
            Command(id: "preview.agent", title: T("Show the Agent's Preview", "Mostrar o preview do agente"),
                    keywords: ["agent", "browser", "preview", "agente", "navegador"], category: .view,
                    action: .run { active()?.focus() })
                .acceptingLater("action=<goto|show|close|wait|snapshot|click|fill|press|scroll|screenshot|console|notes|resize|eval|network|elements|sources|performance|storage|secret> [page= url= show= clean= selector= timeout= ref= text= key= target= size= code= filter= id= part= from= lines= area=]") { request, reply in
                    guard enabled() else { return reply(.failed("the agent's browser is off in Cadex")) }
                    run(request, tab: tab, open: open, show: show, close: close, noPage: noPage, reply: reply)
                },
            Command(id: "preview.stop-agent", title: T("Stop the Agent on This Preview", "Parar o agente neste preview"),
                    keywords: ["agent", "stop", "esc", "agente", "parar"], category: .view,
                    action: .run { active()?.agent.stop() },
                    unavailableReason: { active()?.agent.isAttached == true ? nil : T("No agent on this preview", "Nenhum agente neste preview") }),
        ]
    }

    @MainActor
    static func run(_ request: CommandRequest, tab: (CommandRequest) -> PreviewDocument?, open: (CommandRequest) -> PreviewDocument?,
                    show: (CommandRequest) -> CommandReply = { _ in .failed("the preview could not open") },
                    close: (PreviewDocument) -> Void = { _ in },
                    noPage: (CommandRequest) -> String? = { _ in nil },
                    reply answer: @escaping @MainActor (CommandReply) -> Void) {
        let action = request["action"] ?? ""
        if action == "show" {
            guard let page = tab(request) else { return answer(.failed(noPage(request) ?? "no page yet: call browser_goto first")) }
            if let reason = page.agent.refusal() { return answer(.failed(reason)) }
            page.agent.noteActing()
            return answer(show(request))
        }
        if action == "close" {
            guard let page = tab(request) else { return answer(.failed(noPage(request) ?? "no page yet")) }
            close(page)
            return answer(.ok("closed"))
        }
        // The limit is said before a page is made, and only when one would be.
        if action == "goto", tab(request) == nil, let reason = noPage(request) { return answer(.failed(reason)) }
        let found = action == "goto" && request["url"]?.isEmpty == false ? tab(request) ?? open(request) : tab(request)
        if action == "goto", request["show"] == "true", found?.isHiddenPage == true { _ = show(request) }
        // The page keeps a window while the agent acts, also with the owner on another tab.
        let giveBack = found?.agent.lendWindow() ?? {}
        // Every request of the browser's tools lights the page's dot blue, as long as they come.
        if found?.agent.isAttached == true { found?.agent.noteActing() }
        let reply: @MainActor (CommandReply) -> Void = { giveBack(); found?.agent.noteActing(); answer($0) }
        if action == "goto" {
            guard let url = request["url"], !url.isEmpty else { return reply(.failed("url= is needed")) }
            guard let doc = found else { return reply(.failed("the preview could not open")) }
            return doc.agent.goto(url) { result in
                // Said each time: an agent that thinks the owner saw it never shows it.
                if case .ok(let text) = result, doc.isHiddenPage { return reply(.ok(text + "\n(hidden from the owner; browser_show puts it beside your terminal)")) }
                reply(result)
            }
        }
        guard let doc = found else { return reply(.failed(noPage(request) ?? "no page yet: call browser_goto first")) }
        let agent = doc.agent
        switch action {
        case "wait": agent.wait(selector: request["selector"], timeout: request["timeout"].flatMap(Double.init) ?? 10, reply: reply)
        case "snapshot": agent.snapshot(reply: reply)
        case "click": request["ref"].map { agent.click($0, reply: reply) } ?? reply(.failed("ref= is needed"))
        case "fill":
            guard let ref = request["ref"], let text = request["text"] else { return reply(.failed("ref= and text= are needed")) }
            agent.fill(ref, text: text, reply: reply)
        case "press": request["key"].map { agent.press($0, reply: reply) } ?? reply(.failed("key= is needed"))
        case "scroll": agent.scroll(request["target"] ?? "down", reply: reply)
        case "screenshot": agent.screenshot(reply: reply)
        case "console": agent.console(reply: reply)
        case "notes": reply(.ok(doc.notesForAgent()))
        case "resize": request["size"].map { agent.resize($0, reply: reply) } ?? reply(.failed("size= is needed"))
        case "eval": request["code"].map { agent.eval($0, reply: reply) } ?? reply(.failed("code= is needed"))
        case "network": agent.network(filter: request["filter"], id: request["id"].flatMap(Int.init), url: request["url"], reply: reply)
        case "elements": request["selector"].map { agent.elements($0, part: request["part"], reply: reply) } ?? reply(.failed("selector= is needed"))
        case "sources": agent.sources(url: request["url"], from: request["from"].flatMap(Int.init), lines: request["lines"].flatMap(Int.init), reply: reply)
        case "performance": agent.performance(reply: reply)
        case "storage": agent.storage(area: request["area"], reply: reply)
        case "secret": request["from"].map { agent.secret($0, reply: reply) } ?? reply(.failed("from= is needed"))
        case "site-secret": request["from"].map { agent.secret($0, anySite: true, reply: reply) } ?? reply(.failed("from= is needed"))
        default: reply(.failed("action is one of goto, show, close, wait, snapshot, click, fill, press, scroll, screenshot, console, notes, resize, eval, network, elements, sources, performance, storage, secret"))
        }
    }
}
