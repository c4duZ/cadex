import AppKit
import Checks
// Declared, not just reached through Power: it copies Command values, and
// without the import a change to Command's layout did not recompile this
// file, which then crashed copying one (2026-11-15).
import CommandPalette
@testable import Power

// Tests of the power feature. Run with `make macos-test` (see
// shared/checks/Checks.swift for why this is an executable).

@MainActor
final class FakeHold: PowerHold {
    var held = false
    var display = false
    var refuse = false
    func hold(display: Bool) -> Bool {
        held = !refuse
        self.display = display
        return held
    }
    func release() { held = false }
}

@MainActor
final class FakeLid: LidSwitch {
    var isAllowed = true
    var keepsRunning = false
    var charge: (onBattery: Bool, percent: Int)? = (true, 80)
    func setKeepRunning(_ on: Bool) -> Bool {
        keepsRunning = on
        return true
    }
    func battery() -> (onBattery: Bool, percent: Int)? { charge }
}

let exitCode = await Checks.run([
    ("the lid on battery keeps running only while held, with the setting, the rule and enough charge (ADR 0048)", {
        let lid = FakeLid()
        let power = PowerController(anyRunning: { false }, holder: FakeHold(), lid: lid)
        power.lidOnBattery = true
        expect(!lid.keepsRunning, "not held: sleeps")
        power.set(.always)
        expect(lid.keepsRunning && power.lidKeepsRunning, "held with the setting: keeps running")
        lid.charge = (true, 9)
        power.checkLid()
        expect(!lid.keepsRunning, "under 10% on battery: sleeps again")
        lid.charge = (false, 5)
        power.checkLid()
        expect(lid.keepsRunning, "plugged in, any charge")
        power.lidOnBattery = false
        expect(!lid.keepsRunning, "the setting off")
        power.lidOnBattery = true
        power.set(.off)
        expect(!lid.keepsRunning, "keep awake off: sleeps")
        power.set(.always)
        power.quit()
        expect(!lid.keepsRunning, "Cadex quits: sleeps again")
        lid.isAllowed = false
        power.checkLid()
        expect(!lid.keepsRunning, "without the rule nothing runs")
        expect(SystemLid.rule(user: "cadu") == "cadu ALL=(root) NOPASSWD: /usr/bin/pmset -a disablesleep 0, /usr/bin/pmset -a disablesleep 1\n",
               "the rule lets only these two commands")
    }),
    ("Always from For 1 hour stays on without the timer", {
        let power = PowerController(anyRunning: { false }, holder: FakeHold())
        power.keepAwake(for: 3600)
        expect(power.until != nil)
        power.set(.always)
        expect(power.mode == .always && power.until == nil)
    }),
    ("always holds until allowed to sleep, the display only when asked", {
        let hold = FakeHold()
        let power = PowerController(anyRunning: { false }, holder: hold)
        power.set(.always)
        expect(hold.held && !hold.display && power.isHolding)
        power.keepDisplayOn = true
        expect(hold.held && hold.display)
        power.set(.off)
        expect(!hold.held && !power.isHolding && power.mode == .off)
    }),
    ("running holds only while a program runs", {
        let hold = FakeHold()
        var running = false
        let power = PowerController(anyRunning: { running }, holder: hold)
        power.set(.running)
        expect(!hold.held && !power.isHolding && power.mode == .running)
        running = true
        power.check()
        expect(hold.held && power.isHolding)
        running = false
        power.check()
        expect(!hold.held && !power.isHolding && power.mode == .running)
        power.set(.off)
    }),
    ("toggle turns on the default mode and then off", {
        let hold = FakeHold()
        let power = PowerController(anyRunning: { false }, holder: hold)
        power.defaultMode = .running
        power.toggle()
        expect(power.mode == .running)
        power.toggle()
        expect(power.mode == .off && !hold.held)
    }),
    ("a request the system refuses goes back to off", {
        let hold = FakeHold()
        hold.refuse = true
        let power = PowerController(anyRunning: { false }, holder: hold)
        var changes = 0
        power.onChange = { changes += 1 }
        power.set(.always)
        expect(power.mode == .off && !power.isHolding && changes == 1)
    }),
    ("another feature's job holds apart from the mode: the last one to end lets go, the coffee stays off", {
        let job = FakeHold()
        let power = PowerController(anyRunning: { false }, holder: FakeHold())
        power.makeJobHolder = { job }
        expect(power.hold(job: "a") && job.held && power.mode == .off && !power.isHolding)
        power.hold(job: "b")
        power.release(job: "a")
        expect(job.held, "b still runs")
        power.release(job: "b")
        expect(!job.held && power.jobs.isEmpty)
        power.release(job: "b")
    }),
    ("each command shows only when it changes something", {
        let power = PowerController(anyRunning: { false }, holder: FakeHold())
        let commands = Dictionary(uniqueKeysWithValues: PowerCommands.all(power).map { ($0.id, $0) })
        expect(commands["power.allow-sleep"]?.unavailableReason() != nil && commands["power.keep-awake"]?.unavailableReason() == nil)
        power.set(.always)
        expect(commands["power.keep-awake"]?.unavailableReason() != nil && commands["power.allow-sleep"]?.unavailableReason() == nil)
        expect(commands["power.keep-awake-while-running"]?.unavailableReason() == nil)
        power.set(.off)
    }),
])
exit(exitCode)
