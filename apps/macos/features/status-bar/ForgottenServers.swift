import Darwin
import Foundation

/// A server someone left behind: it listens on a port, its terminal closed, and it has run for more
/// than a day. The only open port worth a line in the card (the owner, 2026-12-25: a list of ports
/// "não traz inteligência"). A service of the system or of Homebrew never comes here: launchd gives
/// each one a session of its own, while a terminal's child keeps the session of a shell that is gone.
public struct ForgottenServer: Equatable, Sendable {
    public var pid: pid_t
    public var port: UInt16
    /// The folder it runs in ("site").
    public var folder: String
    var since: Date
    var memory: UInt64

    static let after: TimeInterval = 24 * 60 * 60

    /// The rule, pure: `session`, the process's session, and whether that session's leader lives.
    static func isForgotten(pid: pid_t, session: pid_t, leaderAlive: Bool, since: Date, now: Date = Date()) -> Bool {
        session > 1 && session != pid && !leaderAlive && now.timeIntervalSince(since) > after
    }

    /// The ones there are now, for ports.stop.
    @MainActor
    public static func now() -> [ForgottenServer] { find(in: ProcessTable.shared.sample()) }

    static func find(in processes: [ProcessTable.Process], now: Date = Date()) -> [ForgottenServer] {
        processes.compactMap { process in
            let session = getsid(process.pid)
            guard session > 1, session != process.pid, kill(session, 0) != 0, errno == ESRCH else { return nil }
            var info = proc_bsdinfo()
            let size = Int32(MemoryLayout<proc_bsdinfo>.size)
            guard proc_pidinfo(process.pid, PROC_PIDTBSDINFO, 0, &info, size) == size, info.pbi_uid == getuid() else { return nil }
            let since = Date(timeIntervalSince1970: TimeInterval(info.pbi_start_tvsec))
            guard isForgotten(pid: process.pid, session: session, leaderAlive: false, since: since, now: now),
                  let port = ListeningPorts.listening(process.pid).min() else { return nil }
            let memory = AppUsage.tree(of: process.pid, in: processes).map(\.memory).reduce(0, +)
            return ForgottenServer(pid: process.pid, port: port, folder: folder(of: process.pid), since: since, memory: memory)
        }
    }

    private static func folder(of pid: pid_t) -> String {
        var info = proc_vnodepathinfo()
        let size = Int32(MemoryLayout<proc_vnodepathinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &info, size) == size else { return "" }
        let path = withUnsafeBytes(of: &info.pvi_cdir.vip_path) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        return (path as NSString).lastPathComponent
    }

    /// Asks it to stop and waits up to 3 s: true once it is gone. The process is looked at again
    /// first: the number could be another program's by now.
    func stop() async -> Bool {
        guard ListeningPorts.listening(pid).contains(port) else { return true }
        kill(pid, SIGTERM)
        for _ in 0..<15 {
            try? await Task.sleep(for: .milliseconds(200))
            if kill(pid, 0) != 0 { return true }
        }
        return false
    }
}
