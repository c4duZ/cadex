import AppKit
import Strings
import UILooks

/// What the About page says about updates, given by the app (the settings feature does not know
/// the updates one): a line, and a button that runs a command by its id.
public struct AboutUpdate {
    public let status: String
    public let button: (title: String, command: String)?

    public init(status: String, button: (title: String, command: String)?) {
        self.status = status
        self.button = button
    }
}

/// The "About" page (docs/spec/settings.md; the owner, 2026-12-14): the icon, the version and one
/// line on what Cadex is; the update, with the button that fits (it was only in ⌘K and in the
/// status bar item that shows once one is found); the links, each a command. The credits'
/// paragraph went to the NOTICE link. General's rows went to their sections (plan 32 B).
@MainActor
enum GeneralPages {
    static func about(update: AboutUpdate?, run: @escaping (String) -> Void) -> NSView {
        let line = FrameField.wrapping(T("A terminal-centered development workspace, native and open source.",
                                         "Workspace de desenvolvimento centrado no terminal, nativo e de código aberto."),
                                       color: SettingsColors.secondaryText)
        var rows: [NSView] = [line]
        if let update {
            let control = update.button.map { button in SettingsPage.button(button.title) { run(button.command) } as NSView } ?? NSView()
            rows.append(SettingsPage.section(T("Updates", "Atualizações")))
            rows.append(SettingsPage.row(update.status, nil, control: control))
        }
        rows.append(SettingsPage.section(T("Links", "Links")))
        rows += AboutLinks.all.map { AboutLinks.row($0, run: run) }
        // Nothing to select here: the first wrapping text took the window's focus and showed all
        // selected in blue (the owner's print, 2026-12-14).
        func unselectable(_ view: NSView) {
            (view as? NSTextField)?.isSelectable = false
            view.subviews.forEach(unselectable)
        }
        rows.forEach(unselectable)
        return SettingsPage.make(title: "Cadex", subtitle: T("Version", "Versão") + " " + AboutLinks.version,
                                 icon: NSApp.applicationIconImage, rows: rows)
    }
}
