import AppKit
import Icons
import Strings

/// The settings' sections, in groups in the list on the left (the owner, 2026-12-26, on the mockup):
/// the app, the work, the agents and the devices. `parent`: a page opened from another one (the
/// themes, the status bar's items), out of the list and under its parent's name.
enum SettingsSection: String, CaseIterable, Sendable {
    case general, appearance, shortcuts
    case terminal, files, web, git
    case accounts, permissions, orchestration, memory, notifications
    case phone, machines
    case about
    case themes, statusBar, allShortcuts, phoneSSH

    /// The names before 2026-12-26, for who still opens them by those.
    static func named(_ id: String) -> SettingsSection? { SettingsSection(rawValue: id) ?? ["agents": .accounts][id] }

    var parent: SettingsSection? {
        switch self {
        case .themes, .statusBar: .appearance
        case .allShortcuts: .shortcuts
        case .phoneSSH: .phone
        default: nil
        }
    }

    /// The list's groups; About stays apart, at the bottom.
    static var groups: [(title: String, sections: [SettingsSection])] {
        [(T("App", "App"), [.general, .appearance, .shortcuts]),
         (T("Work", "Trabalho"), [.terminal, .files, .web, .git]),
         (T("Agents", "Agentes"), [.accounts, .permissions, .orchestration, .memory, .notifications]),
         (T("Devices", "Aparelhos"), [.phone, .machines])]
    }

    var title: String {
        switch self {
        case .general: T("General", "Geral")
        case .appearance: T("Appearance", "Aparência")
        case .shortcuts: T("Shortcuts", "Atalhos")
        case .terminal: "Terminal"
        case .files: T("Files", "Arquivos")
        case .web: T("Web preview", "Preview web")
        case .git: T("Tasks and Git", "Tarefas e Git")
        case .accounts: T("Accounts", "Contas")
        case .permissions: T("Permissions", "Permissões")
        case .orchestration: T("Many agents", "Vários agentes")
        case .memory: T("Memory", "Memória")
        case .notifications: T("Notifications", "Avisos")
        case .phone: T("Phone", "Celular")
        case .machines: T("Machines", "Máquinas")
        case .about: T("About", "Sobre")
        case .themes: T("Themes", "Temas")
        case .statusBar: T("Status bar", "Barra de status")
        case .allShortcuts: T("Every command", "Todos os comandos")
        case .phoneSSH: T("By SSH", "Por SSH")
        }
    }

    var icon: Icon {
        switch self {
        case .general: .gearSix
        case .appearance, .themes, .statusBar: .palette
        case .shortcuts, .allShortcuts: .keyboard
        case .terminal: .terminalWindow
        case .files: .folder
        case .web: .globe
        case .git: .gitBranch
        case .accounts: .userCircle
        case .permissions: .shieldCheck
        case .orchestration: .kanban
        case .memory: .brain
        case .notifications: .bell
        case .phone, .phoneSSH: .deviceMobile
        case .machines: .hardDrives
        case .about: .info
        }
    }
}
