import AppKit
import Terminal
import Web

/// The terminal on the phone (plan 41 D): the web feature asks by the
/// terminal's key (AppDelegate.key, the same the Projetos screen sends) and
/// this finds the TerminalView in any window and project.
extension AppDelegate {
    func startWebTerminal() {
        let mirror = WebMirror.shared
        mirror.screen = { [weak self] key in
            self?.webTerminal(key)?.phoneScreen().map(Self.webScreen)
        }
        mirror.resize = { [weak self] key, cols, rows in self?.webTerminal(key)?.setPhoneSize(cols: cols, rows: rows) }
        mirror.release = { [weak self] key in self?.webTerminal(key)?.clearPhoneSize() }
        mirror.type = { [weak self] key, text in self?.webTerminal(key)?.phoneType(text) }
        mirror.key = { [weak self] key, name, shift in
            guard let pressed = TerminalPhoneKey(rawValue: name) else { return }
            self?.webTerminal(key)?.phoneKey(pressed, shift: shift)
        }
        mirror.control = { [weak self] key, letter in self?.webTerminal(key)?.phoneControl(letter) }
        mirror.scroll = { [weak self] key, rows in self?.webTerminal(key)?.phoneScroll(rows) }
        mirror.left = { [weak self] key in self?.webTerminal(key)?.phoneLeft() }
        mirror.history = { [weak self] key, top in self?.webTerminal(key)?.phoneHistory(top: top).map(Self.webScreen) }
    }

    func webTerminal(_ key: String) -> TerminalView? {
        webTerminalsByKey()[key]?.terminal
    }

    static func webScreen(_ screen: TerminalScreen) -> WebScreen {
        var web = WebScreen(cols: screen.cols, rows: screen.rows,
                            lines: screen.lines.map { $0.map { WebScreen.Run(text: $0.text, fg: $0.fg, bg: $0.bg, style: $0.style) } },
                            background: screen.background, foreground: screen.foreground,
                            cursorX: screen.cursor?.x, cursorY: screen.cursor?.y, atBottom: screen.atBottom)
        web.linkStarts = screen.linkStarts
        web.top = screen.top
        web.total = screen.total
        return web
    }
}
