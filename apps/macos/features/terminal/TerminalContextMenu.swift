import AppKit
import Icons
import Menus
import Strings

/// The right click's menu, as in TextEdit and Google Docs: Copy, Paste, Select All, Find, Clear.
/// A right click did nothing before (the owner, 2026-12-03, comparing the terminal's copy with an
/// editor's). Each line runs its command by id (ADR 0005); a program that asked for the mouse
/// (vim, htop) gets the click instead (`rightMouseDown`).
extension TerminalView {
    override public func menu(for event: NSEvent) -> NSMenu? {
        window?.makeFirstResponder(self)
        // On a word with nothing selected, the word, as TextEdit does: Copy then has something.
        if session?.hasSelection != true {
            let pointer = geometry.pointer(at: written(event))
            session?.selectPress(pointer, clicks: 2, extend: false)
            session?.selectRelease(pointer)
            needsDisplay = true
        }
        PopupMenu.show(contextEntries(), at: convert(event.locationInWindow, from: nil), in: self)
        return nil
    }

    /// The menu's lines; Copy only with something selected.
    func contextEntries() -> [MenuEntry] {
        let selected = session?.hasSelection == true
        return [
            entry("edit.copy", T("Copy", "Copiar"), .copy, "⌘C", enabled: selected) { $0.copySelection() },
            entry("edit.paste", T("Paste", "Colar"), .clipboardText, "⌘V") { $0.pasteFromClipboard() },
            .separator,
            entry("edit.select-all", T("Select All", "Selecionar tudo"), nil, "⌘A") { $0.selectAll(nil) },
            entry("edit.find", T("Find", "Buscar"), .magnifyingGlass, "⌘F") { $0.showFindBar() },
            .separator,
            entry("terminal.clear", T("Clear Terminal", "Limpar o terminal"), .trash, "⌘L") { $0.terminalClear(nil) },
        ]
    }

    /// A line that runs `id` through the app's registry; a view with no registry (a test) runs
    /// `fallback` itself.
    private func entry(_ id: String, _ title: String, _ icon: Icon?, _ shortcut: String, enabled: Bool = true,
                       fallback: @escaping @MainActor (TerminalView) -> Void) -> MenuEntry {
        MenuEntry(title, icon: icon, shortcut: shortcut, isEnabled: enabled) { [weak self] in
            guard let self else { return }
            if runCommand?(id) != true { fallback(self) }
        }
    }
}
