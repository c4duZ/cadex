import AppKit
import Checks
@testable import Sidebar
import StateGlyph
import Strings
@testable import UILooks

// The sidebar drawn off screen, one picture per state, beside the mockup
// docs/design/sidebar/7-cada-linha-conta.html (option B). Only with CADEX_SNAPSHOT_DIR; the names and
// the messages are made up.

private let blue = [0.60, 0.72, 0.96], gold = [0.93, 0.78, 0.47], green = [0.58, 0.82, 0.66]

private func terminal(_ id: String, _ name: String, _ state: GlyphState?, _ says: String = "", unseen: Bool = false) -> WorkPlace {
    WorkPlace(id: id, name: name, isMain: true, state: state, says: says, unseen: unseen)
}

private func project(_ name: String, _ tint: [Double]?, _ places: [WorkPlace], open: Bool = true) -> WorkProject {
    WorkProject(id: "/" + name, name: name, tint: tint, terminals: places.count, waiting: places.filter { $0.state == .needs }.count,
                expanded: open, places: places)
}

private func scene(_ first: WorkPlace) -> [WorkProject] {
    [project("sample-app", blue, [
        first,
        terminal("2", "Second conversation", .working, "Reading Settings.swift and the tests that go with it"),
        terminal("3", "Third conversation, a name that is long", .done, "Finished 4m ago", unseen: true),
        terminal("4", "Fourth conversation", .idle, "Idle for 2h"),
        terminal("5", "zsh", nil),
     ]),
     project("folded-one", gold, [terminal("6", "a", .needs), terminal("7", "b", .working), terminal("8", "c", nil)], open: false),
     project("Quiet", green, []), project("No color", nil, [])]
}

private let calm = terminal("1", "First conversation", .working, "Running the tests")
private let asking = terminal("1", "First conversation", .needs, "Wants to run make check && open the page that comes after it")

private let many = (1...12).map { n -> WorkProject in
    let states: [GlyphState?] = [.done, .working, nil, .idle, .failed, .needs]
    return project("project-\(n)", [blue, gold, green][n % 3], (0..<(n % 5 + (n == 6 ? 8 : 0))).map { t in
        let state = states[(n * 3 + t) % 6]
        return terminal("\(n)-\(t)", "Conversation \(t + 1)", state, state == nil ? "" : "What it says, line \(t + 1)")
    }, open: n < 4)
}

/// The view over `ground` (what lies behind a translucent window), into dir/name.png at 2x.
@MainActor
private func picture(_ name: String, _ dir: String, width: CGFloat = 248, height: CGFloat = 560, ground: NSColor? = nil, hover: String? = nil,
                     _ fill: (WorkSidebarView) -> Void) {
    let view = WorkSidebarView { _ in }
    view.onOpenProjectPage = { _ in }
    view.frame = NSRect(x: 0, y: 0, width: width, height: height)
    let back = NSView(frame: view.frame)
    back.wantsLayer = true
    back.layer?.backgroundColor = (ground ?? DesignTokens.solid(DesignTokens.Color.bgSidebar)).cgColor
    back.addSubview(view)
    let window = NSWindow(contentRect: view.frame, styleMask: [.borderless], backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    window.contentView = back
    fill(view)
    if let hover { view.rows.first { $0.title == hover }?.mouseEntered(with: pointer()) }
    back.layoutSubtreeIfNeeded()
    view.updateEdge()
    back.layoutSubtreeIfNeeded()
    let pixels = NSSize(width: width * 2, height: height * 2)
    guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(pixels.width), pixelsHigh: Int(pixels.height), bitsPerSample: 8, samplesPerPixel: 4,
                                        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return }
    bitmap.size = view.frame.size
    back.cacheDisplay(in: back.bounds, to: bitmap)
    try? bitmap.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: dir + "/" + name + ".png"))
}

@MainActor
let pictureChecks: [(name: String, body: Checks.Body)] = [
    ("the pictures of the Work list, by state (CADEX_SNAPSHOT_DIR)", {
        guard let dir = ProcessInfo.processInfo.environment["CADEX_SNAPSHOT_DIR"] else { return }
        defer { DesignTokens.applyTheme(chrome: nil, text: nil); Strings.language = .en }
        let shown = { (projects: [WorkProject]) in { (view: WorkSidebarView) in view.show(projects, place: "2") } }
        picture("sidebar-normal", dir, shown(scene(calm)))
        picture("sidebar-waiting", dir, shown(scene(asking)))
        picture("sidebar-hover", dir, hover: "sample-app", shown(scene(calm)))
        picture("sidebar-many", dir, height: 700, shown(many))
        picture("sidebar-240", dir, width: 240, shown(scene(asking)))
        picture("sidebar-400", dir, width: 400, shown(scene(asking)))
        picture("sidebar-nothing-open", dir) { view in
            view.showRecents([WorkRecent(project: WorkProject(id: "/a", name: "sample-app", tint: blue), when: "yesterday"),
                              WorkRecent(project: WorkProject(id: "/b", name: "Quiet"), when: "2 days")], openShortcut: "⌃⌘N")
        }
        DesignTokens.applyTheme(chrome: nil, text: nil, glass: true)
        picture("sidebar-glass-dark", dir, ground: NSColor(srgbRed: 0.16, green: 0.18, blue: 0.22, alpha: 1), shown(scene(asking)))
        let day = (chrome: NSColor(srgbRed: 0.94, green: 0.945, blue: 0.955, alpha: 1), text: NSColor(srgbRed: 0.11, green: 0.12, blue: 0.14, alpha: 1))
        DesignTokens.applyTheme(chrome: day.chrome, text: day.text)
        picture("sidebar-light", dir, shown(scene(asking)))
        DesignTokens.applyTheme(chrome: day.chrome, text: day.text, glass: true)
        picture("sidebar-glass-light", dir, ground: NSColor(srgbRed: 0.80, green: 0.84, blue: 0.90, alpha: 1), shown(scene(asking)))
        DesignTokens.applyTheme(chrome: nil, text: nil)
        Strings.language = .pt
        picture("sidebar-pt", dir, shown(scene(terminal("1", "Primeira conversa", .failed, "Falhou há 12m"))))
    }),
]
