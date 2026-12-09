import AppKit
import Strings

/// The page's size in the preview (docs/spec/preview.md, Tamanhos; the owner, 2026-12-08): the
/// pane's ("fit", the size the window gives), a phone's (390 × 844) or a browser's (1920 × 1080).
/// The two fixed ones keep their size whatever the pane: the page lays out at that size, shrunk
/// to fit when the pane is smaller (the page's zoom, so the page still sees 1920 CSS pixels), and
/// centered with bars around it, never grown.
public enum PreviewSize: String, CaseIterable, Sendable {
    case fit, phone, browser

    /// The size new previews open with (preview.defaultSize, set by the app).
    @MainActor public static var defaultSize = PreviewSize.fit

    /// The page's own size in CSS pixels; nil: the pane's.
    var canvas: CGSize? {
        switch self {
        case .fit: nil
        case .phone: CGSize(width: 390, height: 844) // token-exempt: the iPhone's screen in points, not a design value
        case .browser: CGSize(width: 1920, height: 1080) // token-exempt: a Full HD browser window, not a design value
        }
    }

    /// Where the page goes in `area` and its zoom: the canvas shrunk to fit (never grown) and
    /// centered; the whole area at zoom 1 for fit. Rounded to whole points, so the page is sharp.
    func place(in area: CGRect) -> (frame: CGRect, zoom: CGFloat) {
        guard let canvas, area.width > 0, area.height > 0 else { return (area, 1) }
        let zoom = min(1, area.width / canvas.width, area.height / canvas.height)
        let width = (canvas.width * zoom).rounded(.down), height = (canvas.height * zoom).rounded(.down)
        let frame = CGRect(x: (area.minX + (area.width - width) / 2).rounded(), y: (area.minY + (area.height - height) / 2).rounded(),
                           width: width, height: height)
        return (frame, width / canvas.width)
    }

    /// The bar's tooltip and the menu's line.
    var title: String {
        switch self {
        case .fit: T("Fit the pane", "No tamanho do painel")
        case .phone: T("Phone 390 × 844", "Celular 390 × 844")
        case .browser: T("Browser 1920 × 1080", "Navegador 1920 × 1080")
        }
    }

    /// The command that shows it (the bar's buttons run these by id).
    var command: String { "preview.\(rawValue)-size" }
}

/// The preview's view, telling the page when the pane's size changed (the fixed sizes follow it).
/// Before the layout pass, so the page's size is in the pass that places it: set after it, from
/// the stage's frame, the size was the pane's before the resize and the corrected one waited for a
/// second pass that did not always come (the owner's print, 2026-12-09: the 1920 × 1080 page
/// stayed small and off center in a pane that had grown).
final class PreviewRootView: NSView {
    var onLayout: (() -> Void)?

    override func layout() {
        onLayout?()
        super.layout()
    }
}
