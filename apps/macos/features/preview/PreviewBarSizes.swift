import AppKit
import Menus
import Strings

/// Choosing a screen (the size chooser's menu, PreviewBarSend.swift; the owner, 2026-12-15): each
/// line runs preview.set-screen with kind= and size= (ADR 0005); the choice becomes
/// preview.browserSize or preview.phoneSize, and that size from then on; "Other size…" asks.
extension PreviewDocument {
    /// Through the command, by id; without the command (a preview with no app around it, the tests),
    /// straight here.
    func chooseScreen(_ kind: PreviewSize, size: String?) {
        var arguments = ["kind": kind.rawValue]
        if let size { arguments["size"] = size }
        if runCommandWith?("preview.set-screen", arguments) != true { setScreen(kind, size: size) }
    }

    /// preview.set-screen: `size` "1440x900" makes it the kind's screen and shows the page at it;
    /// nil asks for one.
    public func setScreen(_ kind: PreviewSize, size: String?) {
        guard let size else { return askScreen(kind) }
        guard let screen = PreviewSize.screen(size) else { return }
        if kind == .phone { PreviewSize.phoneScreen = screen } else { PreviewSize.browserScreen = screen }
        PreviewSize.onScreenChosen?(kind, screen)
        setSize(kind)
        // The chooser's glyph and tip say the new screen.
        styleSizeChooser(compact: barFit == .overflow)
    }

    /// "Other size…": width × height typed, from 320 × 240 to 7680 × 4320, as a sheet on the window.
    func askScreen(_ kind: PreviewSize) {
        let alert = NSAlert()
        alert.messageText = kind == .phone ? T("Phone screen", "Tela do celular") : T("Browser screen", "Tela do navegador")
        alert.informativeText = T("Width × height, from 320 × 240 to 7680 × 4320.", "Largura × altura, de 320 × 240 a 7680 × 4320.")
        let field = NSTextField(string: Self.sizeText(kind == .phone ? PreviewSize.phoneScreen : PreviewSize.browserScreen, plain: true))
        field.frame = NSRect(x: 0, y: 0, width: 200, height: 24) // token-exempt: an alert's field, the system's size
        alert.accessoryView = field
        alert.addButton(withTitle: T("Use", "Usar"))
        alert.addButton(withTitle: T("Cancel", "Cancelar"))
        let done = { [weak self] (response: NSApplication.ModalResponse) in
            guard response == .alertFirstButtonReturn, PreviewSize.screen(field.stringValue) != nil else { return }
            self?.setScreen(kind, size: field.stringValue)
        }
        if let window = view.window { alert.beginSheetModal(for: window, completionHandler: done) } else { done(alert.runModal()) }
        alert.window.makeFirstResponder(field)
    }

    /// "1440 × 900", or "1440x900" for a command's argument.
    static func sizeText(_ size: CGSize, plain: Bool = false) -> String {
        "\(Int(size.width))" + (plain ? "x" : " × ") + "\(Int(size.height))"
    }
}
