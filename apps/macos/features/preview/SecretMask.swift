import Foundation

/// Secrets out of everything the agent's browser tools answer (docs/adr/0046-agent-devtools.md,
/// Segredos): a JWT shows its header and claims, when it expires, never its value; a long token its
/// first characters and length; the auth headers, the cookies and the fields named like secrets
/// (token, password, api key…) likewise. The agent sees where a token is, how it is sent and when
/// it expires; the value reaches it only as a file (browser_secret), never in the conversation,
/// which lands in transcripts, commits and logs (the owner, 2026-12-14). Pure, tested.
enum SecretMask {
    /// Header names whose values are credentials.
    static let headers: Set<String> = ["authorization", "proxy-authorization", "cookie", "set-cookie", "x-api-key", "x-auth-token",
                                       "x-access-token", "x-refresh-token", "x-csrf-token", "x-xsrf-token", "x-amz-security-token"]

    /// A key or a name that holds a secret: `access_token`, `refreshToken`, `password`, `apiKey`, `sessionid`.
    static func isSecretName(_ name: String) -> Bool {
        secretName.firstMatch(in: name, range: NSRange(name.startIndex..., in: name)) != nil
    }

    // Compiled once: compiled at each use, masking 100 KB took 441 ms (2026-12-14).
    nonisolated(unsafe) private static let secretName = try! NSRegularExpression(
        pattern: #"(?i)(token|secret|passw|pwd|api[-_]?key|apikey|session|sess_?id|auth|credential|jwt|bearer|signature|private[-_]?key|cookie)"#)
    nonisolated(unsafe) private static let jwtRegex = try! NSRegularExpression(pattern: jwtPattern)
    nonisolated(unsafe) private static let schemeRegex = try! NSRegularExpression(pattern: #"(?i)\b(bearer|basic)\s+([A-Za-z0-9\-._~+/]{12,}=*)"#)
    nonisolated(unsafe) private static let jsonFieldRegex = try! NSRegularExpression(pattern: #"("[A-Za-z0-9_\-]*"\s*:\s*")([^"\\]{8,})(")"#)
    nonisolated(unsafe) private static let pairRegex = try! NSRegularExpression(pattern: #"([?&;\s]|^)([A-Za-z0-9_\-]+)=([^&;\s"'<>]{8,})"#)

    /// A value known to be secret, shown without itself.
    static func value(_ text: String) -> String {
        if let jwt = jwt(text) { return jwt }
        let count = text.count
        guard count >= 12 else { return "•••(hidden)" }
        return String(text.prefix(4)) + "…(\(count) chars, hidden)"
    }

    /// Whether a value looks like a token on its own: a JWT, or a long string with no spaces mixing
    /// letters and digits (an opaque session id, an API key).
    static func looksSecret(_ text: String) -> Bool {
        if text.range(of: jwtPattern, options: .regularExpression) != nil { return true }
        guard text.count >= 24, !text.contains(" "), !text.contains("/") || text.count >= 40 else { return false }
        let letters = text.contains { $0.isLetter }, digits = text.contains { $0.isNumber }
        return letters && digits && !text.hasPrefix("http")
    }

    /// One header's value: credentials masked, keeping the scheme ("Bearer …") and each cookie's name.
    static func header(_ name: String, _ value: String) -> String {
        let lower = name.lowercased()
        guard headers.contains(lower) || isSecretName(lower) else { return text(value) }
        if lower == "cookie" { return cookies(value, separator: ";") }
        if lower == "set-cookie" {
            let parts = value.split(separator: ";", maxSplits: 1).map(String.init)
            return cookies(parts[0], separator: ";") + (parts.count > 1 ? ";" + parts[1] : "")
        }
        if let space = value.firstIndex(of: " "), ["bearer", "basic", "token", "digest"].contains(value[..<space].lowercased()) {
            return value[..<space] + " " + self.value(String(value[value.index(after: space)...]).trimmingCharacters(in: .whitespaces))
        }
        return self.value(value)
    }

    /// "a=1; session=abc…" with each value masked, names kept.
    static func cookies(_ list: String, separator: Character) -> String {
        list.split(separator: separator).map { pair in
            let parts = pair.split(separator: "=", maxSplits: 1).map { String($0).trimmingCharacters(in: .whitespaces) }
            guard parts.count == 2 else { return String(pair) }
            return parts[0] + "=" + cookieValue(name: parts[0], parts[1])
        }.joined(separator: "\(separator) ")
    }

    /// A cookie's value: masked when its name says secret or it looks like a token; "theme=dark" stays.
    static func cookieValue(name: String, _ value: String) -> String {
        isSecretName(name) || looksSecret(value) ? self.value(value) : value
    }

    /// Any structure from the page (JSON): secret-named keys masked, every string scanned.
    static func json(_ any: Any, key: String? = nil) -> Any {
        if let dictionary = any as? [String: Any] {
            return dictionary.reduce(into: [String: Any]()) { $0[$1.key] = json($1.value, key: $1.key) }
        }
        if let array = any as? [Any] { return array.map { json($0, key: key) } }
        if let string = any as? String {
            if let key, isSecretName(key), !string.isEmpty { return maskedString(string) }
            return text(string)
        }
        return any
    }

    /// A string under a secret key: a JSON string inside is opened (localStorage often keeps one).
    private static func maskedString(_ string: String) -> String {
        if let data = string.data(using: .utf8), let inner = try? JSONSerialization.jsonObject(with: data),
           inner is [String: Any] || inner is [Any],
           let back = try? JSONSerialization.data(withJSONObject: json(inner), options: [.sortedKeys, .withoutEscapingSlashes]) {
            return String(decoding: back, as: UTF8.self)
        }
        return value(string)
    }

    /// Free text (a body, a console line, an eval result, HTML): JWTs, "Bearer …", `"token": "…"` and
    /// `token=…` in it masked.
    static func text(_ input: String) -> String {
        var out = replace(input, jwtRegex) { value($0) }
        out = replace(out, schemeRegex) { match in
            let parts = match.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
            return parts.count == 2 ? parts[0] + " " + value(String(parts[1]).trimmingCharacters(in: .whitespaces)) : match
        }
        out = replace(out, jsonFieldRegex) { match in
            guard let colon = match.firstIndex(of: ":"), isSecretName(String(match[..<colon])) else { return match }
            let open = match[match.index(after: colon)...].firstIndex(of: "\"")!
            let inner = String(match[match.index(after: open)..<match.index(before: match.endIndex)])
            return match[...open] + (inner.hasPrefix("…") || inner.contains("hidden)") ? inner : value(inner)) + "\""
        }
        out = replace(out, pairRegex) { match in
            guard let eq = match.firstIndex(of: "=") else { return match }
            let name = match[..<eq].trimmingCharacters(in: CharacterSet(charactersIn: "?&; \t\n"))
            let raw = String(match[match.index(after: eq)...])
            guard isSecretName(name), !raw.contains("hidden)") else { return match }
            return match[...eq] + value(raw)
        }
        return out
    }

    /// A whole answer (browser_eval's value): a lone token-like string masked as a value, the rest
    /// scanned as text. Only whole: a long id inside code or prose is not taken for a token.
    static func result(_ answer: String) -> String {
        let trimmed = answer.trimmingCharacters(in: .whitespacesAndNewlines)
        let bare = trimmed.hasPrefix("\"") && trimmed.hasSuffix("\"") && trimmed.count > 2 ? String(trimmed.dropFirst().dropLast()) : trimmed
        return !bare.contains(where: \.isWhitespace) && looksSecret(bare) ? value(bare) : text(answer)
    }

    static let jwtPattern = #"eyJ[A-Za-z0-9_\-]{8,}\.eyJ[A-Za-z0-9_\-]{8,}\.[A-Za-z0-9_\-]*"#

    /// "JWT eyJh…(812 chars, hidden) alg HS256; exp 2026-12-14 15:00 UTC (in 14 min); sub …" or nil.
    static func jwt(_ token: String, now: Date = Date()) -> String? {
        let parts = token.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3, token.hasPrefix("eyJ"),
              let header = decode(parts[0]) as? [String: Any], let claims = decode(parts[1]) as? [String: Any] else { return nil }
        var said = ["JWT " + String(token.prefix(4)) + "…(\(token.count) chars, hidden)"]
        if let alg = header["alg"] { said.append("alg \(alg)") }
        for key in ["exp", "iat", "nbf"] {
            guard let seconds = (claims[key] as? NSNumber)?.doubleValue else { continue }
            let date = Date(timeIntervalSince1970: seconds)
            let minutes = Int(date.timeIntervalSince(now) / 60)
            let when = key == "exp" ? (minutes >= 0 ? " (in \(minutes) min)" : " (expired \(-minutes) min ago)") : ""
            said.append("\(key) \(ISO8601DateFormatter().string(from: date))\(when)")
        }
        for (key, value) in claims.sorted(by: { $0.key < $1.key }) where !["exp", "iat", "nbf"].contains(key) {
            let shown = isSecretName(key) ? "(hidden)" : String("\(value)".prefix(80))
            said.append("\(key) \(shown)")
        }
        return said.joined(separator: "; ")
    }

    private static func decode(_ part: Substring) -> Any? {
        var base = part.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while base.count % 4 != 0 { base += "=" }
        guard let data = Data(base64Encoded: base) else { return nil }
        return try? JSONSerialization.jsonObject(with: data)
    }

    /// Every match of `pattern` through `transform`, the text put together in one pass (UTF-16
    /// offsets of an NSString: a String's index from an offset is walked from the start, and doing
    /// it at each match made the masking quadratic).
    private static func replace(_ text: String, _ regex: NSRegularExpression, _ transform: (String) -> String) -> String {
        let source = text as NSString
        let matches = regex.matches(in: text, range: NSRange(location: 0, length: source.length))
        guard !matches.isEmpty else { return text }
        var out = "", at = 0
        out.reserveCapacity(source.length)
        for match in matches {
            out += source.substring(with: NSRange(location: at, length: match.range.location - at))
            out += transform(source.substring(with: match.range))
            at = match.range.location + match.range.length
        }
        return out + source.substring(from: at)
    }
}
