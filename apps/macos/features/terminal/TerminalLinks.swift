import AppKit

/// A URL or path under the pointer is underlined; a click opens it (with ⌘ or not, since
/// 2026-11-30). The core finds the link (cadex_terminal_link_at); this file tracks the pointer and opens.
extension TerminalView {
    public override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let area = mouse.trackingArea { removeTrackingArea(area) }
        let area = NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self)
        addTrackingArea(area)
        mouse.trackingArea = area
    }

    public override func mouseMoved(with event: NSEvent) {
        // Something on top owns the pointer (a split's divider handle): its
        // cursor stays. Setting the I-beam here at every move fought the
        // resize cursor along the divider (the owner, 2026-10-22).
        guard isUnderPointer(event) else { return }
        let location = convert(event.locationInWindow, from: nil)
        let onImage = !event.modifierFlags.contains(.command) && refreshImageHover(at: location)
        if !onImage { hideImageHover() }
        // Where Claude wrote what is under the pointer (its screen is drawn moved, ClaudeDress): the
        // drawn place found no link, and none was underlined (the owner's print, 2026-11-30).
        refreshHoveredLink(at: written(at: location), command: event.modifierFlags.contains(.command), onImage: onImage)
        reportHover(event)
    }

    public override func mouseExited(with event: NSEvent) {
        hideImageHover()
    }

    /// Whether this terminal is the view the pointer is on, not one above it.
    private func isUnderPointer(_ event: NSEvent) -> Bool {
        guard let content = window?.contentView, let superview = content.superview ?? Optional(content) else { return true }
        guard let hit = superview.hitTest(superview.convert(event.locationInWindow, from: nil)) else { return true }
        return hit === self || hit.isDescendant(of: self)
    }

    public override func flagsChanged(with event: NSEvent) {
        super.flagsChanged(with: event)
        guard let window else { return }
        let location = written(at: convert(window.mouseLocationOutsideOfEventStream, from: nil))
        refreshHoveredLink(at: location, command: event.modifierFlags.contains(.command), onImage: imageHover != nil)
    }

    /// Cell indices (row-major) of the hovered link, for the renderer.
    var hoveredLinkCells: ClosedRange<Int>? {
        guard let link = mouse.hoveredLink else { return nil }
        let cols = geometry.cols
        let first = link.start.row * cols + link.start.col
        let last = link.end.row * cols + link.end.col
        return first <= last ? first...last : nil
    }

    /// ⌘+click: opens the link under the pointer. Returns false when there
    /// is none, so the click selects as usual.
    func openLink(at location: CGPoint) -> Bool {
        guard bounds.contains(location), let link = linkUnder(location) else { return false }
        open(link)
        return true
    }

    /// A URL in the default browser; a file opened in Cadex (editor or media); a folder shown in
    /// Finder. Showing a file in Finder brought Finder forward and macOS left Cadex's full-screen
    /// Space (the owner, 2026-12-03), so a file stays in the app.
    func open(_ link: TerminalSession.Link) {
        switch link.kind {
        case .url:
            if let url = URL(string: link.target) { NSWorkspace.shared.open(url) }
        case .path:
            var isFolder: ObjCBool = false
            let exists = FileManager.default.fileExists(atPath: link.target, isDirectory: &isFolder)
            if exists, !isFolder.boolValue, let onOpenFile {
                onOpenFile(link.target, nil)
            } else {
                NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: link.target)])
            }
        }
    }

    /// `onImage`: the pointer is on a pasted image's tag, whose hand cursor stays.
    private func refreshHoveredLink(at location: CGPoint, command: Bool, onImage: Bool) {
        // Without ⌘ too since 2026-11-30 (a plain click opens it); the core is asked once per cell.
        let p = geometry.pointer(at: location)
        let cell = (col: Int(p.col), row: isOverFirstRow(location) ? -1 : Int(p.row))
        if let last = mouse.linkLookupCell, last == cell, !command { return }
        mouse.linkLookupCell = cell
        let link = bounds.contains(location) ? linkUnder(location) : nil
        if link != mouse.hoveredLink {
            mouse.hoveredLink = link
            needsDisplay = true
        }
        (link == nil && !onImage ? NSCursor.iBeam : NSCursor.pointingHand).set()
    }

    /// Over the first row written: the padding, or the history over Claude's screen (ClaudeTopFill).
    /// `pointer` clamps to the first row there, for the selections; no link is under it.
    private func isOverFirstRow(_ location: CGPoint) -> Bool { bounds.height - location.y < geometry.padding }

    /// Before a frame: the output moves the text under a still pointer, and the underline stayed on
    /// the cells its link had left. Gone until the pointer moves.
    func dropMovedLink() {
        guard let link = mouse.hoveredLink else { return }
        if let cell = mouse.linkLookupCell, session?.link(atCol: cell.col, row: cell.row) == link { return }
        mouse.hoveredLink = nil
        mouse.linkLookupCell = nil
    }

    func linkUnder(_ location: CGPoint) -> TerminalSession.Link? {
        guard !isOverFirstRow(location) else { return nil }
        let p = geometry.pointer(at: location)
        return session?.link(atCol: Int(p.col), row: Int(p.row))
    }
}
