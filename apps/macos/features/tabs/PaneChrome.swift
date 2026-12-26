import AppKit
import UILooks

/// The box of each pane (components.pane; plan 28 phase B; the mosaic, 2026-12-06): rounded, with
/// its line; the focused pane with a thin line in the accent (PaneLook), the others a shade darker. Layers under the panes, so the terminal
/// draws on top as before. Reads the tokens at each layout, so a theme change reaches it.
@MainActor
final class PaneChrome {
    typealias P = DesignTokens.Pane
    private var boxes: [Int: (box: CALayer, halo: CALayer)] = [:]
    private var animated = false
    private weak var host: CALayer?

    init(host: CALayer?) {
        self.host = host
    }

    /// One box per frame; the focused one lit (every pane looks focused when there is one).
    /// `animated`: the tree changed (a split, a close, a swap), and the boxes glide on a spring to
    /// their places; a window resized or a divider dragged moves them at once.
    /// `flush`: a pane alone, edge to edge, with no corners and no line.
    func place(_ frames: [Int: CGRect], focused: Int?, animated: Bool = false, flush: Bool = false) {
        self.animated = animated
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        for (id, layers) in boxes where frames[id] == nil {
            layers.box.removeFromSuperlayer()
            layers.halo.removeFromSuperlayer()
            boxes[id] = nil
        }
        let radius = flush ? 0 : UILooks.pt(P.radius)
        let look = PaneLookFile.current
        for (id, frame) in frames {
            let made = boxes[id] == nil
            let layers = boxes[id] ?? make()
            boxes[id] = layers
            let lit = id == focused || frames.count == 1
            let marked = id == focused && frames.count > 1
            move(layers, to: frame, appearing: made && frames.count > 1)
            layers.box.cornerRadius = radius
            layers.box.backgroundColor = Self.fill(lit: lit, look: look).cgColor
            if let glow = Glass.glow {
                place(glow: glow, layers, frame: frame, radius: radius, lit: lit)
                continue
            }
            // A quiet line on the focused pane (layout.json focusLine, focusColor, focusOpacity): at
            // full strength it shouted, so the contrast comes from the others receding (restAlpha).
            let color = look.focusColor ?? DesignTokens.Color.accentLink
            layers.box.borderWidth = flush ? 0 : marked ? UILooks.pt(look.focusLine) : DesignTokens.Stroke.hairline
            layers.box.borderColor = (marked ? color.withAlphaComponent(look.focusOpacity) : P.Idle.border).cgColor
            layers.halo.isHidden = true
            layers.halo.shadowOpacity = 0
        }
    }

    /// The box's ground: the tokens', or under the glass only the veil the wallpaper asks for
    /// (Glass.paneVeil): what tells the panes apart there is their light line. A darker glass of
    /// their own (2026-11-24) was a black box behind the text (the owner, 2026-12-26).
    static func fill(lit: Bool, look: PaneLook) -> NSColor {
        // The desktop in the gaps (layout.json gapsShowDesktop): each pane its own ground, the
        // theme's at paneOpacity, as in Omarchy.
        if look.gapsShowDesktop, Glass.opacity != nil { return DesignTokens.solid(P.Focused.bg).withAlphaComponent(look.paneOpacity) }
        guard Glass.strong else { return lit ? P.Focused.bg : P.Idle.bg }
        return DesignTokens.solid(lit ? P.Focused.bg : P.Idle.bg).withAlphaComponent(Glass.paneVeil)
    }

    /// appearance.paneBorder "glow": the border a ring in the glow's color with a soft light around
    /// it, strong on the focused pane and faint on the others; the box's own line goes.
    private func place(glow: NSColor, _ layers: (box: CALayer, halo: CALayer), frame: CGRect, radius: CGFloat, lit: Bool) {
        layers.box.borderWidth = 0
        layers.halo.isHidden = false
        layers.halo.frame = frame
        layers.halo.cornerRadius = radius
        layers.halo.borderWidth = UILooks.pt(lit ? 2 : 1)
        layers.halo.borderColor = glow.withAlphaComponent(lit ? 1 : 0.45).cgColor
        // Without a ground the shadow follows the ring alone: light inside and outside its line.
        layers.halo.shadowColor = glow.cgColor
        layers.halo.shadowOffset = .zero
        layers.halo.shadowRadius = UILooks.pt(lit ? 12 : 7)
        layers.halo.shadowOpacity = lit ? 1 : 0.45
    }

    /// The box (and its halo) to `frame`; on a change of the tree, on a spring from where it was,
    /// and a new box grows in from 92 % and transparent (the tiling spec's Hyprland feel). Only the
    /// boxes move: a terminal resized at every frame of the spring would resize its shell each time.
    private func move(_ layers: (box: CALayer, halo: CALayer), to frame: CGRect, appearing: Bool) {
        let from = layers.box.frame
        layers.box.frame = frame
        layers.halo.frame = frame
        guard animated else { return }
        if appearing {
            for layer in [layers.box, layers.halo] {
                layer.add(Self.spring("transform.scale", from: 0.92, to: 1), forKey: "grow")
                layer.add(Self.spring("opacity", from: 0, to: 1), forKey: "fade")
            }
        } else if from != frame, from.width > 0 {
            for layer in [layers.box, layers.halo] {
                layer.add(Self.spring("position", from: NSValue(point: CGPoint(x: from.midX, y: from.midY)),
                                      to: NSValue(point: CGPoint(x: frame.midX, y: frame.midY))), forKey: "glide")
                layer.add(Self.spring("bounds.size", from: NSValue(size: from.size), to: NSValue(size: frame.size)), forKey: "size")
            }
        }
    }

    /// SwiftUI's spring(response: 0.38, dampingFraction: 0.82) as Core Animation numbers: stiffness
    /// (2π / response)², damping 4π · fraction / response, mass 1.
    static func spring(_ path: String, from: Any, to: Any) -> CASpringAnimation {
        let response = 0.38, fraction = 0.82
        let spring = CASpringAnimation(keyPath: path)
        spring.mass = 1
        spring.stiffness = pow(2 * .pi / response, 2)
        spring.damping = 4 * .pi * fraction / response
        spring.fromValue = from
        spring.toValue = to
        spring.duration = spring.settlingDuration
        return spring
    }

    private func make() -> (box: CALayer, halo: CALayer) {
        let halo = CALayer()
        let box = CALayer()
        host?.insertSublayer(halo, at: 0)
        host?.insertSublayer(box, above: halo)
        return (box, halo)
    }
}
