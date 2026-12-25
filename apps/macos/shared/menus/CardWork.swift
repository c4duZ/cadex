import Foundation

/// What a card does in place: the button that says "Sending…" and then "Sent", or the line with
/// what went wrong and "Try again" (the owner, 2026-12-25). One for each card, kept while the
/// window is, so a card closed and opened meanwhile finds the work where it is.
@MainActor
public final class CardWork {
    public enum Phase: Equatable, Sendable { case running(String), done(String) }

    public private(set) var phases: [String: Phase] = [:]
    public private(set) var problem: (key: String, text: String)?
    /// Something moved: the card draws again (HoverCard.refresh).
    public var onChange: () -> Void = {}
    /// How long "Sent" stays before the card says the new state.
    var doneFor: Duration = .seconds(1.8)

    public init() {}

    public func isRunning(_ key: String) -> Bool { if case .running = phases[key] { true } else { false } }

    /// Runs `work` once at a time by key; it returns what went wrong, or nil.
    public func run(_ key: String, _ running: String, done: String, _ work: @escaping @MainActor () async -> String?) {
        guard !isRunning(key) else { return }
        phases[key] = .running(running)
        problem = nil
        onChange()
        Task {
            let wrong = await work()
            guard wrong == nil else {
                phases[key] = nil
                problem = (key, wrong ?? "")
                return onChange()
            }
            phases[key] = .done(done)
            onChange()
            try? await Task.sleep(for: doneFor)
            if phases[key] == .done(done) { phases[key] = nil }
            onChange()
        }
    }

    /// The card closed: an old problem is not said again when it opens.
    public func forgetProblem() { problem = nil }

    /// A card's button for `run`: its words while it works, and "try again" after a problem.
    public func action(_ title: String, key: String, primary: Bool = false, running: String, done: String, again: String,
                       _ work: @escaping @MainActor () async -> String?) -> StatusCard.Action {
        let failed = problem?.key == key
        var action = StatusCard.Action(failed ? again : title, primary: primary, stays: true) { [weak self] in
            self?.run(key, running, done: done, work)
        }
        action.phase = phases[key]
        action.problem = failed ? problem?.text : nil
        return action
    }
}
