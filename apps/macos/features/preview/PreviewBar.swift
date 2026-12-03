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
    static func urlBox(_ field: NSTextField, dot: NSView) -> NSView {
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
        let box = NSStackView(views: [dot, field])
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

    /// The width a phone gives a page.
    static let phoneWidth: CGFloat = 390 // token-exempt: the iPhone's width in points, not a design value
}

extension PreviewDocument {
    /// The bar, the progress line and the page; the bar is the pane's header (no other is drawn).
    func layoutBar() {
        let reload = PreviewBar.icon(.arrowClockwise, T("Reload", "Recarregar"))
        for (button, selector) in [(back, #selector(backPressed)), (forward, #selector(forwardPressed)),
                                   (reload, #selector(reloadPressed)), (pick, #selector(pickPressed)),
                                   (desktop, #selector(desktopPressed)), (phone, #selector(phonePressed)),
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
        let bar = PreviewBarStack(views: [back, forward, reload, PreviewBar.urlBox(address, dot: dot), pick] + tools + [more])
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
        for v in [bar, line, progress, web, overlay, start] as [NSView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(v)
        }
        let fullWidth = [web.leadingAnchor.constraint(equalTo: view.leadingAnchor), web.trailingAnchor.constraint(equalTo: view.trailingAnchor)]
        let phoneWidth = [web.centerXAnchor.constraint(equalTo: view.centerXAnchor),
                          web.widthAnchor.constraint(equalToConstant: PreviewBar.phoneWidth)]
        sizes = (fullWidth, phoneWidth)
        NSLayoutConstraint.activate(fullWidth + [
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
            web.topAnchor.constraint(equalTo: progress.bottomAnchor),
            web.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            overlay.topAnchor.constraint(equalTo: web.topAnchor),
            overlay.leadingAnchor.constraint(equalTo: web.leadingAnchor),
            overlay.trailingAnchor.constraint(equalTo: web.trailingAnchor),
            overlay.bottomAnchor.constraint(equalTo: web.bottomAnchor),
            start.topAnchor.constraint(equalTo: web.topAnchor), start.bottomAnchor.constraint(equalTo: web.bottomAnchor),
            start.leadingAnchor.constraint(equalTo: view.leadingAnchor), start.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        ])
        showSize()
        showDot(loading: false, failed: false)
    }

    /// The page as a desktop or a phone shows it (the mockup's sizes).
    func showSize() {
        NSLayoutConstraint.deactivate(phoneSized ? sizes.full : sizes.phone)
        NSLayoutConstraint.activate(phoneSized ? sizes.phone : sizes.full)
        desktop.contentTintColor = phoneSized ? DesignTokens.Color.textTertiary : DesignTokens.Color.textPrimary
        phone.contentTintColor = phoneSized ? DesignTokens.Color.textPrimary : DesignTokens.Color.textTertiary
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
        for button in [pick, desktop, phone] { button.isEnabled = has }
        for button in [desktop, phone] { button.alphaValue = has ? 1 : 0.4 }
        PreviewBar.pickChip(pick, picking: picker.isPicking, available: has, compact: barFit != .full)
        if !has { dot.layer?.backgroundColor = DesignTokens.Color.stateIdle.cgColor }
    }

    @objc func backPressed() { goBack() }
    @objc func forwardPressed() { goForward() }
    @objc func reloadPressed() { reload() }
    @objc func desktopPressed() { if runCommand?("preview.desktop-width") != true { setPhoneSized(false) } }
    @objc func phonePressed() { if runCommand?("preview.phone-width") != true { setPhoneSized(true) } }

    /// The page at a phone's width or the pane's (preview.phone-width, preview.desktop-width).
    public func setPhoneSized(_ phone: Bool) {
        phoneSized = phone
        showSize()
    }
    @objc func pickPressed() {
        if runCommand?("preview.pick-element") != true { togglePicking() }
    }
}
