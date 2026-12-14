import AppKit
import CommandPalette
import WebKit

/// The agent's DevTools (docs/adr/0046-agent-devtools.md; the owner, 2026-12-14: "poder de devtools
/// total"): Console (eval), Elements, Network, Sources, Performance and Application (storage), each
/// read when asked, the network recorder beside the console's buffer (DevtoolsScript). Everything
/// that comes back is page content.
extension PreviewAgent {
    /// How long browser_eval may run before the answer says it is still running.
    static let evalTimeout: TimeInterval = 30

    /// browser_eval: the code in the page's world, its value as text.
    public func eval(_ code: String, reply: @escaping (CommandReply) -> Void) {
        if let reason = refusal() { return reply(.failed(reason)) }
        guard let web else { return reply(.failed("the preview is closed")) }
        var answered = false
        let answer: @MainActor (CommandReply) -> Void = { result in
            guard !answered else { return }
            answered = true
            reply(result)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.evalTimeout) {
            answer(.failed("the code is still running after \(Int(Self.evalTimeout)) s (a promise that never settles?)"))
        }
        web.callAsyncJavaScript(DevtoolsEval.body(for: code), arguments: [:], in: nil, in: .page) { [weak self] result in
            MainActor.assumeIsolated {
                switch result {
                case .success(let value): answer(.ok(self?.devtoolsContent(SecretMask.result(value as? String ?? "undefined")) ?? ""))
                case .failure(let error): answer(.failed("the code threw: " + Self.thrown(error)))
                }
            }
        }
    }

    /// browser_network: the list, one recorded request by id, or one by url (asked again by Cadex
    /// when the recorder never saw it, PreviewDevtoolsRepeat).
    public func network(filter: String?, id: Int?, url: String?, reply: @escaping (CommandReply) -> Void) {
        if let reason = refusal() { return reply(.failed(reason)) }
        if let url, !url.isEmpty { return requestByURL(url, reply: reply) }
        if let id {
            return run(DevtoolsScript.oneRequest, ["id": id], reply: reply) { [weak self] json in
                guard let json, let object = Self.object(json) else { return "no request #\(id) (the list keeps the last \(DevtoolsScript.maxRequests), and a navigation empties it)" }
                return self?.detail(object) ?? ""
            }
        }
        run(DevtoolsScript.listNetwork, [:], reply: reply) { [weak self] json in
            let rows = (json.flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [[String: Any]] } ?? [])
            return self?.list(rows, filter: filter?.lowercased()) ?? ""
        }
    }

    /// browser_elements: html, styles or box of what matches `selector`.
    public func elements(_ selector: String, part: String?, reply: @escaping (CommandReply) -> Void) {
        if let reason = refusal() { return reply(.failed(reason)) }
        let part = ["html", "styles", "box"].contains(part ?? "") ? part! : "html"
        run(DevtoolsScript.elements, ["selector": selector, "part": part], world: PickerScript.world, reply: reply) { json in
            guard let json, let object = Self.object(json) else { return "the page could not be read" }
            if let error = object["error"] as? String { return error }
            let count = object["count"] as? Int ?? 0
            if count == 0 { return "no element matches \(selector)" }
            return "\(count) match\(count == 1 ? "" : "es")" + (count > 20 ? " (the first 20)" : "") + "\n" + SecretMask.text(Self.pretty(object["elements"] ?? []))
        }
    }

    /// browser_sources: the list, or a source's lines (`from`, 1-based; `lines`, 400 by default).
    public func sources(url: String?, from: Int?, lines: Int?, reply: @escaping (CommandReply) -> Void) {
        if let reason = refusal() { return reply(.failed(reason)) }
        guard let url, !url.isEmpty else {
            return run(DevtoolsScript.listSources, [:], reply: reply) { json in
                Self.pretty(json.flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) } ?? [])
            }
        }
        run(DevtoolsScript.readSource, ["url": url], reply: reply) { text in
            guard let text else { return "no source \(url) (see browser_sources for the list)" }
            if let object = Self.object(text), let error = object["error"] as? String { return "\(url) could not be read: \(error)" }
            return SecretMask.text(Self.numbered(text, from: max(1, from ?? 1), count: min(2000, max(1, lines ?? 400))))
        }
    }

    /// browser_performance: the page's timings.
    public func performance(reply: @escaping (CommandReply) -> Void) {
        if let reason = refusal() { return reply(.failed(reason)) }
        run(DevtoolsScript.performance, [:], reply: reply) { json in
            Self.pretty(json.flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) } ?? [:]) + "\n(times in ms from the navigation's start)"
        }
    }

    /// browser_storage: local, session, cookies, indexeddb or all.
    public func storage(area: String?, reply: @escaping (CommandReply) -> Void) {
        if let reason = refusal() { return reply(.failed(reason)) }
        guard let web else { return reply(.failed("the preview is closed")) }
        let area = ["local", "session", "cookies", "indexeddb"].contains(area ?? "") ? area! : "all"
        let host = web.url?.host?.lowercased() ?? ""
        // The cookies from the preview's own store, HttpOnly too (never the owner's browser's).
        web.configuration.websiteDataStore.httpCookieStore.getAllCookies { [weak self] cookies in
            MainActor.assumeIsolated {
                guard let self else { return }
                let mine = cookies.filter { cookie in
                    let domain = cookie.domain.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
                    return host == domain || host.hasSuffix("." + domain)
                }
                let jar = mine.map { c -> [String: Any] in
                    var row: [String: Any] = ["name": c.name, "value": SecretMask.cookieValue(name: c.name, c.value.count > 500 ? String(c.value.prefix(500)) + "…" : c.value),
                                              "domain": c.domain, "path": c.path, "httpOnly": c.isHTTPOnly, "secure": c.isSecure]
                    if let expires = c.expiresDate { row["expires"] = ISO8601DateFormatter().string(from: expires) } else { row["expires"] = "session" }
                    if let sameSite = c.sameSitePolicy { row["sameSite"] = sameSite.rawValue }
                    return row
                }
                guard area != "cookies" else { return reply(.ok(self.devtoolsContent(Self.pretty(["cookies": jar])))) }
                self.run(DevtoolsScript.storage, ["area": area], reply: reply) { json in
                    var object = Self.maskStores(json.flatMap { Self.object($0) } ?? [:])
                    if area == "all" { object["cookies"] = jar }
                    return Self.pretty(object)
                }
            }
        }
    }

    // MARK: Running and showing

    /// Runs `body` with `arguments` in `world` and replies with what `show` makes of its string.
    private func run(_ body: String, _ arguments: [String: Any], world: WKContentWorld = .page, reply: @escaping (CommandReply) -> Void,
                     show: @escaping @MainActor (String?) -> String) {
        guard let web else { return reply(.failed("the preview is closed")) }
        web.callAsyncJavaScript(body, arguments: arguments, in: nil, in: world) { [weak self] result in
            MainActor.assumeIsolated {
                switch result {
                case .success(let value): reply(.ok(self?.devtoolsContent(show(value as? String)) ?? ""))
                case .failure(let error): reply(.failed("the page could not be read: " + Self.thrown(error)))
                }
            }
        }
    }

    func devtoolsContent(_ text: String) -> String { Self.pageContent(page: web?.url?.absoluteString ?? "", text) }

    /// The network list: the document first, then one line a request.
    private func list(_ rows: [[String: Any]], filter: String?) -> String {
        var lines: [String] = []
        if let doc = documentResponse {
            lines.append("doc  GET  \(doc["status"] ?? "")  \(doc["type"] ?? "")  \(doc["url"] ?? "")  (the page itself)")
        }
        let kept = rows.filter { filter == nil || filter!.isEmpty || (($0["url"] as? String)?.lowercased().contains(filter!) ?? false) }
        for row in kept.suffix(100) {
            let id = (row["id"] as? Int).map { "#\($0)" } ?? "-"
            let method = row["method"] as? String ?? (row["initiator"] as? String ?? "")
            let status = (row["error"] as? String).map { "failed (\($0))" } ?? (row["status"].map { "\($0)" } ?? "…")
            let size = (row["size"] as? Int).map { Self.bytes($0) } ?? ""
            let time = (row["time"] as? Int).map { "\($0) ms" } ?? ""
            let type = (row["type"] as? String).map { $0.split(separator: ";").first.map(String.init) ?? $0 } ?? ""
            let note = row["kind"] as? String == "timing" ? "  (timing only)" : ""
            lines.append([id, method, status, type, size, time, SecretMask.text(row["url"] as? String ?? "")].filter { !$0.isEmpty }.joined(separator: "  ") + note)
        }
        if kept.count > 100 { lines.insert("(\(kept.count) requests, the last 100)", at: 0) }
        return lines.isEmpty ? "(no requests yet)" : lines.joined(separator: "\n") + "\n(browser_network id=<n> for a request's headers and bodies; url=<address> for a timing-only one, asked again by Cadex)"
    }

    /// One request: its line, then each block.
    private func detail(_ e: [String: Any]) -> String {
        let address = SecretMask.text("\(e["url"] ?? "")")
        var out = "\(e["method"] ?? "") \(address)\nstatus: \(e["status"] ?? "pending") \(e["statusText"] ?? "")  time: \(e["time"].map { "\($0) ms" } ?? "…")  via \(e["kind"] ?? "")"
        if let error = e["error"] { out += "\nerror: \(error)" }
        for (title, key) in [("request headers", "requestHeaders"), ("request body", "requestBody"), ("response headers", "responseHeaders"), ("response body", "responseBody")] {
            guard let value = e[key], !(value is NSNull) else { continue }
            if let fields = value as? [String: Any] {
                out += "\n\n\(title):\n" + fields.keys.sorted().map { "\($0): " + SecretMask.header($0, "\(fields[$0] ?? "")") }.joined(separator: "\n")
            } else {
                out += "\n\n\(title):\n" + SecretMask.text(value as? String ?? Self.pretty(value))
            }
        }
        return out
    }

    static func numbered(_ text: String, from: Int, count: Int) -> String {
        let all = text.components(separatedBy: "\n")
        guard from <= all.count else { return "(the source has \(all.count) lines)" }
        let slice = all[(from - 1)..<min(all.count, from - 1 + count)]
        let width = String(from + slice.count).count
        let body = slice.enumerated().map { offset, line in
            let number = String(from + offset)
            return String(repeating: " ", count: width - number.count) + number + "  " + (line.count > 400 ? String(line.prefix(400)) + "…" : line)
        }.joined(separator: "\n")
        let more = from - 1 + slice.count < all.count ? "\n(lines \(from)-\(from + slice.count - 1) of \(all.count); from=\(from + slice.count) for more)" : ""
        return body + more
    }

    static func pretty(_ value: Any) -> String {
        guard JSONSerialization.isValidJSONObject(value),
              let data = try? JSONSerialization.data(withJSONObject: value, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]) else { return "\(value)" }
        return String(decoding: data, as: UTF8.self)
    }

    /// localStorage and sessionStorage with secret-named keys and token-like values masked.
    static func maskStores(_ object: [String: Any]) -> [String: Any] {
        object.reduce(into: [String: Any]()) { out, pair in
            guard let store = pair.value as? [String: Any], pair.key.hasSuffix("Storage") else { return out[pair.key] = pair.value }
            out[pair.key] = store.reduce(into: [String: Any]()) { masked, item in
                if let text = item.value as? String, !SecretMask.isSecretName(item.key), SecretMask.looksSecret(text) {
                    masked[item.key] = SecretMask.value(text)
                } else {
                    masked[item.key] = SecretMask.json(item.value, key: item.key)
                }
            }
        }
    }

    static func bytes(_ count: Int) -> String { count < 1024 ? "\(count) B" : count < 1_048_576 ? "\(count / 1024) KB" : String(format: "%.1f MB", Double(count) / 1_048_576) }

    /// What the page threw, as WebKit reports it.
    static func thrown(_ error: any Error) -> String {
        let info = (error as NSError).userInfo
        return info["WKJavaScriptExceptionMessage"] as? String ?? error.localizedDescription
    }
}
