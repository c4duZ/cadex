import AppKit
import Strings
import UILooks

/// "Hold ⌘Q to quit" over the middle of the window, a line filling while the keys are down. Never
/// takes the mouse or the keyboard.
@MainActor
final class HoldToQuitPanel {
    /// How long it stays after a tap, for the words to be read.
    static let linger: TimeInterval = 0.7
    private var panel: NSPanel?
    private var closing: Timer?

    func show(keys: String, seconds: TimeInterval) {
        close()
        let box = HoldToQuitView(text: T("Hold \(keys) to quit", "Segure \(keys) para sair"))
        let size = box.fittingSize
        let panel = NSPanel(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .popUpMenu
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.fullScreenAuxiliary, .moveToActiveSpace, .transient, .ignoresCycle]
        panel.contentView = box
        let around = (NSApp.keyWindow ?? NSApp.mainWindow)?.frame ?? NSScreen.main?.visibleFrame ?? .zero
        panel.setFrameOrigin(NSPoint(x: (around.midX - size.width / 2).rounded(), y: (around.midY - size.height / 2).rounded()))
        panel.orderFrontRegardless()
        box.fill(in: seconds)
        self.panel = panel
        NSAccessibility.post(element: panel, notification: .announcementRequested,
                             userInfo: [.announcement: box.text, .priority: NSAccessibilityPriorityLevel.high.rawValue])
    }

    func letGo() {
        guard let panel else { return }
        (panel.contentView as? HoldToQuitView)?.empty()
        let timer = Timer(timeInterval: Self.linger, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.close() }
        }
        RunLoop.main.add(timer, forMode: .common)
        closing = timer
    }

    private func close() {
        closing?.invalidate()
        closing = nil
        panel?.orderOut(nil)
        panel = nil
    }
}

final class HoldToQuitView: NSView {
    let text: String
    private let track = NSView()
    private let bar = CALayer()

    init(text: String) {
        self.text = text
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = UILooks.pt(12)
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        layer?.borderWidth = DesignTokens.Stroke.hairline
        layer?.borderColor = DesignTokens.Color.lineControl.cgColor
        Glass.dress(self, DesignTokens.Popover.bg)
        let label = NSTextField(labelWithString: text)
        label.font = UILooks.font(16, weight: .medium)
        label.textColor = DesignTokens.Color.textPrimary
        track.wantsLayer = true
        track.layer?.cornerRadius = UILooks.pt(1.5)
        track.layer?.masksToBounds = true
        track.layer?.backgroundColor = DesignTokens.Color.lineControl.cgColor
        bar.backgroundColor = DesignTokens.Color.textPrimary.cgColor
        bar.anchorPoint = .zero
        track.layer?.addSublayer(bar)
        for view in [label, track] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        let side = UILooks.pt(24), edge = UILooks.pt(18)
        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: topAnchor, constant: edge),
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: side),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -side),
            track.topAnchor.constraint(equalTo: label.bottomAnchor, constant: UILooks.pt(12)),
            track.leadingAnchor.constraint(equalTo: label.leadingAnchor),
            track.trailingAnchor.constraint(equalTo: label.trailingAnchor),
            track.heightAnchor.constraint(equalToConstant: UILooks.pt(3)),
            track.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -edge),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("HoldToQuitView is created in code") }

    func fill(in seconds: TimeInterval) {
        layoutSubtreeIfNeeded()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        bar.frame = track.bounds
        CATransaction.commit()
        let grow = CABasicAnimation(keyPath: "transform.scale.x")
        grow.fromValue = 0
        grow.toValue = 1
        grow.duration = seconds
        bar.add(grow, forKey: "fill")
    }

    func empty() {
        bar.removeAnimation(forKey: "fill")
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        bar.isHidden = true
        CATransaction.commit()
    }
}
