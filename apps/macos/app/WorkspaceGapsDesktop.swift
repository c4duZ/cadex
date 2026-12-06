import AppKit
import Tabs
import Themes

/// layout.json "gapsShowDesktop" with a translucent window: the desktop shows sharp between the
/// panes, as in Omarchy (the tiling spec, 2026-12-06). The window's frost and tint get a hole over
/// the center; each pane paints its own ground there (PaneChrome, "paneOpacity"), so the gaps are
/// all that is left of the hole. The window server's blur goes with it: it blurs the whole window.
extension WorkspaceView {
    /// Cuts (or closes) the hole over the center in the frost and the tint.
    func cutGapsHole() {
        guard gapsShowDesktop, bounds.width > 0 else {
            frost.maskImage = nil
            glass.layer?.mask = nil
            return
        }
        let hole = contentPanel.frame
        let size = bounds.size
        frost.maskImage = NSImage(size: size, flipped: isFlipped) { rect in
            NSColor.black.setFill()
            rect.fill()
            NSColor.clear.setFill()
            hole.fill(using: .copy)
            return true
        }
        let mask = CAShapeLayer()
        let path = CGMutablePath()
        path.addRect(CGRect(origin: .zero, size: glass.bounds.size))
        path.addRect(convert(hole, to: glass))
        mask.path = path
        mask.fillRule = .evenOdd
        mask.frame = glass.bounds
        glass.layer?.mask = mask
    }

    override func layout() {
        super.layout()
        // The setting read again (layout.json changed) or the center moved: the hole follows.
        let wanted = isTranslucent && TabsController.gapsShowDesktop
        if wanted != gapsShowDesktop { return apply(ThemeStore.shared.current) }
        cutGapsHole()
    }
}
