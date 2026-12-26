import AppKit
import CCadex
import Checks
@testable import Terminal

// Tests of the terminal feature. Run with `make macos-test` (see
// shared/checks/Checks.swift for why this is an executable).

let keepExit = await Checks.run(keepChecks)
let shellExit = await Checks.run(shellIntegrationChecks)
let dressExit = await Checks.run(dressChecks)
let inputFieldExit = await Checks.run(inputFieldChecks)
let footPinExit = await Checks.run(footPinChecks)
let highlightExit = await Checks.run(highlightChecks)
let phoneExit = await Checks.run(phoneChecks)
let seenExit = await Checks.run(seenChecks)
let heldExit = await Checks.run(heldChecks)
let exitCode = await Checks.run([
    ("the scrollbar's marks: at the cursor's row of the whole history, amber wins, gone with a clear", {
        let bar = TerminalScrollbar(frame: NSRect(x: 0, y: 0, width: 8, height: 400))
        bar.update(total: 100, offset: 60, rows: 40)
        bar.mark(cursorRow: 5, needs: false)
        expect(bar.marks == [TerminalScrollbar.Mark(row: 65, needs: false)], "\(bar.marks)")
        bar.mark(cursorRow: 5, needs: true)
        expect(bar.marks.count == 1 && bar.marks[0].needs, "one mark per row, the amber kept")
        expect(bar.thumbRect().map { $0.maxY.rounded() } == 400, "at the bottom of the history, the thumb is at the bottom")
        bar.update(total: 40, offset: 0, rows: 40)
        expect(bar.marks.isEmpty && bar.thumbRect() == nil, "cleared: no marks, nothing to scroll")
    }),
    ("special keys go to the core's encoder", {
        expect(KeyEncoding.route(keyCode: 36, modifiers: [], optionAsMeta: false) == .core(key: UInt16(CADEX_KEY_ENTER), mods: 0))
        expect(KeyEncoding.route(keyCode: 126, modifiers: [], optionAsMeta: false) == .core(key: UInt16(CADEX_KEY_UP), mods: 0))
        expect(KeyEncoding.route(keyCode: 122, modifiers: [], optionAsMeta: false) == .core(key: UInt16(CADEX_KEY_F1), mods: 0))
        expect(KeyEncoding.route(keyCode: 111, modifiers: [], optionAsMeta: false) == .core(key: UInt16(CADEX_KEY_F12), mods: 0))
        let ctrlRight = KeyEncoding.route(keyCode: 124, modifiers: .control, optionAsMeta: false)
        expect(ctrlRight == .core(key: UInt16(CADEX_KEY_RIGHT), mods: UInt8(CADEX_MOD_CTRL)), "\(ctrlRight)")
    }),
    ("Option moves and deletes by word", {
        expect(KeyEncoding.route(keyCode: 123, modifiers: .option, optionAsMeta: false) == .macEditing("\u{1B}b"))
        expect(KeyEncoding.route(keyCode: 124, modifiers: .option, optionAsMeta: true) == .macEditing("\u{1B}f"))
        expect(KeyEncoding.route(keyCode: 51, modifiers: .option, optionAsMeta: false) == .macEditing("\u{1B}\u{7F}"))
    }),
    ("Command jumps and deletes to the ends of the line", {
        expect(KeyEncoding.route(keyCode: 123, modifiers: .command, optionAsMeta: false) == .macEditing("\u{01}"))
        expect(KeyEncoding.route(keyCode: 124, modifiers: .command, optionAsMeta: false) == .macEditing("\u{05}"))
        expect(KeyEncoding.route(keyCode: 51, modifiers: .command, optionAsMeta: false) == .macEditing("\u{15}"))
        // Other ⌘ shortcuts (⌘V, ⌘K) are not line editing.
        expect(KeyEncoding.route(keyCode: 9, modifiers: .command, optionAsMeta: false) == .text)
    }),
    ("control combinations go to the core as text with Ctrl", {
        expect(KeyEncoding.route(keyCode: 8, modifiers: .control, optionAsMeta: false) == .core(key: UInt16(CADEX_KEY_NONE), mods: UInt8(CADEX_MOD_CTRL)))
    }),
    ("left Option is Meta only when configured", {
        let leftOption = NSEvent.ModifierFlags(rawValue: NSEvent.ModifierFlags.option.rawValue | 0x20)
        let rightOption = NSEvent.ModifierFlags(rawValue: NSEvent.ModifierFlags.option.rawValue | 0x40)
        expect(KeyEncoding.route(keyCode: 11, modifiers: leftOption, optionAsMeta: false) == .text)
        expect(KeyEncoding.route(keyCode: 11, modifiers: leftOption, optionAsMeta: true) == .core(key: UInt16(CADEX_KEY_NONE), mods: UInt8(CADEX_MOD_ALT)))
        expect(KeyEncoding.route(keyCode: 11, modifiers: rightOption, optionAsMeta: true) == .text)
    }),
    ("text goes to the input system so accents compose", {
        expect(KeyEncoding.route(keyCode: 0, modifiers: [], optionAsMeta: false) == .text)
        expect(KeyEncoding.route(keyCode: 0, modifiers: .shift, optionAsMeta: false) == .text)
    }),
    ("position to cell with padding and Retina scale", {
        // 8 pt padding at scale 2 is 16 px; cells 16x32 px; a 400x300 pt view.
        let g = TerminalGeometry(viewSize: CGSize(width: 400, height: 300), scale: 2, padding: 8,
                                 cellWidth: 16, cellHeight: 32, cols: 48, rows: 17)
        // Top-left cell: AppKit's y grows upward, so the top is y = 300.
        let first = g.pointer(at: CGPoint(x: 9, y: 291))
        expect(first.col == 0 && first.row == 0, "\(first.col),\(first.row)")
        expect(first.x == 18 && first.y == 18, "\(first.x),\(first.y)")
        // Column 3 spans 16 + 3*16 = 64 px to 80 px (32..40 pt); row 2 spans
        // 16 + 2*32 = 80 px to 112 px (40..56 pt down).
        let inner = g.pointer(at: CGPoint(x: 34, y: 300 - 41))
        expect(inner.col == 3 && inner.row == 2, "\(inner.col),\(inner.row)")
        // Outside the grid clamps to the edge cells.
        let outside = g.pointer(at: CGPoint(x: -20, y: -50))
        expect(outside.col == 0 && outside.row == 16, "\(outside.col),\(outside.row)")
        expect(first.padding_left == 16 && first.view_height == 600 && first.cell_width == 16)
    }),
    ("mouse events for programs are in pixels from the top-left", {
        let g = TerminalGeometry(viewSize: CGSize(width: 400, height: 300), scale: 2, padding: 8,
                                 cellWidth: 16, cellHeight: 32, cols: 48, rows: 17)
        let e = g.mouseEvent(at: CGPoint(x: 10, y: 290), action: CADEX_MOUSE_PRESS,
                             button: CADEX_MOUSE_BUTTON_LEFT, mods: 0)
        expect(e.x == 20 && e.y == 20, "\(e.x),\(e.y)")
        expect(e.view_width == 800 && e.view_height == 600 && e.padding == 16)
        expect(e.cell_width == 16 && e.cell_height == 32 && e.button == UInt8(CADEX_MOUSE_BUTTON_LEFT))
    }),
    ("trackpad and wheel deltas become whole rows", {
        var acc = ScrollAccumulator()
        // Trackpad: 10 pt rows; 4 pt per event moves nothing until it adds up.
        expect(acc.rows(deltaY: 4, precise: true, cellHeightPoints: 10) == 0)
        expect(acc.rows(deltaY: 4, precise: true, cellHeightPoints: 10) == 0)
        expect(acc.rows(deltaY: 4, precise: true, cellHeightPoints: 10) == -1)
        // Wheel: lines; negative delta goes down (toward the bottom).
        acc.reset()
        expect(acc.rows(deltaY: -3, precise: false, cellHeightPoints: 10) == 3)
    }),
    ("⌘V order: files, then image, then text", {
        let pasteboard = NSPasteboard(name: NSPasteboard.Name("cadex-test-\(UUID().uuidString)"))
        defer { pasteboard.releaseGlobally() }
        expect(PasteContent.read(from: pasteboard) == nil, "empty clipboard pastes nothing")

        pasteboard.clearContents()
        pasteboard.setString("só texto", forType: .string)
        expect(PasteContent.read(from: pasteboard) == .text("só texto"))

        // An image and text together (a browser copy): the image wins.
        let image = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 2, pixelsHigh: 2, bitsPerSample: 8,
                                     samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                     colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        pasteboard.clearContents()
        pasteboard.setData(image.tiffRepresentation, forType: .tiff)
        pasteboard.setString("https://exemplo.com/foto.png", forType: .string)
        if case .image(let png) = PasteContent.read(from: pasteboard) {
            expect(png.starts(with: [0x89, 0x50, 0x4E, 0x47]), "not a PNG")
        } else {
            expect(false, "image did not win over text")
        }

        // Files copied in Finder come with their names as text: files win.
        let file = URL(fileURLWithPath: "/tmp/Meus Arquivos/a b.txt")
        pasteboard.clearContents()
        pasteboard.writeObjects([file as NSURL])
        expect(PasteContent.read(from: pasteboard) == .files([file]))
    }),
    ("pasted paths are escaped by the core", {
        expect(TerminalSession.quotePaths(["/tmp/a b.txt", "/tmp/c"]) == "'/tmp/a b.txt' /tmp/c")
        expect(TerminalSession.quotePaths(["/tmp/it's"]) == "'/tmp/it'\\''s'")
        expect(TerminalSession.quotePaths([]) == "")
    }),
    ("cell metrics are whole pixels and scale with the display", {
        let retina = TerminalFont(scale: 2).metrics
        let standard = TerminalFont(scale: 1).metrics
        expect(retina.width > 0 && retina.height > retina.width, "\(retina)")
        expect(retina.width >= standard.width * 2 - 1 && retina.width <= standard.width * 2 + 1, "\(retina) vs \(standard)")
        expect(retina.baseline < retina.height)
    }),
    ("line height and letter spacing widen the cell, the glyph centered", {
        let plain = TerminalFont(scale: 2).metrics
        let spaced = TerminalFont(scale: 2, typesetting: Typesetting(lineHeight: 1.5, letterSpacing: 1, features: ["calt", "-liga", "zero"])).metrics
        expect(spaced.height >= plain.height * 3 / 2 && spaced.height <= plain.height * 3 / 2 + 1, "\(spaced) vs \(plain)")
        expect(spaced.width == plain.width + 2 && spaced.glyphOffset == 1, "\(spaced)")
        expect(spaced.baseline > plain.baseline && spaced.baseline < spaced.height)
    }),
    ("SF Mono sets symbols letter by letter: no ligature", {
        guard let device = MTLCreateSystemDefaultDevice(),
              let atlas = GlyphAtlas(device: device, font: TerminalFont(scale: 2, typesetting: Typesetting(features: ["calt", "liga"]))) else { return }
        expect(!atlas.joins("->", bold: false, italic: false))
        expect(atlas.font.typesetting.joinsLetters)
    }),
    ("the atlas keeps letters in one channel and makes the emoji's texture with the first emoji", {
        guard let device = MTLCreateSystemDefaultDevice(), let atlas = GlyphAtlas(device: device, font: TerminalFont(scale: 2)) else { return }
        guard let letter = atlas.glyph(text: "A", bold: false, italic: false, cells: 1) else { return expect(false, "no letter") }
        expect(!letter.isColor && atlas.texture.pixelFormat == .r8Unorm && atlas.colorTexture == nil)
        var ink = [UInt8](repeating: 0, count: letter.width * letter.height)
        atlas.texture.getBytes(&ink, bytesPerRow: letter.width, from: MTLRegionMake2D(letter.x, letter.y, letter.width, letter.height), mipmapLevel: 0)
        expect(ink.max() == 255 && ink.min() == 0, "the coverage: \(ink.min() ?? 1)...\(ink.max() ?? 0)")
        let emoji = atlas.glyph(text: "🚀", bold: false, italic: false, cells: 2)
        expect(emoji?.isColor == true && atlas.colorTexture?.width == GlyphAtlas.colorSize)
        // Full, it starts over and still gives every glyph.
        for code in 0x4E00..<0x4E00 + 2500 {
            guard let glyph = atlas.glyph(text: String(UnicodeScalar(code)!), bold: false, italic: false, cells: 2) else { return expect(false, "\(code)") }
            if glyph.x + glyph.width > GlyphAtlas.size || glyph.y + glyph.height > GlyphAtlas.size { return expect(false, "outside: \(glyph)") }
        }
    }),
    ("terminals with the same font share one atlas, the queue and the pipeline", {
        guard let device = MTLCreateSystemDefaultDevice() else { return }
        var made = 0
        let first = TerminalGPU.atlas(device, key: "test SF Mono 2") { made += 1; return TerminalFont(scale: 2) }
        let second = TerminalGPU.atlas(device, key: "test SF Mono 2") { made += 1; return TerminalFont(scale: 2) }
        let other = TerminalGPU.atlas(device, key: "test SF Mono 1") { made += 1; return TerminalFont(scale: 1) }
        expect(first != nil && first === second && other !== first && made == 2, "made \(made)")
        guard let atlas = first else { return }
        let a = TerminalRenderer(device: device, atlas: atlas, pixelFormat: .bgra8Unorm)
        let b = TerminalRenderer(device: device, atlas: atlas, pixelFormat: .bgra8Unorm)
        expect(a != nil && a?.atlas === b?.atlas && a?.metrics == atlas.font.metrics)
    }),
    ("the shaders compile, minimum contrast included", {
        guard let device = MTLCreateSystemDefaultDevice() else { return }
        expect((try? device.makeLibrary(source: TerminalShaders.source, options: nil)) != nil)
    }),
    ("GPU quad layout matches the shader", {
        expect(MemoryLayout<QuadInstance>.stride == QuadInstance.shaderStride, "stride \(MemoryLayout<QuadInstance>.stride)")
    }),
    ("a session runs a shell through the core", {
        let session = try TerminalSession(cols: 80, rows: 24, shell: "/bin/sh")
        defer { session.close() }
        session.write("echo swift-$((20+3))\n")

        var found = false
        for _ in 0..<250 where !found {
            try await Task.sleep(for: .milliseconds(20))
            if let frame = session.currentFrame(), let text = frame.pointee.text {
                let bytes = UnsafeBufferPointer(start: text, count: Int(frame.pointee.text_len))
                found = String(decoding: bytes, as: UTF8.self).contains("swift-23")
            }
        }
        expect(found, "shell output never reached the frame")
    }),
    ("an agent's OSC 7501 report reaches the app with its state, kind and text", {
        let session = try TerminalSession(cols: 80, rows: 24, shell: "/bin/sh")
        defer { session.close() }
        expect(session.agentStatus() == nil, "nothing reported yet")
        var notices = 0
        session.onAgentStatus = { notices += 1 }
        // As Claude Code 2.1.325 sends it while it waits for a permission (2026-11-14).
        session.write("printf '\\033]7501;state=blocked:app=claude-code:kind=permission:msg=YXBwcm92ZSBCYXNoOiB0b3VjaCB4\\007'\n")
        for _ in 0..<250 where session.agentStatus() == nil { try await Task.sleep(for: .milliseconds(20)) }
        let status = session.agentStatus()
        expect(status == TerminalAgentStatus(state: .blocked, kind: .permission, app: "claude-code", message: "approve Bash: touch x"),
               "\(String(describing: status))")
        expect(notices >= 1 && status?.needsYou == true)
        // A finished turn with a shell left running: Claude Code 2.1.331 says "working" (2026-11-24).
        let shells = TerminalAgentStatus(state: .working, kind: .none, app: "claude-code", message: "1 shell still running")
        expect(shells.state == .done && TerminalAgentStatus(state: .working, kind: .none, app: "claude-code", message: "2 shells still running").state == .done,
               "only shells left: done")
        expect(TerminalAgentStatus(state: .working, kind: .none, app: "claude-code", message: "Running 1 shell…").state == .working, "other words: working")
    }),
    ("select all and copy through the core; typing clears the selection", {
        let session = try TerminalSession(cols: 80, rows: 24, shell: "/bin/sh")
        defer { session.close() }
        expect(session.selectedText() == nil, "no selection copies nothing")
        session.write("echo copy-$((3+4))\n")

        var copied = ""
        for _ in 0..<250 where !copied.contains("copy-7") {
            try await Task.sleep(for: .milliseconds(20))
            session.selectAll()
            copied = session.selectedText() ?? ""
        }
        expect(copied.contains("copy-7"), copied)
        session.write(" ")
        expect(!session.hasSelection)
    }),
    ("several lines into a shell without bracketed paste are not safe", {
        let session = try TerminalSession(cols: 80, rows: 24, shell: "/bin/sh")
        defer { session.close() }
        expect(session.isPasteSafe("uma linha"))
        expect(!session.isPasteSafe("ls\nrm -rf x\n"))
    }),
    ("find counts matches and links resolve through the core", {
        let session = try TerminalSession(cols: 80, rows: 24, shell: "/bin/sh")
        defer { session.close() }
        session.write("clear; echo 'achar https://cadex.dev/docs'\n")
        var link: TerminalSession.Link?
        for _ in 0..<250 where link == nil {
            try await Task.sleep(for: .milliseconds(20))
            // The echo output is on the row after the command.
            for row in 0..<4 where link == nil {
                link = session.link(atCol: 10, row: row)
            }
        }
        expect(link?.target == "https://cadex.dev/docs", "\(String(describing: link))")
        expect(link?.kind == .url && link?.start.col == 6)

        session.searchStart("cadex.dev")
        var counts = session.searchCounts()
        // `clear` wiped the command line (and the history): only the output.
        expect(counts.total == 1, "\(counts)")
        session.searchSelect(forward: true)
        counts = session.searchCounts()
        expect(counts.current == 1, "\(counts)")
        session.searchStop()
        expect(session.searchCounts().total == 0)
    }),
    ("the title a program sets reaches the app", {
        let session = try TerminalSession(cols: 80, rows: 24, shell: "/bin/sh")
        defer { session.close() }
        var titled = false
        session.onTitle = { titled = true }
        session.write("printf '\\033]2;titulo-cadex\\007'\n")
        for _ in 0..<250 where !titled {
            try await Task.sleep(for: .milliseconds(20))
        }
        expect(titled, "on_title never came")
        expect(session.title() == "titulo-cadex", session.title())
    }),
    ("a program's notification (OSC 777) reaches the app with its title and text", {
        let session = try TerminalSession(cols: 80, rows: 24, shell: "/bin/sh")
        defer { session.close() }
        var got: (String, String)?
        session.onNotification = { got = ($0, $1) }
        session.write("printf '\\033]777;notify;Build;pronto em %ss\\007' $((40+2))\n")
        for _ in 0..<250 where got == nil {
            try await Task.sleep(for: .milliseconds(20))
        }
        expect(got?.0 == "Build" && got?.1 == "pronto em 42s", "\(String(describing: got))")
    }),
    ("arrow keys reach the shell through the core", {
        let session = try TerminalSession(cols: 80, rows: 24, shell: "/bin/sh")
        defer { session.close() }
        // od shows the bytes the shell got: ESC [ A is 033 [ A.
        session.write("stty raw -echo; head -c 3 | od -c; stty sane\n")
        try await Task.sleep(for: .milliseconds(200))
        session.key(UInt16(CADEX_KEY_UP), mods: 0)

        var found = false
        for _ in 0..<250 where !found {
            try await Task.sleep(for: .milliseconds(20))
            if let frame = session.currentFrame(), let text = frame.pointee.text {
                let bytes = UnsafeBufferPointer(start: text, count: Int(frame.pointee.text_len))
                found = String(decoding: bytes, as: UTF8.self).contains("033")
            }
        }
        expect(found, "the arrow key never reached the shell")
    }),
    ("image tags are found by cell, wide characters kept apart", {
        let row = ["❯", "", " "] + "[Image #12] e [Image #3]".map(String.init)
        let tags = PastedImageTag.find(inRow: row, row: 4)
        expect(tags == [PastedImageTag(number: 12, row: 4, firstCol: 3, lastCol: 13),
                        PastedImageTag(number: 3, row: 4, firstCol: 17, lastCol: 26)], "\(tags)")
        expect(PastedImageTag.find(inRow: "[Image #] [Image 2] [Image #4".map(String.init), row: 0).isEmpty)
    }),
    ("a tag whose space was never written is still a tag (Claude Code's second image)", {
        var row = "[Image #1][Image #2]".map(String.init)
        row[16] = ""
        let tags = PastedImageTag.find(inRow: row, row: 0)
        expect(tags.map(\.number) == [1, 2], "\(tags)")
    }),
    ("a paste takes the first new tag number, even one seen before", {
        let a = URL(fileURLWithPath: "/tmp/a.png"), b = URL(fileURLWithPath: "/tmp/b.png")
        let now = Date()
        var links = PastedImageLinks()
        // #1 already on screen (an old message): only a second #1 or a new number counts.
        links.pasted(a, visible: [1: 1], now: now)
        links.pasted(b, visible: [1: 1], now: now)
        links.screenChanged(visible: [1: 1], now: now)
        expect(links.isWaiting && links.files.isEmpty)
        links.screenChanged(visible: [1: 2, 2: 1], now: now)
        expect(links.file(for: 1) == a && links.file(for: 2) == b && !links.isWaiting, "\(links.files)")
        expect(links.latest == b)
    }),
    ("a paste without a tag gives up after a while", {
        let now = Date()
        var links = PastedImageLinks()
        links.pasted(URL(fileURLWithPath: "/tmp/a.png"), visible: [:], now: now)
        links.screenChanged(visible: [7: 1], now: now.addingTimeInterval(PastedImageLinks.wait + 1))
        expect(links.files.isEmpty && !links.isWaiting)
    }),
    ("the session reads image tags off the screen", {
        let session = try TerminalSession(cols: 80, rows: 24, shell: "/bin/sh")
        session.write("printf '[Image #%d]\\n' 5\r")
        var tags: [PastedImageTag] = []
        for _ in 0..<250 where tags.isEmpty {
            try await Task.sleep(for: .milliseconds(20))
            tags = session.visibleImageTags().filter { $0.firstCol == 0 }
        }
        expect(tags.first?.number == 5, "\(tags)")
    }),
])
exit(heldExit != 0 ? heldExit : seenExit != 0 ? seenExit : keepExit != 0 ? keepExit : shellExit != 0 ? shellExit : dressExit != 0 ? dressExit : inputFieldExit != 0 ? inputFieldExit : footPinExit != 0 ? footPinExit : highlightExit != 0 ? highlightExit : phoneExit != 0 ? phoneExit : exitCode)
