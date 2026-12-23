import AppKit

public extension DesignTokens {
    /// The ink that reads best on `fill`: the theme's text, or the one it uses over a light fill. An
    /// avatar's letters were always the light text, 1.55:1 over a project's light blue (measured on the
    /// owner's print, 2026-12-23).
    static func ink(on fill: NSColor) -> NSColor {
        [Color.textPrimary, Color.textOnLight].max { contrast($0, fill) < contrast($1, fill) } ?? Color.textPrimary
    }

    /// A project's avatar, the same in the sidebar, the top bar and the place's menu: its color and the
    /// letters' over it. Without a color of its own, line.control; under a translucent window that gray
    /// is the ground's and the square vanished (seen off screen, 2026-12-23), so there it is the text's
    /// color made thin.
    static func avatar(_ tint: NSColor?) -> (fill: NSColor, ink: NSColor) {
        if let tint { return (tint, ink(on: tint)) }
        let glass = Color.bgSidebar.alphaComponent < 1
        return (glass ? Color.textPrimary.withAlphaComponent(Opacity.veilPress) : Color.lineControl, Color.textPrimary)
    }

    /// `color` as it reads on `ground`: as it is at 4.5:1 or more, else taken toward the text's color only
    /// as far as it needs. The green and red of the lines were 3.4:1 on a card in a light theme (2026-12-23).
    static func readable(_ color: NSColor, on ground: NSColor, at least: CGFloat = 4.5) -> NSColor {
        let solid = Self.solid(ground)
        guard contrast(color, solid) < least, let base = color.usingColorSpace(.sRGB) else { return color }
        let steps = 20
        for step in 1...steps {
            guard let mixed = base.blended(withFraction: CGFloat(step) / CGFloat(steps), of: Color.textPrimary) else { break }
            if contrast(mixed, solid) >= least { return mixed }
        }
        return Color.textPrimary
    }

    /// WCAG's contrast between two solid colors, from 1 to 21.
    static func contrast(_ a: NSColor, _ b: NSColor) -> CGFloat {
        let (x, y) = (luminance(a), luminance(b))
        return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }

    private static func luminance(_ color: NSColor) -> CGFloat {
        guard let c = color.usingColorSpace(.sRGB) else { return 0 }
        func linear(_ v: CGFloat) -> CGFloat { v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(c.redComponent) + 0.7152 * linear(c.greenComponent) + 0.0722 * linear(c.blueComponent)
    }
}
