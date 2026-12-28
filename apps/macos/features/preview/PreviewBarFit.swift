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

    /// "…": the page's picture, Pick element, the size, then each of the app's controls after a line.
    @objc func morePressed() {
        let picking = picker.isPicking
        let entries: [MenuEntry] = [
            MenuEntry(T("Send the Page's Picture", "Enviar o print da página"), icon: .camera, shortcut: "⌥⌘P", isEnabled: pick.isEnabled) { [weak self] in self?.sendPressed() },
            MenuEntry(picking ? T("Stop Picking", "Parar de escolher") : T("Pick an Element", "Escolher elemento"),
                      icon: .crosshair, shortcut: "⇧⌘C", isEnabled: pick.isEnabled) { [weak self] in self?.pickPressed() },
            MenuEntry(T("The Page's Size…", "Tamanho da página…"), icon: .frameCorners, isEnabled: pick.isEnabled) { [weak self] in
                guard let self else { return }
                self.showSizeChooser(below: self.more)
            },
        ]
        PopupMenu.show(MenuEntry.tidy(entries + extras.flatMap { [.separator] + $0.entries() }), below: more)
    }

    /// Shows what fits `width`. Later on the main queue: the stack is in its layout pass.
    func fitBar(_ width: CGFloat) {
        typealias B = PreviewBar.B
        let icon = UILooks.pt(B.Url.height) // the roomy buttons (PreviewBarButton)
        let widths = PreviewBarFit.Widths(
            fixed: [icon, icon, icon] + (hide.isHidden ? [] : [icon]),
            // The size, the camera and the crosshair, three icons with their gaps.
            pickFull: icon * 3 + UILooks.pt(B.Bar.gap) * 2, pickCompact: icon * 3 + UILooks.pt(B.Bar.gap) * 2,
            tools: tools.map { _ in icon }, more: icon, urlRoomy: UILooks.pt(B.Url.roomyWidth),
            gap: UILooks.pt(B.Bar.gap), padding: UILooks.pt(B.Bar.padding.left + B.Bar.padding.right))
        let fit = PreviewBarFit.choose(width: width, widths)
        guard fit != barFit else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self, self.barFit != fit else { return }
            self.barFit = fit
            for tool in self.tools { tool.isHidden = fit == .overflow }
            self.more.isHidden = fit != .overflow
            for button in [self.pick, self.sendMore, self.browser] { button.isHidden = fit == .overflow }
            self.styleSend(compact: fit != .full)
            self.styleSizeChooser(compact: fit != .full)
        }
    }
}
