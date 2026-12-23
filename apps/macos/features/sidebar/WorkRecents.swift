import AppKit
import Strings
import UILooks

/// A recent project while nothing is open (plan 38 G; ADR 0039, Nada aberto): its face as an open
/// project's, and when it was used ("yesterday", "2 days").
public struct WorkRecent: Equatable, Sendable {
    public var project: WorkProject
    public var when: String

    public init(project: WorkProject, when: String) {
        self.project = project
        self.when = when
    }
}

/// Nothing open: the sidebar lists the recents, then New Project… and Open Folder…, without the
/// Work | Files switch (there is no place to look at); the Board stays beside the title. A recent
/// clicked comes back by `onPickRecent`; the two rows run their commands.
extension WorkSidebarView {
    public func showRecents(_ recents: [WorkRecent], openShortcut: String) {
        guard recents != recentsShown else { return }
        recentsShown = recents
        shown = nil
        stale = false
        lines = [:]
        head.say(T("Recent", "Recentes"))
        list.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for recent in recents {
            let row = WorkRow(WorkRow.Face(title: recent.project.name, project: recent.project, note: recent.when))
            row.onRecents = true
            row.onPress = { [weak self] in self?.onPickRecent?(recent.project.id) }
            row.rightMenu = { [weak self] in self?.menuFor?(recent.project.id) ?? [] }
            addRecent(row)
        }
        addRecent(commandRow(T("New Project…", "Novo projeto…"), .plus, note: "", "project.create"))
        addRecent(commandRow(T("Open Folder…", "Abrir pasta…"), .folder, note: openShortcut, "project.new"))
        arrange()
    }

    private func addRecent(_ row: WorkRow) {
        list.addArrangedSubview(row)
        row.widthAnchor.constraint(equalTo: list.widthAnchor).isActive = true
    }

    /// A project opened: the switch and the view come back.
    func leaveRecents() {
        guard recentsShown != nil else { return }
        recentsShown = nil
        arrange()
    }

    /// For tests: nothing open.
    var showsRecents: Bool { recentsShown != nil }
}
