import AppKit
import Icons
import Menus
import StatusBar
import Strings
import UILooks

/// The coffee (docs/spec/power.md), out of the bar by factory: will the Mac sleep in the middle of
/// the work? The click turns it on and off (power.toggle); its card says why it is awake and until
/// when, with the ways as a list, chosen in place.
extension WindowSession {
    func makeKeepAwakeItem() -> StatusItem {
        let label = StatusLabel(icon: .coffee, tip: T("Keep awake", "Manter acordado"))
        label.onClick = act("power.toggle")
        label.rightMenu = { [weak self] in self?.keepAwakeMenu() ?? [] }
        keepAwakeCard = attachCard(to: label, clicks: false) { [weak self] close in self?.keepAwakeCard(close: close) ?? NSView() }
        keepAwakeLabel = label
        return StatusItem(id: "keepAwake", title: T("Keep awake", "Manter acordado"),
                          subtitle: T("The coffee: keeps the computer awake", "O café: mantém o computador acordado"),
                          icon: .coffee, side: .right, view: label)
    }

    /// Keep-awake's state: the coffee filled while on.
    func showPower() {
        keepAwakeLabel?.setIcon(.coffee, filled: app.power.mode != .off)
        keepAwakeLabel?.setTip(app.powerTip)
        keepAwakeCard?.refresh()
    }

    private func awakeSentence() -> String {
        let power = app.power
        if let until = power.until {
            let time = DateFormatter.localizedString(from: until, dateStyle: .none, timeStyle: .short)
            return T("Awake until \(time).", "Acordado até as \(time).")
        }
        switch power.mode {
        case .always: return T("The Mac does not sleep until you turn this off.", "O Mac não dorme até você desligar.")
        case .running:
            return power.isHolding ? T("Awake because a program is running. It sleeps when that ends.", "Acordado porque há um programa rodando. Dorme quando ele acabar.")
                : T("No program is running: the Mac may sleep.", "Nenhum programa rodando: o Mac pode dormir.")
        case .off:
            let working = app.workingAgents().count
            guard working > 0 else { return T("The Mac sleeps as usual.", "O Mac dorme como de costume.") }
            return working == 1 ? T("The Mac sleeps as usual, even with an agent working.", "O Mac dorme como de costume, mesmo com um agente trabalhando.")
                : T("The Mac sleeps as usual, even with \(working) agents working.", "O Mac dorme como de costume, mesmo com \(working) agentes trabalhando.")
        }
    }

    private func keepAwakeCard(close: @escaping () -> Void) -> NSView {
        let power = app.power, timed = power.until != nil
        func way(_ title: String, _ on: Bool, _ id: String) -> StatusCard.Row { .init(title, checked: on, stays: true) { [weak self] in _ = self?.commands.run(id) } }
        return StatusCard.build([
            .header(T("Keep awake", "Manter acordado")), .say(awakeSentence()),
            .rows([way(T("Off", "Desligado"), power.mode == .off, "power.allow-sleep"),
                   way(T("Always", "Sempre"), power.mode == .always && !timed, "power.keep-awake"),
                   way(T("While a program runs", "Com programa rodando"), power.mode == .running, "power.keep-awake-while-running"),
                   way(T("For 1 hour", "Por 1 hora"), timed, "power.keep-awake-hour")]),
            .actions([.init(T("Settings", "Configurar"), run: act("settings.open-power"))]),
        ], close: close)
    }

    /// The coffee's right click (the owner, 2026-12-14): the card's ways, and the screen and the lid
    /// on battery, which stay as chosen. ✓ what holds.
    func keepAwakeMenu() -> [MenuEntry] {
        let power = app.power, prefs = app.settings.store.settings.power
        func entry(_ title: String, _ on: Bool, _ id: String) -> MenuEntry {
            MenuEntry(title, icon: on ? .check : nil) { [weak self] in _ = self?.commands.run(id) }
        }
        var entries = [
            entry(T("Keep Awake Always", "Manter acordado sempre"), power.mode == .always && power.until == nil, "power.keep-awake"),
            entry(T("Keep Awake While a Program Runs", "Manter acordado com programa rodando"), power.mode == .running, "power.keep-awake-while-running"),
            entry(T("Keep Awake for 1 Hour", "Manter acordado por 1 hora"), power.until != nil, "power.keep-awake-hour"),
        ]
        if power.mode != .off { entries.append(entry(T("Turn Off", "Desligar"), false, "power.allow-sleep")) }
        entries += [.separator,
                    entry(T("Screen On", "Tela acesa"), prefs.keepDisplayOn, "power.toggle-display"),
                    entry(T("Keep Running with the Lid Closed on Battery", "Continuar rodando com a tampa fechada na bateria"), prefs.lidOnBattery, "power.toggle-lid-on-battery"),
                    .separator,
                    entry(T("Keep Awake Settings…", "Configurações do manter acordado…"), false, "settings.open-power")]
        return entries
    }
}
