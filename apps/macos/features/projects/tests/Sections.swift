import AppKit
import Checks
import Icons
@testable import UILooks
@testable import Projects

// The project page's sections (plan 34 C to E): the switch inside the page, the list and the
// rendered detail beside it.

@MainActor
func sectionsPage(_ section: ProjectSection) -> (ProjectPageDocument, NSWindow) {
    var actions = ProjectPageActions()
    actions.load = { show in show(ProjectPageState(name: "bkdg-center", place: "~/Cadu/Trabalho/bkdg/bkdg-center · dev/center · 34 memory pages · 29 sessions")) }
    actions.items = { section, query in
        guard section == .memory else {
            return [PageListItem(id: "s1", title: "Estado da memória do AI Memory", note: "fba. + BKDG · dev/center · 8 min", noteLogo: true),
                    PageListItem(id: "s2", title: "Avaliação de arquitetura do Space", note: "bhband · backend · 6 d", noteLogo: true)]
        }
        return [PageListItem(id: "r", title: "Nunca rodar migração sem backup do banco", note: "", tile: .pushPin, tint: DesignTokens.Color.stateReview, group: "Rules · what every agent gets"),
                PageListItem(id: "d", title: "Descrição de competência usa texto único com rótulos", note: "from \"Corrigir a descrição…\" · 2 h", tile: .checkCircle, tint: DesignTokens.Color.accentLink, group: "Decisions"),
                PageListItem(id: "g", title: "Ciclo guarda cópia das competências", note: "3 h", tile: .warning, tint: DesignTokens.Color.stateNeeds, group: "Cautions")]
            .filter { query.isEmpty || $0.title.localizedCaseInsensitiveContains(query) }
    }
    actions.detail = { section, id in
        section == .memory
            ? PageDetail(chip: ("Decision", DesignTokens.Color.accentLink), title: "Descrição de competência usa texto único com rótulos",
                         meta: "from \"Corrigir a descrição das competências\" · bhband", metaLogo: true,
                         blocks: [.paragraph("A descrição de cada competência fica num campo de texto só, com rótulos."), .heading("Why"),
                                  .paragraph("Os níveis variam de 3 a 5 por competência."), .heading("Where"), .item("src/competencias/Descricao.tsx")],
                         buttons: [PageDetail.Button("Edit") {}, PageDetail.Button("Open the Session") {}, PageDetail.Button("Delete…", danger: true) {}])
            : PageDetail(title: "Estado da memória do AI Memory", meta: "fba. + BKDG · dev/center · today 14:34", metaLogo: true,
                         blocks: [.paragraph("Auditoria da memória ai-memory do bkdg-center."), .heading("What was done"), .item("Apagadas 6 páginas de outro projeto.")],
                         tags: ["ai-memory", "cadex"], relatedTitle: "What the memory kept", related: [.init(tile: .warning, tint: DesignTokens.Color.stateNeeds, text: "Páginas de sessão misturam projetos")],
                         buttons: [PageDetail.Button("Resume", primary: true) {}, PageDetail.Button("View the Page") {}],
                         fold: PageDetail.Fold(title: "What this session was given", text: "> profile\nIndent with tabs."))
    }
    actions.sectionView = { $0 == .settings ? ProjectSettingsLook(pinned: true, edit: {}, pinned: { _ in }) : nil }
    // The button of the mouse in use on this Mac is not the tests' (the page waited for the owner's click, 2026-12-28).
    MousePress.isDown = { false }
    let page = ProjectPageDocument(folder: "/tmp/bkdg-center", actions: actions)
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1200, height: 760), styleMask: [.titled], backing: .buffered, defer: false)
    window.contentView = page.view
    page.show(section: section)
    page.view.layoutSubtreeIfNeeded()
    return (page, window)
}

@MainActor
func saveSectionsSnapshot(_ view: NSView, _ name: String) {
    guard let dir = ProcessInfo.processInfo.environment["CADEX_SNAPSHOT_DIR"], let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
    view.cacheDisplay(in: view.bounds, to: bitmap)
    try? bitmap.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: dir + "/" + name + ".png"))
}

@MainActor
func sectionViews<T: NSView>(_ type: T.Type, in view: NSView) -> [T] {
    ((view as? T).map { [$0] } ?? []) + view.subviews.flatMap { sectionViews(type, in: $0) }
}

let sectionTests: [(name: String, body: Checks.Body)] = [
    ("Memory: the pages grouped, the first chosen and shown rendered beside the list; the search filters", { @MainActor in
        let (page, _) = sectionsPage(.memory)
        Checks.expect(page.section == .memory)
        Checks.expect(sectionViews(ListRow.self, in: page.view).count == 3, "three lines")
        Checks.expect(sectionViews(SearchField.self, in: page.view).count == 1, "the memory's search")
        saveSectionsSnapshot(page.view, "project-memory")
    }),
    ("Sessions: the list with the accounts and the chosen one's summary, what the memory kept and Resume", { @MainActor in
        let (page, _) = sectionsPage(.sessions)
        Checks.expect(sectionViews(ListRow.self, in: page.view).count == 2)
        Checks.expect(sectionViews(SearchField.self, in: page.view).isEmpty, "no search in Sessions")
        // Plan 35 H: the briefing the session received, closed under the summary; a click opens it.
        let folds = sectionViews(ProjectFold.self, in: page.view)
        Checks.expect(folds.count == 1 && folds[0].isOpen == false, "the briefing starts closed")
        let body = sectionViews(NSTextField.self, in: folds[0]).first { $0.stringValue.contains("Indent with tabs") }
        Checks.expect(body?.isHidden == true, "its text hidden")
        folds[0].toggle()
        Checks.expect(folds[0].isOpen && body?.isHidden == false, "open, the text shows")
        saveSectionsSnapshot(page.view, "project-sessions")
    }),
    ("a page's words sit inside their own line at every size: nothing cut at the top or at the bottom", { @MainActor in
        // The single-line cell put the baseline by its own 13 pt font (2026-12-23).
        for size in [9, 9.5, 10.5, 13, 16, 20, 22] as [CGFloat] {
            let label = pageLabel("HEH", size: size, color: .black, weight: .bold)
            label.frame = NSRect(origin: .zero, size: label.fittingSize)
            guard let bitmap = label.bitmapImageRepForCachingDisplay(in: label.bounds) else { return Checks.expect(false, "no bitmap") }
            label.cacheDisplay(in: label.bounds, to: bitmap)
            let inked = { (y: Int) in (0..<bitmap.pixelsWide).contains { (bitmap.colorAt(x: $0, y: y)?.alphaComponent ?? 0) > 0.5 } }
            Checks.expect(!inked(0) && !inked(bitmap.pixelsHigh - 1), "\(size) pt is cut")
        }
    }),
    ("under a translucent window the cards and the list are one denser glass", { @MainActor in
        DesignTokens.applyTheme(chrome: nil, text: nil, glass: true)
        defer { DesignTokens.applyTheme(chrome: nil, text: nil) }
        for color in [PP.Stat.bg, PP.Row.bg, PP.Account.bg, PP.Group.bg] { Checks.expect(color.alphaComponent == DesignTokens.cardOpacity) }
        let (page, _) = sectionsPage(.memory)
        let list = sectionViews(ListRow.self, in: page.view).first?.superview
        Checks.expect(list?.layer?.backgroundColor?.alpha == DesignTokens.cardOpacity, "the list's card")
        saveSectionsSnapshot(page.view, "project-memory-glass")
    }),
    ("a page read again during a press waits for the click: the pressed section still opens", { @MainActor in
        let (page, window) = sectionsPage(.overview)
        window.makeFirstResponder(nil)
        page.focus()
        Checks.expect(window.firstResponder === page.view, "the page has the keyboard")
        let real = MousePress.isDown
        MousePress.isDown = { true }
        let pressed = sectionViews(SectionSwitch.self, in: page.view).first
        page.reload()
        Checks.expect(pressed?.window === window, "what was pressed is still on the page")
        MousePress.isDown = { false }
        try? await Task.sleep(for: .milliseconds(200))
        Checks.expect(pressed?.window == nil, "read again once the button is up")
        MousePress.isDown = real
    }),
    ("Settings: a form's width on a wide page, and the project said once", { @MainActor in
        let (page, _) = sectionsPage(.settings)
        let look = sectionViews(ProjectSettingsLook.self, in: page.view).first
        Checks.expect(look?.frame.width == UILooks.pt(DesignTokens.Sheet.newTaskWidth), "\(look?.frame.width ?? 0)")
        Checks.expect(page.view.frame.width == 1200, "the window keeps its size: \(page.view.frame.width)")
        Checks.expect(sectionViews(NSTextField.self, in: page.view).filter { $0.stringValue == "bkdg-center" }.count == 1)
        saveSectionsSnapshot(page.view, "project-settings")
    }),
]
