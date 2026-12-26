import AppKit
import Checks
@testable import UILooks

// Tests of the interface's zoom, density and font. Run with `make macos-test`
// (see shared/checks/Checks.swift for why this is an executable).

/// Counts the actions a framed popup sends.
@MainActor final class PopupProbe: NSObject {
    var fired = 0
    @objc func fire() { fired += 1 }
}

let exitCode = await Checks.run([
    ("under glass the quiet texts rise toward the primary, so they read over a light wallpaper", {
        // The owner, 2026-11-27: New Project…, the sidebar's foot and the status bar's left vanished
        // in full screen over a light wallpaper.
        defer { DesignTokens.applyTheme(chrome: nil, text: nil, glass: false) }
        func brightness(_ c: NSColor) -> CGFloat { (c.usingColorSpace(.sRGB) ?? c).brightnessComponent }
        DesignTokens.applyTheme(chrome: nil, text: nil, glass: false)
        let solid = (brightness(DesignTokens.Color.textMuted), brightness(DesignTokens.Color.textTertiary))
        DesignTokens.applyTheme(chrome: nil, text: nil, glass: true)
        let glass = (brightness(DesignTokens.Color.textMuted), brightness(DesignTokens.Color.textTertiary))
        expect(glass.0 > solid.0 + 0.1 && glass.1 > solid.1 + 0.1, "muted \(solid.0)→\(glass.0), tertiary \(solid.1)→\(glass.1)")
        expect(glass.1 < brightness(DesignTokens.Color.textPrimary), "still below the primary")
    }),
    ("the window opacity slider is the glass's strength: its floor is the strong glass, its top a solid window", {
        // The owner, 2026-11-27: "os 10% do vidro forte sejam os 10% aqui"; the strong glass held
        // 0.62 at every slider position before. The floor is 0.57 since 2026-12-26, the ground of the
        // mockup the owner chose, with their yes; the slider is still theirs.
        defer { Glass.set(opacity: nil) }
        var tints: [CGFloat] = []
        for opacity in [0.1, 0.5, 0.999] as [CGFloat] {
            Glass.set(opacity: opacity, strong: true)
            tints.append(Glass.tint ?? 0)
        }
        expect(abs(tints[0] - 0.57) < 0.001, "10% is the strong glass: \(tints[0])")
        expect(tints[0] < tints[1] && tints[1] < tints[2], "each position its own glass: \(tints)")
        expect(tints[2] > 0.99, "the top nearly solid: \(tints[2])")
    }),
    ("under the strong glass a borderless rounded panel keeps its frost cut to its corners, and only a titled window takes the square window blur", {
        // The owner's screenshot, 2026-11-27: a blurred square around ⌘K's rounded corners.
        Glass.set(opacity: 0.3, strong: true)
        defer { Glass.set(opacity: nil) }
        let titled = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 200, height: 100), styleMask: [.titled], backing: .buffered, defer: true)
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 200, height: 100), styleMask: [.borderless], backing: .buffered, defer: true)
        titled.isReleasedWhenClosed = false
        panel.isReleasedWhenClosed = false
        expect(Glass.blursWindow(titled) && !Glass.blursWindow(panel), "the window blur only in a titled window")
        let box = NSView(frame: NSRect(x: 0, y: 0, width: 200, height: 100))
        box.wantsLayer = true
        box.layer?.cornerRadius = 14
        panel.contentView = box
        Glass.dress(box, .black)
        guard let pane = box.subviews.first(where: { $0 is GlassPane }) as? GlassPane else { return expect(false, "no glass") }
        expect(!pane.frost.isHidden, "the panel keeps its frost under the strong glass")
        expect(pane.frost.maskImage != nil, "cut to the box's corners")
        Glass.set(opacity: 0.3, strong: false)
        expect(!Glass.blursWindow(titled), "no window blur without the strong glass")
    }),
    ("what floats over the window follows the slider: only the blur of the system's frost, and a tint lighter than the window's", {
        // The owner's screenshots, 2026-12-25: at 10% the menus and the cards were nearly black.
        Glass.set(opacity: 0.1, strong: true)
        defer { Glass.set(opacity: nil) }
        expect(abs((Glass.overTint ?? 0) - Glass.floorOverTint) < 0.001 && Glass.overTint! < Glass.tint!, "\(String(describing: Glass.overTint))")
        let panel = NSPanel(contentRect: NSRect(x: -4000, y: -4000, width: 200, height: 100), styleMask: [.borderless], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        let box = NSView(frame: NSRect(x: 0, y: 0, width: 200, height: 100))
        panel.contentView = box
        Glass.dress(box, .black)
        box.layoutSubtreeIfNeeded()
        // The system builds the material only in a window that shows: far off the screen, without focus.
        panel.orderFrontRegardless()
        defer { panel.orderOut(nil) }
        try await Task.sleep(for: .milliseconds(300))
        guard let pane = box.subviews.first(where: { $0 is GlassPane }) as? GlassPane else { return expect(false, "no glass") }
        let material = pane.frost.layer?.sublayers?.first { ($0.sublayers ?? []).count > 1 }
        let shown = (material?.sublayers ?? []).filter { !$0.isHidden }.map { NSStringFromClass(type(of: $0)) }
        expect(shown.count == 1 && shown[0].contains("Backdrop"), "\(shown)")
        Glass.set(opacity: 0.999, strong: true)
        expect(Glass.overTint! > 0.99, "the top nearly solid")
    }),
    ("a popup framed after its target and action were set still sends its action", {
        // The cell holds them; the frame's cell dropped them and every popup in Settings and the
        // project's memory place did nothing (the owner, 2026-11-27).
        let probe = PopupProbe()
        let popup = NSPopUpButton()
        popup.addItems(withTitles: ["a", "b"])
        popup.selectItem(at: 1)
        popup.target = probe
        popup.action = #selector(PopupProbe.fire)
        _ = FrameField.popup(popup)
        expect(popup.target === probe && popup.action == #selector(PopupProbe.fire), "target and action kept")
        expect(popup.indexOfSelectedItem == 1, "the selection kept")
        popup.sendAction(popup.action, to: popup.target)
        expect(probe.fired == 1, "the action reaches its target")
    }),
    ("by default every design size comes back unchanged", {
        UILooks.configure(zoom: 1, compact: false, fontFamily: "", fontSize: 13)
        expect(UILooks.font(13).pointSize == 13 && UILooks.pt(38) == 38 && UILooks.rowHeight(22) == 22)
        expect(UILooks.font(12, weight: .medium) == NSFont.systemFont(ofSize: 12, weight: .medium))
    }),
    ("zoom 1.25 scales fonts and sizes", {
        UILooks.configure(zoom: 1.25, compact: false, fontFamily: "", fontSize: 13)
        expect(UILooks.font(13).pointSize == 16.25, "\(UILooks.font(13).pointSize)")
        expect(UILooks.pt(38) == 47.5)
        expect(UILooks.monospaced(11).pointSize == 13.75)
    }),
    ("compact tightens heights only", {
        UILooks.configure(zoom: 1, compact: true, fontFamily: "", fontSize: 13)
        expect(UILooks.rowHeight(20) == 17 && UILooks.pt(20) == 20)
    }),
    ("the base font size scales the design sizes", {
        UILooks.configure(zoom: 1, compact: false, fontFamily: "", fontSize: 19.5)
        expect(UILooks.font(12).pointSize == 18)
    }),
    ("a chosen family keeps the weight; a missing one is the system font", {
        UILooks.configure(zoom: 1, compact: false, fontFamily: "Helvetica Neue", fontSize: 13)
        let bold = UILooks.font(13, weight: .bold)
        expect(bold.familyName == "Helvetica Neue" && bold.fontDescriptor.symbolicTraits.contains(.bold))
        UILooks.configure(zoom: 1, compact: false, fontFamily: "No Such Font", fontSize: 13)
        expect(UILooks.font(13) == NSFont.systemFont(ofSize: 13))
    }),
    ("the frame follows a theme: Cadex Night keeps the mockups' colors; another theme's repaints a built view", {
        let night = DesignTokens.Color.bgSidebar
        expect(ColorKey(night) == ColorKey(DesignTokens.rgb(0x131417)), "Cadex Night: the mockup's value")
        let view = NSView(frame: NSRect(x: 0, y: 0, width: 10, height: 10))
        view.wantsLayer = true
        view.layer?.backgroundColor = DesignTokens.Color.bgSidebar.cgColor
        let label = NSTextField(labelWithString: "x")
        label.textColor = DesignTokens.Color.textMuted
        view.addSubview(label)
        let before = DesignTokens.themedColors()
        // A light theme: white frame, near-black text.
        expect(DesignTokens.applyTheme(chrome: DesignTokens.rgb(0xFFFFFF), text: DesignTokens.rgb(0x1F2328)))
        DesignTokens.repaint(view, from: before)
        let sidebar = DesignTokens.Color.bgSidebar
        expect(ColorKey(sidebar) != ColorKey(night) && sidebar.usingColorSpace(.sRGB)!.redComponent > 0.9, "a light sidebar: \(sidebar)")
        expect(view.layer?.backgroundColor.map { ColorKey($0) } == ColorKey(sidebar.cgColor), "the built layer repainted")
        expect(ColorKey(label.textColor!) == ColorKey(DesignTokens.Color.textMuted), "the built label repainted")
        expect(ColorKey(DesignTokens.Color.stateNeeds) == ColorKey(DesignTokens.rgb(0xF2A93B)), "a state keeps its color in every theme")
        expect(!DesignTokens.applyTheme(chrome: DesignTokens.rgb(0xFFFFFF), text: DesignTokens.rgb(0x1F2328)), "the same theme changes nothing")
        DesignTokens.applyTheme(chrome: nil, text: nil)
        expect(ColorKey(DesignTokens.Color.bgSidebar) == ColorKey(night), "back to Cadex Night")
    }),
    ("the primary button and the chosen pill read in every theme, built in it or repainted", {
        // Its label stayed #111214 over the theme's text color: 1.14:1 in Cadex Day (2026-12-23).
        func contrast(_ a: NSColor, _ b: NSColor) -> CGFloat {
            func light(_ color: NSColor) -> CGFloat {
                let c = color.usingColorSpace(.sRGB)!
                let v = [c.redComponent, c.greenComponent, c.blueComponent].map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
                return 0.2126 * v[0] + 0.7152 * v[1] + 0.0722 * v[2]
            }
            return (max(light(a), light(b)) + 0.05) / (min(light(a), light(b)) + 0.05)
        }
        @MainActor func label(_ button: NSButton) -> NSColor { button.attributedTitle.attribute(.foregroundColor, at: 0, effectiveRange: nil) as! NSColor }
        defer { DesignTokens.applyTheme(chrome: nil, text: nil) }
        let button = DesignButton.make("New task", .primary) {}
        let pane = NSView()
        pane.wantsLayer = true
        pane.layer?.backgroundColor = DesignTokens.Color.bgPaneIdle.cgColor
        button.addSubview(pane)
        expect(ColorKey(label(button)) == ColorKey(DesignTokens.rgb(0x111214)), "Cadex Night: the mockup's")
        for (chrome, text, glass) in [(0xF9F9FA, 0x1D1F23, false), (0xFFFFFF, 0x1F2328, true), (0x101214, 0xE0E0E0, false), (0x101214, 0xE0E0E0, true)] as [(UInt32, UInt32, Bool)] {
            let before = DesignTokens.themedColors()
            DesignTokens.applyTheme(chrome: DesignTokens.rgb(chrome), text: DesignTokens.rgb(text), glass: glass)
            DesignTokens.repaint(button, from: before)
            for (name, one) in [("repainted", button), ("built", DesignButton.make("New task", .primary) {})] {
                let ratio = contrast(label(one), NSColor(cgColor: one.layer!.backgroundColor!)!)
                expect(ratio > 7 && label(one).alphaComponent == 1, "\(name), \(String(chrome, radix: 16)) glass \(glass): \(ratio)")
            }
            // The idle pane's ground has the same color in the mockups: it still turns to glass.
            expect(ColorKey(pane.layer!.backgroundColor!) == ColorKey(DesignTokens.Color.bgPaneIdle.cgColor), "the pane's ground, glass \(glass)")
        }
    }),
    ("a label repainted once: its new color is not taken for another token's old one", {
        let label = NSTextField(labelWithString: "Uncommitted")
        label.textColor = DesignTokens.Color.textPrimary
        let before = DesignTokens.themedColors()
        // Cadex Day: its text #1D1F23 is Cadex Night's bg.chip.
        DesignTokens.applyTheme(chrome: DesignTokens.rgb(0xF9F9FA), text: DesignTokens.rgb(0x1D1F23))
        DesignTokens.repaint(label, from: before)
        expect(ColorKey(label.textColor!) == ColorKey(DesignTokens.Color.textPrimary), "\(label.textColor!)")
        DesignTokens.applyTheme(chrome: nil, text: nil)
    }),
    ("a plain label repainted still follows the color set after (the Work | Files switch, 2026-11-20)", {
        let label = NSTextField(labelWithString: "Work")
        label.textColor = DesignTokens.Color.textPrimary
        let before = DesignTokens.themedColors()
        DesignTokens.applyTheme(chrome: DesignTokens.rgb(0x101214), text: DesignTokens.rgb(0xE0E0E0))
        DesignTokens.repaint(label, from: before)
        label.textColor = DesignTokens.Color.textMuted
        var drawn: NSColor?
        label.attributedStringValue.enumerateAttribute(.foregroundColor, in: NSRange(location: 0, length: 4)) { value, _, _ in drawn = value as? NSColor }
        expect(drawn.map { ColorKey($0) } == ColorKey(DesignTokens.Color.textMuted), "the word draws the new color: \(String(describing: drawn))")
        DesignTokens.applyTheme(chrome: nil, text: nil)
    }),
    ("a translucent window: the grounds turn to glass, cards to a denser one, and text in a ground's color stays solid", {
        let view = NSView(frame: NSRect(x: 0, y: 0, width: 10, height: 10))
        view.wantsLayer = true
        view.layer?.backgroundColor = DesignTokens.Color.bgChrome.cgColor
        let card = NSView(), label = NSTextField(labelWithString: "Open PR")
        card.wantsLayer = true
        card.layer?.backgroundColor = DesignTokens.Color.bgCard.cgColor
        label.textColor = DesignTokens.Color.bgPaneIdle
        view.addSubview(card); view.addSubview(label)
        var before = DesignTokens.themedColors()
        expect(DesignTokens.applyTheme(chrome: nil, text: nil, glass: true))
        DesignTokens.repaint(view, from: before)
        expect(DesignTokens.Color.bgChrome.alphaComponent < 0.05 && DesignTokens.Color.bgCard.alphaComponent == DesignTokens.cardOpacity)
        expect(view.layer!.backgroundColor!.alpha < 0.05 && abs(card.layer!.backgroundColor!.alpha - DesignTokens.cardOpacity) < 0.01, "the ground is glass, the card a denser one")
        expect(label.textColor!.alphaComponent == 1, "the text stays solid")
        before = DesignTokens.themedColors()
        DesignTokens.applyTheme(chrome: nil, text: nil)
        DesignTokens.repaint(view, from: before)
        expect(ColorKey(view.layer!.backgroundColor!) == ColorKey(DesignTokens.Color.bgChrome.cgColor) && card.layer!.backgroundColor!.alpha == 1, "solid again")
    }),
    ("a small picture: reduced to the exact pixels, a color never past its alpha, one tile per screen", {
        let context = CGContext(data: nil, width: 240, height: 240, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 80, y: 0, width: 80, height: 240))
        let tile = SharpPicture.tile(context.makeImage()!, pixels: 24)!
        let bytes = [UInt8](tile.dataProvider!.data! as Data)
        expect(tile.width == 24 && bytes.count >= 24 * 24 * 4)
        expect(bytes[12 * tile.bytesPerRow + 12 * 4] == 255 && bytes[12 * tile.bytesPerRow + 2 * 4 + 3] == 0, "the bar, and nothing beside it")
        expect((0..<24 * 24).allSatisfy { bytes[$0 * 4] <= bytes[$0 * 4 + 3] })
        let file = NSTemporaryDirectory() + "sharp-\(UUID().uuidString).png"
        try? NSBitmapImageRep(cgImage: context.makeImage()!).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: file))
        expect(SharpPicture.image(path: file, side: 16)?.representations.map(\.pixelsWide) == [16, 32])
        try? FileManager.default.removeItem(atPath: file)
        expect(SharpPicture.image(path: file, side: 16) == nil, "a file gone: none")
    }),
    ("a sheet with a lit place: the rest of the window dimmed, the place and the panel not", {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 900, height: 600), styleMask: [.titled], backing: .buffered, defer: false)
        let host = NSView(frame: NSRect(x: 0, y: 0, width: 900, height: 600))
        host.wantsLayer = true
        host.layer?.backgroundColor = NSColor.white.cgColor
        window.contentView = host
        let red = NSView()
        red.wantsLayer = true
        red.layer?.backgroundColor = NSColor.red.cgColor
        red.heightAnchor.constraint(equalToConstant: 200).isActive = true
        let sheet = FrameSheet.show(in: window, title: "Edit", text: nil, body: red, primary: "Save", cancel: "Cancel",
                                    lit: { NSRect(x: 10, y: 500, width: 100, height: 30) }) { _ in }
        host.layoutSubtreeIfNeeded()
        let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
        host.cacheDisplay(in: host.bounds, to: bitmap)
        let scale = CGFloat(bitmap.pixelsWide) / 900
        @MainActor func at(_ x: CGFloat, _ y: CGFloat) -> NSColor? { bitmap.colorAt(x: Int(x * scale), y: Int((600 - y) * scale))?.usingColorSpace(.sRGB) }
        expect((at(60, 515)?.redComponent ?? 0) > 0.95, "the place is lit: \(String(describing: at(60, 515)))")
        expect((at(60, 85)?.redComponent ?? 1) < 0.7, "its mirror is not (a flipped view): \(String(describing: at(60, 85)))")
        let inside = red.convert(NSPoint(x: red.bounds.midX, y: red.bounds.midY), to: nil)
        expect((at(inside.x, inside.y)?.redComponent ?? 0) > 0.9, "the panel is over the dimming: \(String(describing: at(inside.x, inside.y)))")
        sheet?.finish(false)
    }),
    ("out-of-range values are clamped", {
        UILooks.configure(zoom: 9, compact: false, fontFamily: "", fontSize: 1)
        expect(UILooks.zoom == 1.5 && UILooks.fontSize == 9)
        UILooks.configure(zoom: 1, compact: false, fontFamily: "", fontSize: 13)
    }),
    ("a blurred picture is read as small as its blur allows, a sharp one no bigger than the screen", {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("cadex-blur-\(UUID().uuidString).png")
        defer { try? FileManager.default.removeItem(at: url) }
        let context = CGContext(data: nil, width: 1200, height: 600, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 1200, height: 600))
        try NSBitmapImageRep(cgImage: context.makeImage()!).representation(using: .png, properties: [:])!.write(to: url)
        let soft = BlurredPicture.make(url, radius: { $0 / 50 })
        expect(soft?.width == 150 && soft?.height == 75, "24 px of blur read at an eighth: \(soft?.width ?? 0)")
        let corner = soft.map { NSBitmapImageRep(cgImage: $0).colorAt(x: 0, y: 0) } ?? nil
        expect((corner?.alphaComponent ?? 0) > 0.98, "the edges do not fade")
        expect(BlurredPicture.make(url, radius: { _ in 2 })?.width == 1200, "a light blur keeps its detail")
        expect(BlurredPicture.covering(CGSize(width: 300, height: 300), url)?.width == 600, "covers the screen's taller side")
        expect(BlurredPicture.covering(CGSize(width: 9000, height: 9000), url)?.width == 1200, "never made bigger")
        expect(BlurredPicture.make(url.appendingPathExtension("gone"), radius: { _ in 9 }) == nil)
    }),
    ("the panes' ground over glass: none over a dark wallpaper, a veil over a light one, and the text reads", {
        let night = GlassGround.rgb(0x121316), text = GlassGround.rgb(0xC9CCD1)
        let golden = GlassGround.over([GlassGround.rgb(0xC19E89), GlassGround.rgb(0x202020)], ground: night, text: text, tint: 0.57)
        expect(golden.veil == 0 && GlassGround.ratio(golden.color, text) >= 3.8, "the owner's wallpaper: \(golden)")
        let white = GlassGround.over([.init(repeating: 1), .init(repeating: 0)], ground: night, text: text, tint: 0.57)
        expect(white.veil > 0.15 && white.veil <= 0.25 && GlassGround.ratio(white.color, text) >= 3.75, "pure white: \(white)")
        expect(GlassGround.over([], ground: night, text: text, tint: 0.57) == white, "a wallpaper that does not read counts as the worst")
        let day = GlassGround.over([.init(repeating: 1), .init(repeating: 0)], ground: .init(repeating: 1), text: .init(repeating: 0.1), tint: 0.62)
        expect(day.color.x < 0.8, "a light theme's worst is the dark spot: \(day)")
        let page = GlassGround.over(GlassGround.window, ground: night, text: text, tint: 0.57, most: GlassGround.mostOverWindow)
        expect(page.veil > 0.25 && page.veil < 0.35 && GlassGround.ratio(page.color, text) >= 3.8, "another app's window: \(page)")
        expect(GlassGround(veil: 0, color: .init(1, 0.5, 0)).rgb == 0xFF8000)
    }),
    ("over glass the frame's lines are light veils, and dark solid ones without it", {
        defer { DesignTokens.applyTheme(chrome: nil, text: nil) }
        DesignTokens.applyTheme(chrome: nil, text: nil, glass: true)
        let line = DesignTokens.Color.lineSubtle
        expect(line.alphaComponent < 0.15 && line.redComponent > 0.8, "\(line)")
        expect(Set(DesignTokens.glassLines.map(\.1)).count == DesignTokens.glassLines.count, "each its own alpha, for repaint")
        DesignTokens.applyTheme(chrome: nil, text: nil)
        expect(DesignTokens.Color.lineSubtle.alphaComponent == 1)
    }),
])
exit(exitCode)
