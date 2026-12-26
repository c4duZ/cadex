import AppKit

/// The translucent window's glass (appearance.windowOpacity, 2026-11-18) for the pieces that live
/// in windows of their own: ⌘K, the menus, the popovers and the settings window. Under a box's
/// subviews it lays the system's frost and the box's color at the window's opacity, as the main
/// window does; with the window solid it paints the color as it was.
@MainActor
public enum Glass {
    /// The window's opacity while it is translucent; nil when solid (or in high contrast).
    public private(set) static var opacity: CGFloat?
    /// The strong glass (the owner, 2026-11-24, after a fork's screenshot), on whenever the window is
    /// translucent since 2026-11-27 (one glass, the opacity its tint): the wallpaper blurred behind
    /// everything with its shapes, the panes glass boxes of their own, and ⌘K, the menus and the
    /// cards in the same glass. The system's frost alone, the old "normal", read a flat muddy gray.
    public private(set) static var strong = false
    /// appearance.paneBorder "glow": the panes' border in this color with a soft glow (the work
    /// color, else the accent); nil keeps the line.
    public private(set) static var glow: NSColor?

    /// The system's frost for the glass: the strong one darker and cleaner, so the color under it
    /// is the desktop's and the tint's, not the material's own gray.
    public static var material: NSVisualEffectView.Material { strong ? .hudWindow : .underWindowBackground }
    /// The frost's own look: dark under the strong glass whatever the window's, so it never goes
    /// to the light gray the HUD material takes over bright windows (seen in a capture, 2026-11-24).
    public static var frostAppearance: NSAppearance? { strong ? NSAppearance(named: .vibrantDark) : nil }
    /// The tint's alpha over the blur, from the window's opacity: the slider's floor (10%) is the
    /// strong glass as it was (`floorTint`, a dark glass the wallpaper shows through; the fork's
    /// screenshot), and the rest of the slider runs from there to a solid window (the owner,
    /// 2026-11-27: "os 10% do vidro forte sejam os 10% aqui"). The strong glass held 0.62 at every
    /// position before, so the slider changed nothing.
    public static var tint: CGFloat? { opacity.map { 1 - (1 - tint(for: $0)) * (1 - veil) } }
    /// 0.62 until 2026-12-26: the mockup the owner chose came out a tenth lighter than the glass, and
    /// 0.57 is its ground, measured at the same points of their wallpaper.
    static let floorTint: CGFloat = 0.57

    /// The tint for an opacity: 0.1 → `floorTint`, 1 → 1, in a line between.
    public static func tint(for opacity: CGFloat) -> CGFloat {
        let along = min(max((opacity - 0.1) / 0.9, 0), 1)
        return floorTint + (1 - floorTint) * along
    }
    /// More of the theme's ground over the whole window when what is behind asks for it: a light
    /// wallpaper, or another window (GlassGround). The window as one, never a box behind the terminal.
    public private(set) static var veil: CGFloat = 0
    /// Each pane's own ground: none, but over the owner's picture. It was 45% always, a black box
    /// (the owner, 2026-12-26).
    public private(set) static var paneVeil: CGFloat = 0
    public static func set(veil newVeil: CGFloat, pane: CGFloat = 0) {
        guard newVeil != veil || pane != paneVeil else { return }
        veil = newVeil
        paneVeil = pane
        NotificationCenter.default.post(name: DesignTokens.didChange, object: nil)
    }

    /// The tint of a window of its own (settings, updates), over the desktop as the main one: ten
    /// points above the main window's (the owner, 2026-11-24).
    public static var panelTint: CGFloat? { tint.map { min($0 + 0.1, 1) } }

    /// The tint of what floats over the window (⌘K, the menus, the cards, the tips, the sheets): a
    /// step more solid than Cadex itself and no more (the owner, 2026-12-25). Behind it is the
    /// window, which already has its tint: at 10% this much over it makes the window's 57% some 68%.
    /// The window's own tint again, over the frost's gray, read nearly black.
    static let floorOverTint: CGFloat = 0.26
    public static var overTint: CGFloat? {
        opacity.map { floorOverTint + (1 - floorOverTint) * min(max(($0 - 0.1) / 0.9, 0), 1) }
    }

    /// The strong glass's window server blur, only in a window with a title bar: the window server
    /// blurs the window's whole rectangle, and it cuts the corners of a titled window only. A
    /// borderless panel with rounded corners (⌘K, the menus, the popovers, the cards) showed a blurred
    /// square around them (the owner's screenshot, 2026-11-27): they keep the frost, cut to their shape.
    public static func blursWindow(_ window: NSWindow?) -> Bool {
        strong && window?.styleMask.contains(.titled) == true
    }

    /// A mask for a frost in a box with rounded corners: stretched, the corners stay round.
    public static func roundedMask(_ radius: CGFloat) -> NSImage? {
        guard radius > 0 else { return nil }
        let side = radius * 2 + 1
        let mask = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        mask.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        mask.resizingMode = .stretch
        return mask
    }

    /// Set by the app with the window's looks; a change tells the windows that build their
    /// colors once (DesignTokens.didChange).
    public static func set(opacity new: CGFloat?, strong newStrong: Bool = false, glow newGlow: NSColor? = nil) {
        guard new != opacity || newStrong != strong || newGlow != glow else { return }
        opacity = new
        strong = newStrong && new != nil
        glow = newGlow
        NotificationCenter.default.post(name: DesignTokens.didChange, object: nil)
    }

    /// Paints `box` in `color`: solid, or frost with the color at the glass's opacity. The box
    /// must draw nothing of its own but its layer (its subviews go over the frost), and clip to
    /// its corners for the frost to follow them. `within`: the box is over the window's own content
    /// (a sheet) and not in a window of its own, so the frost blurs what the window shows behind it.
    ///
    /// Every surface that floats goes through here (the menus, the cards, the tips, the sheets, ⌘K,
    /// the update window): the sheets, the tips and the link list were solid while the menus were
    /// glass (the owner, 2026-12-25: "a opacidade não se aplica a eles").
    public static func dress(_ box: NSView, _ color: NSColor, within: Bool = false) {
        box.wantsLayer = true
        let pane = box.subviews.first { $0 is GlassPane } as? GlassPane
        guard let opacity else {
            pane?.isHidden = true
            box.layer?.backgroundColor = color.cgColor
            return
        }
        let glass = pane ?? GlassPane(in: box)
        glass.isHidden = false
        glass.within = within
        glass.frost.material = material
        glass.frost.appearance = frostAppearance
        // The strong glass: the window server's blur of the desktop, as the main window's, in a titled
        // window; elsewhere the frost, cut to the box's corners (blursWindow).
        glass.frost.maskImage = roundedMask(box.layer?.cornerRadius ?? 0)
        glass.tint.layer?.cornerRadius = box.layer?.cornerRadius ?? 0
        glass.blurWindow()
        glass.tint.layer?.backgroundColor = color.withAlphaComponent(color.alphaComponent * ((blursWindow(box.window) ? panelTint : overTint) ?? opacity)).cgColor
        box.layer?.backgroundColor = NSColor.clear.cgColor
    }
}

/// The frost and the tint over it, filling the box under everything else.
@MainActor
final class GlassPane: NSView {
    let tint = NSView()
    let frost = ClearFrost()
    /// Over the window's own content (Glass.dress).
    var within = false { didSet { frost.blendingMode = within ? .withinWindow : .behindWindow } }

    init(in box: NSView) {
        super.init(frame: box.bounds)
        autoresizingMask = [.width, .height]
        frost.frame = bounds
        frost.blendingMode = .behindWindow
        frost.material = Glass.material
        frost.state = .active
        frost.autoresizingMask = [.width, .height]
        tint.frame = bounds
        tint.wantsLayer = true
        tint.autoresizingMask = [.width, .height]
        addSubview(frost)
        addSubview(tint)
        box.addSubview(self, positioned: .below, relativeTo: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("GlassPane is created in code") }

    /// The box's window blurred behind under the strong glass (WindowBlur), none otherwise. A window
    /// made deferred (settings, the menus, the cards) has no number until it shows, and the blur set
    /// before was dropped: the settings window showed the terminal behind it sharp (the owner's
    /// screenshot, 2026-11-27). Shown, it has one at once, so the next turns of the loop try again,
    /// for a second at most (the occlusion notice did not come for a window's first showing).
    func blurWindow(tries: Int = 20) {
        guard let window, !within else { return }
        frost.isHidden = Glass.blursWindow(window)
        guard window.windowNumber <= 0 else { return WindowBlur.set(window, radius: Glass.blursWindow(window) && !isHidden ? WindowBlur.strong : 0) }
        guard tries > 0 else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in self?.blurWindow(tries: tries - 1) }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        blurWindow()
    }

    // The box's controls under the pointer, not this.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

/// The system's frost with its blur alone. The material lays a dark gray over the blur, whatever the
/// slider says, and under it the menus and the cards hid the window's glass (the owner, 2026-12-25).
/// The blur is the system's; only the gray layers it puts beside it are hidden, looked for by their
/// kind: on a macOS that builds the material another way, the frost stays as it comes.
@MainActor
final class ClearFrost: NSVisualEffectView {
    override func updateLayer() {
        super.updateLayer()
        clear()
    }

    override func layout() {
        super.layout()
        clear()
    }

    private func clear() {
        guard Glass.strong, let material = layer?.sublayers?.first(where: { $0.sublayers?.contains(where: Self.isBlur) == true }) else { return }
        for part in material.sublayers ?? [] where !Self.isBlur(part) { part.isHidden = true }
    }

    private static func isBlur(_ layer: CALayer) -> Bool { NSStringFromClass(type(of: layer)).contains("Backdrop") }
}
