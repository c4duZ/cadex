import AppKit
import Customize
import Strings
import UILooks

/// The first section of the project's Settings (plan 36 phase E): how it shows in the sidebar, its
/// name and image with Edit… and Pinned. The project itself is the page's own head: said again here,
/// it showed twice (the owner, 2026-12-23). The app runs each change by its command (project.edit,
/// project.pin).
@MainActor
public final class ProjectSettingsLook: NSView {
    private let pin: ThemeSwitch

    public init(pinned isPinned: Bool, edit: @escaping () -> Void, pinned: @escaping (Bool) -> Void) {
        pin = ThemeSwitch(on: isPinned, accent: DesignTokens.Project.Toggle.on, off: DesignTokens.Project.Toggle.off, label: "")
        super.init(frame: .zero)
        pin.onChange = pinned
        let column = SettingGroup.section(T("Sidebar", "Barra lateral"), [
            SettingGroup.row(T("Name, image and color", "Nome, imagem e cor"), nil, DesignButton.make(T("Edit…", "Editar…"), .secondary) { edit() }),
            SettingGroup.row(T("Pinned", "Fixado"), T("Stays in the sidebar with no terminal open.", "Fica na barra lateral sem terminal aberto."), pin),
        ])
        column.translatesAutoresizingMaskIntoConstraints = false
        addSubview(column)
        NSLayoutConstraint.activate([
            column.leadingAnchor.constraint(equalTo: leadingAnchor), column.trailingAnchor.constraint(equalTo: trailingAnchor),
            column.topAnchor.constraint(equalTo: topAnchor), column.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("ProjectSettingsLook is created in code") }

    public override var isFlipped: Bool { true }

    var pinShown: Bool { pin.isOn }
    func clickPin() { pin.flip() }
}
