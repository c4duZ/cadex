import AppKit
import Icons
import Strings

/// The page's size in the preview (docs/spec/preview.md, Tamanhos; the owner, 2026-12-08): the
/// pane's ("fit", the size the window gives), a phone's (390 × 844) or a browser's (1920 × 1080).
/// The two fixed ones keep their size whatever the pane: the page lays out at that size, drawn
/// smaller to fit when the pane is smaller (PreviewCanvas, so the page still sees 1920 CSS pixels),
/// and centered with bars around it, never grown.
public enum PreviewSize: String, CaseIterable, Sendable {
    case fit, phone, browser

    /// The size new previews open with (preview.defaultSize, set by the app).
    @MainActor public static var defaultSize = PreviewSize.fit

    /// The browser size's screen (preview.browserSize, set by the app; 1920 × 1080 by default).
    @MainActor public static var browserScreen = CGSize(width: 1920, height: 1080) // token-exempt: a Full HD screen, not a design value
    /// The phone size's screen (preview.phoneSize, set by the app; 390 × 844 by default).
    @MainActor public static var phoneScreen = CGSize(width: 390, height: 844) // token-exempt: the iPhone's screen in points, not a design value
    /// A screen the owner picked in the bar's right-click menu; the app keeps it as the setting.
    @MainActor public static var onScreenChosen: ((PreviewSize, CGSize) -> Void)?

    /// The screens the right-click menus offer (the owner, 2026-12-15), each with its name and the
    /// Phosphor glyph of the device (laptop, monitor, the wide screen, tablet, phone).
    static let browserScreens: [(String, CGSize, Icon)] = [
        ("Notebook", CGSize(width: 1280, height: 800), .laptop), ("MacBook Air 13\"", CGSize(width: 1440, height: 900), .laptop), // token-exempt: screens
        ("MacBook Air 15\"", CGSize(width: 1512, height: 982), .laptop), ("Full HD", CGSize(width: 1920, height: 1080), .monitor), // token-exempt: screens
        ("2K", CGSize(width: 2560, height: 1440), .desktop), ("Ultrawide", CGSize(width: 3440, height: 1440), .televisionSimple), // token-exempt: screens
        ("Tablet", CGSize(width: 820, height: 1180), .deviceTablet), // token-exempt: a tablet's screen
    ]
    static let phoneScreens: [(String, CGSize, Icon)] = [
        ("iPhone", CGSize(width: 390, height: 844), .deviceMobile), ("iPhone Pro Max", CGSize(width: 430, height: 932), .deviceMobile), // token-exempt: phones
        ("iPhone SE", CGSize(width: 375, height: 667), .deviceMobile), ("Android", CGSize(width: 412, height: 915), .deviceMobile), // token-exempt: phones
    ]

    /// The page's own size in CSS pixels; nil: the pane's.
    @MainActor var canvas: CGSize? {
        switch self {
        case .fit: nil
        case .phone: Self.phoneScreen
        case .browser: Self.browserScreen
        }
    }

    /// Where the page goes in `area` and its zoom: the canvas shrunk to fit (never grown) and
    /// centered; the whole area at zoom 1 for fit. Rounded to whole points, so the page is sharp.
    @MainActor func place(in area: CGRect) -> (frame: CGRect, zoom: CGFloat) { Self.place(canvas, in: area) }

    /// Where a page of `canvas` goes in `area` (nil: the whole area at zoom 1).
    static func place(_ canvas: CGSize?, in area: CGRect) -> (frame: CGRect, zoom: CGFloat) {
        guard let canvas, area.width > 0, area.height > 0 else { return (area, 1) }
        let zoom = min(1, area.width / canvas.width, area.height / canvas.height)
        let width = (canvas.width * zoom).rounded(.down), height = (canvas.height * zoom).rounded(.down)
        let frame = CGRect(x: (area.minX + (area.width - width) / 2).rounded(), y: (area.minY + (area.height - height) / 2).rounded(),
                           width: width, height: height)
        return (frame, width / canvas.width)
    }

    /// The bar's tooltip and the menu's line.
    @MainActor var title: String {
        let browser = "\(Int(Self.browserScreen.width)) × \(Int(Self.browserScreen.height))"
        let phone = "\(Int(Self.phoneScreen.width)) × \(Int(Self.phoneScreen.height))"
        let more = T(" · right-click for other sizes", " · clique direito para outros tamanhos")
        switch self {
        case .fit: return T("Fit the pane", "No tamanho do painel")
        case .phone: return T("Phone ", "Celular ") + phone + more
        case .browser: return T("Browser ", "Navegador ") + browser + more
        }
    }

    /// "1440x900" (or with ×) as a screen, from a small phone's to an 8K screen's; nil otherwise.
    /// Any screen the agent wants to check a layout on (browser_resize; the owner, 2026-12-14).
    static func screen(_ text: String) -> CGSize? {
        let parts = text.lowercased().replacingOccurrences(of: "×", with: "x").split(separator: "x")
            .map { $0.trimmingCharacters(in: .whitespaces) }
        guard parts.count == 2, let width = Int(parts[0]), let height = Int(parts[1]),
              (320...7680).contains(width), (240...4320).contains(height) else { return nil }
        return CGSize(width: width, height: height)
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

/// The page's room in the preview, holding the web view. At a fixed size the web view really is
/// that size (1920 × 1080 points) and the canvas only draws it smaller, as its bounds are the page's
/// size and its frame what the pane has: the page sees a 24-inch screen at the display's own pixel
/// ratio. Shrunk by the page's zoom instead, it saw devicePixelRatio 0.57 and drew as on a low
/// resolution screen, smaller images and blurred canvases (the owner, 2026-12-14; measured: zoom
/// 0.57 gave devicePixelRatio 0.57, the canvas 1, both with innerWidth 1920). Clicks go through
/// AppKit's conversion; the views over the page multiply web view points by `scale`.
final class PreviewCanvas: NSView {
    let web: NSView
    /// The page's size in points; nil: the canvas's own size (the pane's, scale 1).
    var canvas: CGSize? { didSet { if canvas != oldValue { fitBounds() } } }

    init(_ web: NSView) {
        self.web = web
        super.init(frame: .zero)
        addSubview(web)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("PreviewCanvas is created in code") }

    override var isFlipped: Bool { true }

    /// Web view points to the canvas's frame points (the views over the page are its size).
    var scale: CGFloat { bounds.width > 0 ? frame.width / bounds.width : 1 }

    /// Back in a window the owner sees (its tab shown again, or given back by the backstage): the
    /// web view's size nudged by a point and put back on the next turn, so WebKit lays the page out
    /// and draws a new frame. A page hidden for a while came back black, at 1920 × 1080, and stayed
    /// so until the agent's next request or a size change, both of which make WebKit draw (the
    /// owner, 2026-12-14; nothing else in the frame changed, so nothing asked for a frame).
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard let window, !PreviewBackstage.isBackstage(window), web.frame.height > 1 else { return }
        let page = web.frame
        web.frame.size.height = page.height - 1
        DispatchQueue.main.async { [weak self] in
            guard let self, self.web.frame.size.height == page.height - 1 else { return }
            self.web.frame = page
        }
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        fitBounds()
    }

    private func fitBounds() {
        let size = canvas ?? frame.size
        if bounds.size != size { bounds = NSRect(origin: .zero, size: size) }
        // The size itself, not the bounds read back: scaled, AppKit gave 1920.0000000000002.
        let page = NSRect(origin: .zero, size: size)
        if web.frame != page { web.frame = page }
    }
}
