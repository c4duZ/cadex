import AppKit
import Icons
import Menus
import Strings
import UILooks

/// The preview's bar as the PreviewOne and PreviewMany mockups draw it (plan 28 phase E;
/// components.preview): it is the pane's header (the pane draws no other), 40 pt with its line,
/// back, forward and reload small and dim, the address in its box with the page's dot (green
/// loaded, gray loading, red failed), "Pick element" in blue, and the page's sizes (desktop, phone).
@MainActor
enum PreviewBar {
    typealias B = DesignTokens.Preview

    /// A small dim icon button of the bar.
    static func icon(_ icon: Icon, _ tip: String) -> NSButton {
        let button = NSButton(image: icon.image(size: UILooks.pt(B.Url.dot * 2)), target: nil, action: nil)
        // No title: NSButton(image:) carries "Button", which macOS 27 draws truncated over the
        // glyph ("B‹." in the bar, the owner 2026-12-03).
        button.title = ""
        button.imagePosition = .imageOnly
        button.isBordered = false
        button.contentTintColor = DesignTokens.Color.textTertiary
        HoverTip.attach(tip, to: button)
        button.widthAnchor.constraint(equalToConstant: UILooks.pt(B.Url.height - B.Url.dot)).isActive = true
        return button
    }

    /// The address in its box, the page's dot before it.
    static func urlBox(_ field: NSTextField, dot: NSView, tag: NSTextField) -> NSView {
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = UILooks.font(B.Url.fontSize)
        field.textColor = B.Url.color
        field.setContentHuggingPriority(.init(1), for: .horizontal)
        dot.wantsLayer = true
        dot.layer?.cornerRadius = UILooks.pt(B.Url.dot) / 2
        dot.widthAnchor.constraint(equalToConstant: UILooks.pt(B.Url.dot)).isActive = true
        dot.heightAnchor.constraint(equalToConstant: UILooks.pt(B.Url.dot)).isActive = true
        tag.font = UILooks.font(B.Url.fontSize)
        tag.textColor = DesignTokens.Color.textTertiary
        tag.isHidden = true
        tag.setContentCompressionResistancePriority(.required, for: .horizontal)
        let box = NSStackView(views: [dot, field, tag])
        box.spacing = UILooks.pt(B.Bar.gap)
        box.edgeInsets = NSEdgeInsets(top: 0, left: UILooks.pt(B.Bar.padding.left), bottom: 0, right: UILooks.pt(B.Bar.padding.right))
        box.wantsLayer = true
        box.layer?.cornerRadius = UILooks.pt(B.Url.radius)
        box.layer?.backgroundColor = B.Url.bg.cgColor
        box.layer?.borderColor = B.Url.border.cgColor
        box.layer?.borderWidth = DesignTokens.Stroke.hairline
        box.heightAnchor.constraint(equalToConstant: UILooks.pt(B.Url.height)).isActive = true
        // A stack's own hugging, not the view's: the box takes the bar's free room (it hugged
        // "http://", 2026-11-17).
        box.setHuggingPriority(.init(1), for: .horizontal)
        box.setContentHuggingPriority(.init(1), for: .horizontal)
        return box
    }

    /// "Pick element": the blue chip; lit (the stronger fill) while picking. The glyph and the words
    /// together in the middle: the glyph sat on the chip's left edge and the words off center. With
    /// no page, gray words and no fill: the blue chip dimmed read as a smudge (the owner, 2026-11-18).
    /// `compact`: the glyph alone, the first thing a narrow bar gives up (PreviewBarFit).
    static func pickChip(_ button: NSButton, picking: Bool, available: Bool = true, compact: Bool = false) {
        typealias P = B.Pick
        let color = available ? P.color : DesignTokens.Color.textTertiary
        button.isBordered = false
        button.wantsLayer = true
        let glyph = Icon.crosshair.image(size: UILooks.pt(P.fontSize))
        button.image = glyph
        button.imagePosition = compact ? .imageOnly : .imageLeading
        button.imageHugsTitle = true
        button.alignment = .center
        button.contentTintColor = color
        button.attributedTitle = pickTitle(compact: compact, color: color)
        button.layer?.cornerRadius = UILooks.pt(P.radius)
        button.layer?.backgroundColor = available ? (picking ? P.color.withAlphaComponent(0.28) : P.bg).cgColor : nil
        let width = pickWidth(compact: compact)
        if let old = button.constraints.first(where: { $0.firstAttribute == .width }) { old.constant = width } else {
            button.widthAnchor.constraint(equalToConstant: width).isActive = true
        }
        // Once: each restyle (picking on and off) added another.
        if !button.constraints.contains(where: { $0.firstAttribute == .height }) {
            button.heightAnchor.constraint(equalToConstant: UILooks.pt(B.Url.height)).isActive = true
        }
    }

    static func pickTitle(compact: Bool, color: NSColor = B.Pick.color) -> NSAttributedString {
        NSAttributedString(string: compact ? "" : " " + T("Pick element", "Escolher elemento"), attributes: [
            .font: UILooks.font(B.Pick.fontSize, weight: B.Pick.weight), .foregroundColor: color,
        ])
    }

    /// The chip's width with its words or without (the glyph and the padding).
    static func pickWidth(compact: Bool) -> CGFloat {
        let glyph = UILooks.pt(B.Pick.fontSize)
        return (glyph + pickTitle(compact: compact).size().width + UILooks.pt(B.Pick.padding.left + B.Pick.padding.right)).rounded(.up)
    }

    /// The page's dot: what the page is doing.
    static func dotColor(loading: Bool, failed: Bool) -> NSColor {
        failed ? DesignTokens.Color.stateFailed : loading ? DesignTokens.Color.stateIdle : DesignTokens.Color.stateDone
    }

}

extension PreviewDocument {
    /// The bar, the progress line and the page; the bar is the pane's header (no other is drawn).
    func layoutBar() {
        let reload = PreviewBar.icon(.arrowClockwise, T("Reload", "Recarregar"))
        for (button, selector) in [(back, #selector(backPressed)), (forward, #selector(forwardPressed)),
                                   (reload, #selector(reloadPressed)), (pick, #selector(pickPressed)),
                                   (browser, #selector(browserPressed)), (phone, #selector(phonePressed)),
                                   (more, #selector(morePressed))] {
            button.target = self
            button.action = selector
        }
        back.isEnabled = false
        forward.isEnabled = false
        address.delegate = self
        // Dim, and plainly a hint: "http://localhost:3000" read as the page's address (2026-11-18).
        address.placeholderAttributedString = NSAttributedString(string: T("Address or localhost:port", "Endereço ou localhost:porta"), attributes: [
            .font: UILooks.font(PreviewBar.B.Url.fontSize), .foregroundColor: DesignTokens.Color.textTertiary,
        ])
        PreviewBar.pickChip(pick, picking: false)
        progress.style = .bar
        progress.isIndeterminate = false
        progress.controlSize = .small
        progress.isHidden = true
        let bar = PreviewBarStack(views: [back, forward, reload, PreviewBar.urlBox(address, dot: dot, tag: screenTag), pick] + tools + [more])
        more.isHidden = true
        bar.onWidth = { [weak self] width in self?.fitBar(width) }
        bar.spacing = UILooks.pt(PreviewBar.B.Bar.gap)
        // .fill: the address box takes the room left (gravity areas kept every piece at its size).
        bar.distribution = .fill
        bar.edgeInsets = NSEdgeInsets(top: 0, left: UILooks.pt(PreviewBar.B.Bar.padding.left), bottom: 0,
                                      right: UILooks.pt(PreviewBar.B.Bar.padding.right))
        let line = NSView()
        line.wantsLayer = true
        line.layer?.backgroundColor = PreviewBar.B.Bar.borderBottom.cgColor
        for v in [bar, line, progress, canvas, overlay, start] as [NSView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(v)
        }
        view.addLayoutGuide(stage)
        sizes = ([canvas.leadingAnchor.constraint(equalTo: stage.leadingAnchor), canvas.trailingAnchor.constraint(equalTo: stage.trailingAnchor),
                  canvas.topAnchor.constraint(equalTo: stage.topAnchor), canvas.bottomAnchor.constraint(equalTo: stage.bottomAnchor)],
                 [canvas.centerXAnchor.constraint(equalTo: stage.centerXAnchor), canvas.centerYAnchor.constraint(equalTo: stage.centerYAnchor),
                  canvas.widthAnchor.constraint(equalToConstant: 0), canvas.heightAnchor.constraint(equalToConstant: 0)])
        (view as? PreviewRootView)?.onLayout = { [weak self] in self?.fitPage() }
        NSLayoutConstraint.activate([
            bar.topAnchor.constraint(equalTo: view.topAnchor),
            bar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            bar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            bar.heightAnchor.constraint(equalToConstant: UILooks.rowHeight(PreviewBar.B.Bar.height)),
            line.topAnchor.constraint(equalTo: bar.bottomAnchor),
            line.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            line.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            line.heightAnchor.constraint(equalToConstant: DesignTokens.Stroke.hairline),
            progress.topAnchor.constraint(equalTo: line.bottomAnchor),
            progress.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            progress.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            progress.heightAnchor.constraint(equalToConstant: DesignTokens.Stroke.glyph),
            stage.topAnchor.constraint(equalTo: progress.bottomAnchor),
            stage.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            stage.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            stage.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            overlay.topAnchor.constraint(equalTo: canvas.topAnchor),
            overlay.leadingAnchor.constraint(equalTo: canvas.leadingAnchor),
            overlay.trailingAnchor.constraint(equalTo: canvas.trailingAnchor),
            overlay.bottomAnchor.constraint(equalTo: canvas.bottomAnchor),
            start.topAnchor.constraint(equalTo: stage.topAnchor), start.bottomAnchor.constraint(equalTo: stage.bottomAnchor),
            start.leadingAnchor.constraint(equalTo: view.leadingAnchor), start.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        ])
        showSize()
        showDot(loading: false, failed: false)
    }

    /// The page at its size: filling the pane, or fixed in its middle (PreviewSize). The toggle
    /// that is on is lit.
    func showSize() {
        let fixed = pageCanvas != nil
        NSLayoutConstraint.deactivate(fixed ? sizes.fill : sizes.fixed)
        NSLayoutConstraint.activate(fixed ? sizes.fixed : sizes.fill)
        browser.contentTintColor = size == .browser && screen == nil ? DesignTokens.Color.textPrimary : DesignTokens.Color.textTertiary
        phone.contentTintColor = size == .phone && screen == nil ? DesignTokens.Color.textPrimary : DesignTokens.Color.textTertiary
        screenTag.stringValue = screen.map { "\(Int($0.width)) × \(Int($0.height))" } ?? ""
        screenTag.isHidden = screen == nil
        fitPage()
        view.needsLayout = true
    }

    /// A fixed size follows the pane: the page at its own size in the canvas, drawn shrunk to fit
    /// the pane (a 1920 page in a 900 pt pane is a 1920 pt web view, PreviewCanvas). At each layout.
    func fitPage() {
        // The stage is the view under the bar, its line and the progress line (layoutBar), from the
        // view's own bounds: the stage's frame is only set by the layout pass this runs before.
        let top = UILooks.rowHeight(PreviewBar.B.Bar.height) + DesignTokens.Stroke.hairline + DesignTokens.Stroke.glyph
        let area = CGRect(x: 0, y: 0, width: view.bounds.width, height: max(0, view.bounds.height - top))
        let placed = PreviewSize.place(pageCanvas, in: area)
        if pageCanvas != nil, placed.frame.width > 0 {
            if sizes.fixed[2].constant != placed.frame.width { sizes.fixed[2].constant = placed.frame.width }
            if sizes.fixed[3].constant != placed.frame.height { sizes.fixed[3].constant = placed.frame.height }
        }
        canvas.canvas = pageCanvas
    }

    func showDot(loading: Bool, failed: Bool) {
        dot.layer?.backgroundColor = PreviewBar.dotColor(loading: loading, failed: failed).cgColor
    }

    /// No page yet: the gray dot, and "Pick element" and the sizes dim (nothing to pick or size).
    func showBlank() {
        showHasPage(false)
        start.showBlank()
    }

    func showHasPage(_ has: Bool) {
        for button in [pick, browser, phone] { button.isEnabled = has }
        for button in [browser, phone] { button.alphaValue = has ? 1 : 0.4 }
        PreviewBar.pickChip(pick, picking: picker.isPicking, available: has, compact: barFit != .full)
        if !has { dot.layer?.backgroundColor = DesignTokens.Color.stateIdle.cgColor }
    }

    @objc func backPressed() { goBack() }
    @objc func forwardPressed() { goForward() }
    @objc func reloadPressed() { reload() }
    /// The toggles: on again, back to the pane's size.
    @objc func browserPressed() { toggle(.browser) }
    @objc func phonePressed() { toggle(.phone) }

    private func toggle(_ chosen: PreviewSize) {
        let next = size == chosen && screen == nil ? PreviewSize.fit : chosen
        if runCommand?(next.command) != true { setSize(next) }
    }

    /// The page at the pane's, a phone's or a browser's size (preview.fit-size, preview.phone-size,
    /// preview.browser-size).
    public func setSize(_ chosen: PreviewSize) {
        size = chosen
        screen = nil
        showSize()
    }

    /// Any screen (browser_resize with WIDTHxHEIGHT): laid out at it, drawn smaller to fit.
    func setScreen(_ chosen: CGSize) {
        screen = chosen
        showSize()
    }
    @objc func pickPressed() {
        if runCommand?("preview.pick-element") != true { togglePicking() }
    }
}
