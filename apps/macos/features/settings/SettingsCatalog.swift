import AppKit
import Icons
import Strings

/// An account in the Accounts section, given by the app (this feature does not know the agents one).
public struct SettingsAccount {
    public var id: String
    public var name: String
    /// "Team · 55% of the session", "No login".
    public var state: String
    public var logo: ProviderLogo?
    /// The next session opens in it; nil: it is not chosen that way (Codex).
    public var inUse: Bool?
    /// In the account card and in New Task.
    public var isShown: Bool
    public var use: @MainActor () -> Void
    public var show: @MainActor (Bool) -> Void

    public init(id: String, name: String, state: String, logo: ProviderLogo?, inUse: Bool?, isShown: Bool,
                use: @escaping @MainActor () -> Void, show: @escaping @MainActor (Bool) -> Void) {
        (self.id, self.name, self.state, self.logo) = (id, name, state, logo)
        (self.inUse, self.isShown, self.use, self.show) = (inUse, isShown, use, show)
    }
}

/// Every section's options, as words (SettingsItem): the pages and the search read the same lists.
/// The options themselves are in SettingsCatalog+*.swift, a file per group of the list.
@MainActor
final class SettingsCatalog {
    let store: SettingsStore
    let themes: ThemesPage
    /// The interface's size, font or language changed (the new language): they count on reopening.
    var askRelaunch: @MainActor (String?) -> Void = { _ in }
    var open: @MainActor (SettingsSection) -> Void = { _ in }
    var run: (String) -> Void = { _ in }
    var accounts: () -> [SettingsAccount] = { [] }
    var statusBar: @MainActor () -> NSView = { NSView() }
    var aboutUpdate: () -> AboutUpdate? = { nil }
    var shortcuts: (_ all: Bool) -> [SettingsGroup] = { _ in [] }

    init(store: SettingsStore) {
        self.store = store
        themes = ThemesPage(store: store)
    }

    func groups(_ section: SettingsSection) -> [SettingsGroup] {
        switch section {
        case .general: general()
        case .appearance: appearance()
        case .shortcuts: shortcuts(false)
        case .terminal: terminal()
        case .files: files()
        case .web: web()
        case .git: git()
        case .accounts: accountsPage()
        case .permissions: permissions()
        case .orchestration: orchestration()
        case .memory: memory()
        case .notifications: notifications()
        case .phone: phone()
        case .machines: machines()
        case .about: about()
        case .themes: themes.groups()
        case .statusBar: [SettingsGroup(view: statusBar)]
        case .allShortcuts: shortcuts(true)
        case .phoneSSH: phoneSSH()
        }
    }

    /// The options with the words typed, by section; the pages inside another count as it.
    func search(_ query: String) -> [(section: String, items: [SettingsItem])] {
        SettingsSection.allCases.compactMap { section in
            // The commands' keys are the Shortcuts page's own list.
            guard section != .shortcuts, section != .allShortcuts, section != .statusBar, section != .themes else { return nil }
            let found = groups(section).flatMap(\.items).filter { $0.matches(query, in: section.title) }
            return found.isEmpty ? nil : ((section.parent.map { $0.title + " › " } ?? "") + section.title, found)
        }
    }
}
