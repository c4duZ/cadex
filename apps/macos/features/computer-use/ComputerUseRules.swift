import Foundation

/// Which app the agent may act in (docs/adr/0026-computer-use.md): never the
/// blocked ones (System Settings, Keychain Access, Terminal, Cadex itself,
/// and the owner's own list); the ones the owner allowed; the rest ask at
/// the first action.
public struct ComputerUseRules: Equatable, Sendable {
    public static let alwaysBlocked: Set<String> = ["com.apple.systempreferences", "com.apple.Preferences", "com.apple.keychainaccess", "com.apple.Terminal"]

    public var allowed: Set<String> = []
    public var blocked: Set<String> = []
    /// Cadex's own bundle id: the agent has Cadex by its tools (ADR 0024).
    public var own: String = Bundle.main.bundleIdentifier ?? "io.github.c4duz.cadex"

    public enum Decision: Equatable, Sendable { case blocked, allowed, ask }

    public init(allowed: Set<String> = [], blocked: Set<String> = [], own: String = Bundle.main.bundleIdentifier ?? "io.github.c4duz.cadex") {
        self.allowed = allowed
        self.blocked = blocked
        self.own = own
    }

    /// What an app is known by here and in the settings: its bundle id, or its
    /// executable's path when it runs without a bundle. A program just compiled
    /// has none, and was refused without asking (Cadari's window, 2026-12-28).
    public static func identity(bundleID: String?, executable: URL?) -> String {
        if let bundleID, !bundleID.isEmpty { return bundleID }
        return executable?.resolvingSymlinksInPath().path ?? ""
    }

    public func decide(_ id: String) -> Decision {
        if Self.alwaysBlocked.contains(id) || blocked.contains(id) || isCadex(id) || id.isEmpty { return .blocked }
        return allowed.contains(id) ? .allowed : .ask
    }

    /// Why a blocked app is refused, for the agent to tell the owner.
    public func whyBlocked(_ id: String) -> String {
        if id.isEmpty { return "macOS gives it no bundle id and no path, so a permission could not be kept" }
        if isCadex(id) { return "Cadex itself, which agents use by its own tools" }
        return blocked.contains(id) ? "the owner's computerUse.blockedApps" : "always blocked in Cadex"
    }

    /// Cadex itself, also as a bare build (.build/debug/Cadex).
    private func isCadex(_ id: String) -> Bool {
        id == own || (id.hasPrefix("/") && (id as NSString).lastPathComponent.lowercased() == "cadex")
    }
}
