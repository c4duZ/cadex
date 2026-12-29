import AppKit
import Icons
import Menus
import Strings
import UILooks

/// A page of the agent under its terminal's line (components.workSidebar.page;
/// docs/design/sidebar/8-paginas-do-agente.html, the owner, 2026-12-28): the click shows it whole or
/// hides it again, the pointer peeks at a picture of it, the ✕ closes it.
@MainActor
final class WorkPageRow: WorkPressView {
    typealias L = DesignTokens.WorkSidebar.Page
    private(set) var page: WorkPage
    private let face = NSView()
    private let globe = NSImageView()
    private let name = WorkLook.lineLabel(UILooks.font(L.fontSize))
    private let address = WorkLook.lineLabel(UILooks.font(L.address))
    private let thread = NSView()
    private let cross = WorkAct(.x, size: DesignTokens.WorkSidebar.Row.Action.caret, T("Close the page", "Fechar a página"))
    private var card: HoverCard?
    var onClose: (() -> Void)?
    /// The card's content under the pointer; asked only when it opens.
    var peek: (() -> NSView?)?

    override var title: String { page.name.isEmpty ? page.address : page.name }

    init(_ page: WorkPage, last: Bool) {
        self.page = page
        super.init(frame: .zero)
        for view in [thread, face] {
            view.wantsLayer = true
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        face.layer?.cornerRadius = UILooks.pt(DesignTokens.WorkSidebar.Terminal.radius)
        globe.image = Icon.globe.fittedImage(size: UILooks.pt(L.icon))
        globe.translatesAutoresizingMaskIntoConstraints = false
        [globe, name, address, cross].forEach(face.addSubview)
        name.setContentHuggingPriority(.defaultHigh, for: .horizontal)
        // The name first; the address takes what is left.
        name.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        cross.onPress = { [weak self] in self?.onClose?() }
        layOut()
        write(page, last: last)
        let card = HoverCard(over: self, beside: true, flush: true, delay: 0.35) { [weak self] in self?.peek?() ?? NSView() }
        // The page in front of you needs no picture.
        card.canOpen = { [weak self] in self?.page.shown == false }
        self.card = card
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("WorkPageRow is created in code") }

    func update(_ page: WorkPage, last: Bool) {
        guard page != self.page || last != thread.isHidden else { return }
        write(page, last: last)
    }

    private func write(_ page: WorkPage, last: Bool) {
        self.page = page
        let words = WorkLook.oneLine(page.name), place = WorkLook.oneLine(page.address)
        if name.stringValue != words { name.stringValue = words }
        name.isHidden = words.isEmpty
        if address.stringValue != place { address.stringValue = place }
        gap?.constant = words.isEmpty ? 0 : UILooks.pt(L.gap)
        thread.isHidden = last
        if page.shown { card?.close() }
        speak([T("Page", "Página"), words, place, page.acting ? T("the agent is working on it", "o agente está mexendo nela") : nil,
               page.shown ? T("shown", "à mostra") : T("hidden", "escondida")].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", "))
        setAccessibilitySelected(page.shown)
        paint()
    }

    /// The ✕ takes its own click.
    override func hitTest(_ point: NSPoint) -> NSView? {
        guard super.hitTest(point) != nil else { return nil }
        return cross.hitTest(face.convert(point, from: superview)) ?? self
    }

    override func paint() {
        thread.layer?.backgroundColor = WorkLook.veil(WorkLook.V.thread).cgColor
        face.layer?.backgroundColor = page.shown ? WorkLook.veil(WorkLook.V.selected).cgColor : hovering ? WorkLook.veil(WorkLook.V.hover).cgColor : nil
        globe.contentTintColor = page.acting ? DesignTokens.Color.stateWorking : WorkLook.soft
        name.textColor = page.shown ? DesignTokens.Color.textPrimary : DesignTokens.WorkSidebar.Row.color
        address.textColor = page.name.isEmpty ? name.textColor : WorkLook.soft
        cross.isHidden = !hovering
        end?.constant = -(hovering ? UILooks.pt(DesignTokens.WorkSidebar.Row.Action.size + L.padding.right) : UILooks.pt(L.padding.right))
        cross.paint()
    }

    private var gap: NSLayoutConstraint?
    private var end: NSLayoutConstraint?

    private func layOut() {
        typealias A = DesignTokens.WorkSidebar.Avatar
        typealias R = DesignTokens.WorkSidebar.Row
        let axis = UILooks.pt(R.padding.left + A.size / 2)
        let start = UILooks.pt(R.padding.left + A.size + L.indent) + DesignTokens.Stroke.hairline
        let gap = address.leadingAnchor.constraint(equalTo: name.trailingAnchor), end = address.trailingAnchor.constraint(equalTo: face.trailingAnchor)
        // With no name, its label is empty and the address starts where it would.
        let nothing = name.widthAnchor.constraint(equalToConstant: 0)
        nothing.priority = .init(2)
        (self.gap, self.end) = (gap, end)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: UILooks.rowHeight(L.height) + UILooks.pt(L.marginTop)),
            face.topAnchor.constraint(equalTo: topAnchor, constant: UILooks.pt(L.marginTop)), face.bottomAnchor.constraint(equalTo: bottomAnchor),
            face.leadingAnchor.constraint(equalTo: leadingAnchor, constant: start), face.trailingAnchor.constraint(equalTo: trailingAnchor),
            globe.leadingAnchor.constraint(equalTo: face.leadingAnchor, constant: UILooks.pt(L.padding.left)), globe.centerYAnchor.constraint(equalTo: face.centerYAnchor),
            name.leadingAnchor.constraint(equalTo: globe.trailingAnchor, constant: UILooks.pt(L.gap)), name.centerYAnchor.constraint(equalTo: face.centerYAnchor),
            name.trailingAnchor.constraint(lessThanOrEqualTo: face.trailingAnchor, constant: -UILooks.pt(L.padding.right)),
            address.centerYAnchor.constraint(equalTo: face.centerYAnchor), gap, end, nothing,
            cross.trailingAnchor.constraint(equalTo: face.trailingAnchor, constant: -UILooks.pt(L.padding.right) / 2), cross.centerYAnchor.constraint(equalTo: face.centerYAnchor),
            thread.topAnchor.constraint(equalTo: topAnchor), thread.bottomAnchor.constraint(equalTo: bottomAnchor),
            thread.widthAnchor.constraint(equalToConstant: DesignTokens.Stroke.hairline), thread.centerXAnchor.constraint(equalTo: leadingAnchor, constant: axis),
        ])
    }
}
