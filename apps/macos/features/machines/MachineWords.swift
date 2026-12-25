import Foundation
import Strings

/// A tailnet machine in words, for ⌘K and the Machines card (docs/spec/machines.md).
@MainActor
public enum MachineWords {
    public static func stateText(_ state: String) -> String {
        switch state {
        case "NeedsLogin", "NeedsMachineAuth": T("Tailscale needs you to log in", "O Tailscale pede que você entre")
        case "Stopped": T("Tailscale is turned off", "O Tailscale está desligado")
        default: T("Tailscale is starting…", "O Tailscale está começando…")
        }
    }

    /// "direct 12 ms", "relay (sao) 80 ms", "offline, seen 3h ago".
    public static func describe(_ machine: Machine, ping: MachinePing?, pinging: Bool = false, now: Date = Date()) -> String {
        guard machine.online else {
            guard let seen = machine.lastSeen else { return T("offline", "fora do ar") }
            return T("offline, seen ", "fora do ar, visto há ") + ago(seen, now: now) + T(" ago", "")
        }
        if pinging { return T("pinging…", "medindo…") }
        let ms = ping?.ms.map { " \($0) ms" } ?? ""
        switch ping?.path ?? machine.path {
        case .direct: return T("direct", "direto") + ms
        case .relay(let region): return "relay (\(region))" + ms
        case .idle: return ping?.error != nil ? T("no answer", "sem resposta") : T("online", "no ar") + ms
        }
    }

    public static func ago(_ date: Date, now: Date = Date()) -> String {
        let seconds = max(0, Int(now.timeIntervalSince(date)))
        if seconds < 3600 { return "\(max(1, seconds / 60))min" }
        if seconds < 86400 { return "\(seconds / 3600)h" }
        return "\(seconds / 86400)d"
    }
}
