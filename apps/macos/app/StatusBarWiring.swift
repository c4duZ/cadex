import AppKit
import Menus
import Settings
import SourceControl
import StatusBar
import Strings
import Terminal
import UILooks

/// The status bar's catalog in this window (docs/spec/status-bar.md; docs/adr/0052-status-bar-answers.md):
/// each item answers a question and its card says the answer in the first line. One file for each
/// (StatusBar…Item.swift). An item reads only while it can be seen, its card while it is open; the
/// sides are statusBar.left and statusBar.right in settings.json.
extension WindowSession {
    func setUpStatusBar(_ bar: StatusBarView, git: SourceControlController) {
        // The panel reads the status anyway; the project only shows it.
        git.onBranch = { [weak self] info in
            self?.showPanelBranch(info)
            self?.showProject(branch: info)
        }
        bar.add([makeProjectItem(), makeAgentsItem(), makeBrowserItem(), makeUsageItem(), makeMacItem(), makeMachinesItem(), makePhoneItem(),
                 makeKeepAwakeItem(), makeUpdateItem()])
        bar.run = { [weak self] id in _ = self?.commands.run(id) }
        commands.register([stopPortCommand(), removeMergedCommand()])
        bar.onLayoutChange = { [weak self] left, right in
            self?.settings.store.update {
                $0.statusBar.left = left
                $0.statusBar.right = right
            }
        }
        applyStatusBar(settings.store.settings.statusBar)
    }

    /// statusBar.left and statusBar.right, in this window.
    func applyStatusBar(_ prefs: Settings.StatusBar) {
        guard let bar = workspace?.statusBar, prefs.left != bar.left || prefs.right != bar.right else { return }
        for problem in bar.setLayout(left: prefs.left, right: prefs.right) { NSLog("Cadex settings: %@", problem) }
        refreshCustomize()
    }

    /// The pointer over `label` opens `content`, a click pins it open; built each time it shows.
    /// `clicks` false: the item's click is its own (the coffee).
    @discardableResult
    func attachCard(to label: StatusLabel, clicks: Bool = true, _ content: @escaping (_ close: @escaping () -> Void) -> NSView) -> HoverCard {
        var card: HoverCard?
        card = HoverCard(over: label) { content { card?.close() } }
        statusCards.append(card!)
        if clicks { label.onClick = { card?.click() } }
        return card!
    }

    /// Runs a command by id from a card (ADR 0005).
    func act(_ id: String) -> () -> Void { { [weak self] in _ = self?.commands.run(id) } }

    /// A sheet of the app over this window (never the system's alert; the owner, 2026-12-25); `done`
    /// gets true for the main button. Without `cancel` it only says something.
    func showSheet(_ title: String, _ text: String, body: NSView = NSView(), primary: String, cancel: String? = nil, first: NSView? = nil,
                   done: @escaping @MainActor (Bool) -> Void = { _ in }) {
        let sheet = FrameSheet.show(in: window, title: title, text: text, body: body, primary: primary, cancel: cancel, first: first, done: done)
        if let sheet { perfAnswer(sheet, title: title, text: text, accept: cancel == nil) }
    }

    /// "4 min", "3 h", "2 dias" since `date`.
    static func ago(_ date: Date) -> String {
        let days = Int(Date().timeIntervalSince(date) / 86_400)
        if days >= 1 { return days == 1 ? T("1 day", "1 dia") : T("\(days) days", "\(days) dias") }
        return TerminalCommand.duration(since: date)
    }

    /// A program's output for a card, off the main thread; nil when it fails. Read before waiting: a
    /// pipe holds 64 KB, and a long output waited on first never ended.
    nonisolated static func output(_ executable: String, _ args: [String]) async -> String? {
        await Task.detached {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: executable)
            process.arguments = args
            let out = Pipe()
            process.standardOutput = out
            process.standardError = FileHandle.nullDevice
            guard (try? process.run()) != nil else { return nil }
            let data = out.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            return process.terminationStatus == 0 ? String(decoding: data, as: UTF8.self) : nil
        }.value
    }
}
