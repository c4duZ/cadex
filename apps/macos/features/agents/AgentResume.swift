import CommandPalette
import Foundation
import SessionKit
import Strings

/// Bringing a conversation back (docs/spec/agents.md, Retomar): `claude --resume <id>` in the same
/// folder and account, by the kit with the same token, when the app reopens a pane or the owner
/// restarts an agent that quit. The rules here; the terminals are the app's.
public enum AgentResume {
    /// The account's folder from a conversation's file
    /// (`<account>/projects/<project>/<id>.jsonl`); nil for the default
    /// account (~/.claude), which the kit opens without CLAUDE_CONFIG_DIR.
    public static func configDir(transcript: String, home: String = NSHomeDirectory()) -> String? {
        guard let range = transcript.range(of: "/projects/", options: .backwards) else { return nil }
        let dir = String(transcript[..<range.lowerBound])
        return dir == home + "/.claude" ? nil : dir
    }

    /// The folder the conversation was started in: the first `cwd` in its file. Claude Code writes
    /// each entry with the folder it is in then, and a `cd` by the agent moves it (CwdChanged); the
    /// conversation still belongs to where it began. Taking the last folder made a pane reopen
    /// Claude in a worktree's backend, where /resume lists other conversations (the owner,
    /// 2026-12-06: "ela sempre considera como se eu tivesse nessa pasta").
    public static func launchFolder(transcript: String) -> String? {
        guard let handle = FileHandle(forReadingAtPath: transcript) else { return nil }
        defer { try? handle.close() }
        // The first entries carry it; 256 KB covers a first message with pasted text.
        guard let data = try? handle.read(upToCount: 256 * 1024) else { return nil }
        for line in data.split(separator: UInt8(ascii: "\n")) {
            guard let entry = try? JSONSerialization.jsonObject(with: Data(line)) as? [String: Any],
                  let cwd = entry["cwd"] as? String, !cwd.isEmpty else { continue }
            return cwd
        }
        return nil
    }

    /// The conversation's file in its account, in whichever project folder Claude Code put it.
    public static func findTranscript(sessionID: String, configDir: String?, home: String = NSHomeDirectory()) -> String? {
        let projects = (configDir ?? home + "/.claude") + "/projects"
        let folders = (try? FileManager.default.contentsOfDirectory(atPath: projects)) ?? []
        return folders.lazy.map { projects + "/" + $0 + "/" + sessionID + ".jsonl" }
            .first { FileManager.default.fileExists(atPath: $0) }
    }

    /// What is typed in the terminal to bring the conversation back: into
    /// its folder, then `claude --resume <id>` by the kit, in its account,
    /// with the arguments the session was opened with, keeping the kit
    /// session (and so the token) when it is still there. Without kept
    /// arguments, the permission flag as agents.launchSkipPermissions says.
    @MainActor
    public static func resumeCommand(sessionID: String, folder: String, configDir: String?, kitSession: String?,
                                     skipPermissions: Bool, kit: SessionKit = .shared) -> String {
        let flags = openedFlags(kitSession: kitSession, skipPermissions: skipPermissions, kit: kit)
        let claude = kit.claudeCommand(configDir: configDir, arguments: ["--resume", sessionID] + flags, session: kitSession, cwd: folder)
        return "cd " + SessionKit.quote(folder) + " && " + claude
    }

    /// Switching account with the same conversation: its file resumed by path with --fork-session
    /// in the other account (what History's Continue in Another Account does: by the id alone the
    /// other account finds nothing, and without the fork it writes into the first one's file,
    /// tested 2026-11-14), with the flags the session was opened with and a kit session of its own.
    @MainActor
    public static func carryCommand(transcript: String, folder: String, configDir: String?, kitSession: String?,
                                    skipPermissions: Bool, kit: SessionKit = .shared) -> String {
        let flags = openedFlags(kitSession: kitSession, skipPermissions: skipPermissions, kit: kit)
        let claude = kit.claudeCommand(configDir: configDir, arguments: ["--resume", transcript, "--fork-session"] + flags, cwd: folder)
        return "cd " + SessionKit.quote(folder) + " && " + claude
    }

    /// The arguments the session was opened with, without its conversation, and the permission flag
    /// as agents.launchSkipPermissions says unless they choose a mode of their own. A typed `claude`
    /// keeps what was typed, and its flag is added at launch, not kept: with the kept arguments
    /// taken as the whole answer, every conversation reopened with the app came back asking for
    /// permissions, in auto mode (the owner, 2026-11-24: "tem vezes que não abre com bypass
    /// permissions, abre com auto mode"; the zsh history had `--resume` launches without it).
    @MainActor
    public static func openedFlags(kitSession: String?, skipPermissions: Bool, kit: SessionKit) -> [String] {
        let kept = kitSession.flatMap(kit.arguments(of:)).map(withoutConversation) ?? []
        return kept + SessionKit.skipPermissions(on: skipPermissions, typed: kept)
    }

    /// The arguments without what picked the conversation then (`--resume
    /// <id>`, `--continue`, `--fork-session`): the resume picks it now.
    static func withoutConversation(_ arguments: [String]) -> [String] {
        var out: [String] = []
        var skipNext = false
        for argument in arguments {
            if skipNext { skipNext = false; continue }
            switch argument {
            case "--resume", "-r": skipNext = true
            case "--continue", "-c", "--fork-session": continue
            default: out.append(argument)
            }
        }
        return out
    }

    /// agents.restart: bring back the focused terminal's agent that quit.
    @MainActor
    public static func commands(restart: @escaping @MainActor () -> Void) -> [Command] {
        [
            Command(id: "agents.restart", title: T("Restart This Agent", "Reiniciar este agente"),
                    keywords: ["restart", "resume", "relaunch", "reiniciar", "retomar"], category: .terminal,
                    action: .run { restart() }),
        ]
    }
}
