import AppKit
import Icons
import Menus
import Strings
import UILooks

/// The menu of the place at the start of the top bar (docs/spec/tabs.md): where you are and where
/// you can go. The app gives what is open and runs the command each row names (ADR 0005).
@MainActor
public enum PlaceMenu {
    /// Past these the menu would be a list to read: the rest are in Find Project…, the search in ⌘K.
    static let most = 8

    /// `projects` in the sidebar's order; `current`, the one shown (nil: the home folder's terminals,
    /// no project); `tasks`, the current one's; `place`, the task you are in (none of them: the
    /// project's own terminals). `run` gets the command's id and the row's folder.
    public static func entries(projects: [WorkProject], current: String?, tasks: [WorkPlace], place: String?,
                               run: @escaping @MainActor (_ command: String, _ folder: String?) -> Void) -> [MenuEntry] {
        var entries = projectRows(projects, current: current, run: run)
        guard let project = projects.first(where: { $0.id == current }) else { return entries }
        if !tasks.isEmpty { entries += [.separator] + placeRows(of: project, tasks: tasks, place: place, run: run) }
        return entries + [
            .separator,
            MenuEntry(T("Project Page", "Página do projeto"), icon: .squaresFour) { run("project.show-overview", nil) },
            // They were in the sidebar's foot until 2026-12-23 (ADR 0039).
            MenuEntry(T("Memory", "Memória"), icon: .brain) { run("memory.show-panel", nil) },
            MenuEntry(T("Automations", "Automações"), icon: .clock) { run("orchestration.show-automations", nil) },
            MenuEntry(T("Project Settings…", "Configurações do projeto…"), icon: .gearSix) { run("project.show-settings", nil) },
        ]
    }

    /// The task whose tabs the bar shows, by its worktree; nil in the project's own terminals.
    public static func task(at place: String?, among tasks: [WorkPlace]) -> WorkPlace? { tasks.first { $0.id == place } }

    private static func projectRows(_ projects: [WorkProject], current: String?,
                                    run: @escaping @MainActor (String, String?) -> Void) -> [MenuEntry] {
        var rows = [MenuEntry.caption(T("Projects", "Projetos"))]
        rows += listed(projects, current: current).map { project in
            var row = MenuEntry(project.name) { run("project.go", project.id) }
            row.image = WorkAvatar.image(of: project)
            row.imageSide = UILooks.pt(WorkAvatar.A.size)
            row.isChosen = project.id == current
            return row
        }
        if projects.count > most {
            rows.append(MenuEntry(T("Find Project…", "Achar projeto…"), icon: .magnifyingGlass) { run("project.switch", nil) })
        }
        return rows + [MenuEntry(T("New Project…", "Novo projeto…"), icon: .plus) { run("project.create", nil) }]
    }

    /// The first ones, never reordered; a current one further down takes the last line.
    private static func listed(_ projects: [WorkProject], current: String?) -> [WorkProject] {
        let first = projects.prefix(most)
        guard let here = projects.dropFirst(most).first(where: { $0.id == current }) else { return Array(first) }
        return first.dropLast() + [here]
    }

    private static func placeRows(of project: WorkProject, tasks: [WorkPlace], place: String?,
                                  run: @escaping @MainActor (String, String?) -> Void) -> [MenuEntry] {
        let here = task(at: place, among: tasks)?.id ?? project.id
        func row(_ title: String, _ icon: Icon, _ folder: String) -> MenuEntry {
            var row = MenuEntry(title, icon: icon) { run("place.go", folder) }
            row.isChosen = folder == here
            return row
        }
        return [.caption(project.name), row(T("Terminals", "Terminais"), .terminalWindow, project.id)]
            + tasks.map { row($0.name, .gitBranch, $0.id) }
    }
}

extension WorkAvatar {
    /// The avatar for a list that draws images (a menu), as the sidebar's to the point. Its picture is
    /// drawn from tiles made at this size, so it stays sharp on 1x and 2x; a file gone shows the letters.
    static func image(of project: WorkProject) -> NSImage {
        let side = UILooks.pt(A.size), radius = UILooks.pt(A.radius)
        let picture = project.image.flatMap { SharpPicture.image(path: $0, side: side) }
        let tint = project.tint.map { NSColor(srgbRed: $0[0], green: $0[1], blue: $0[2], alpha: 1) } // token-exempt: the project's own color, from the app
        let (fill, ink) = DesignTokens.avatar(tint)
        let mark = NSAttributedString(string: project.emoji.flatMap { $0.isEmpty ? nil : $0 } ?? project.initials, attributes: [
            .font: UILooks.font(A.fontSize, weight: A.weight), .foregroundColor: ink])
        return NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).addClip()
            fill.setFill()
            rect.fill()
            if let picture {
                picture.draw(in: rect)
            } else {
                let size = mark.size()
                mark.draw(at: NSPoint(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2))
            }
            return true
        }
    }
}
