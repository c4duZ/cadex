import AppKit
import CommandPalette
import WebKit

/// browser_network url=: the headers of a request the page's recorder never saw (what the HTML
/// loads: scripts, styles, images; or what came before the agent took the tab). WebKit has no
/// public way to read them, so Cadex asks again, as GET only (a POST again would act twice), with
/// the preview's cookies for that address and the page's user agent, and shows every response
/// header: asked from the page instead, the browser hides another origin's headers (CORS). Only an
/// address the page itself loaded (the owner, 2026-12-14: "headers é o mais importante").
extension PreviewAgent {
    /// The request recorded for `url`, else its repeat.
    func requestByURL(_ url: String, reply: @escaping (CommandReply) -> Void) {
        guard let web else { return reply(.failed("the preview is closed")) }
        web.callAsyncJavaScript(DevtoolsScript.listNetwork, arguments: [:], in: nil, in: .page) { [weak self] result in
            MainActor.assumeIsolated {
                guard let self else { return }
                let rows = ((try? result.get()) as? String).flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [[String: Any]] } ?? []
                let page = self.web?.url?.absoluteString
                if let recorded = rows.last(where: { $0["url"] as? String == url && $0["id"] is Int }), let id = recorded["id"] as? Int {
                    return self.network(filter: nil, id: id, url: nil, reply: reply)
                }
                guard url == page || rows.contains(where: { $0["url"] as? String == url }) else {
                    return reply(.failed("\(url) is not in the page's network list (browser_network shows it)"))
                }
                guard let address = URL(string: url), ["http", "https"].contains(address.scheme?.lowercased() ?? "") else {
                    return reply(.failed("only http and https requests are asked again"))
                }
                self.ask(again: address, reply: reply)
            }
        }
    }

    /// GET `url` with the preview's cookies for it and the page's user agent; the answer whole.
    private func ask(again url: URL, reply: @escaping (CommandReply) -> Void) {
        guard let web else { return reply(.failed("the preview is closed")) }
        let referer = web.url?.absoluteString
        web.evaluateJavaScript("navigator.userAgent") { agent, _ in
            MainActor.assumeIsolated {
                web.configuration.websiteDataStore.httpCookieStore.getAllCookies { [weak self] cookies in
                    MainActor.assumeIsolated {
                        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
                        request.httpShouldHandleCookies = false
                        for (name, value) in HTTPCookie.requestHeaderFields(with: cookies.filter { Self.sends($0, to: url) }) {
                            request.setValue(value, forHTTPHeaderField: name)
                        }
                        if let agent = agent as? String { request.setValue(agent, forHTTPHeaderField: "User-Agent") }
                        if let referer { request.setValue(referer, forHTTPHeaderField: "Referer") }
                        let sent = request.allHTTPHeaderFields ?? [:]
                        Task { @MainActor [weak self] in
                            var data: Data?, response: URLResponse?, failure: (any Error)?
                            do { (data, response) = try await URLSession(configuration: .ephemeral).data(for: request) } catch { failure = error }
                            let text = Self.describe(url: url, sent: sent, data: data, response: response, error: failure)
                            reply(.ok(self?.devtoolsContent(text) ?? text))
                        }
                    }
                }
            }
        }
    }

    /// Whether the browser would send `cookie` to `url`: domain, path, secure and not expired.
    nonisolated static func sends(_ cookie: HTTPCookie, to url: URL) -> Bool {
        guard let host = url.host?.lowercased() else { return false }
        let domain = cookie.domain.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
        // ".example.com" is for its subdomains too; "example.com" only for itself.
        guard host == domain || (cookie.domain.hasPrefix(".") && host.hasSuffix("." + domain)) else { return false }
        if cookie.isSecure, url.scheme?.lowercased() != "https" { return false }
        if let expires = cookie.expiresDate, expires < Date() { return false }
        let path = url.path.isEmpty ? "/" : url.path
        return path.hasPrefix(cookie.path)
    }

    /// The repeat as the network detail shows a request, marked as a repeat.
    nonisolated static func describe(url: URL, sent: [String: String], data: Data?, response: URLResponse?, error: (any Error)?) -> String {
        var out = "GET \(url.absoluteString)\n(asked again by Cadex with the page's cookies: the page's own request was not recorded; the server answered now, not then)"
        if let error { return out + "\nerror: \(error.localizedDescription)" }
        guard let http = response as? HTTPURLResponse else { return out + "\nno HTTP answer" }
        out += "\nstatus: \(http.statusCode)" + (http.url != url ? "  (after redirects: \(http.url?.absoluteString ?? ""))" : "")
        let shown = sent.map { name, value in "\(name): " + SecretMask.header(name, value) }
        out += "\n\nrequest headers:\n" + shown.sorted().joined(separator: "\n")
        out += "\n\nresponse headers:\n" + http.allHeaderFields.map { "\($0.key): " + SecretMask.header("\($0.key)", "\($0.value)") }.sorted().joined(separator: "\n")
        let type = (http.mimeType ?? "").lowercased()
        if let data, !data.isEmpty {
            if type.isEmpty || ["json", "text", "xml", "javascript", "html", "css"].contains(where: type.contains) {
                let text = String(decoding: data.prefix(DevtoolsScript.maxBody), as: UTF8.self)
                out += "\n\nresponse body (\(data.count) bytes):\n" + SecretMask.text(text) + (data.count > DevtoolsScript.maxBody ? "…" : "")
            } else {
                out += "\n\nresponse body: \(data.count) bytes of \(type)"
            }
        }
        return out
    }
}
