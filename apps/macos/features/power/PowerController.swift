import Foundation

/// Entry point of the power feature (docs/spec/power.md): keeps the
/// computer awake always, or only while a terminal runs a program, until
/// turned off or Cadex closes. One for the app, shared by every window.
@MainActor
public final class PowerController {
    public enum Mode: String, CaseIterable, Sendable {
        case off, always, running
    }

    public private(set) var mode: Mode = .off
    /// Whether the computer is held now: always, or running with a program
    /// running. False while running mode waits.
    public private(set) var isHolding = false
    /// power.keepDisplayOn: the screen stays on too. Counts at once.
    public var keepDisplayOn = false {
        didSet { if keepDisplayOn != oldValue, isHolding { holdNow() } }
    }
    /// What toggle() turns on: power.mode in settings.json.
    public var defaultMode: Mode = .always
    /// The mode or the hold changed (the title bar's icon).
    public var onChange: (() -> Void)?

    /// power.lidOnBattery: with the computer held, it keeps running with the lid closed on battery
    /// too (`pmset disablesleep`, PowerLid.swift; docs/adr/0048-lid-closed-on-battery.md).
    public var lidOnBattery = false {
        didSet { if lidOnBattery != oldValue { checkLid() } }
    }
    /// power.minBattery: under this charge on battery, the lid sleeps again (a Mac left in a bag).
    public var minBattery = 10

    private let anyRunning: () -> Bool
    private let holder: PowerHold
    private let lid: LidSwitch?
    /// Whether Cadex turned disablesleep on (and must turn it off).
    public private(set) var lidKeepsRunning = false
    private var lidTimer: Timer?
    /// How often the battery is looked at while the lid keeps running.
    static let batteryInterval: TimeInterval = 30
    private var timer: Timer?
    /// How often running mode looks at the terminals: a program that ends
    /// lets the computer sleep within this.
    static let checkInterval: TimeInterval = 5

    /// anyRunning: whether a terminal in any window runs a program.
    public convenience init(anyRunning: @escaping () -> Bool) {
        self.init(anyRunning: anyRunning, holder: SystemPowerHold(), lid: SystemLid())
    }

    init(anyRunning: @escaping () -> Bool, holder: PowerHold, lid: LidSwitch? = nil) {
        self.anyRunning = anyRunning
        self.holder = holder
        self.lid = lid
        // A crash left disablesleep on: undone now (the marker says Cadex turned it on).
        if lid != nil, FileManager.default.fileExists(atPath: SystemLid.marker.path) { _ = lid?.setKeepRunning(false) }
    }

    /// Whether the sudoers rule for the lid is in.
    public var lidAllowed: Bool { lid?.isAllowed ?? false }

    /// Puts the rule in, with the owner's password; false when refused.
    public func allowLid() -> Bool {
        guard let system = lid as? SystemLid else { return false }
        let done = system.allow()
        checkLid()
        return done
    }

    /// Takes the rule out (power.remove-lid-permission); the lid sleeps again first.
    public func removeLidPermission() {
        guard let system = lid as? SystemLid else { return }
        lidKeepsRunning = false
        _ = system.remove()
        checkLid()
    }

    /// Cadex quits: the lid sleeps again.
    public func quit() {
        guard lidKeepsRunning else { return }
        _ = lid?.setKeepRunning(false)
        lidKeepsRunning = false
    }

    /// Whether the lid should keep running now: held, the setting on, the rule in, and on power or
    /// above the minimum charge.
    static func lidShouldRun(holding: Bool, setting: Bool, allowed: Bool, battery: (onBattery: Bool, percent: Int)?, minimum: Int) -> Bool {
        guard holding, setting, allowed else { return false }
        guard let battery, battery.onBattery else { return true }
        return battery.percent >= minimum
    }

    /// disablesleep on or off as lidShouldRun says; the battery looked at every 30 s while on.
    func checkLid() {
        guard let lid else { return }
        let should = Self.lidShouldRun(holding: isHolding, setting: lidOnBattery, allowed: lid.isAllowed,
                                       battery: lid.battery(), minimum: minBattery)
        if should != lidKeepsRunning, lid.setKeepRunning(should) {
            lidKeepsRunning = should
            onChange?()
        }
        if lidKeepsRunning, lidTimer == nil {
            lidTimer = Timer.scheduledTimer(withTimeInterval: Self.batteryInterval, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.checkLid() }
            }
        } else if !lidKeepsRunning {
            lidTimer?.invalidate()
            lidTimer = nil
        }
    }

    /// Since when the mode is on (the coffee's card); nil while off.
    public private(set) var since: Date?
    /// When a timed keep-awake (`keepAwake(for:)`) lets the computer sleep again; nil without one.
    public private(set) var until: Date?
    private var untilTimer: Timer?

    /// Awake for a while, then off by itself (power.keep-awake-hour; the card's "For 1 hour").
    public func keepAwake(for seconds: TimeInterval) {
        set(.always)
        until = Date().addingTimeInterval(seconds)
        untilTimer?.invalidate()
        untilTimer = Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.set(.off) }
        }
        onChange?()
    }

    public func set(_ mode: Mode) {
        // The same mode still ends a timed one: "Always" from "For 1 hour" stays on (the coffee's menu).
        guard mode != self.mode || until != nil else { return }
        if mode == .off || self.mode == .off { since = mode == .off ? nil : Date() }
        // Any other choice ends a timed one.
        untilTimer?.invalidate()
        untilTimer = nil
        until = nil
        self.mode = mode
        timer?.invalidate()
        timer = nil
        if mode == .running {
            timer = Timer.scheduledTimer(withTimeInterval: Self.checkInterval, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.check() }
            }
        }
        check(force: true)
    }

    /// ⇧⌘A, the coffee and the menu bar symbol: off turns on the default
    /// mode, on turns off (owner, 2026-10-20).
    public func toggle() {
        set(mode == .off ? defaultMode : .off)
    }

    /// The jobs of other features holding the computer awake now (an
    /// automation running, docs/spec/power.md): their own power request,
    /// apart from the mode, so the coffee does not change.
    public private(set) var jobs: Set<String> = []
    private lazy var jobHolder: PowerHold = makeJobHolder()
    var makeJobHolder: () -> PowerHold = { SystemPowerHold() }

    /// Keeps the computer awake while the job runs; false when the system refused.
    @discardableResult
    public func hold(job: String) -> Bool {
        let first = jobs.isEmpty
        jobs.insert(job)
        return first ? jobHolder.hold(display: false) : true
    }

    /// The job ended: the request goes with the last one.
    public func release(job: String) {
        guard jobs.remove(job) != nil, jobs.isEmpty else { return }
        jobHolder.release()
    }

    /// Holds or releases as the mode and the terminals say now.
    func check(force: Bool = false) {
        let should = mode == .always || (mode == .running && anyRunning())
        guard force || should != isHolding else { return }
        if should {
            holdNow()
        } else {
            holder.release()
            isHolding = false
        }
        checkLid()
        onChange?()
    }

    private func holdNow() {
        isHolding = holder.hold(display: keepDisplayOn)
        // Refused by the system: back to off, without the icon (spec).
        if !isHolding, mode == .always { mode = .off }
    }
}
