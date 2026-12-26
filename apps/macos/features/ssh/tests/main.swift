import Checks
import AppKit
import Foundation
@testable import SSH

// Tests of the ssh feature. Run with `make macos-test` (see
// shared/checks/Checks.swift for why this is an executable).

nonisolated(unsafe) let fm = FileManager.default

func write(_ path: String, _ text: String) {
    try? fm.createDirectory(atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
    fm.createFile(atPath: path, contents: Data(text.utf8))
}

func fakeHome() -> String {
    let home = NSTemporaryDirectory() + "cadex-ssh-\(UUID().uuidString)"
    write(home + "/.ssh/config", """
    # servers
    Host vps-a vps-b
        HostName 10.0.0.1
        User root
    Host *.internal !skip
        User me
    Host db
        HostName=db.example.com
        Port 2222
    Host inner
        ProxyJump bastion
    Include conf.d/*.conf
    Match host foo
        User x
    Host alias-%h
        HostName %h.example.com
    """)
    write(home + "/.ssh/conf.d/work.conf", "Host work\n  HostName work.example.com\n")
    write(home + "/.ssh/conf.d/loop.conf", "Include ~/.ssh/config\n")
    return home
}

let configChecks: [(name: String, body: Checks.Body)] = [
    ("hosts with a fixed name, their address and port; patterns and Match are rules", {
        let home = fakeHome()
        defer { try? fm.removeItem(atPath: home) }
        let hosts = SSHConfig.hosts(at: home + "/.ssh/config", home: home)
        expect(hosts.map(\.alias) == ["vps-a", "db", "inner", "work", "alias-%h"], "\(hosts.map(\.alias))")
        expect(hosts[0].otherNames == ["vps-b"], "one machine, vps-b its alias")
        expect(hosts[0].hostName == "10.0.0.1" && hosts[0].port == 22)
        expect(hosts[1].hostName == "db.example.com" && hosts[1].port == 2222, "Key=value works")
        expect(hosts[2].proxy == "bastion", "through a proxy")
        expect(hosts[3].hostName == "work.example.com", "an Include from ~/.ssh, and a loop read once")
        expect(hosts[4].hostName == "alias-%h.example.com", "%h is the alias")
    }),
    ("nobody watching: no test and no file watched; a test reaches each direct host", {
        let home = fakeHome()
        defer { try? fm.removeItem(atPath: home) }
        let controller = SSHController.shared
        controller.home = home
        var probed: [String] = []
        controller.retryAfter = .milliseconds(1)
        var refusedOnce = Set<String>()
        controller.probe = { host in
            // Each one fails once first: a second try decides, not the network of an instant.
            if refusedOnce.insert(host.alias).inserted { return .down }
            probed.append(host.alias)
            return host.alias == "db" ? .down : .up(20)
        }
        expect(!controller.isRunning)
        let token = controller.watch {}
        let done = await eventually { probed.count == 4 && controller.counts.tested == 4 }
        expect(done, "\(probed) \(controller.reach)")
        expect(!probed.contains("inner") && controller.reach["inner"] == .proxied, "a proxied host is not tested")
        expect(controller.counts.up == 3)
        controller.pings = false
        probed = []
        controller.testNow()
        expect(probed.isEmpty, "ssh.ping off: nothing goes out")
        controller.pings = true
        controller.stop(token)
        expect(!controller.isRunning)
    }),
    ("the config changing is read again", {
        let home = fakeHome()
        defer { try? fm.removeItem(atPath: home) }
        let controller = SSHController.shared
        controller.home = home
        controller.probe = { _ in .up(1) }
        let token = controller.watch {}
        write(home + "/.ssh/config", "Host only\n  HostName 1.2.3.4\n")
        let seen = await eventually { controller.hosts.map(\.alias) == ["only"] }
        expect(seen, "\(controller.hosts.map(\.alias))")
        controller.stop(token)
    }),
    ("a real refused connection is down, fast", {
        let reach = await SSHController.connect(SSHHost(alias: "x", hostName: "127.0.0.1", port: 1, proxy: nil))
        expect(reach == .down, "\(reach)")
    }),
    ("a machine's load and disk: free, busy, filling up, and nothing for what is not an answer", {
        let free = SSHLoad.parse("load 0.42\ncores 8\ndisk 62\n")
        expect(free?.disk == 62 && free?.isFree == true && free?.isFull == false, "\(String(describing: free))")
        expect(SSHLoad.parse("load 7.5\ncores 8\ndisk 20")?.isFree == false)
        let full = SSHLoad.parse("load 0.1\ncores 8\ndisk 91")
        expect(full?.isFull == true && full?.isFree == false)
        expect(SSHLoad.parse("disk 40")?.isFree == false, "no load read: never said to be free")
        expect(SSHLoad.parse("Welcome to the server") == nil)
    }),
    ("the load is asked once a minute, and never again in this run to a machine that refused, but on Test again", {
        final class Asked: @unchecked Sendable { let lock = NSLock(); var list: [String] = []; func add(_ s: String) { lock.lock(); list.append(s); lock.unlock() } }
        let asked = Asked()
        let loads = SSHLoads()
        loads.run = { asked.add($0); return $0 == "box" ? "load 0.1\ncores 4\ndisk 10" : nil }
        loads.read(["box", "locked", "-oProxyCommand=x"])
        expect(await eventually { loads.reading.isEmpty && loads.loads["box"] != nil })
        loads.read(["box", "locked"])
        expect(asked.list.sorted() == ["box", "locked"], "\(asked.list)")
        loads.read(["box", "locked"], force: true)
        expect(await eventually { loads.reading.isEmpty })
        expect(asked.list.count == 4, "\(asked.list)")
    }),
]
let exitCode = await Checks.run(editChecks + configChecks)

@MainActor func eventually(_ condition: () -> Bool) async -> Bool {
    for _ in 0..<60 {
        if condition() { return true }
        try? await Task.sleep(nanoseconds: 100_000_000)
    }
    return condition()
}
exit(exitCode)
