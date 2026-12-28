import AppKit
import Icons
import Menus
import Strings
import UILooks

/// The preview's bar as the PreviewOne and PreviewMany mockups draw it (plan 28 phase E;
/// components.preview): it is the pane's header (the pane draws no other), 40 pt with its line,
/// back, forward and reload small and dim, the address in its box with the page's dot (green
/// loaded, gray loading, red failed, blue while an agent works the page), then the size chooser, the
/// camera (the page's picture to Claude) and Pick element's crosshair, as plain icons (2026-12-15).
@MainActor
enum PreviewBar {
    typealias B = DesignTokens.Preview

    /// A small dim icon button of the bar.
    static func icon(_ icon: Icon, _ tip: String) -> NSButton {
        let button = PreviewBarButton(image: icon.image(size: UILooks.pt(B.Url.dot * 2)), target: nil, action: nil)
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

    /// The page's dot: what the page is doing.
    static func dotColor(loading: Bool, failed: Bool) -> NSColor {
        failed ? DesignTokens.Color.stateFailed : loading ? DesignTokens.Color.stateIdle : DesignTokens.Color.stateDone
    }

}

/// A button of the bar (the owner, 2026-12-15, "o clique está duro"): once `roomy`, a 26 pt square
/// to hit (the glyph's 19 × 14 pt let near misses fall on the bar), a soft fill under the pointer
/// and a stronger one while pressed or while its menu is open; `opensMenu`, its action runs on the
/// press, as a system menu button's, so the menu can be dragged into and released on a row.
final class PreviewBarButton: NSButton {
    var opensMenu = false

    func roomy() {
        let side = UILooks.pt(PreviewBar.B.Url.height)
        if let width = constraints.first(where: { $0.firstAttribute == .width }) { width.constant = side } else {
            widthAnchor.constraint(equalToConstant: side).isActive = true
        }
        if !constraints.contains(where: { $0.firstAttribute == .height }) { heightAnchor.constraint(equalToConstant: side).isActive = true }
        HoverHighlight.attach(self)
    }

    override func mouseDown(with event: NSEvent) {
        guard opensMenu, isEnabled else { return pressed(event) }
        layer?.backgroundColor = NSColor.labelColor.withAlphaComponent(0.14).cgColor
        sendAction(action, to: target)
    }

    private func pressed(_ event: NSEvent) {
        let rest = layer?.backgroundColor
        if isEnabled { layer?.backgroundColor = NSColor.labelColor.withAlphaComponent(0.14).cgColor }
        super.mouseDown(with: event)
        // NSButton tracked the press to its release; back to the hover fill if the pointer stayed.
        let inside = window.map { bounds.contains(convert($0.mouseLocationOutsideOfEventStream, from: nil)) } ?? false
        layer?.backgroundColor = inside ? rest : nil
    }
}

extension PreviewDocument {
    /// The bar, the progress line and the page; the bar is the pane's header (no other is drawn).
    func layoutBar() {
        let reload = PreviewBar.icon(.arrowClockwise, T("Reload", "Recarregar"))
        for (button, selector) in [(back, #selector(backPressed)), (forward, #selector(forwardPressed)),
                                   (reload, #selector(reloadPressed)), (pick, #selector(sendPressed)),
                                   (sendMore, #selector(pickPressed)), (browser, #selector(sizeChooserPressed)),
                                   (more, #selector(morePressed)), (hide, #selector(hidePressed))] {
            button.target = self
            button.action = selector
        }
        back.isEnabled = false
        forward.isEnabled = false
        for button in [back, forward, reload, browser, pick, sendMore, more, hide] + tools {
            (button as? PreviewBarButton)?.roomy()
        }
        for button in [browser, more] + tools { (button as? PreviewBarButton)?.opensMenu = true }
        address.delegate = self
        // Dim, and plainly a hint: "http://localhost:3000" read as the page's address (2026-11-18).
        address.placeholderAttributedString = NSAttributedString(string: T("Address or localhost:port", "Endereço ou localhost:porta"), attributes: [
            .font: UILooks.font(PreviewBar.B.Url.fontSize), .foregroundColor: DesignTokens.Color.textTertiary,
        ])
        styleSend(compact: false)
        progress.style = .bar
        progress.isIndeterminate = false
        progress.controlSize = .small
        progress.isHidden = true
        let bar = PreviewBarStack(views: [back, forward, reload, PreviewBar.urlBox(address, dot: dot, tag: screenTag), browser, pick, sendMore] + tools + [more, hide])
        showsHide()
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
        // The chooser says the size, the agent's screen too (the tag in the address said it before).
        styleSizeChooser(compact: barFit == .overflow)
        screenTag.isHidden = true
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
        dotState = (loading, failed)
        paintDot()
    }

    /// The page's state, or blue and breathing while the agent works the page (the owner,
    /// 2026-12-15: the address's blue dot said it well, without the band over the page).
    func paintDot() {
        let acting = agentController?.acting == true
        dot.layer?.backgroundColor = (acting ? DesignTokens.Color.stateWorking : PreviewBar.dotColor(loading: dotState.loading, failed: dotState.failed)).cgColor
        if acting, dot.layer?.animation(forKey: "breathe") == nil, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            let breathe = CABasicAnimation(keyPath: "opacity")
            breathe.fromValue = 1
            breathe.toValue = 0.35
            breathe.duration = 0.8
            breathe.autoreverses = true
            breathe.repeatCount = .infinity
            dot.layer?.add(breathe, forKey: "breathe")
        } else if !acting {
            dot.layer?.removeAnimation(forKey: "breathe")
        }
    }

    /// The agent began or stopped working the page: the dot here and the page's tab in the strip.
    func agentActingChanged() {
        paintDot()
        deck?.refreshStrip()
        if agentTerminal != nil, !isHiddenPage { HiddenPages.shared.changed() }
    }

    /// No page yet: the gray dot, and "Pick element" and the sizes dim (nothing to pick or size).
    func showBlank() {
        showHasPage(false)
        start.showBlank()
    }

    func showHasPage(_ has: Bool) {
        for button in [pick, browser, sendMore] { button.isEnabled = has }
        browser.alphaValue = has ? 1 : 0.4
        styleSend(compact: barFit != .full)
        if !has { dot.layer?.backgroundColor = DesignTokens.Color.stateIdle.cgColor }
    }

    /// Only an agent's page hides: it goes on without a pane (preview.hide-agent-page).
    func showsHide() { hide.isHidden = agentTerminal == nil }
    @objc func hidePressed() { _ = runCommand?("preview.hide-agent-page") }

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
