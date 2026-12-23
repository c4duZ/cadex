import AppKit
import CommandPalette
import Menus
import Projects
import Sidebar
import Strings
import Themes

/// The place at the start of the top bar (ADR 0039, plan 38 phase E): "project › task ▾", from the
/// shown project and the group of its bar; the click opens the place's menu (the projects, this
/// project's terminals and tasks, its page and settings). Review shows inside a task.
extension WindowSession {
    func showPlace() {
        guard let workspace else { return }
        let bar = workspace.titleBar
        guard let folder = projects?.activeFolder, !Self.isLoose(folder),
              let project = sidebarModel().first(where: { $0.id == folder }) else {
            // The home folder's terminals are no project (ADR 0038): the place says so and its menu
            // still leads to the projects. Hidden, it left a hole in the bar and no way to know where
            // you were (the owner, 2026-11-20).
            bar.place.isHidden = false
            bar.place.show(project: T("No project", "Sem projeto"), task: nil, mark: "~", image: nil, tint: nil)
            bar.setReviewShown(false)
            return
        }
        bar.place.isHidden = false
        // Among the worktrees, not the sidebar's places: those became terminals (2026-11-20), and since
        // then neither the task's name nor Review ever showed (2026-12-23).
        let task = PlaceMenu.task(at: tabs?.currentGroup, among: placeTasks(folder))
        let tint = project.tint.map { NSColor(srgbRed: $0[0], green: $0[1], blue: $0[2], alpha: 1) } // token-exempt: the project's own color, from the app
        bar.place.show(project: project.name, task: task?.name, mark: project.emoji.flatMap { $0.isEmpty ? nil : $0 } ?? project.initials,
                       image: project.image, tint: tint)
        bar.setReviewShown(task != nil)
    }

    /// The project's tasks as places: its worktrees (the sidebar model's places are its terminals).
    private func placeTasks(_ folder: String) -> [WorkPlace] {
        (treeTasks[folder] ?? []).map { WorkPlace(id: $0.path, name: ($0.path as NSString).lastPathComponent) }
    }

    /// The place's menu (Sidebar's PlaceMenu), from what is open now.
    func placeMenu() -> [MenuEntry] {
        let current = projects?.activeFolder
        return PlaceMenu.entries(projects: sidebarModel().filter { !Self.isLoose($0.id) }, current: current,
                                 tasks: current.map(placeTasks) ?? [],
                                 place: tabs?.currentGroup) { [weak self] id, folder in self?.go(id, folder) }
    }

    /// Every row runs a command by its id (ADR 0005), with the row's folder when it has one.
    private func go(_ id: String, _ folder: String?) {
        guard let folder else { _ = commands.run(id); return }
        _ = commands.run(id, request: CommandRequest(arguments: ["folder": folder], folder: folder))
    }
}
