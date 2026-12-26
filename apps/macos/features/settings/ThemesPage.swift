import AppKit
import UILooks
import Strings
import Themes
import UniformTypeIdentifiers

/// The "Themes" page: the mode, a search with a dark/light filter, the
/// grid of theme cards (ThemeGrid), importing, and the window's looks.
/// Picking a card changes the theme at once (docs/spec/themes.md).
@MainActor
final class ThemesPage {
    enum Filter: Int { case all, dark, light }
    private let store: SettingsStore
    private let grid: ThemeGrid
    private var query = ""
    private var filter = Filter.all
    private var library: [ThemeFamily] = []

    init(store: SettingsStore) {
        self.store = store
        var pick: (ThemeFamily) -> Void = { _ in }
        grid = ThemeGrid { pick($0) }
        pick = { [weak self] family in self?.pick(family) }
    }

    /// Appearance's cards: the themes in use and the next ones of the list; the others a click away.
    func few() -> NSView {
        let (families, _) = ThemeLibrary.all()
        let (dark, light) = Self.inUse(store.settings.appearance)
        library = families
        (query, filter) = ("", .all)
        let used = families.filter { [dark, light].contains($0.id) }
        grid.selected = [dark, light]
        grid.families = Array((used + families.filter { ![dark, light].contains($0.id) }).prefix(4))
        return grid
    }

    /// The Themes page, inside Appearance: the search and the filter, every card, and the user's own.
    func groups() -> [SettingsGroup] {
        let (families, problems) = ThemeLibrary.all()
        library = families
        let (dark, light) = Self.inUse(store.settings.appearance)
        grid.selected = [dark, light]
        applyFilter()
        var groups = [SettingsGroup(view: { [self] in toolbar(count: families.count) }), SettingsGroup(view: { [grid] in grid }), SettingsGroup(T("Your themes", "Seus temas"), [
            .button(T("Import a theme", "Importar um tema"), "iTerm2, Ghostty, base16, base24", T("Import…", "Importar…")) { [store] in ThemeActions.importTheme(store: store) },
            .button(T("Folder of your themes", "Pasta dos seus temas"), nil, T("Open Folder", "Abrir pasta")) { ThemeActions.openFolder() },
        ])]
        if !problems.isEmpty {
            groups.append(SettingsGroup(T("Themes that could not be read", "Temas que não deu para ler"), problems.map { SettingsItem(title: $0) }))
        }
        return groups
    }

    /// The search and the dark/light filter.
    private func toolbar(count: Int) -> NSView {
        let search = NSSearchField()
        search.stringValue = query
        search.placeholderString = T("Search \(count) themes", "Buscar entre \(count) temas")
        search.target = ActionBox.keep(search) { [weak self, weak search] in
            self?.query = search?.stringValue ?? ""
            self?.applyFilter()
        }
        search.action = #selector(ActionBox.fire)
        let kinds = SettingsPage.popup([(T("All", "Todos"), "all"), (T("Dark", "Escuros"), "dark"), (T("Light", "Claros"), "light")],
                                       selected: ["all", "dark", "light"][filter.rawValue]) { [weak self] value in
            self?.filter = ["dark": .dark, "light": .light][value] ?? .all
            self?.applyFilter()
        }
        // The search in the frame's box (plan 31 D), the filter beside it.
        let bar = NSStackView(views: [FrameField.field(search), kinds])
        bar.spacing = UILooks.pt(DesignTokens.NewTask.Option.gap)
        return bar
    }

    private func applyFilter() {
        grid.families = library.filter { family in
            switch filter {
            case .all: break
            case .dark: if family.dark == nil { return false }
            case .light: if family.light == nil { return false }
            }
            return query.isEmpty || [family.name, family.description, family.id].contains {
                $0.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) != nil
            }
        }
    }

    /// The image behind the terminal: its name, Choose and Remove.
    func image() -> SettingsItem {
        let store = store
        return SettingsItem(title: T("Image", "Imagem"), detail: { store.settings.appearance.backgroundImage.map { ($0 as NSString).lastPathComponent } ?? T("None", "Nenhuma") },
                            words: "background fundo picture", value: { store.settings.appearance.backgroundImage }, control: { [weak self] in
            let pick = SettingsPage.button(T("Choose…", "Escolher…")) { self?.pickImage() }
            guard store.settings.appearance.backgroundImage != nil else { return pick }
            let buttons = NSStackView(views: [SettingsPage.button(T("Remove", "Remover")) {
                if let old = store.settings.appearance.backgroundImage { try? FileManager.default.removeItem(atPath: old) }
                store.update { $0.appearance.backgroundImage = nil }
            }, pick])
            buttons.spacing = UILooks.pt(DesignTokens.SettingsWindow.Row.controlGap)
            return buttons
        })
    }

    private func pickImage() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let copy = try? BackgroundImages.keepCopy(of: url) else { NSSound.beep(); return }
        if let old = store.settings.appearance.backgroundImage { try? FileManager.default.removeItem(atPath: old) }
        store.update {
            $0.appearance.backgroundImage = copy
            // At 0% the image chosen did not show, with nothing saying why.
            if $0.appearance.backgroundOpacity == 0 { $0.appearance.backgroundOpacity = Settings().appearance.backgroundOpacity }
        }
    }

    /// With the Dark or Light filter, the theme for that mode only;
    /// otherwise one theme for both (plan 15, phase B).
    private func pick(_ family: ThemeFamily) {
        store.update {
            switch filter {
            case .dark: $0.appearance.darkTheme = family.id
            case .light: $0.appearance.lightTheme = family.id
            case .all: ($0.appearance.theme, $0.appearance.darkTheme, $0.appearance.lightTheme) = (family.id, "", "")
            }
        }
        let (dark, light) = Self.inUse(store.settings.appearance)
        grid.selected = [dark, light]
    }

    /// Which themes are in use for dark and for light.
    static func inUse(_ a: Settings.Appearance) -> (dark: String, light: String) {
        (a.darkTheme.isEmpty ? a.theme : a.darkTheme, a.lightTheme.isEmpty ? a.theme : a.lightTheme)
    }

    /// Two themes, one for each mode, and the way back to one.
    static func pair(_ store: SettingsStore) -> SettingsItem {
        SettingsItem(title: T("A theme for each mode", "Um tema para cada modo"), detail: {
            let (dark, light) = inUse(store.settings.appearance)
            return dark == light ? T("Filter Dark or Light in All themes", "Filtre Escuros ou Claros em Todos os temas")
                : ThemeStore.shared.darkFamily.name + " · " + ThemeStore.shared.lightFamily.name
        }, words: "dark light escuro claro theme tema", value: { [inUse(store.settings.appearance).dark, inUse(store.settings.appearance).light] }, control: {
            let (dark, light) = inUse(store.settings.appearance)
            guard dark != light else { return nil }
            return SettingsPage.button(T("Use One", "Usar um só")) {
                store.update { ($0.appearance.theme, $0.appearance.darkTheme, $0.appearance.lightTheme) = (dark, "", "") }
            }
        })
    }

    static func accent(_ store: SettingsStore) -> SettingsItem {
        SettingsItem(title: T("Accent color", "Cor de destaque"), words: "accent destaque color cor", value: { store.settings.appearance.accent },
                     changed: { !store.settings.appearance.accent.isEmpty }, reset: { store.update { $0.appearance.accent = "" } }, control: {
            let accent = store.settings.appearance.accent
            let well = NSColorWell(style: .minimal)
            well.color = (accent.isEmpty ? ThemeStore.shared.current.interface.accent : (try? ThemeFile.parse(accent, field: "")) ?? RGB(0)).nsColor
            well.isContinuous = false
            well.target = ActionBox.keep(well) { SettingsItem.save(store) { $0.appearance.accent = AccentPicker.hex(well.color) } }
            well.action = #selector(ActionBox.fire)
            well.widthAnchor.constraint(equalToConstant: 44).isActive = true
            return well
        })
    }
}

/// The accent from ⌘K (theme.accent): the system's color panel, saved when
/// a color is picked.
@MainActor
enum AccentPicker {
    private static var target: ActionBox?

    static func show(_ store: SettingsStore) {
        let panel = NSColorPanel.shared
        panel.showsAlpha = false
        panel.isContinuous = false
        panel.color = ThemeStore.shared.current.interface.accent.nsColor
        target = ActionBox.keep(panel) { store.update { $0.appearance.accent = hex(panel.color) } }
        panel.setTarget(target)
        panel.setAction(#selector(ActionBox.fire))
        panel.orderFront(nil)
    }

    static func hex(_ color: NSColor) -> String {
        guard let c = color.usingColorSpace(.sRGB) else { return "" }
        return String(format: "#%02X%02X%02X", Int((c.redComponent * 255).rounded()), Int((c.greenComponent * 255).rounded()),
                      Int((c.blueComponent * 255).rounded()))
    }
}
