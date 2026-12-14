import Foundation
import IOKit.ps

/// The lid closed on battery (docs/adr/0048-lid-closed-on-battery.md): macOS sleeps when the lid
/// closes on battery whatever an app asks; only `pmset disablesleep 1` stops it, as root, for the
/// whole system. The owner wants it to keep Claude running on the move, the bag's heat a risk taken
/// (2026-12-14). A sudoers rule, put in once with the owner's password, lets this user run only
/// `pmset -a disablesleep 0` and `1`, as Amphetamine Enhancer does; then Cadex turns it on and off
/// with no password. A marker file says Cadex turned it on, so a crash is undone at the next launch.
@MainActor
protocol LidSwitch: AnyObject {
    /// Whether the sudoers rule is in.
    var isAllowed: Bool { get }
    /// `pmset -a disablesleep 1` or `0`; false when it failed.
    func setKeepRunning(_ on: Bool) -> Bool
    /// On battery and its charge in percent; nil without a battery (a desktop Mac).
    func battery() -> (onBattery: Bool, percent: Int)?
}

@MainActor
public final class SystemLid: LidSwitch {
    public init() {}

    static let rulePath = "/etc/sudoers.d/cadex-lid"
    static let pmset = "/usr/bin/pmset"

    /// Only this user, only these two commands, no other argument.
    static func rule(user: String) -> String {
        "\(user) ALL=(root) NOPASSWD: \(pmset) -a disablesleep 0, \(pmset) -a disablesleep 1\n"
    }

    /// The marker: Cadex turned disablesleep on and has not turned it off yet.
    static var marker: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return support.appendingPathComponent("Cadex/power-lid-keeps-running")
    }

    public var isAllowed: Bool { FileManager.default.fileExists(atPath: Self.rulePath) }

    /// Puts the rule in, asking for the owner's password (the system's dialog); checked by visudo
    /// before it is installed, so a bad file never reaches /etc/sudoers.d. False when refused.
    public func allow() -> Bool {
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("cadex-lid-\(UUID().uuidString)")
        guard (try? Self.rule(user: NSUserName()).write(to: temp, atomically: true, encoding: .utf8)) != nil else { return false }
        defer { try? FileManager.default.removeItem(at: temp) }
        let path = temp.path.replacingOccurrences(of: "'", with: "")
        return Self.asAdmin("/usr/sbin/visudo -cf '\(path)' && /usr/bin/install -m 0440 -o root -g wheel '\(path)' \(Self.rulePath)")
    }

    /// Takes the rule out (power.remove-lid-permission), sleep given back first.
    public func remove() -> Bool {
        _ = setKeepRunning(false)
        return Self.asAdmin("/bin/rm -f \(Self.rulePath)")
    }

    func setKeepRunning(_ on: Bool) -> Bool {
        let sudo = Process()
        sudo.executableURL = URL(fileURLWithPath: "/usr/bin/sudo")
        sudo.arguments = ["-n", Self.pmset, "-a", "disablesleep", on ? "1" : "0"]
        sudo.standardOutput = FileHandle.nullDevice
        sudo.standardError = FileHandle.nullDevice
        guard (try? sudo.run()) != nil else { return false }
        sudo.waitUntilExit()
        guard sudo.terminationStatus == 0 else { return false }
        if on {
            try? FileManager.default.createDirectory(at: Self.marker.deletingLastPathComponent(), withIntermediateDirectories: true)
            FileManager.default.createFile(atPath: Self.marker.path, contents: nil)
        } else {
            try? FileManager.default.removeItem(at: Self.marker)
        }
        return true
    }

    func battery() -> (onBattery: Bool, percent: Int)? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for source in list {
            guard let description = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  description[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  let current = description[kIOPSCurrentCapacityKey] as? Int,
                  let max = description[kIOPSMaxCapacityKey] as? Int, max > 0 else { continue }
            let onBattery = description[kIOPSPowerSourceStateKey] as? String == kIOPSBatteryPowerValue
            return (onBattery, current * 100 / max)
        }
        return nil
    }

    /// A shell line as root through the system's password dialog.
    private static func asAdmin(_ line: String) -> Bool {
        let escaped = line.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        var error: NSDictionary?
        NSAppleScript(source: "do shell script \"\(escaped)\" with administrator privileges")?.executeAndReturnError(&error)
        return error == nil
    }
}
