import Foundation
import Strings

/// What the host form edits of a `Host` block (docs/spec/ssh.md, Editar os hosts). Values as
/// written; an empty one is no line.
public struct SSHHostFields: Equatable, Sendable {
    /// The name first, then the aliases.
    public var names: [String] = []
    public var hostName = ""
    public var user = ""
    public var port = ""
    public var identityFile = ""
    public var proxyJump = ""

    public init() {}

    /// The keys the form writes, in the order a new block gets them.
    static var keys: [(name: String, field: WritableKeyPath<SSHHostFields, String>)] {
        [("HostName", \.hostName), ("User", \.user), ("Port", \.port), ("IdentityFile", \.identityFile), ("ProxyJump", \.proxyJump)]
    }
}

/// Edits ~/.ssh/config's text a block at a time, touching only the `Host` line and the form's keys:
/// comments, the other keys, the order and the indent stay as the owner wrote them (the owner,
/// 2026-12-07: "editar o ssh de forma fácil"). Pure, so the rules are tested on text.
public enum SSHConfigEdit {
    /// The form's values for the block named `name` (any of its names); nil when no block has it.
    public static func fields(of name: String, in text: String) -> SSHHostFields? {
        let lines = text.components(separatedBy: "\n")
        guard let block = block(of: name, in: lines) else { return nil }
        var fields = SSHHostFields()
        fields.names = names(lines[block.lowerBound])
        for index in block.dropFirst() {
            let (key, value) = SSHConfig.split(lines[index].trimmingCharacters(in: .whitespaces))
            for (written, field) in SSHHostFields.keys where key == written.lowercased() && fields[keyPath: field].isEmpty {
                fields[keyPath: field] = value
            }
        }
        return fields
    }

    /// The text with the block named `name` saying `fields`; nil when no block has it.
    public static func replacing(_ name: String, with fields: SSHHostFields, in text: String) -> String? {
        var lines = text.components(separatedBy: "\n")
        guard let block = block(of: name, in: lines) else { return nil }
        let hostLine = lines[block.lowerBound]
        let indent = String(hostLine.prefix { $0 == " " || $0 == "\t" })
        let keyword = String(hostLine.trimmingCharacters(in: .whitespaces).prefix { !$0.isWhitespace && $0 != "=" })
        var body = Array(lines[block.dropFirst()])
        var lastKey = body.lastIndex { isKey($0) }
        let keyIndent = body.first(where: isKey).map { String($0.prefix { $0 == " " || $0 == "\t" }) } ?? indent + "    "
        for (written, field) in SSHHostFields.keys {
            let value = quoted(fields[keyPath: field].trimmingCharacters(in: .whitespaces))
            if let at = body.firstIndex(where: { SSHConfig.split($0.trimmingCharacters(in: .whitespaces)).0 == written.lowercased() }) {
                if value.isEmpty {
                    body.remove(at: at)
                    lastKey = body.lastIndex { isKey($0) }
                } else {
                    let line = body[at]
                    let word = String(line.trimmingCharacters(in: .whitespaces).prefix { !$0.isWhitespace && $0 != "=" })
                    let lead = String(line.prefix { $0 == " " || $0 == "\t" })
                    body[at] = lead + word + " " + value
                }
            } else if !value.isEmpty {
                let at = (lastKey ?? -1) + 1
                body.insert(keyIndent + written + " " + value, at: at)
                lastKey = at
            }
        }
        lines.replaceSubrange(block, with: [indent + keyword + " " + fields.names.joined(separator: " ")] + body)
        return lines.joined(separator: "\n")
    }

    /// The text with a block for `fields` at its end, after a blank line.
    public static func adding(_ fields: SSHHostFields, to text: String) -> String {
        var block = ["Host " + fields.names.joined(separator: " ")]
        for (written, field) in SSHHostFields.keys {
            let value = quoted(fields[keyPath: field].trimmingCharacters(in: .whitespaces))
            if !value.isEmpty { block.append("    " + written + " " + value) }
        }
        var start = text
        if !start.isEmpty, !start.hasSuffix("\n") { start += "\n" }
        if !start.isEmpty, !start.hasSuffix("\n\n") { start += "\n" }
        return start + block.joined(separator: "\n") + "\n"
    }

    /// The text without the block named `name` and the comment lines right above it (they speak of
    /// it); nil when no block has it.
    public static func removing(_ name: String, from text: String) -> String? {
        var lines = text.components(separatedBy: "\n")
        guard let block = block(of: name, in: lines) else { return nil }
        var start = block.lowerBound
        while start > 0, lines[start - 1].trimmingCharacters(in: .whitespaces).hasPrefix("#") { start -= 1 }
        lines.removeSubrange(start..<block.upperBound)
        // No two blank lines where the block was.
        if start > 0, start < lines.count, isBlank(lines[start - 1]), isBlank(lines[start]) { lines.remove(at: start) }
        if start == lines.count - 1, start > 0, isBlank(lines[start - 1]), lines[start].isEmpty { lines.remove(at: start - 1) }
        return lines.joined(separator: "\n")
    }

    /// What is wrong with `fields` for saving, in the owner's words; nil when nothing. `taken`: the
    /// names the other hosts use.
    public static func problem(_ fields: SSHHostFields, taken: Set<String>) -> String? {
        guard let name = fields.names.first, !name.isEmpty else { return T("Give the host a name.", "Dê um nome ao host.") }
        for each in fields.names {
            if each.contains(where: { $0 == "*" || $0 == "?" || $0 == "!" || $0 == "#" || $0 == "\"" }) {
                return T("\"\(each)\": a name has no *, ?, !, # or quotes.", "\"\(each)\": um nome não tem *, ?, !, # nem aspas.")
            }
            if taken.contains(each) { return T("\"\(each)\" is already another host's name.", "\"\(each)\" já é o nome de outro host.") }
        }
        if Set(fields.names).count != fields.names.count { return T("A name is repeated.", "Um nome está repetido.") }
        let port = fields.port.trimmingCharacters(in: .whitespaces)
        if !port.isEmpty, !(Int(port).map { (1...65535).contains($0) } ?? false) {
            return T("The port is a number from 1 to 65535.", "A porta é um número de 1 a 65535.")
        }
        if fields.hostName.trimmingCharacters(in: .whitespaces).contains(" ") {
            return T("The address has no spaces.", "O endereço não tem espaços.")
        }
        return nil
    }

    /// "a b  c" as names.
    public static func names(from text: String) -> [String] {
        text.split(whereSeparator: \.isWhitespace).map(String.init)
    }

    // MARK: Pieces

    /// The lines of the block whose `Host` line has `name`: from it to its last line that is not
    /// blank or a comment before the next `Host` or `Match` (those belong to the next block).
    static func block(of name: String, in lines: [String]) -> Range<Int>? {
        guard let start = lines.indices.first(where: { keyword(lines[$0]) == "host" && names(lines[$0]).contains(name) }) else { return nil }
        var end = lines.indices.first { $0 > start && ["host", "match"].contains(keyword(lines[$0])) } ?? lines.count
        while end - 1 > start, !isKey(lines[end - 1]) { end -= 1 }
        return start..<end
    }

    /// A `Host` line's names.
    static func names(_ line: String) -> [String] {
        names(from: SSHConfig.split(line.trimmingCharacters(in: .whitespaces)).1)
    }

    static func keyword(_ line: String) -> String? {
        isKey(line) ? SSHConfig.split(line.trimmingCharacters(in: .whitespaces)).0 : nil
    }

    static func isKey(_ line: String) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        return !trimmed.isEmpty && !trimmed.hasPrefix("#")
    }

    static func isBlank(_ line: String) -> Bool { line.trimmingCharacters(in: .whitespaces).isEmpty }

    /// A value with a space (a key's path) between quotes, as ssh reads it.
    static func quoted(_ value: String) -> String {
        value.contains(" ") && !value.hasPrefix("\"") ? "\"" + value + "\"" : value
    }
}
