import Darwin
import Foundation

/// The app a process belongs to, as Activity Monitor and the system's own permission questions
/// count it: a browser's helpers are the browser's, a program in a terminal is the terminal app's.
/// The card listed "git, git, zsh" before (the owner, 2026-12-25: "por que você tá mostrando git?").
enum AppOwner {
    /// libSystem's, not in the headers; absent one day, each process answers for itself.
    private typealias Responsible = @convention(c) (pid_t) -> pid_t
    private static let responsible: Responsible? = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "responsibility_get_pid_responsible_for_pid")
        .map { unsafeBitCast($0, to: Responsible.self) }

    static func name(of pid: pid_t) -> String? {
        let owner = responsible?(pid) ?? pid
        return appName(path: path(of: owner > 0 ? owner : pid))
    }

    static func path(of pid: pid_t) -> String {
        var path = [CChar](repeating: 0, count: Int(MAXPATHLEN) * 4)
        return proc_pidpath(pid, &path, UInt32(path.count)) > 0 ? String(cString: path) : ""
    }

    /// The outermost bundle's name: "Google Chrome" for a helper deep inside it.
    static func appName(path: String) -> String? {
        path.split(separator: "/").first { $0.hasSuffix(".app") }.map { String($0.dropLast(4)) }
    }
}

/// Who weighs the most, one line for each app with everything it started.
struct AppUsage: Equatable {
    var name: String
    var memory: UInt64
    /// Share of the whole processor, 0 to 100; nil on a first reading.
    var cpu: Double?

    static func byApp(_ processes: [ProcessTable.Process], cores: Int) -> [AppUsage] {
        var apps: [String: AppUsage] = [:]
        for process in processes {
            guard let name = process.app else { continue }
            var app = apps[name] ?? AppUsage(name: name, memory: 0, cpu: nil)
            app.memory += process.memory
            if let cpu = process.cpu { app.cpu = (app.cpu ?? 0) + cpu / Double(max(cores, 1)) }
            apps[name] = app
        }
        return Array(apps.values)
    }

    /// `root` and everything under it.
    static func tree(of root: pid_t, in processes: [ProcessTable.Process]) -> [ProcessTable.Process] {
        let children = Dictionary(grouping: processes, by: \.parent)
        var out = processes.filter { $0.pid == root }
        var next = [root], seen: Set<pid_t> = [root]
        while let pid = next.popLast() {
            for child in children[pid] ?? [] where seen.insert(child.pid).inserted {
                out.append(child)
                next.append(child.pid)
            }
        }
        return out
    }
}
