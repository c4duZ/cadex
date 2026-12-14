import AppKit
import CommandPalette
import WebKit

/// browser_resize (docs/spec/preview.md, O tamanho da página do agente): the screen the agent's page
/// sees, the pane's, a phone's, the browser size's or any WIDTHxHEIGHT, so it checks a layout at the
/// screens people use. A site's tablet layout took over 16:10 laptops and broke there, and nothing
/// showed it (the owner, 2026-12-14). The answer is what the page itself reports, not what was asked.
extension PreviewAgent {
    public func resize(_ size: String, reply: @escaping (CommandReply) -> Void) {
        if let reason = refusal() { return reply(.failed(reason)) }
        guard let document else { return reply(.failed("the preview is closed")) }
        let word = size.trimmingCharacters(in: .whitespaces).lowercased()
        if let named = PreviewSize(rawValue: word) {
            document.setSize(named)
        } else if let screen = PreviewSize.screen(word) {
            document.setScreen(screen)
        } else {
            return reply(.failed("size is fit, phone, browser or WIDTHxHEIGHT between 320x240 and 7680x4320"))
        }
        document.view.layoutSubtreeIfNeeded()
        // The page lays out at its new size on its next frame: read before it, the old one came back.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            guard let web = self?.web else { return reply(.failed("the preview is closed")) }
            web.evaluateJavaScript("innerWidth + 'x' + innerHeight + ' at devicePixelRatio ' + devicePixelRatio") { value, _ in
                MainActor.assumeIsolated {
                    let seen = (value as? String) ?? "an unknown size"
                    reply(.ok("the page now sees \(seen)" + Self.shrunk(document)))
                }
            }
        }
    }

    /// ", drawn at 57 %" when the pane shows it smaller.
    private static func shrunk(_ document: PreviewDocument) -> String {
        let scale = document.canvas.scale
        return scale < 0.995 ? ", drawn at \(Int((scale * 100).rounded())) % to fit the pane" : ""
    }
}
