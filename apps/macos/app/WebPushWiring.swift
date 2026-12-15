import AppKit
import Agents
import Strings
import Web

/// The phone's notices (plan 41 F, ADR 0044): when an agent asks for
/// permission, asks a question, finishes or fails, every phone that said yes
/// gets a notice; a tap opens the page on that agent's terminal. Only with
/// web.https on (the page in HTTPS is where a phone can say yes).
extension AppDelegate {
    /// web-push.json beside the settings (a test Cadex's beside its own settings file).
    static var webPushStore: WebPushStore = {
        let settings = ProcessInfo.processInfo.environment["CADEX_SETTINGS_FILE"].map { URL(fileURLWithPath: $0) }
        let folder = settings?.deletingLastPathComponent()
            ?? URL(fileURLWithPath: NSHomeDirectory() + "/Library/Application Support/Cadex")
        return WebPushStore(path: folder.appendingPathComponent("web-push.json").path)
    }()

    func startWebPush() {
        let store = Self.webPushStore
        WebServer.shared.pushKey = { store.publicKey }
        WebPublisher.shared.subscribe = { store.add($0) }
        var seen = Date()
        _ = AgentAttention.shared.watch { [weak self] in
            guard let self, self.settings.store.settings.web.https, WebWiring.enabled else { return }
            let fresh = AgentAttention.shared.feed.filter { $0.at > seen }
            guard let newest = fresh.first?.at else { return }
            seen = newest
            for entry in fresh.prefix(3).reversed() { Self.notifyPhones(entry, store: store) }
        }
    }

    /// One feed line as a notice: who, in which project, and what.
    static func notifyPhones(_ entry: AgentFeedEntry, store: WebPushStore) {
        let what: String
        switch entry.kind {
        case .permission: what = T("Asks for permission", "Pede permissão")
        case .question: what = T("Asks you something", "Pergunta algo")
        case .finished: what = T("Finished", "Terminou")
        case .failed: what = T("Failed", "Falhou")
        case .taskCreated, .note: return
        }
        // A phone already on that terminal sees it: no notice (plan 43 G).
        if let key = entry.key, WebMirror.shared.isWatched(key) { return }
        let who = entry.session.isEmpty ? entry.project : entry.session
        let title = who.isEmpty ? what : "\(who) · \(what)"
        let body = [entry.project == who ? "" : entry.project, entry.text].filter { !$0.isEmpty }.joined(separator: " · ")
        WebPushSender.send(title: title, body: body, terminal: entry.key, store: store,
                           request: entry.kind == .permission || entry.kind == .question, waiting: AgentAttention.shared.cards.count)
    }
}
