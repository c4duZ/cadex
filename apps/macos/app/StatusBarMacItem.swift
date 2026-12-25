import AppKit
import CommandPalette
import Icons
import Menus
import Settings
import StatusBar
import Strings
import Terminal
import UILooks
import Worktrees

/// The This Mac item's part of the app: its terminals by name, and the finished tasks that can go
/// (features/status-bar/MacCard.swift has the rest).
extension WindowSession {
    func makeMacItem() -> StatusItem {
        let card = MacCard()
        card.terminals = { [weak self] in self?.macTerminals() ?? [] }
        card.activityMonitor = act("statusBar.activity-monitor")
        card.freeable = { [weak self] in self?.mergedTasks.row() ?? [] }
        card.onOpen = { [weak self] in
            guard let self else { return }
            self.mergedTasks.read(self.treeTasks, busy: self.app.openTerminals().compactMap(\.view.currentDirectory))
        }
        mergedTasks.onChange = { [weak card] in card?.onChange() }
        mergedTasks.onRemoved = { [weak self] in self?.loadTreeTasks() }
        return MacItem.make(card)
    }

    /// worktrees.remove-merged: the card's ✕ on the tasks already in main, from ⌘K, asking first.
    func removeMergedCommand() -> Command {
        Command(id: "worktrees.remove-merged", title: T("Delete the Tasks Already in Main…", "Apagar as tarefas já na main…"),
                keywords: ["task", "worktree", "merged", "clean", "disk", "tarefa", "limpar", "disco", "espaço"], category: .terminal,
                action: .run { [weak self] in
                    guard let self else { return }
                    self.mergedTasks.read(self.treeTasks, busy: self.app.openTerminals().compactMap(\.view.currentDirectory), again: true) { [weak self] names in
                        guard let self else { return }
                        guard !names.isEmpty else {
                            return self.showSheet(T("Nothing to delete", "Nada para apagar"),
                                                  T("No task is all in main, closed and untouched for a day.", "Nenhuma tarefa está toda na main, fechada e sem mexida há um dia."), primary: "OK")
                        }
                        self.showSheet(T("Delete the tasks already in main?", "Apagar as tarefas já na main?"),
                                       names.joined(separator: ", ") + T(". Their folders and branches go; the work is in main.", ". As pastas e os branches saem; o trabalho está na main."),
                                       primary: T("Delete", "Apagar"), cancel: T("Cancel", "Cancelar")) { [weak self] ok in if ok { self?.mergedTasks.remove() } }
                    }
                })
    }

    private func macTerminals() -> [MacCard.Terminal] {
        app.openTerminals().map { open in
            let status = open.view.agentStatus
            let runs = status.map { $0.app.lowercased().hasPrefix("codex") ? "Codex" : "Claude" } ?? open.view.command.running.map(TerminalCommand.shortName)
            let key = AppDelegate.key(open.view)
            return .init(shell: open.view.shellPid, name: [open.place, runs].compactMap { $0 }.joined(separator: " · "), isAgent: status != nil) { [weak app] in
                app?.goToAgent(key: key, pid: 0)
            }
        }
    }
}

/// The tasks whose work is all in main and that nobody touched for a day: their folders are only
/// weight. Looked for when the card opens, off the main thread, at most every 5 minutes.
@MainActor
final class MergedTasks {
    private struct Found: Sendable {
        var tasks: [(task: TaskWorktree, repo: String)] = []
        var bytes: UInt64 = 0
    }

    var onChange: () -> Void = {}
    var onRemoved: () -> Void = {}
    private var found = Found()
    private var readAt = Date.distantPast
    private var removing = false
    private var problem: String?

    /// `again`: now, whatever the last reading's age; `then` gets the branches found.
    func read(_ tasks: [String: [TaskWorktree]], busy: [String], again: Bool = false, then: (([String]) -> Void)? = nil) {
        guard !removing, again || Date().timeIntervalSince(readAt) > 300 else { return }
        readAt = Date()
        problem = nil
        // A task with an environment is taken away by its own command, which asks about it.
        let store = WorktreesController.shared.store
        let candidates = tasks.flatMap { repo, tasks in tasks.map { (task: $0, repo: repo) } }.filter { each in
            store.environment(each.task.path) == nil && !busy.contains { $0 == each.task.path || $0.hasPrefix(each.task.path + "/") }
        }
        guard !candidates.isEmpty else {
            found = Found()
            return then?([]) ?? ()
        }
        Task {
            found = await Task.detached(priority: .utility) {
                var found = Found()
                for each in candidates where Self.isOld(each.task.path)
                    && WorktreesCore.whatWouldBeLost(path: each.task.path, branch: each.task.branch)?.isEmpty == true {
                    found.tasks.append(each)
                    found.bytes += Self.allocated(each.task.path)
                }
                return found
            }.value
            onChange()
            then?(found.tasks.map(\.task.branch))
        }
    }

    func row() -> [StatusCard.Row] {
        guard !found.tasks.isEmpty else { return [] }
        let count = found.tasks.count
        let title = count == 1 ? T("1 task already in main", "1 tarefa já na main") : T("\(count) tasks already in main", "\(count) tarefas já na main")
        let tip = T("Delete the folders; the work is in main", "Apagar as pastas; o trabalho está na main")
        return [.init(title, detail: problem ?? T("nothing pending", "nada pendente"), value: removing ? T("deleting…", "apagando…") : SystemStats.sizeText(found.bytes),
                      icon: .folder, warn: problem != nil, buttons: removing ? [] : [.init(.x, tip: tip) { [weak self] in self?.remove() }])]
    }

    func remove() {
        let tasks = found.tasks
        removing = true
        problem = nil
        onChange()
        Task {
            problem = await WorktreesController.shared.removeMerged(tasks).map { WindowSession.cut($0, 40) }
            removing = false
            found.tasks.removeAll { !FileManager.default.fileExists(atPath: $0.task.path) }
            onRemoved()
            onChange()
        }
    }

    /// Nothing moved there for a day: a task made a moment ago has nothing to lose either, and must stay.
    nonisolated static func isOld(_ path: String, now: Date = Date()) -> Bool {
        let link = (try? String(contentsOfFile: path + "/.git", encoding: .utf8)) ?? ""
        guard link.hasPrefix("gitdir: ") else { return false }
        let git = link.dropFirst(8).trimmingCharacters(in: .whitespacesAndNewlines)
        let dates = [path, git + "/HEAD", git + "/logs/HEAD"].compactMap { (try? FileManager.default.attributesOfItem(atPath: $0))?[.modificationDate] as? Date }
        guard let last = dates.max() else { return false }
        return now.timeIntervalSince(last) > 86_400
    }

    /// The room a folder takes on the disk.
    nonisolated static func allocated(_ path: String) -> UInt64 {
        var sum: UInt64 = 0
        let walk = FileManager.default.enumerator(at: URL(fileURLWithPath: path), includingPropertiesForKeys: [.totalFileAllocatedSizeKey], options: [],
                                                  errorHandler: { _, _ in true })
        while let item = walk?.nextObject() as? URL {
            sum += UInt64((try? item.resourceValues(forKeys: [.totalFileAllocatedSizeKey]).totalFileAllocatedSize) ?? 0)
        }
        return sum
    }
}
