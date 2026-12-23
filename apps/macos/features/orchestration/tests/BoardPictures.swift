import AppKit
import Checks
import StateGlyph
import Strings
@testable import UILooks
@testable import Orchestration

// The board drawn off screen, beside the mockup (option B, 2026-12-23). Only with CADEX_SNAPSHOT_DIR;
// the names and the words are made up.

private let blue = [0.60, 0.72, 0.96], gold = [0.93, 0.78, 0.47], green = [0.58, 0.82, 0.66]

private func agent(_ id: Int, _ name: String, _ state: GlyphState, _ text: String = "", minutes: Int, face: ProjectFace, project: String,
                   ask: BoardAsk? = nil, unseen: Bool = false, context: Int? = nil, files: Int = 0, lines: (Int, Int)? = nil, plain: String = "Model",
                   group: String? = nil, filter: String? = nil) -> BoardCard {
    BoardCard(id: "\(id)", state: state, name: name, age: minutes < 1 ? "now" : minutes < 60 ? "\(minutes)m" : "\(minutes / 60)h",
              since: Date(timeIntervalSince1970: 1_800_000_000 - Double(minutes) * 60), text: text, ask: ask, unseen: unseen, face: face, project: project,
              agent: "Claude", context: context, files: files, added: lines?.0, removed: lines?.1, plain: plain, group: group, filter: filter)
}

private let one = ProjectFace(tint: blue, letters: "PO"), two = ProjectFace(tint: green, letters: "PT"), three = ProjectFace(letters: "PH"), four = ProjectFace(tint: gold, emoji: "🪁", letters: "KI")
private let sentence = "A long sentence from the agent, to show what happens when the words do not fit in the card"
private let few = [
    agent(1, "First conversation", .needs, minutes: 4, face: one, project: "One", ask: boardRun("a", "npm install"), context: 38, files: 2, lines: (46, 12)),
    agent(2, "Second conversation", .working, "Checking the last measurements…", minutes: 12, face: one, project: "One", context: 61, files: 3, lines: (214, 38)),
    agent(3, "Third conversation", .done, "The crop keeps the whole picture now.", minutes: 2, face: two, project: "Two", unseen: true, context: 46, files: 4, lines: (88, 41)),
]
private let many = few + [
    agent(4, "Conversation 4", .needs, minutes: 11, face: three, project: "Three", ask: boardRun("b", "npm install && npm run build -- --mode production && npm test")),
    agent(5, "Conversation 5", .needs, minutes: 7, face: four, project: "Kite", ask: BoardAsk(id: "c", kind: .question, body: "Keep the old text?", options: ["Old", "New"])),
    agent(6, "Conversation 6", .needs, minutes: 3, face: three, project: "Three", ask: BoardAsk(id: "d", kind: .question, body: "Which should I start with?", options: ["The first, long", "The second, also long", "The third"])),
    agent(7, "Conversation 7", .needs, minutes: 1, face: two, project: "Two", ask: BoardAsk(id: "e", kind: .permission, lead: "Wants to use Edit", body: "App.swift")),
    agent(8, "kite-1", .working, "Rewriting the cache layer…", minutes: 6, face: four, project: "Kite", context: 34, files: 5, lines: (88, 41), group: "Race: kite #1", filter: "Race: kite"),
    agent(9, "kite-2", .working, minutes: 6, face: four, project: "Kite", lines: (52, 12), group: "Race: kite #2", filter: "Race: kite"),
    agent(10, "Conversation 10, with a name too long for one line of the card", .working, sentence, minutes: 0, face: three, project: "Three", context: 91, files: 11, lines: (1204, 388)),
    agent(11, "Conversation 11", .working, "Reading the files…", minutes: 18, face: one, project: "One", context: 12),
    agent(12, "Conversation 12", .working, "Running the tests…", minutes: 2, face: two, project: "Two"),
    agent(13, "release-notes", .review, "Notes ready, links checked.", minutes: 15, face: two, project: "Two", context: 40, lines: (64, 3), group: "Run: release", filter: "Run: release"),
    agent(14, "kite-3", .review, sentence, minutes: 22, face: four, project: "Kite", context: 66, lines: (140, 77), group: "Race: kite #3", filter: "Race: kite"),
    agent(15, "nightly-check", .done, "Tests passed, nothing to report.", minutes: 500, face: one, project: "One", context: 9, lines: (0, 0), group: "Automation: nightly", filter: "Automations"),
    agent(16, "Conversation 16", .done, minutes: 25, face: three, project: "Three", context: 31),
    agent(17, "Conversation 17", .failed, minutes: 9, face: three, project: "Three", plain: ""),
    agent(18, "Conversation 18", .done, sentence, minutes: 64, face: two, project: "Two", context: 83, files: 7, lines: (310, 95)),
]

/// The page over `ground` (what lies behind a translucent window, under the window's own tint), at 2x.
@MainActor
private func picture(_ name: String, _ dir: String, _ cards: [BoardCard], width: CGFloat, height: CGFloat = 620, ground: NSColor? = nil, scale: CGFloat = 2) {
    let back = NSView(frame: NSRect(x: 0, y: 0, width: width, height: height)), tint = NSView(frame: back.frame)
    let board = BoardFixture(cards, width: width, height: height)
    for (view, color) in [(back, ground ?? DesignTokens.Color.bgWindow), (tint, ground == nil ? .clear : DesignTokens.solid(DesignTokens.Color.bgChrome).withAlphaComponent(0.62))] {
        view.wantsLayer = true
        view.layer?.backgroundColor = color.cgColor
    }
    board.window.contentView = back
    back.addSubview(tint)
    board.page.frame = back.bounds
    back.addSubview(board.page)
    board.settle()
    guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(width * scale), pixelsHigh: Int(height * scale), bitsPerSample: 8, samplesPerPixel: 4,
                                        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return }
    bitmap.size = back.frame.size
    back.cacheDisplay(in: back.bounds, to: bitmap)
    try? bitmap.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: dir + "/" + name + ".png"))
}

let boardPictures: [(name: String, body: Checks.Body)] = [
    ("board: the pictures by state, width and theme (CADEX_SNAPSHOT_DIR)", { @MainActor in
        guard let dir = ProcessInfo.processInfo.environment["CADEX_SNAPSHOT_DIR"] else { return }
        defer { DesignTokens.applyTheme(chrome: nil, text: nil); Strings.language = .en }
        // The page inside a window of 1300 (the sidebar takes 248), 900 and 600 (the strip takes 56).
        picture("board-b-3-1300", dir, few, width: 1052)
        picture("board-b-18-1300", dir, many, width: 1052, height: 760)
        picture("board-b-none-1300", dir, [], width: 1052, height: 300)
        picture("board-b-18-900", dir, many, width: 844, height: 1300, scale: 1)
        picture("board-b-3-900", dir, few, width: 844)
        picture("board-b-18-600", dir, many, width: 544, height: 1500, scale: 1)
        picture("board-b-3-600", dir, few, width: 544)
        DesignTokens.applyTheme(chrome: nil, text: nil, glass: true)
        picture("board-b-18-glass-dark", dir, many, width: 1052, height: 760, ground: DesignTokens.rgb(0x5E6E8C))
        let day = (chrome: DesignTokens.rgb(0xEFF1F3), text: DesignTokens.rgb(0x1D1F23))
        DesignTokens.applyTheme(chrome: day.chrome, text: day.text)
        picture("board-b-18-light", dir, many, width: 1052, height: 760)
        DesignTokens.applyTheme(chrome: day.chrome, text: day.text, glass: true)
        picture("board-b-18-glass-light", dir, many, width: 1052, height: 760, ground: DesignTokens.rgb(0x5E6E8C))
        DesignTokens.applyTheme(chrome: nil, text: nil)
        for (name, ask) in [("command", many[3].ask), ("question", many[5].ask)] {
            guard let ask else { continue }
            let view = BoardReadView(ask) { _ in }
            view.wantsLayer = true
            view.layer?.backgroundColor = DesignTokens.Popover.bg.cgColor
            view.translatesAutoresizingMaskIntoConstraints = false
            view.frame = NSRect(origin: .zero, size: view.fittingSize)
            view.layoutSubtreeIfNeeded()
            saveAutomationsSnapshot(view, "board-b-read-" + name)
        }
        Strings.language = .pt
        picture("board-b-3-pt", dir, few, width: 1052)
    }),
]
