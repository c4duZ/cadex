import AppKit
import CommandPalette
import WebKit

/// browser_secret (docs/adr/0046-agent-devtools.md, Segredos): the one way to a token's value, as a
/// file only this user reads, never in the answer. Everything else the browser tools say is masked
/// (SecretMask); a scraping script reads the file when it runs, so the token never passes through
/// the conversation (the owner, 2026-12-14: "ter acesso, mas não vazar"). `from`:
/// cookie:NAME, local:KEY, session:KEY, request:ID:HEADER (a recorded request's header) or
/// response:ID:FIELD (a field of its JSON body, else its response header).
extension PreviewAgent {
    /// Where the files go: the user's own temporary folder, 0700, each file 0600.
    static var secretsFolder: URL { FileManager.default.temporaryDirectory.appendingPathComponent("cadex-secrets", isDirectory: true) }

    /// `anySite`: browser_site_secret, which Claude Code asks the owner about each time; plain
    /// browser_secret goes without asking and only on this Mac's pages (localhost), the test
    /// backend's tokens. With the logins kept on disk (ADR 0047), a free secret from any site would
    /// let an agent carry the owner's Google session away unseen (the owner, 2026-12-14).
    public func secret(_ from: String, anySite: Bool = false, reply: @escaping (CommandReply) -> Void) {
        if let reason = refusal() { return reply(.failed(reason)) }
        guard let web else { return reply(.failed("the preview is closed")) }
        guard anySite || PreviewData.isLocal(web.url) else {
            return reply(.failed("browser_secret is for this Mac's pages (localhost); for \(web.url?.host ?? "this site") use browser_site_secret, which asks the owner first"))
        }
        let parts = from.split(separator: ":", maxSplits: 2).map(String.init)
        guard parts.count >= 2, !parts[1].isEmpty else { return reply(.failed(Self.secretUsage)) }
        let host = web.url?.host ?? "page"
        let done: @MainActor (String?) -> Void = { [weak self] value in
            guard let self else { return }
            guard let value, !value.isEmpty else { return reply(.failed("nothing at \(from)")) }
            reply(self.save(value, name: "\(host)-\(from)"))
        }
        switch parts[0] {
        case "cookie":
            web.configuration.websiteDataStore.httpCookieStore.getAllCookies { cookies in
                MainActor.assumeIsolated {
                    let lower = host.lowercased()
                    done(cookies.first { cookie in
                        let domain = cookie.domain.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
                        return cookie.name == parts[1] && (lower == domain || lower.hasSuffix("." + domain))
                    }?.value)
                }
            }
        case "local", "session":
            pageValue("return \(parts[0])Storage.getItem(key)", ["key": parts[1]], done)
        case "request", "response":
            guard parts.count == 3, let id = Int(parts[1]) else { return reply(.failed(Self.secretUsage)) }
            pageValue(DevtoolsScript.oneRequest, ["id": id]) { json in
                guard let json, let entry = Self.object(json) else { return done(nil) }
                done(Self.pick(parts[2], in: entry, response: parts[0] == "response"))
            }
        default:
            reply(.failed(Self.secretUsage))
        }
    }

    static let secretUsage = "from is cookie:NAME, local:KEY, session:KEY, request:ID:HEADER or response:ID:FIELD (ids from browser_network)"

    /// A request's header, or a response's JSON field (anywhere in the body) or header.
    static func pick(_ name: String, in entry: [String: Any], response: Bool) -> String? {
        let lower = name.lowercased()
        if !response { return (entry["requestHeaders"] as? [String: Any])?[lower] as? String }
        if let body = entry["responseBody"] as? String, let data = body.data(using: .utf8),
           let tree = try? JSONSerialization.jsonObject(with: data), let found = field(name, in: tree) {
            return found
        }
        return (entry["responseHeaders"] as? [String: Any])?[lower] as? String
    }

    /// The first string or number under `name`, depth first.
    static func field(_ name: String, in tree: Any) -> String? {
        if let dictionary = tree as? [String: Any] {
            if let value = dictionary[name] { return value as? String ?? (value as? NSNumber)?.stringValue }
            for value in dictionary.values { if let found = field(name, in: value) { return found } }
        }
        if let array = tree as? [Any] { for value in array { if let found = field(name, in: value) { return found } } }
        return nil
    }

    private func pageValue(_ body: String, _ arguments: [String: Any], _ done: @escaping @MainActor (String?) -> Void) {
        web?.callAsyncJavaScript(body, arguments: arguments, in: nil, in: .page) { result in
            MainActor.assumeIsolated { done((try? result.get()) as? String) }
        }
    }

    /// The value in its file; the answer has the path and the masked value only.
    private func save(_ value: String, name: String) -> CommandReply {
        let folder = Self.secretsFolder
        let file = folder.appendingPathComponent(name.map { $0.isLetter || $0.isNumber || "-_.".contains($0) ? $0 : "_" }.reduce("") { $0 + String($1) })
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
            FileManager.default.createFile(atPath: file.path, contents: nil, attributes: [.posixPermissions: 0o600])
            try Data(value.utf8).write(to: file)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
        } catch {
            return .failed("the secret could not be saved: \(error.localizedDescription)")
        }
        return .ok("saved to \(file.path) (only you can read it): \(SecretMask.value(value))\n"
                   + "Read it where it is used, e.g. TOKEN=\"$(cat '\(file.path)')\" in a script, or by path in code. "
                   + "Never print it, paste it in an answer, put it in code, a commit or the repository's files.")
    }
}
