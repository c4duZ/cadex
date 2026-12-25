import AppKit
import UILooks

/// The page's two ways to see the same work.
public enum BotView: String, Sendable { case list, timeline }

/// "Lista | Linha do tempo", drawn as the sidebar's "Trabalho | Arquivos".
@MainActor
final class BotSwitch: NSView {
    typealias S = DesignTokens.WorkSidebar.Switch
    private let press: () -> Void
    private var options: [(view: BotView, label: NSTextField, box: NSView)] = []

    /// `press`: the word that is not lit was clicked.
    init(press: @escaping () -> Void) {
        self.press = press
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = UILooks.pt(S.radius)
        layer?.backgroundColor = LineLook.veil(DesignTokens.Opacity.veilTrack).cgColor
        for (view, title) in [(BotView.list, "Lista"), (.timeline, "Linha do tempo")] {
            let label = LineLook.label(UILooks.font(S.Option.fontSize)), box = NSView()
            label.stringValue = title
            label.alignment = .center
            box.wantsLayer = true
            box.layer?.cornerRadius = UILooks.pt(S.Option.radius)
            box.addSubview(label)
            addSubview(box)
            options.append((view, label, box))
        }
        translatesAutoresizingMaskIntoConstraints = false
        widthAnchor.constraint(equalToConstant: UILooks.pt(BotLook.switchWidth)).isActive = true
        heightAnchor.constraint(equalToConstant: UILooks.rowHeight(S.Option.height) + UILooks.pt(S.padding) * 2).isActive = true
        setAccessibilityElement(true)
        setAccessibilityRole(.radioGroup)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("BotSwitch is created in code") }

    private(set) var chosen: BotView = .timeline
    func select(_ view: BotView) {
        chosen = view
        for option in options {
            let on = option.view == view
            option.label.font = UILooks.font(S.Option.fontSize, weight: on ? S.On.weight : S.Option.weight)
            option.label.textColor = on ? S.On.color : LineLook.soft
            option.box.layer?.backgroundColor = on ? LineLook.veil(DesignTokens.Opacity.veilPress).cgColor : nil
        }
        setAccessibilityLabel("Lista ou linha do tempo")
        setAccessibilityValue(options.first { $0.view == view }?.label.stringValue)
    }

    override func layout() {
        super.layout()
        let pad = UILooks.pt(S.padding), gap = UILooks.pt(S.gap), width = (bounds.width - pad * 2 - gap) / 2
        for (index, option) in options.enumerated() {
            option.box.frame = NSRect(x: pad + CGFloat(index) * (width + gap), y: pad, width: width, height: bounds.height - pad * 2)
            let tall = ceil(option.label.intrinsicContentSize.height)
            option.label.frame = NSRect(x: 0, y: (option.box.bounds.height - tall) / 2, width: width, height: tall)
        }
    }

    override var mouseDownCanMoveWindow: Bool { false }
    override func hitTest(_ point: NSPoint) -> NSView? { frame.contains(point) ? self : nil }
    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        guard bounds.contains(point), (point.x < bounds.midX ? BotView.list : .timeline) != chosen else { return }
        press()
    }
    override func accessibilityPerformPress() -> Bool { press(); return true }
}
