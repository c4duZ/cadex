import AppKit
import CCadex

/// What the view remembers between mouse events.
struct MouseState {
    var scroll = ScrollAccumulator()
    /// The typed text, while ⌘A or the clicks have it selected (TerminalInputSelection.swift).
    var field: InputField?
    /// Runs while a drag is past the top or bottom edge (selection.zig).
    var autoscrollTimer: Timer?
    var lastDragLocation: CGPoint = .zero
    /// Set by mouseDown; mouseUp copies only after a press made a selection.
    var selecting = false
    /// The button a press sent to the program, so its drags and release go
    /// there too (CADEX_MOUSE_BUTTON_*).
    var reportedButton: Int32?
    /// The link under the pointer (TerminalLinks.swift).
    var hoveredLink: TerminalSession.Link?
    /// The cell the link was last looked up for: the core is asked again only when it changes.
    var linkLookupCell: (col: Int, row: Int)?
    /// A plain click's link, opened on release if the press did not drag (TerminalLinks.swift).
    var pressedLink: TerminalSession.Link?
    /// A plain click on Claude's input text: its caret goes there on release (TerminalCaret.swift).
    var pressedCaret: InputField.Cell?
    /// Counts the clicks that moved Claude's caret: a newer one, or a key, ends the older one's
    /// watch and correction (TerminalCaretWatch.swift).
    var caretPlacement = 0
    var trackingArea: NSTrackingArea?
}

/// Mouse: scrolling, selecting text, and clicks for programs that track the
/// mouse (vim, htop, tmux). Shift always selects, as in other terminals.
extension TerminalView {
    /// libghostty-vt's suggested pace for autoscroll: one row every ~15 ms.
    private static let autoscrollInterval: TimeInterval = 0.015

    public override func scrollWheel(with event: NSEvent) {
        guard let session else { return }
        if event.phase == .began { mouse.scroll.reset() }
        let g = geometry
        let rows = mouse.scroll.rows(
            deltaY: event.scrollingDeltaY,
            precise: event.hasPreciseScrollingDeltas,
            cellHeightPoints: CGFloat(g.cellHeight) / g.scale)
        guard rows != 0 else { return }
        let location = written(event)
        session.wheel(programEvent(location, CADEX_MOUSE_PRESS, CADEX_MOUSE_BUTTON_NONE, event), rows: rows)
        needsDisplay = true
    }

    public override func mouseDown(with event: NSEvent) {
        // A click that brings this terminal into focus only focuses it: a link or pasted image under
        // the pointer opens only in the terminal already in use (the owner, 2026-12-09: clicking a
        // random terminal to switch to it opened a folder in Finder).
        let wasFocused = window?.isKeyWindow == true && window?.firstResponder === self
        window?.makeFirstResponder(self)
        returnToPinnedFoot(event)
        let location = written(event)
        if wasFocused, event.modifierFlags.contains(.command), openLink(at: location) { return }
        let plain = event.modifierFlags.intersection([.command, .shift, .option, .control]).isEmpty
        if wasFocused, plain, event.clickCount == 1, openPastedImage(at: location) { return }
        // A plain click on a link opens it, on a letter of Claude's input puts the caret there; both on
        // release, so a press that drags still selects (the owner, 2026-11-30: the link comes first,
        // selecting over one is a drag).
        mouse.pressedLink = wasFocused && plain && event.clickCount == 1 ? linkUnder(location) : nil
        mouse.pressedCaret = plain && event.clickCount == 1 && mouse.pressedLink == nil ? caretTarget(at: location) : nil
        // A double click on blank or a triple click: the typed text or the paragraph, here and not in
        // the program (Claude selects a line, and cannot delete what it selected).
        mouse.field = nil
        if event.modifierFlags.intersection([.command, .shift, .option, .control]).isEmpty,
           selectByClicks(at: location, clicks: event.clickCount) { return }
        if reportPress(event, button: CADEX_MOUSE_BUTTON_LEFT) { return }
        session?.selectPress(
            geometry.pointer(at: location),
            clicks: event.clickCount,
            extend: event.modifierFlags.contains(.shift))
        mouse.selecting = true
        needsDisplay = true
    }

    public override func mouseDragged(with event: NSEvent) {
        if reportMotion(event) { return }
        guard mouse.selecting, let session else { return }
        mouse.lastDragLocation = written(event)
        let direction = session.selectDrag(geometry.pointer(at: mouse.lastDragLocation))
        updateAutoscroll(direction)
        needsDisplay = true
    }

    public override func mouseUp(with event: NSEvent) {
        if reportRelease(event) { return }
        guard mouse.selecting else { return }
        mouse.selecting = false
        updateAutoscroll(0)
        let location = written(event)
        session?.selectRelease(geometry.pointer(at: location))
        let link = mouse.pressedLink, caret = mouse.pressedCaret
        mouse.pressedLink = nil
        mouse.pressedCaret = nil
        if session?.hasSelection != true {
            if let link { return open(link) }
            if let caret { return placeClaudeCaret(at: caret) }
        }
        // Only when the setting is on; a click without a selection never
        // copies (docs/spec/terminal.md).
        if copyOnSelect, session?.hasSelection == true { copySelection() }
    }

    public override func rightMouseDown(with event: NSEvent) {
        if !reportPress(event, button: CADEX_MOUSE_BUTTON_RIGHT) { super.rightMouseDown(with: event) }
    }

    public override func rightMouseDragged(with event: NSEvent) { _ = reportMotion(event) }
    public override func rightMouseUp(with event: NSEvent) { _ = reportRelease(event) }

    public override func otherMouseDown(with event: NSEvent) {
        _ = reportPress(event, button: CADEX_MOUSE_BUTTON_MIDDLE)
    }

    public override func otherMouseDragged(with event: NSEvent) { _ = reportMotion(event) }
    public override func otherMouseUp(with event: NSEvent) { _ = reportRelease(event) }

    /// Motion without a button, for programs that track every motion.
    func reportHover(_ event: NSEvent) {
        guard let session, session.mouseTracking == UInt8(CADEX_MOUSE_TRACKING_MOTION) else { return }
        let location = written(event)
        session.mouse(programEvent(location, CADEX_MOUSE_MOTION, CADEX_MOUSE_BUTTON_NONE, event))
    }

    // MARK: Reporting to the program

    /// Sends a press to the program if it tracks the mouse and Shift is not
    /// held. Returns false to let the click select locally.
    private func reportPress(_ event: NSEvent, button: Int32) -> Bool {
        guard let session, session.mouseTracking != UInt8(CADEX_MOUSE_TRACKING_NONE),
              !event.modifierFlags.contains(.shift)
        else { return false }
        let location = written(event)
        session.mouse(programEvent(location, CADEX_MOUSE_PRESS, button, event))
        mouse.reportedButton = button
        return true
    }

    private func reportMotion(_ event: NSEvent) -> Bool {
        guard let session, let button = mouse.reportedButton else { return false }
        let location = written(event)
        session.mouse(programEvent(location, CADEX_MOUSE_MOTION, button, event))
        return true
    }

    private func reportRelease(_ event: NSEvent) -> Bool {
        guard let session, let button = mouse.reportedButton else { return false }
        mouse.reportedButton = nil
        let location = written(event)
        session.mouse(programEvent(location, CADEX_MOUSE_RELEASE, button, event))
        return true
    }

    private func programEvent(_ location: CGPoint, _ action: Int32, _ button: Int32, _ event: NSEvent) -> cadex_terminal_mouse_event {
        let mods = KeyEncoding.coreMods(event.modifierFlags, meta: event.modifierFlags.contains(.option))
        return geometry.mouseEvent(at: location, action: action, button: button, mods: mods)
    }

    // MARK: Autoscroll

    private func updateAutoscroll(_ direction: Int8) {
        if direction == 0 {
            mouse.autoscrollTimer?.invalidate()
            mouse.autoscrollTimer = nil
            return
        }
        guard mouse.autoscrollTimer == nil else { return }
        mouse.autoscrollTimer = Timer.scheduledTimer(withTimeInterval: Self.autoscrollInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.autoscrollStep() }
        }
    }

    private func autoscrollStep() {
        guard mouse.selecting, let session else {
            updateAutoscroll(0)
            return
        }
        let direction = session.selectAutoscroll(geometry.pointer(at: mouse.lastDragLocation))
        needsDisplay = true
        if direction == 0 { updateAutoscroll(0) }
    }
}

extension TerminalView {
    /// Where the event is, moved to the cell that was written there: the drawing of Claude's
    /// screen moves some rows (ClaudeDress.source), and clicks, drags and selections go by the
    /// written cells, as the program and the core know them.
    func written(_ event: NSEvent) -> CGPoint { written(at: convert(event.locationInWindow, from: nil)) }

    /// A point in the view, moved back to where the program wrote what is drawn there.
    func written(at location: CGPoint) -> CGPoint {
        guard let shift = renderer?.lastShift else { return location }
        let g = geometry
        let width = CGFloat(g.cellWidth) / g.scale, height = CGFloat(g.cellHeight) / g.scale
        let col = Int(((location.x - g.padding) / width).rounded(.down))
        let row = Int(((g.viewSize.height - location.y - g.padding) / height).rounded(.down))
        let source = ClaudeDress.source(row: row, col: col, shift: shift)
        return CGPoint(x: location.x + CGFloat(source.col - col) * width, y: location.y - CGFloat(source.row - row) * height)
    }
}

extension TerminalView {
    /// A click on Claude's foot pinned over the history (ClaudeFootPin) goes back to the bottom
    /// first: the foot is drawn on the rows it has there, so the click then lands where it shows.
    func returnToPinnedFoot(_ event: NSEvent) {
        guard let from = renderer?.pinnedFrom else { return }
        let g = geometry
        let location = convert(event.locationInWindow, from: nil)
        let row = Int(((g.viewSize.height - location.y - g.padding) / (CGFloat(g.cellHeight) / g.scale)).rounded(.down))
        guard row >= from else { return }
        session?.scrollToBottom()
        needsDisplay = true
    }
}

