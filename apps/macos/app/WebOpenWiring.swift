import AppKit
import Machines
import Terminal
import Web

/// Opening what the terminal shows, from the phone (plan 41 E, docs/spec/web.md,
/// Abrir o que o terminal mostra): the screen's links found as ⌘+click finds
/// them; a tapped file shared by the file server (`cadex share`, a page that
/// shows it and Download); a local server reached through a port of this
/// Mac's tailnet address; any other address handed back for Safari.
extension AppDelegate {
    func startWebOpen() {
        let mirror = WebMirror.shared
        mirror.links = { [weak self] key, row, starts in
            (self?.webTerminal(key)?.phoneLinks(row: row, starts: starts) ?? []).map { [$0.start, $0.end, $0.kind.rawValue, $0.target] }
        }
        mirror.open = { [weak self] key, col, row, reply in
            guard let link = self?.webTerminal(key)?.phoneLink(col: col, row: row) else {
                return reply(["ok": false, "error": "Nada para abrir aí"])
            }
            Self.webOpen(link, reply)
        }
    }

    static func webOpen(_ link: TerminalPhoneLink, _ reply: @escaping @MainActor ([String: Any]) -> Void) {
        if link.kind == .url {
            guard let local = WebForward.localPort(link.target) else { return reply(["ok": true, "kind": "external", "url": link.target]) }
            guard let port = WebForwards.open(local.port) else {
                return reply(["ok": false, "error": "Sem porta livre para localhost:\(local.port)"])
            }
            return reply(["ok": true, "kind": "local", "name": "localhost:\(local.port)",
                          "url": "http://\(WebWiring.ip):\(port)\(local.path)"])
        }
        var folder: ObjCBool = false
        guard FileManager.default.fileExists(atPath: link.target, isDirectory: &folder), !folder.boolValue else {
            return reply(["ok": false, "error": "É uma pasta: abra um arquivo dela"])
        }
        MachinesController.shared.shareFile(link.target) { result in
            switch result {
            case .success(let shared):
                let name = shared.share.name
                let raw = shared.url + "raw/" + (name.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? name)
                reply(["ok": true, "kind": webKind(FileSharePage.kind(of: link.target)), "name": name,
                       "page": shared.url, "raw": raw, "download": shared.url + "download"])
            case .failure(let error): reply(["ok": false, "error": error.words])
            }
        }
    }

    private static func webKind(_ kind: FileSharePage.Kind) -> String {
        switch kind {
        case .html: "html"
        case .image: "image"
        case .video: "video"
        case .audio: "audio"
        case .pdf: "pdf"
        case .office: "office"
        case .markdown: "markdown"
        case .text: "text"
        case .other: "other"
        }
    }
}

/// The local servers the phone opened, each on its own port of the tailnet address, kept
/// until the Cadex Web turns off (the page reloads through it while the owner works).
@MainActor
enum WebForwards {
    private static var listeners: [UInt16: (port: UInt16, listener: TailnetListener)] = [:]

    /// The tailnet port for local `port`, opened now if needed; nil when none is free.
    static func open(_ local: UInt16) -> UInt16? {
        if let open = listeners[local] { return open.port }
        guard !WebWiring.ip.isEmpty else { return nil }
        let used = Set(listeners.values.map(\.port))
        for port in WebForward.ports(after: WebWiring.port) where !used.contains(port) {
            let listener = TailnetListener()
            listener.onAccepted = { WebForward.join($0, toLocal: local) }
            if listener.start(ip: WebWiring.ip, owner: WebWiring.owner, port: port) {
                listeners[local] = (port, listener)
                return port
            }
        }
        return nil
    }

    static func stopAll() {
        for open in listeners.values { open.listener.stop() }
        listeners = [:]
    }
}
