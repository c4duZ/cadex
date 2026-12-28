import AppKit
import Icons
import Strings
import UILooks

/// The Work list drawn in place (components.workSidebar; docs/design/sidebar/7-cada-linha-conta.html).
/// It was built again at each change: with what each agent does on its line that is several times a
/// second, and each time the scroll's neighbors, the pointer's highlight and the spinning rings
/// started over (the owner, 2026-12-23). Now each line keeps its view, by its project or terminal,
/// and writes only what changed.
extension WorkSidebarView {
    /// The projects and the terminal you are in; drawn only when they change, and only while the list
    /// can be seen: closed or on another view, the newest waits for it to show.
    public func show(_ projects: [WorkProject], place: String?) {
        if recentsShown == nil, let shown, shown.projects == projects, shown.place == place { return }
        shown = (projects, place)
        stale = true
        leaveRecents()
        drawIfSeen()
    }

    func drawIfSeen() {
        // Not scroll.isHiddenOrHasHiddenAncestor: in viewDidUnhide the views inside still say hidden.
        guard stale, let shown, !scroll.isHidden, !isHiddenOrHasHiddenAncestor else { return }
        stale = false
        head.say(T("Projects", "Projetos"))
        var wanted: [(key: String, view: WorkPressView)] = []
        var ends: Set<ObjectIdentifier> = []
        // The same folder or terminal twice would fight for one view.
        var used: Set<String> = []
        for project in shown.projects {
            let key = "project " + project.id
            guard used.insert(key).inserted else { continue }
            wanted.append((key, projectRow(project, lines[key] as? WorkRow)))
            guard project.expanded else { continue }
            for (index, place) in project.places.enumerated() {
                let key = "place " + place.id, last = index == project.places.count - 1 && place.pages.isEmpty
                guard used.insert(key).inserted else { continue }
                wanted.append((key, placeRow(place, lit: place.id == shown.place, last: last, lines[key] as? WorkTerminalRow)))
                for (at, page) in place.pages.enumerated() where used.insert("page " + page.id).inserted {
                    let end = index == project.places.count - 1 && at == place.pages.count - 1
                    wanted.append(("page " + page.id, pageRow(page, last: end, lines["page " + page.id] as? WorkPageRow)))
                }
                if index == project.places.count - 1 { ends.insert(ObjectIdentifier(wanted[wanted.count - 1].view)) }
            }
        }
        let new = lines["new"] ?? commandRow(T("New Project…", "Novo projeto…"), .plus, note: "", "project.create")
        wanted.append(("new", new))
        settle(wanted, ends: ends)
        drawLive()
        DispatchQueue.main.async { [weak self] in self?.updateEdge() }
    }

    /// The list made of these lines in this order: what left goes, what is new comes in at its place
    /// and what stays is not touched.
    private func settle(_ wanted: [(key: String, view: WorkPressView)], ends: Set<ObjectIdentifier>) {
        let keep = Set(wanted.map { ObjectIdentifier($0.view) })
        var now = list.arrangedSubviews
        for view in now where !keep.contains(ObjectIdentifier(view)) { view.removeFromSuperview() }
        now.removeAll { !keep.contains(ObjectIdentifier($0)) }
        for (index, (_, view)) in wanted.enumerated() {
            if index >= now.count || now[index] !== view {
                let fresh = view.superview == nil
                list.insertArrangedSubview(view, at: index)
                if fresh { view.widthAnchor.constraint(equalTo: list.widthAnchor).isActive = true }
                now.removeAll { $0 === view }
                now.insert(view, at: index)
            }
            let gap = ends.contains(ObjectIdentifier(view)) ? UILooks.pt(W.Terminal.marginBottom) : 0
            if list.customSpacing(after: view) != gap { list.setCustomSpacing(gap, after: view) }
        }
        lines = Dictionary(wanted.map { ($0.key, $0.view) }, uniquingKeysWith: { first, _ in first })
    }

    private func projectRow(_ project: WorkProject, _ kept: WorkRow?) -> WorkRow {
        let spoken = project.terminals == 0 ? T("nothing open", "nada aberto")
            : [project.terminals == 1 ? T("1 terminal", "1 terminal") : T("\(project.terminals) terminals", "\(project.terminals) terminais"),
               project.waiting > 0 ? T("\(project.waiting) needs you", project.waiting == 1 ? "1 precisa de você" : "\(project.waiting) precisam de você") : nil]
                .compactMap { $0 }.joined(separator: ", ")
        // No terminal to list (the home folder's "No project"): nothing to fold.
        let face = WorkRow.Face(title: project.name, project: project, folded: project.places.isEmpty ? nil : !project.expanded,
                                beads: project.expanded && !project.places.isEmpty ? [] : WorkBeads.fitting(project.beads), spoken: spoken)
        if let kept { kept.update(face); return kept }
        let id = project.id
        let row = WorkRow(face)
        row.onPress = { [weak self] in self?.onPickProject?(id) }
        row.onFold = { [weak self] in self?.onToggle?(id) }
        if onOpenProjectPage != nil { row.onOpenPage = { [weak self] in self?.onOpenProjectPage?(id) } }
        row.rightMenu = { [weak self] in self?.menuFor?(id) ?? [] }
        row.onDropImage = { [weak self] url in self?.onDropImage?(id, url) }
        row.onDrag = { [weak self, weak row] event, ended in
            guard let self, let row else { return }
            row.alphaValue = ended ? 1 : 0.6
            if ended { self.drop(id, at: event) }
        }
        return row
    }

    private func placeRow(_ place: WorkPlace, lit: Bool, last: Bool, _ kept: WorkTerminalRow?) -> WorkTerminalRow {
        let row = kept ?? WorkTerminalRow(place, lit: lit, last: last)
        kept?.update(place, lit: lit, last: last)
        let id = place.id
        if kept == nil {
            row.onPress = { [weak self] in self?.onPickPlace?(id) }
            row.onClear = { [weak self] in self?.onClearPlace?(id) }
        }
        // A task's menu (status, remove…): it lived on the task's tab item, gone in plan 38.
        row.rightMenu = place.isMain ? nil : { [weak self] in self?.menuForPlace?(id) ?? [] }
        return row
    }

    private func pageRow(_ page: WorkPage, last: Bool, _ kept: WorkPageRow?) -> WorkPageRow {
        if let kept { kept.update(page, last: last); return kept }
        let row = WorkPageRow(page, last: last), id = page.id
        row.onPress = { [weak self] in self?.onPickPage?(id) }
        row.onClose = { [weak self] in self?.onClosePage?(id) }
        row.peek = { [weak self] in self?.peekPage?(id) }
        return row
    }

    /// New Project… and Open Folder…: quiet lines that run a command.
    func commandRow(_ title: String, _ icon: Icon, note: String, _ command: String) -> WorkRow {
        let row = WorkRow(WorkRow.Face(title: title, icon: icon, note: note))
        row.onPress = { [weak self] in self?.run(command) }
        return row
    }

    /// A project let go: it goes before the first project whose line's middle is under the pointer.
    private func drop(_ folder: String, at event: NSEvent) {
        let ids = shown?.projects.map(\.id) ?? []
        let rows = ids.compactMap(projectLine)
        guard rows.count == ids.count else { return }
        let y = event.locationInWindow.y
        var order = ids.filter { $0 != folder }
        let above = zip(rows, ids).filter { $0.1 != folder && $0.0.convert(NSPoint(x: 0, y: $0.0.bounds.midY), to: nil).y > y }.count
        order.insert(folder, at: min(above, order.count))
        if order != ids { onMove?(folder, order) }
    }

    func projectLine(_ id: String) -> WorkRow? { lines["project " + id] as? WorkRow }

    /// A project waiting on you whose line is out of the list's sight: the edge says which, on the
    /// side it is (ADR 0039: no amber may live only inside something hidden).
    func updateEdge() {
        let visible = scroll.contentView.bounds, clip = scroll.contentView
        let waiting = waitingLines()
        // The line's frame in the clip's own (flipped) space, where the visible part is.
        let inClip = { (row: WorkRow) in clip.convert(row.bounds, from: row) }
        guard mode == .work, recentsShown == nil, let out = waiting.first(where: { !visible.intersects(inClip($0.0)) }) else { return edge.isHidden = true }
        let below = inClip(out.0).minY >= visible.maxY
        let count = out.1.waiting
        edge.say((below ? "▼ " : "▲ ") + out.1.name + " · " + (count == 1 ? T("1 request ", "1 pedido ") : T("\(count) requests ", "\(count) pedidos "))
                 + (below ? T("below", "abaixo") : T("above", "acima")))
        edge.isHidden = false
    }

    func scrollToWaiting() {
        guard let row = waitingLines().first?.0 else { return }
        row.scrollToVisible(row.bounds)
        updateEdge()
    }

    private func waitingLines() -> [(WorkRow, WorkProject)] {
        (shown?.projects ?? []).filter { $0.waiting > 0 && !$0.expanded }.compactMap { project in projectLine(project.id).map { ($0, project) } }
    }

    /// For tests: the list's lines, the lit one, a click on one.
    var rows: [WorkPressView] { list.arrangedSubviews.compactMap { $0 as? WorkPressView } }
    var lineTitles: [String] { rows.map(\.title) }
    var litTitle: String? { rows.lazy.compactMap { $0 as? WorkTerminalRow }.first(where: \.lit)?.title }
    var edgeSaid: String { edge.isHidden ? "" : edge.said }
    func press(_ title: String) { rows.first { $0.title == title }?.onPress?() }
}
