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
        controller.probe = { host in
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
    ("the dot: green under 100 ms, yellow above, red when one is down; it breathes only then", {
        expect(SSHStrip.level(of: [.up(20), .up(40)]) == .good)
        expect(SSHStrip.level(of: [.up(20), .up(180)]) == .slow)
        expect(SSHStrip.level(of: [.up(20), .down, .up(180)]) == .down)
        expect(SSHStrip.level(of: [.proxied, .unknown]) == .unknown)
        let dot = StatusDot()
        dot.set(color: .systemGreen, breathing: false)
        expect(!dot.isBreathing)
        dot.set(color: .systemRed, breathing: true)
        expect(dot.isBreathing)
        dot.set(color: .systemGreen, breathing: false)
        expect(!dot.isBreathing, "all well again: still")
    }),
    ("a picture of the card, with CADEX_SNAPSHOT_DIR", {
        guard let dir = ProcessInfo.processInfo.environment["CADEX_SNAPSHOT_DIR"] else { return }
        let home = NSTemporaryDirectory() + "cadex-ssh-pic-\(UUID().uuidString)"
        defer { try? fm.removeItem(atPath: home) }
        write(home + "/.ssh/config", "Host vps-bhband\n HostName 72.60.0.1\nHost bkdg-vps\n HostName 31.97.0.1\nHost vps-bkdg\n HostName 76.13.0.1\n Port 2222\nHost inner\n ProxyJump bastion\n")
        let controller = SSHController.shared
        controller.home = home
        controller.probe = { host in host.alias == "vps-bhband" ? .up(203) : host.alias == "vps-bkdg" ? .down : .up(20) }
        let token = controller.watch {}
        _ = await eventually { controller.counts.tested == 3 }
        let strip = SSHStrip()
        strip.text = .white
        strip.secondary = NSColor(white: 0.62, alpha: 1)
        let card = strip.cardContent()
        let view = NSView()
        view.wantsLayer = true
        view.layer?.backgroundColor = NSColor(white: 0.12, alpha: 1).cgColor
        card.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(card)
        NSLayoutConstraint.activate([card.topAnchor.constraint(equalTo: view.topAnchor, constant: 14), card.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 14),
                                     card.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -14), card.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -14)])
        view.layoutSubtreeIfNeeded()
        view.frame = NSRect(origin: .zero, size: view.fittingSize)
        view.layoutSubtreeIfNeeded()
        if let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
            view.cacheDisplay(in: view.bounds, to: bitmap)
            try? bitmap.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: dir + "/ssh-card.png"))
        }
        controller.stop(token)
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
