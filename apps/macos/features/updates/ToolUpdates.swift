import Foundation

/// Claude Code and Codex: the version here and the newest one, for the status bar's Updates card
/// (docs/spec/updates.md, Os agentes; the owner, 2026-12-25: "pode fazer, doido"). Looked at with
/// Cadex's own check, every 6 hours: the version by running `<tool> --version`, the newest from the
/// npm registry's public page of the package (nothing about this Mac is sent). Updating runs the
/// tool's own `update`, on a click only.
@MainActor
public final class ToolUpdates {
    public struct Tool: Equatable, Sendable {
        /// "claude", "codex": the command.
        public let id: String
        public let name: String
        public internal(set) var path: String
        public internal(set) var installed: String
        public internal(set) var latest: String
        public internal(set) var phase: Phase = .waiting
    }

    public enum Phase: Equatable, Sendable { case waiting, updating, done, failed(String) }

    /// The tools with a new version, and the ones updated a moment ago ("up to date, 2.4.3").
    public private(set) var pending: [Tool] = [] { didSet { if pending != oldValue { onChange?() } } }
    public var onChange: (() -> Void)?

    /// The latest version that `update` left as it was, by tool (another channel, or a package
    /// manager behind): not offered again until a newer one.
    private var settled: [String: String] = [:]
    private var checking = false

    /// Where the installers put them: the app's own PATH is the Finder's, without these.
    nonisolated static var folders: [String] {
        let home = NSHomeDirectory()
        return [home + "/.local/bin", home + "/.claude/local", "/opt/homebrew/bin", "/usr/local/bin", home + "/.npm-global/bin"]
    }

    nonisolated static let known: [(id: String, name: String, package: String)] = [
        ("claude", "Claude Code", "@anthropic-ai/claude-code"), ("codex", "Codex", "@openai/codex"),
    ]

    public init() {}

    public func check() {
        guard !checking, !pending.contains(where: { $0.phase == .updating }) else { return }
        checking = true
        Task {
            var found: [Tool] = []
            for tool in Self.known {
                if let read = await Self.read(tool), settled[tool.id] != read.latest { found.append(read) }
            }
            checking = false
            pending = found
        }
    }

    /// The updated ones leave the list: the card closed.
    public func forgetDone() { pending.removeAll { $0.phase == .done } }

    public func update(_ id: String) {
        guard let tool = pending.first(where: { $0.id == id }), tool.phase != .updating, tool.phase != .done else { return }
        set(id) { $0.phase = .updating }
        Task {
            let result = await Self.run(tool.path, ["update"], within: 300)
            let now = await Self.version(tool.path)
            if let now, !UpdateVersion.isNewer(tool.latest, than: now) || result.ok {
                if UpdateVersion.isNewer(tool.latest, than: now) { settled[id] = tool.latest }
                set(id) { $0.installed = now; $0.phase = .done }
            } else {
                let words = result.out.split(separator: "\n").last.map(String.init) ?? ""
                set(id) { $0.phase = .failed(words) }
            }
        }
    }

    private func set(_ id: String, _ change: (inout Tool) -> Void) {
        guard let at = pending.firstIndex(where: { $0.id == id }) else { return }
        change(&pending[at])
    }

    // MARK: Reading

    nonisolated private static func read(_ tool: (id: String, name: String, package: String)) async -> Tool? {
        guard let path = folders.map({ $0 + "/" + tool.id }).first(where: FileManager.default.isExecutableFile(atPath:)),
              let installed = await version(path), let latest = await latest(tool.package, tag: tag(tool.id)),
              UpdateVersion.isNewer(latest, than: installed) else { return nil }
        return Tool(id: tool.id, name: tool.name, path: path, installed: installed, latest: latest)
    }

    /// Claude Code on its stable channel is compared with that one.
    nonisolated private static func tag(_ id: String) -> String {
        guard id == "claude", let data = FileManager.default.contents(atPath: NSHomeDirectory() + "/.claude/settings.json"),
              let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return "latest" }
        return root["autoUpdatesChannel"] as? String == "stable" ? "stable" : "latest"
    }

    nonisolated private static func version(_ path: String) async -> String? {
        let result = await run(path, ["--version"], within: 20)
        return result.ok ? versionWord(result.out) : nil
    }

    /// "2.4.1 (Claude Code)", "codex-cli 0.61.0" → the version.
    nonisolated static func versionWord(_ text: String) -> String? {
        text.split(whereSeparator: \.isWhitespace).map(String.init).first { $0.first?.isNumber == true && $0.contains(".") }
    }

    nonisolated private static func latest(_ package: String, tag: String) async -> String? {
        guard let url = URL(string: "https://registry.npmjs.org/\(package)/\(tag)"),
              let (data, response) = try? await URLSession.shared.data(for: URLRequest(url: url, timeoutInterval: 20)),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return ((try? JSONSerialization.jsonObject(with: data)) as? [String: Any])?["version"] as? String
    }

    /// Runs a tool off the main thread, with its folder in the PATH (a tool that is a script finds its
    /// runtime there), ended after `seconds`.
    nonisolated private static func run(_ path: String, _ args: [String], within seconds: Double) async -> (ok: Bool, out: String) {
        await Task.detached {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: path)
            process.arguments = args
            var environment = ProcessInfo.processInfo.environment
            environment["PATH"] = (folders + [environment["PATH"] ?? "/usr/bin:/bin"]).joined(separator: ":")
            process.environment = environment
            process.currentDirectoryURL = URL(fileURLWithPath: NSHomeDirectory())
            process.standardInput = FileHandle.nullDevice
            let out = Pipe()
            process.standardOutput = out
            process.standardError = out
            guard (try? process.run()) != nil else { return (false, "") }
            DispatchQueue.global().asyncAfter(deadline: .now() + seconds) { if process.isRunning { process.terminate() } }
            let data = out.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            return (process.terminationStatus == 0, String(decoding: data, as: UTF8.self))
        }.value
    }
}
