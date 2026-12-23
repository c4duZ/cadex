import Foundation

/// The name in each account's .claude.json, read again only when the file changes. The accounts are
/// looked for every 10 s, twice, on the main thread, and each file is up to 360 KB: 2 MB of JSON
/// parsed for four names that never change (make perf's CPU after an agent stops, 2026-12-23).
enum AgentAccountNames {
    private struct Kept {
        let modified: Date
        let size: Int
        let organization: [String: Any]?
    }

    private static let lock = NSLock()
    nonisolated(unsafe) private static var kept: [String: Kept] = [:]
    /// How many files were parsed (the tests).
    nonisolated(unsafe) private(set) static var parsed = 0

    static func name(_ path: String, fallback: String) -> String {
        AgentAccount.label(file(path), fallback: fallback)
    }

    /// Only what the name comes from, not the whole file.
    private static func file(_ path: String) -> [String: Any]? {
        let attributes = try? FileManager.default.attributesOfItem(atPath: path)
        guard let modified = attributes?[.modificationDate] as? Date, let size = attributes?[.size] as? Int else { return nil }
        lock.lock()
        defer { lock.unlock() }
        if let known = kept[path], known.modified == modified, known.size == size { return known.organization }
        parsed += 1
        let organization = json(path)?["oauthAccount"].map { ["oauthAccount": $0] }
        kept[path] = Kept(modified: modified, size: size, organization: organization)
        return organization
    }
}
