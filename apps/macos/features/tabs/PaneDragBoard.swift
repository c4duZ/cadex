import AppKit
import UILooks

/// What a tab shows while a pane is dragged by its header: every pane as an
/// empty box with only its header, gliding live to where it would be (the
/// owner's idea, 2026-10-22). The boxes have the panes' own ground and line,
/// over the window as it is: they were opaque over a ground 55 % black, from
/// before the glass (the owner, 2026-12-25: "devia ficar com uma cor normal").
/// The real panes are out of sight (PaneLayoutView) and untouched, so no
/// terminal is resized until the drop. The dragged pane's box is faded.
@MainActor
final class PaneDragBoard: NSView {
    private var windows: [Int: CALayer] = [:]
    private let dragged: Int

    init(frame: NSRect, frames: [Int: CGRect], infos: [Int: PaneHeaderView.Info], dragged: Int, style: TabBarView.Style) {
        self.dragged = dragged
        super.init(frame: frame)
        wantsLayer = true
        for (id, frame) in frames {
            let window = Self.window(infos[id], style: style, dragged: id == dragged)
            window.frame = frame
            Self.place(window)
            layer?.addSublayer(window)
            windows[id] = window
        }
        alphaValue = 0
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.12
            animator().alphaValue = 1
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("PaneDragBoard is created in code") }

    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// The windows glide to `frames`, overshooting a little (0.3 s).
    func show(_ frames: [Int: CGRect]) {
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.3)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(controlPoints: 0.34, 1.3, 0.64, 1))
        for (id, window) in windows {
            if let frame = frames[id] {
                window.frame = frame
                Self.place(window)
            }
        }
        CATransaction.commit()
    }

    /// Fades out, then leaves.
    func dismiss() {
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.14
            animator().alphaValue = 0
        }, completionHandler: { [weak self] in self?.removeFromSuperview() })
    }

    /// As the real header, so the name stays where it was when the drag begins.
    private static var headerHeight: CGFloat { PaneHeaderView.height }

    /// A box: a rounded body, a header strip with the icon's
    /// place and the name.
    private static func window(_ info: PaneHeaderView.Info?, style: TabBarView.Style, dragged: Bool) -> CALayer {
        let window = CALayer()
        window.backgroundColor = PaneChrome.fill(lit: true, look: PaneLookFile.current).cgColor
        window.cornerRadius = UILooks.pt(DesignTokens.Pane.radius)
        window.masksToBounds = true
        window.borderWidth = DesignTokens.Stroke.hairline
        window.borderColor = DesignTokens.Pane.Idle.border.cgColor
        // The dragged one just fades: no accent outline over it (the owner, 2026-10-22).
        window.opacity = dragged ? 0.55 : 1
        let strip = CALayer()
        strip.name = "strip"
        strip.backgroundColor = style.text.withAlphaComponent(0.05).cgColor
        window.addSublayer(strip)
        let title = CATextLayer()
        title.name = "title"
        title.string = info?.title ?? ""
        title.font = UILooks.font(12, weight: .medium)
        title.fontSize = UILooks.pt(12)
        title.foregroundColor = (dragged ? style.text : style.secondaryText).cgColor
        title.truncationMode = .end
        title.contentsScale = NSScreen.main?.backingScaleFactor ?? 2
        window.addSublayer(title)
        return window
    }

    /// The strip and the name follow the window's size.
    private static func place(_ window: CALayer) {
        let bounds = window.bounds
        for layer in window.sublayers ?? [] {
            switch layer.name {
            case "strip": layer.frame = CGRect(x: 0, y: 0, width: bounds.width, height: headerHeight)
            case "title": layer.frame = CGRect(x: 12, y: (headerHeight - UILooks.pt(16)) / 2, width: max(bounds.width - 24, 0), height: UILooks.pt(16))
            default: break
            }
        }
    }
}
