import AppKit
import CommandPalette
import Shortcuts
import Strings
import UILooks

/// The "Atalhos" page: every command with its shortcut. Clicking a shortcut
/// records the next key combination; Delete clears it, Esc cancels. A
/// combination another command had moves here, and the message says so
/// (docs/spec/shortcuts.md, conflito).
///
/// The buttons are the frame's own (DesignButton), and "Default" exists only where there is one to
/// go back to: on macOS 27 AppKit draws each bordered NSButton with SwiftUI, and two for each of the
/// 377 commands took the owner's Cadex from 442 to 712 MB (2026-12-25).
@MainActor
final class ShortcutsPage {
    private let store: SettingsStore
    private let registry: CommandRegistry
    private let keymap: () -> Keymap
    /// Stops the app's shortcuts while recording, or ⌘T would open a tab.
    private let suspendShortcuts: (Bool) -> Void
    private var buttons: [String: NSButton] = [:]
    private var resets: [String: NSButton] = [:]
    private var controls: [String: NSStackView] = [:]
    private let message = NSTextField(labelWithString: "")
    private static var pressKeys: String { T("Press the keys…", "Aperte as teclas…") }
    private var recording: (id: String, monitor: Any)?

    init(store: SettingsStore, registry: CommandRegistry, keymap: @escaping () -> Keymap,
         suspendShortcuts: @escaping (Bool) -> Void) {
        self.store = store
        self.registry = registry
        self.keymap = keymap
        self.suspendShortcuts = suspendShortcuts
    }

    /// The page left the window: its rows go, and a recording left open gives the shortcuts back.
    func letGo() {
        stopRecording()
        buttons = [:]
        resets = [:]
        controls = [:]
        message.removeFromSuperview()
    }

    /// The commands shown first; whatever the owner changed joins them.
    private static let usual = ["palette.open", "tab.new", "pane.split-auto", "pane.split-down", "pane.zoom", "settings.open"]

    /// The Shortcuts page: the usual ones, and the way to all; or every command, by category.
    func groups(all: Bool, open: @escaping @MainActor () -> Void) -> [SettingsGroup] {
        letGo()
        message.stringValue = T("Click a shortcut and press the new keys. Delete removes it, Esc cancels.",
                                "Clique num atalho e aperte as teclas novas. Delete tira, Esc cancela.")
        message.textColor = SettingsColors.secondaryText
        let note = SettingsGroup(view: { [message] in message })
        if all { return [note, SettingsGroup(view: { [self] in everyCommand() })] }
        let custom = Set(store.settings.shortcuts.values.compactMap { $0 })
        let shown = Self.usual + registry.commands.map(\.id).filter { custom.contains($0) && !Self.usual.contains($0) }
        return [note, SettingsGroup(nil, shown.compactMap(registry.command).map(item)), SettingsGroup(nil, [
            .link(T("Every command", "Todos os comandos"), "\(registry.commands.count)", open),
        ])]
    }

    /// Every command under its category's name, only the rows in reach made.
    private func everyCommand() -> NSView {
        typealias W = DesignTokens.SettingsWindow
        let heading = SettingsPage.label("A").fittingSize.height
        var rows: [LazyRows.Row] = []
        for category in Command.Category.allCases {
            let commands = registry.commands.filter { $0.category == category }
            guard !commands.isEmpty else { continue }
            rows.append(.init(height: heading, above: UILooks.pt(W.Page.groupGap), make: { SettingsPage.label(category.title) }))
            for (i, command) in commands.enumerated() {
                rows.append(.init(height: SettingsRowView.height(item(command)), above: i == 0 ? UILooks.pt(W.Group.Label.gap) : 0,
                                  make: { [weak self] in self.map { SettingsRowView($0.item(command), first: i == 0, last: i == commands.count - 1) } ?? NSView() },
                                  gone: { [weak self] in self?.forget(command.id) }))
            }
        }
        return LazyRows(rows)
    }

    private func forget(_ id: String) {
        buttons[id] = nil
        resets[id] = nil
        controls[id] = nil
    }

    private func item(_ command: Command) -> SettingsItem {
        SettingsItem(title: command.title, control: { [weak self] in self?.keys(command) })
    }

    private func keys(_ command: Command) -> NSView {
        let button = DesignButton.make("", .secondary, fill: true, compact: true) { [weak self] in self?.record(command.id) }
        button.widthAnchor.constraint(greaterThanOrEqualToConstant: UILooks.pt(110)).isActive = true
        buttons[command.id] = button
        let controls = NSStackView(views: [button])
        controls.spacing = UILooks.pt(DesignTokens.NewTask.Option.gap)
        self.controls[command.id] = controls
        refreshLabels(only: command.id)
        if recording?.id == command.id { name(button, Self.pressKeys) }
        return controls
    }

    /// The rows made now, or only one.
    private func refreshLabels(only: String? = nil) {
        let map = keymap()
        for (id, button) in buttons where recording?.id != id && (only ?? id) == id {
            name(button, map.combo(for: id)?.label ?? "—")
        }
        // "Padrão" only where the user changed something for this command.
        let custom = store.settings.shortcuts
        for (id, row) in controls where (only ?? id) == id {
            guard let command = registry.command(id) else { continue }
            let defaultText = command.defaultShortcut.flatMap(KeyCombo.init)?.description
            let changed = custom.contains { combo, target in target == id || (target == nil && combo == defaultText) }
            if changed, resets[id] == nil {
                let reset = DesignButton.make(T("Default", "Padrão"), .secondary, compact: true) { [weak self] in self?.restoreDefault(command) }
                reset.toolTip = T("Back to the default shortcut", "Voltar ao atalho padrão")
                resets[id] = reset
                row.insertArrangedSubview(reset, at: 0)
            } else if !changed, let reset = resets.removeValue(forKey: id) {
                reset.removeFromSuperview()
            }
        }
    }

    /// The title in the button's own look (its font and color are in the title it was made with).
    private func name(_ button: NSButton, _ title: String) {
        guard button.title != title else { return }
        button.attributedTitle = NSAttributedString(string: title, attributes: [
            .font: UILooks.font(DesignTokens.Button.Compact.fontSize, weight: DesignTokens.Button.Secondary.weight),
            .foregroundColor: DesignTokens.Button.Secondary.color,
        ])
    }

    private func record(_ id: String) {
        stopRecording()
        if let button = buttons[id] { name(button, Self.pressKeys) }
        suspendShortcuts(true)
        let monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            nonisolated(unsafe) let pressed = event
            MainActor.assumeIsolated { self?.capture(pressed, for: id) }
            return nil
        }
        recording = (id, monitor as Any)
    }

    private func capture(_ event: NSEvent, for id: String) {
        defer { stopRecording(); refreshLabels() }
        if event.keyCode == 53 { return }  // Esc: cancel.
        if event.keyCode == 51 {           // Delete: no shortcut.
            store.update { settings in
                for (combo, target) in keymap().bindings where target == id { settings.shortcuts[combo.description] = .some(nil) }
            }
            message.stringValue = T("Shortcut removed.", "Atalho removido.")
            return
        }
        guard let combo = KeyCombo(event: event) else { return }
        guard !combo.isTerminalControlKey else {
            message.stringValue = T("\(combo.label) belongs to the programs in the terminal; pick another combination.",
                                    "\(combo.label) é dos programas no terminal; escolha outra combinação.")
            return
        }
        let previous = keymap().command(for: combo)
        store.update { settings in
            for (old, target) in keymap().bindings where target == id && old != combo {
                settings.shortcuts[old.description] = .some(nil)
            }
            settings.shortcuts[combo.description] = .some(id)
        }
        if let previous, previous != id {
            let other = registry.command(previous)?.title ?? previous
            message.stringValue = T("\(combo.label) was “\(other)”'s and is now this command's.",
                                    "\(combo.label) era de “\(other)” e agora é deste comando.")
        } else {
            message.stringValue = ""
        }
    }

    private func restoreDefault(_ command: Command) {
        store.update { settings in
            settings.shortcuts = settings.shortcuts.filter { _, target in target != command.id }
            if let text = command.defaultShortcut, let combo = KeyCombo(text) {
                settings.shortcuts[combo.description] = nil
            }
        }
        message.stringValue = ""
        refreshLabels()
    }

    private func stopRecording() {
        if let monitor = recording?.monitor { NSEvent.removeMonitor(monitor) }
        if recording != nil { suspendShortcuts(false) }
        recording = nil
    }
}
