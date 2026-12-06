import AppKit

/// ⌘D's mosaic, ⌘ + arrow's focus and ⌥⌘ + arrow's swap (docs/spec/tabs.md, "Mosaico").
extension TabsController {
    /// layout.json's "gapsShowDesktop", for the window's glass (the app cuts the hole).
    public static var gapsShowDesktop: Bool { PaneLookFile.current.gapsShowDesktop }

    /// layout.json's note and layout.default.json, at the app's start (PaneLookFile).
    public static func prepareLayoutFile() { PaneLookFile.prepare() }

    /// terminal.newPane: true lays ⌘D out as a mosaic, false splits to the right as before.
    public static var mosaic = true

    /// ⌘D: a terminal in the focused pane's folder, right after it, and the tab laid out again; with
    /// terminal.newPane "beside", the focused pane split to the right.
    func splitMosaic() {
        guard Self.mosaic else { return split(.horizontal) }
        guard let tab = activeTab else { return }
        let pane = nextPane
        guard let tree = tab.mosaic(adding: pane) else { return NSSound.beep() }
        nextPane += 1
        let content = Pane.terminal(makeTerminal(cwd: tab.focused.folder))
        tab.lay(tree, pane: pane, content: content)
        wire(content, pane: pane, in: tab)
        refreshBar()
    }

    /// Whether the focused pane has a neighbor on that side: without one, ⌘ + arrow goes on to the
    /// pane's content (⌘← and ⌘→ stay the line's start and end in a terminal).
    func hasNeighbor(_ direction: PaneTree.Direction) -> Bool {
        guard let tab = activeTab, tab.layout.zoomed == nil else { return false }
        return tab.tree.neighbor(of: tab.focusedPane, direction, in: tab.layout.bounds) != nil
    }

    /// ⌥⌘ + arrow: the focused pane trades places with its neighbor; a beep at the edge.
    func moveFocusedPane(_ direction: PaneTree.Direction) {
        guard let tab = activeTab, tab.layout.zoomed == nil, tab.moveFocused(direction) else { return NSSound.beep() }
        refreshBar()
    }
}
