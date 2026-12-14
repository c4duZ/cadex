import AppKit
import Icons
import Menus
import Strings
import UILooks

/// A control the app puts at the end of the preview's bar (plan 23: sharing the page on the
/// tailnet): an icon drawn like the bar's own, whose click opens `entries`. In "…" the entries
/// come in its menu. The entries run commands by id; the preview does not know what they are.
public struct PreviewBarExtra {
    public let icon: Icon
    public let tip: String
    public let entries: @MainActor () -> [MenuEntry]

    public init(icon: Icon, tip: String, entries: @escaping @MainActor () -> [MenuEntry]) {
        self.icon = icon
        self.tip = tip
        self.entries = entries
    }
}

/// What a bar of a given width gives up, in order: the words of "Pick element", then the chip,
/// the sizes and the app's controls go into "…", and only then does the address shrink (the
/// owner, 2026-12-03: the address is what a narrow preview needs).
enum PreviewBarFit: Equatable {
    case full, compactPick, overflow

    /// The widths of what the bar shows in each case, the address at its roomy width included.
    struct Widths {
        var fixed: [CGFloat] // back, forward, reload
        var pickFull: CGFloat
        var pickCompact: CGFloat
        var tools: [CGFloat]
        var more: CGFloat
        var urlRoomy: CGFloat
        var gap: CGFloat
        var padding: CGFloat // left and right together
    }

    static func choose(width: CGFloat, _ w: Widths) -> PreviewBarFit {
        func needs(_ items: [CGFloat]) -> CGFloat {
            items.reduce(0, +) + w.gap * CGFloat(max(items.count - 1, 0)) + w.padding
        }
        let base = w.fixed + [w.urlRoomy]
        if needs(base + [w.pickFull] + w.tools) <= width { return .full }
        if needs(base + [w.pickCompact] + w.tools) <= width { return .compactPick }
        return .overflow
    }
}

/// The bar's stack, telling its width when it changes.
final class PreviewBarStack: NSStackView {
    var onWidth: ((CGFloat) -> Void)?

    override func setFrameSize(_ size: NSSize) {
        let changed = size.width != frame.width
        super.setFrameSize(size)
        if changed { onWidth?(size.width) }
    }
}

extension PreviewDocument {
    func makeExtraButton(_ extra: PreviewBarExtra, at index: Int) -> NSButton {
        let button = PreviewBar.icon(extra.icon, extra.tip)
        button.tag = index
        button.target = self
        button.action = #selector(extraPressed(_:))
        return button
    }

    @objc func extraPressed(_ sender: NSButton) {
        guard extras.indices.contains(sender.tag) else { return }
        PopupMenu.show(extras[sender.tag].entries(), below: sender)
    }

    /// "…": Pick element, the sizes, then each of the app's controls after a line.
    @objc func morePressed() {
        let picking = picker.isPicking
        let pickEntry = MenuEntry(picking ? T("Stop Picking", "Parar de escolher") : T("Pick element", "Escolher elemento"),
                                  icon: .crosshair, shortcut: "⌘⇧C", isEnabled: pick.isEnabled) { [weak self] in self?.pickPressed() }
        var sizes = [
            MenuEntry(PreviewSize.browser.title, icon: .monitor) { [weak self] in self?.browserPressed() },
            MenuEntry(PreviewSize.phone.title, icon: .deviceMobile) { [weak self] in self?.phonePressed() },
        ]
        // The toggle that is on says so (choosing it again goes back to the pane's size).
        for (index, each) in [PreviewSize.browser, .phone].enumerated() where size == each && screen == nil { sizes[index].detail = T("On", "Ligado") }
        PopupMenu.show(MenuEntry.tidy([pickEntry, .separator] + sizes + extras.flatMap { [.separator] + $0.entries() }), below: more)
    }

    /// Shows what fits `width`. Later on the main queue: the stack is in its layout pass.
    func fitBar(_ width: CGFloat) {
        typealias B = PreviewBar.B
        let icon = UILooks.pt(B.Url.height - B.Url.dot)
        let widths = PreviewBarFit.Widths(
            fixed: [icon, icon, icon], pickFull: PreviewBar.pickWidth(compact: false), pickCompact: PreviewBar.pickWidth(compact: true),
            tools: tools.map { _ in icon }, more: icon, urlRoomy: UILooks.pt(B.Url.roomyWidth),
            gap: UILooks.pt(B.Bar.gap), padding: UILooks.pt(B.Bar.padding.left + B.Bar.padding.right))
        let fit = PreviewBarFit.choose(width: width, widths)
        guard fit != barFit else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self, self.barFit != fit else { return }
            self.barFit = fit
            for tool in self.tools { tool.isHidden = fit == .overflow }
            self.more.isHidden = fit != .overflow
            self.pick.isHidden = fit == .overflow
            PreviewBar.pickChip(self.pick, picking: self.picker.isPicking, available: self.pick.isEnabled, compact: fit != .full)
        }
    }
}
