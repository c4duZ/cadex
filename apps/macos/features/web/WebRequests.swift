import Foundation

/// Answering an agent's request from the phone (ADR 0049): Permitir and Negar on a permission whose
/// hook waits, an option of a question. The same actions as agents.approve, agents.deny and
/// agents.answer in ⌘K (ADR 0005), for the one request the card shows: the page names it by id, and
/// only a request of the last home the phones got, in the state it showed, is answered.
extension WebPublisher {
    /// A message of the Leitura or typed in the terminal (was 8 KB and 4 KB: the owner,
    /// 2026-12-24); a WebSocket frame takes 1 MB (WebSocketWire.swift).
    public static let mostMessage = 64 * 1024

    /// The page's `{type: "request", action, id, option}`; the reply is `answered`.
    func requestAnswer(_ message: [String: Any]) -> [String: Any] {
        let id = message["id"] as? String ?? ""
        func refused(_ why: String) -> [String: Any] { ["type": "answered", "id": id, "ok": false, "error": why] }
        guard let action = message["action"] as? String, let shown = lastHome?.waiting.first(where: { $0.id == id && !id.isEmpty }) else {
            return refused("Já respondido no Mac")
        }
        var option: Int?
        switch action {
        case "approve", "deny":
            guard shown.kind == "permission", shown.canAnswer else { return refused("Esse pedido se responde no terminal") }
        case "answer":
            guard shown.kind == "question", let index = message["option"] as? Int, shown.options.indices.contains(index) else {
                return refused("Essa opção não está mais no pedido")
            }
            option = index
        default:
            return refused("not allowed from the phone")
        }
        guard respond?(action, id, option) == true else { return refused("O pedido mudou no Mac") }
        return ["type": "answered", "id": id, "ok": true, "action": action]
    }

    /// New work from the phone (`{type: "start", project, account, text, id}`, plan 43 G): an agent opens
    /// in a new terminal of a project the last home showed, with the owner's words as its prompt, in an
    /// account it offered (none: the project's own), the same path as the home screen of the Mac
    /// (ADR 0033, 0036). Only this button starts it; the answer is `started`, with the new terminal.
    func startAnswer(_ message: [String: Any]) -> [String: Any] {
        let id = message["id"] as? String ?? ""
        func refused(_ why: String) -> [String: Any] { ["type": "started", "id": id, "ok": false, "error": why] }
        guard let project = message["project"] as? String, lastHome?.projects.contains(where: { $0.id == project }) == true else {
            return refused("Esse projeto não está mais aberto no Mac")
        }
        let account = (message["account"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        if let account, lastHome?.accounts.contains(where: { $0.id == account }) != true { return refused("Essa conta não está no Mac") }
        guard let text = message["text"] as? String, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              text.utf8.count <= Self.mostMessage else { return refused("Escreva o pedido") }
        var reply = start?(project, account, text) ?? ["ok": false, "error": "Cadex is closing"]
        reply["type"] = "started"
        reply["id"] = id
        return reply
    }

    /// A message from the Leitura's field (`{type: "prompt", terminal, text, id}`): only to a terminal
    /// with a Claude that the last home showed, at most 64 KB, typed as the owner's words (ADR 0036).
    func promptAnswer(_ message: [String: Any]) -> [String: Any] {
        let id = message["id"] as? String ?? ""
        func refused(_ why: String) -> [String: Any] { ["type": "prompted", "id": id, "ok": false, "error": why] }
        guard let terminal = message["terminal"] as? String,
              let shown = lastHome?.projects.flatMap(\.terminals).first(where: { $0.id == terminal }) else {
            return refused("Esse terminal não está mais aberto no Mac")
        }
        guard shown.claude else { return refused("Sem Claude nesse terminal") }
        guard let text = message["text"] as? String, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              text.utf8.count <= Self.mostMessage else { return refused("Mensagem vazia ou longa demais") }
        guard prompt?(terminal, text) == true else { return refused("O terminal não aceitou") }
        return ["type": "prompted", "id": id, "ok": true]
    }
}
