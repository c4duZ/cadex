import Foundation

/// How busy a machine is and how full its disk: "free", "disk 62%" (docs/spec/ssh.md, A leitura;
/// docs/adr/0052-status-bar-answers.md; the owner said yes on 2026-12-25). Read only when the
/// Machines card opens, at most once a minute, with one read-only line by the owner's own ssh, and
/// only where the key logs in by itself: BatchMode asks no password, and a machine that refused is
/// not asked again in this run but on "Test again" (a server may block who insists).
public struct SSHLoad: Equatable, Sendable {
    /// The one-minute load for each core: 1 is all of them busy.
    public var busy: Double?
    /// Percent of the main disk in use.
    public var disk: Int?

    public var isFree: Bool { (busy ?? 1) < 0.3 && !isFull }
    public var isFull: Bool { (disk ?? 0) >= 85 }

    /// The line's answer: "load 0.42", "cores 8", "disk 62".
    static func parse(_ text: String) -> SSHLoad? {
        var numbers: [String: Double] = [:]
        for line in text.split(separator: "\n") {
            let words = line.split(separator: " ")
            if words.count == 2, let number = Double(words[1]) { numbers[String(words[0])] = number }
        }
        guard !numbers.isEmpty else { return nil }
        let busy = numbers["load"].flatMap { load in numbers["cores"].map { load / max($0, 1) } }
        return SSHLoad(busy: busy, disk: numbers["disk"].map { Int($0) })
    }
}

@MainActor
public final class SSHLoads {
    public static let shared = SSHLoads()

    /// By destination: an alias of ~/.ssh/config, or `user@machine`.
    public private(set) var loads: [String: SSHLoad] = [:]
    public private(set) var reading: Set<String> = []
    public var onChange: () -> Void = {}
    private var refused: Set<String> = []
    private var readAt: [String: Date] = [:]
    static let every: TimeInterval = 60
    /// The program run (tests put a fake).
    var run: @Sendable (_ destination: String) -> String? = SSHLoads.ask

    /// Linux and macOS, by sh whatever the login shell; it writes nothing there.
    nonisolated static let script = """
    exec sh -c 'l=$(cut -d" " -f1 /proc/loadavg 2>/dev/null || sysctl -n vm.loadavg | tr -d "{}" | tr "," "." | cut -d" " -f2); echo "load $l"; \
    c=$(nproc 2>/dev/null || sysctl -n hw.ncpu); echo "cores $c"; \
    d=$(df -Pk "$HOME" | tail -1 | grep -o "[0-9]*%" | tr -d "%"); echo "disk $d"'
    """

    init() {}

    public func read(_ destinations: [String], force: Bool = false) {
        for destination in destinations where !destination.hasPrefix("-") && (force || !refused.contains(destination)) && !reading.contains(destination) {
            if !force, let at = readAt[destination], Date().timeIntervalSince(at) < Self.every { continue }
            reading.insert(destination)
            let run = self.run
            Task {
                let load = await Task.detached { run(destination) }.value.flatMap(SSHLoad.parse)
                reading.remove(destination)
                readAt[destination] = Date()
                if let load { loads[destination] = load; refused.remove(destination) } else { refused.insert(destination) }
                onChange()
            }
        }
    }

    nonisolated static func ask(_ destination: String) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/ssh")
        process.arguments = ["-T", "-o", "BatchMode=yes", "-o", "ConnectTimeout=5", "-o", "StrictHostKeyChecking=yes", "-o", "ClearAllForwardings=yes",
                             "-o", "PermitLocalCommand=no", "-o", "RemoteCommand=none", "--", destination, script]
        process.standardInput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        let out = Pipe()
        process.standardOutput = out
        guard (try? process.run()) != nil else { return nil }
        DispatchQueue.global().asyncAfter(deadline: .now() + 12) { if process.isRunning { process.terminate() } }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return process.terminationStatus == 0 ? String(decoding: data, as: UTF8.self) : nil
    }
}
