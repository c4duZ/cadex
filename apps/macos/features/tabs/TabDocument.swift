import AppKit

/// What a non-terminal tab shows: a file in the editor, an image, a web
/// page. The feature that owns it implements this; the tabs only place,
/// title and close it (docs/spec/tabs.md).
@MainActor
public protocol TabDocument: AnyObject {
    var view: NSView { get }
    /// The tab's title ("render.zig").
    var title: String { get }
    /// What makes two documents the same (the file path): opening it again
    /// selects the tab it already has.
    var identity: String { get }
    /// Shows a dot in the title and makes closing ask.
    var hasUnsavedChanges: Bool { get }
    /// The document changed its title or unsaved state.
    var onChange: (() -> Void)? { get set }
    /// The tab became active: give the keyboard to the right view.
    func focus()
    /// Asks what to do with unsaved changes, if any, then calls `close`
    /// (not called when the user cancels).
    func confirmClose(in window: NSWindow?, then close: @escaping @MainActor () -> Void)
    /// The tab is gone: stop watching, free resources.
    func close()
    /// Its own bar is its pane's header (the preview, plan 28 phase E): the pane draws none.
    var barIsHeader: Bool { get }
    /// A page of the app (a project's, the board): alone in its tab it takes the whole center,
    /// flat, with no pane box (the Project and Board mockups).
    var isPage: Bool { get }
    /// Alone in its tab it never shows in the title bar: every page, and an agent's web page opened
    /// whole from the sidebar, where its line is (the owner, 2026-12-28).
    var staysOutOfBar: Bool { get }
    /// Its share of the tab when it docks beside the terminals (0.5: half).
    var besideShare: CGFloat { get }
    /// ⌘W on the pane: a document with tabs of its own (the preview's pages) closes the one shown and
    /// says true; false lets the pane close (the owner, 2026-12-15: ⌘W closed every page at once).
    func closeInner() -> Bool
}

public extension TabDocument {
    var barIsHeader: Bool { false }
    var isPage: Bool { false }
    var staysOutOfBar: Bool { isPage }
    var besideShare: CGFloat { 0.5 }
    func closeInner() -> Bool { false }
}
