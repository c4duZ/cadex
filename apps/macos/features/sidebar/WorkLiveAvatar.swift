import AppKit

/// A project's avatar while its picture is cut in the Edit project sheet: the sidebar shows it as it
/// will be, at its real place and size (the owner, 2026-12-23: "mostra como que vai ficar a logo, lá na
/// esquerda"). Nothing is saved here; `showLive(nil)` puts the project's own back.
extension WorkSidebarView {
    public func showLive(_ face: WorkProject?, picture: CGImage? = nil) {
        let before = live?.face.id
        live = face.map { ($0, picture) }
        if let before, before != face?.id, let project = shown?.projects.first(where: { $0.id == before }) {
            avatar(of: before)?.show(project)
        }
        drawLive()
    }

    /// Again after the list is built (an agent's state changed with the sheet open).
    func drawLive() {
        guard let live else { return }
        avatar(of: live.face.id)?.show(live.face, live: live.picture)
    }

    /// The project's line on the screen, in the window; nil when it does not show (Files, Memory, the
    /// sidebar closed).
    public func lineFrame(of id: String) -> NSRect? {
        guard let row = line(of: id), let clip = row.enclosingScrollView?.contentView, !row.isHiddenOrHasHiddenAncestor, window != nil else { return nil }
        let seen = row.convert(row.bounds, to: nil).intersection(clip.convert(clip.bounds, to: nil))
        return seen.width > 1 && seen.height > 1 ? seen : nil
    }

    public func scrollToLine(of id: String) {
        guard let row = line(of: id) else { return }
        row.scrollToVisible(row.bounds)
    }

    private func line(of id: String) -> WorkRow? {
        list.arrangedSubviews.lazy.compactMap { $0 as? WorkRow }.first { $0.projectID == id }
    }

    private func avatar(of id: String) -> WorkAvatar? { line(of: id)?.firstAvatar }
}

extension NSView {
    fileprivate var firstAvatar: WorkAvatar? {
        for view in subviews {
            if let found = view as? WorkAvatar ?? view.firstAvatar { return found }
        }
        return nil
    }
}
