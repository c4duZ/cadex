import AppKit
import Checks
@testable import Menus
@testable import Sidebar
import UILooks

// The place's menu (docs/spec/tabs.md): the project's click in the top bar.
@MainActor
private func menu(_ projects: [WorkProject], current: String?, tasks: [WorkPlace] = [], place: String? = "",
                  ran: @escaping @MainActor (String) -> Void = { _ in }) -> [MenuEntry] {
    PlaceMenu.entries(projects: projects, current: current, tasks: tasks, place: place) { id, folder in ran(id + (folder.map { " " + $0 } ?? "")) }
}

/// The rows as text: "[Caption]", "---", "✓ " before the chosen one.
@MainActor
private func lines(_ entries: [MenuEntry]) -> [String] {
    entries.map { $0.isSeparator ? "---" : $0.isCaption ? "[\($0.title)]" : ($0.isChosen ? "✓ " : "") + $0.title }
}

private let three = [WorkProject(id: "/bkdg", name: "bkdg", tint: [0.35, 0.45, 0.8]), WorkProject(id: "/portfolio", name: "Portfolio"),
                     WorkProject(id: "/notes", name: "notes", tint: [0.3, 0.6, 0.45], emoji: "📓")]
private let two = [WorkPlace(id: "/w/corrige-login", name: "corrige-login"), WorkPlace(id: "/w/novo-dashboard", name: "novo-dashboard")]
private let many = (1...11).map { WorkProject(id: "/p\($0)", name: "project \($0)") }

@MainActor
let placeMenuChecks: [(name: String, body: Checks.Body)] = [
    ("the place's menu without tasks: every project in the sidebar's order, the current one checked, then its page and settings", {
        let page = ["---", "Project Page", "Memory", "Automations", "Project Settings…"]
        expect(lines(menu(three, current: "/bkdg")) == ["[Projects]", "✓ bkdg", "Portfolio", "notes", "New Project…"] + page,
               "\(lines(menu(three, current: "/bkdg")))")
        expect(lines(menu(three, current: "/notes")) == ["[Projects]", "bkdg", "Portfolio", "✓ notes", "New Project…"] + page, "the order stays")
    }),
    ("with tasks: their group under the project's name, the check where you are", {
        let main = lines(menu(three, current: "/bkdg", tasks: two))
        expect(main == ["[Projects]", "✓ bkdg", "Portfolio", "notes", "New Project…", "---", "[bkdg]", "✓ Terminals", "corrige-login",
                        "novo-dashboard", "---", "Project Page", "Memory", "Automations", "Project Settings…"], "\(main)")
        let task = lines(menu(three, current: "/bkdg", tasks: two, place: "/w/novo-dashboard"))
        expect(task.filter { $0.hasPrefix("✓") } == ["✓ bkdg", "✓ novo-dashboard"], "\(task)")
    }),
    ("the task you are in, for the bar's name: by its worktree, none in the project's own terminals", {
        expect(PlaceMenu.task(at: "/w/novo-dashboard", among: two)?.name == "novo-dashboard")
        expect(PlaceMenu.task(at: "", among: two) == nil && PlaceMenu.task(at: nil, among: two) == nil && PlaceMenu.task(at: "pages", among: two) == nil)
    }),
    ("no project: only the projects, none checked", {
        let entries = lines(menu(three, current: nil, tasks: two))
        expect(entries == ["[Projects]", "bkdg", "Portfolio", "notes", "New Project…"], "\(entries)")
        expect(lines(menu([], current: nil)) == ["[Projects]", "New Project…"])
    }),
    ("past 8 projects: 8 of them, the current always there, and Find Project…", {
        let names = { (current: String, count: Int) in lines(menu(Array(many.prefix(count)), current: current)).prefix { $0 != "---" } }
        expect(names("/p1", 8).count == 10 && !names("/p1", 8).contains("Find Project…"), "8 fit: \(names("/p1", 8))")
        expect(Array(names("/p2", 11)) == ["[Projects]", "project 1", "✓ project 2"] + (3...8).map { "project \($0)" } + ["Find Project…", "New Project…"],
               "\(names("/p2", 11))")
        expect(Array(names("/p11", 11)) == ["[Projects]"] + (1...7).map { "project \($0)" } + ["✓ project 11", "Find Project…", "New Project…"],
               "\(names("/p11", 11))")
    }),
    ("every row runs a command by its id, with its folder", {
        var ran: [String] = []
        for entry in menu(many, current: "/p1", tasks: two, ran: { ran.append($0) }) where !entry.isSeparator && !entry.isCaption { entry.action() }
        expect(ran == (1...8).map { "project.go /p\($0)" } + ["project.switch", "project.create", "place.go /p1", "place.go /w/corrige-login",
                                                              "place.go /w/novo-dashboard", "project.show-overview", "memory.show-panel",
                                                              "orchestration.show-automations", "project.show-settings"], "\(ran)")
    }),
    ("each project has its avatar: the picture, sharp at 1x and 2x, else the emoji or the letters on its color", {
        let pictured = withPicture()
        defer { pictured[0].image.map { try? FileManager.default.removeItem(atPath: $0) } }
        let entries = menu(pictured, current: "/bkdg", tasks: two)
        let projects = entries.dropFirst().prefix(3)
        expect(!projects.isEmpty && projects.allSatisfy { $0.image != nil && $0.icon == nil && $0.imageSide == UILooks.pt(DesignTokens.WorkSidebar.Avatar.size) })
        expect(entries.filter { $0.title == "corrige-login" }.allSatisfy { $0.icon == .gitBranch && $0.image == nil })
        snapshot(menu(three, current: "/bkdg"), "sem-tarefas")
        snapshot(entries, "com-tarefas-e-imagem")
        snapshot(menu(three, current: "/bkdg", tasks: two, place: "/w/novo-dashboard"), "na-tarefa")
        snapshot(menu(many, current: "/p11"), "mais-de-8")
        snapshot(menu(three, current: nil), "sem-projeto")
    }),
]

/// bkdg with a picture (a file with hard edges, so a blur would show), the others as they are.
@MainActor
private func withPicture() -> [WorkProject] {
    let file = NSTemporaryDirectory() + "cadex-place-menu-\(ProcessInfo.processInfo.processIdentifier).png"
    let context = CGContext(data: nil, width: 240, height: 240, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.setFillColor(CGColor(red: 0.95, green: 0.75, blue: 0.2, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: 240, height: 240))
    context.setFillColor(CGColor(red: 0.1, green: 0.1, blue: 0.15, alpha: 1))
    context.fill(CGRect(x: 60, y: 60, width: 120, height: 40))
    context.fill(CGRect(x: 60, y: 140, width: 120, height: 40))
    try? NSBitmapImageRep(cgImage: context.makeImage()!).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: file))
    var projects = three
    projects[0].image = file
    return projects
}

/// The menu as drawn, at 1x and 2x, when CADEX_SNAPSHOT_DIR asks for it.
@MainActor
private func snapshot(_ entries: [MenuEntry], _ name: String) {
    guard let dir = ProcessInfo.processInfo.environment["CADEX_SNAPSHOT_DIR"], !entries.isEmpty else { return }
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 300), styleMask: [.borderless], backing: .buffered, defer: true)
    let old = MenuStyle.current
    defer { MenuStyle.current = old }
    typealias C = DesignTokens.Color
    MenuStyle.current = MenuStyle(background: C.bgRaised, border: C.lineControl, text: C.textPrimary, secondaryText: C.textSecondary,
                                  selection: C.bgSelected, accent: C.accentLink, keycap: C.bgButton)
    let list = PopupMenuPanel(entries: entries, parent: window).list
    for scale in [1, 2] {
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(list.bounds.width) * scale, pixelsHigh: Int(list.bounds.height) * scale,
                                      bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                      bytesPerRow: 0, bitsPerPixel: 0)!
        bitmap.size = list.bounds.size
        list.cacheDisplay(in: list.bounds, to: bitmap)
        try? bitmap.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(dir)/place-menu-\(name)@\(scale)x.png"))
    }
}
