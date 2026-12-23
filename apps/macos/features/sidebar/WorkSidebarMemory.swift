import AppKit
import Strings
import UILooks

/// The sidebar with the Memória page open (plan 40 C; MemorySidebar.dc.html; the owner,
/// 2026-11-19: one sidebar, no second column): "‹ Trabalho" takes the switch's place, with
/// upstream's version at its right, and the panel's sections (the app gives them, `setMemory`) take
/// the list's.
extension WorkSidebarView {
    /// The sections' view, held for the Memory mode.
    public func setMemory(_ view: NSView) {
        memoryHost?.removeFromSuperview()
        memoryHost = view
        view.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(view)
        NSLayoutConstraint.activate([
            view.topAnchor.constraint(equalTo: content.topAnchor),
            view.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            view.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            view.bottomAnchor.constraint(lessThanOrEqualTo: content.bottomAnchor),
        ])
        view.isHidden = mode != .memory
    }

    /// "ai-memory 3.5.0", at the right of "‹ Trabalho" (it was in the foot until 2026-12-23).
    public func setMemoryVersion(_ text: String) { backRow.setVersion(text) }

    /// Esc in the sidebar, with the sections shown: back to Work (MemorySidebar, "‹ Trabalho").
    override public func cancelOperation(_ sender: Any?) {
        guard mode == .memory else { return super.cancelOperation(sender) }
        run("sidebar.show-work")
    }

    /// For tests.
    var memoryShown: Bool { mode == .memory && memoryHost?.isHidden == false && !backRow.isHidden && switchRow.isHidden }
    func pressBack() { backRow.onPress?() }
}

/// "‹ Trabalho" (components.memoryPanel.nav.back): back to the Work view; the center keeps the page.
@MainActor
final class WorkBackRow: WorkPressView {
    typealias B = DesignTokens.MemoryPanel.Nav.Back
    private let label = NSTextField(labelWithString: "‹ " + T("Work", "Trabalho"))
    private let version = NSTextField(labelWithString: "")

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = UILooks.pt(B.radius)
        label.font = UILooks.font(B.fontSize, weight: B.weight)
        version.font = UILooks.font(B.Version.fontSize)
        version.lineBreakMode = .byTruncatingTail
        version.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        for view in [label, version] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: UILooks.rowHeight(B.height)),
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: UILooks.pt(B.padding.left)),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
            version.leadingAnchor.constraint(greaterThanOrEqualTo: label.trailingAnchor, constant: UILooks.pt(B.gap)),
            version.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -UILooks.pt(B.padding.right)),
            version.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        isHidden = true
        speak(T("Back to Work", "Voltar ao Trabalho"))
        paint()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("WorkBackRow is created in code") }

    func setVersion(_ text: String) { version.stringValue = text }
    var versionSaid: String { version.stringValue }

    override func paint() {
        layer?.backgroundColor = hovering ? WorkLook.veil(WorkLook.V.hover).cgColor : nil
        label.textColor = hovering ? DesignTokens.Color.textPrimary : WorkLook.soft
        version.textColor = WorkLook.soft
    }
}
