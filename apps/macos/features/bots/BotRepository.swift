import Foundation

/// The repository a folder is of, as the robot names it: "acme/portfolio". A session goes to the
/// project of its repository, never to the one its task's code looks like (the owner, 2026-12-24).
public enum BotRepository {
    /// From the folder's git configuration, read as a file; nil without a GitHub-like origin.
    public static func of(_ folder: String) -> String? {
        let git = folder + "/.git"
        var isFolder: ObjCBool = false
        guard FileManager.default.fileExists(atPath: git, isDirectory: &isFolder) else { return nil }
        var common = git
        if !isFolder.boolValue {
            // A worktree: ".git" is a file with "gitdir: <repo>/.git/worktrees/<name>".
            guard let text = try? String(contentsOfFile: git, encoding: .utf8), text.hasPrefix("gitdir:") else { return nil }
            let path = text.dropFirst("gitdir:".count).trimmingCharacters(in: .whitespacesAndNewlines)
            guard let end = path.range(of: "/worktrees/") else { return nil }
            common = String(path[..<end.lowerBound])
        }
        return (try? String(contentsOfFile: common + "/config", encoding: .utf8)).flatMap(origin).flatMap(slug)
    }

    static func origin(_ config: String) -> String? {
        var inOrigin = false
        for raw in config.split(whereSeparator: \.isNewline) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("[") { inOrigin = line == #"[remote "origin"]"#; continue }
            let parts = line.split(separator: "=", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            if inOrigin, parts.count == 2, parts[0] == "url" { return parts[1] }
        }
        return nil
    }

    /// "https://github.com/acme/portfolio.git", "git@github.com:acme/portfolio": the last two parts.
    static func slug(_ url: String) -> String? {
        let clean = url.hasSuffix(".git") ? String(url.dropLast(4)) : url
        let parts = clean.split { $0 == "/" || $0 == ":" }
        guard parts.count >= 3 else { return nil }
        return parts.suffix(2).joined(separator: "/").lowercased()
    }
}
