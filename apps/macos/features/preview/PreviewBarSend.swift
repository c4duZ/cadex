import AppKit
import Icons
import Menus
import Strings
import TempImages
import UILooks

/// The bar's right end, redone (the owner, 2026-12-15; docs/design/preview-bar/index.html, A, then
/// plain icons): the page's size in one chooser (the screens inside it), the camera that sends the
/// page's picture to the agent's chat, the thing most used, and the crosshair of Pick element.
extension PreviewDocument {
    typealias SendLook = DesignTokens.Preview.Pick

    // MARK: Send to Claude

    /// Two quiet icons like the rest of the bar (the owner, 2026-12-15: the blue "Send to Claude"
    /// chip weighed too much): the camera sends the page's picture, the crosshair picks an element
    /// and is blue only while picking. `compact` is kept for the bar's fit; both are icons anyway.
    func styleSend(compact: Bool) {
        let available = pick.isEnabled
        let dim = DesignTokens.Color.textTertiary
        pick.image = Icon.camera.image(size: UILooks.pt(PreviewBar.B.Url.dot * 2))
        pick.imagePosition = .imageOnly
        pick.isBordered = false
        pick.contentTintColor = available ? dim : dim.withAlphaComponent(0.4)
        HoverTip.attach(T("Send the page's picture to Claude (⌥⌘P)", "Enviar o print da página ao Claude (⌥⌘P)"), to: pick)
        if !pick.constraints.contains(where: { $0.firstAttribute == .width }) {
            pick.widthAnchor.constraint(equalToConstant: UILooks.pt(PreviewBar.B.Url.height - PreviewBar.B.Url.dot)).isActive = true
        }
        sendMore.contentTintColor = picker.isPicking ? SendLook.color : available ? dim : dim.withAlphaComponent(0.4)
        HoverTip.attach(picker.isPicking ? T("Stop picking (esc)", "Parar de escolher (esc)")
                        : T("Pick an element for Claude (⇧⌘C)", "Escolher elemento para o Claude (⇧⌘C)"), to: sendMore)
    }

    /// The camera: the page's picture to Claude.
    @objc func sendPressed() {
        if runCommand?("preview.send-page") != true { sendPage() }
    }

    /// preview.send-page: what the page shows now, as a picture, to the agent's terminal, the way a
    /// picked element goes (pasted, no Enter); the agent driving the page gets it first.
    @discardableResult
    public func sendPage() -> Bool {
        guard web.url != nil else { return false }
        let page = web.url?.absoluteString ?? ""
        // The agent that opened this page gets it, also once it stopped working the page.
        let driving = agentTerminal
        web.takeSnapshot(with: nil) { [weak self] image, _ in
            MainActor.assumeIsolated {
                guard let self, let image, let tiff = image.tiffRepresentation,
                      let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]),
                      let url = try? PickerReader.pictures.save(TempImageStore.fitted(png)) else { return }
                var delivery = PickDelivery(elements: [], toClipboard: false, agentTerminal: driving)
                delivery.page = PickDelivery.PagePicture(url: page, picture: url.path)
                // A page no agent opened: the picture to the clipboard, not to whichever agent runs
                // (the owner, 2026-12-15).
                let outcome = driving == nil ? Self.copyPicture(png, file: url)
                    : self.onPickElement?(delivery) ?? PreviewPicker.copy(delivery.text())
                // The picker's outline around the whole page, saying where it went, as a pick's does.
                let words: String = switch outcome {
                case .pasted(let agent): T("Page · sent to \(agent)", "Página · enviada a \(agent)")
                case .copied(let note): T("Page · ", "Página · ") + (note ?? T("copied", "copiada"))
                }
                let inset = UILooks.pt(DesignTokens.Preview.Picked.outlineOffset) * 2
                self.overlay.flash([PickerOverlay.Mark(box: self.overlay.bounds.insetBy(dx: inset, dy: inset), label: words)],
                                   color: PreviewPicker.flashColor(outcome))
            }
        }
        return true
    }

    /// The picture on the clipboard, as an image and as its file, to paste anywhere.
    static func copyPicture(_ png: Data, file: URL) -> PickOutcome {
        let board = NSPasteboard.general
        board.clearContents()
        let item = NSPasteboardItem()
        item.setData(png, forType: .png)
        item.setString(file.absoluteString, forType: .fileURL)
        board.writeObjects([item])
        return .copied(note: nil)
    }

    // MARK: The size

    /// The chooser: the size's glyph and its name ("Painel", "iPhone", "1440 × 900"); `compact`, the
    /// glyph alone.
    func styleSizeChooser(compact: Bool) {
        let (glyph, name) = sizeLook
        browser.image = glyph.image(size: UILooks.pt(PreviewBar.B.Url.dot * 2))
        // An icon like the bar's others, the size's name in its tip (the owner, 2026-12-15); lit
        // while the page is not at the pane's size.
        browser.imagePosition = .imageOnly
        browser.title = ""
        browser.contentTintColor = pageCanvas == nil ? DesignTokens.Color.textTertiary : DesignTokens.Color.textPrimary
        HoverTip.attach(T("The page's size: ", "O tamanho da página: ") + name, to: browser)
    }

    /// The chooser's glyph and the size's name ("Painel", "iPhone", "1440 × 900").
    var sizeLook: (glyph: Icon, name: String) {
        switch (size, screen) {
        case (_, .some(let custom)): (.frameCorners, Self.sizeText(custom))
        case (.phone, nil): (.deviceMobile, Self.screenName(PreviewSize.phoneScreen, in: PreviewSize.phoneScreens))
        case (.browser, nil): (.monitor, Self.screenName(PreviewSize.browserScreen, in: PreviewSize.browserScreens))
        case (.fit, nil): (.frameCorners, T("Pane", "Painel"))
        }
    }

    /// "iPhone", "MacBook Air 13\"", or the size when the screen is not one of the list's.
    static func screenName(_ screen: CGSize, in list: [(String, CGSize, Icon)]) -> String {
        list.first { $0.1 == screen }?.0 ?? sizeText(screen)
    }

    /// The chooser's menu: the pane's size, the phones, the screens, and Other Size…; each line runs
    /// preview.fit-size or preview.set-screen by id.
    @objc func sizeChooserPressed() { showSizeChooser(below: browser) }

    func showSizeChooser(below anchor: NSView) {
        let showing = pageCanvas
        func line(_ name: String, _ glyph: Icon, _ kind: PreviewSize, _ size: CGSize) -> MenuEntry {
            var entry = MenuEntry(name, icon: glyph) { [weak self] in self?.chooseScreen(kind, size: Self.sizeText(size, plain: true)) }
            entry.detail = Self.sizeText(size) + (showing == size ? T(" · current", " · atual") : "")
            return entry
        }
        var pane = MenuEntry(T("The Pane's Size", "No tamanho do painel"), icon: .frameCorners) { [weak self] in
            if self?.runCommand?("preview.fit-size") != true { self?.setSize(.fit) }
        }
        if showing == nil { pane.detail = T("current", "atual") }
        let entries = [pane, .separator]
            + PreviewSize.phoneScreens.map { line($0.0, $0.2, .phone, $0.1) } + [.separator]
            + PreviewSize.browserScreens.map { line($0.0, $0.2, .browser, $0.1) } + [.separator]
            + [MenuEntry(T("Other Size…", "Outro tamanho…"), icon: .frameCorners) { [weak self] in self?.chooseScreen(.browser, size: nil) }]
        PopupMenu.show(entries, below: anchor)
    }
}
