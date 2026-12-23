import AppKit
import Checks
@testable import Projects
import Tabs

// Editing a project (plan 36 phase B): the name, the color, a picture copied in square and small,
// an emoji; all saved and back after a restart; a replaced picture leaves its folder.

@MainActor
let lookTests: [(name: String, body: Checks.Body)] = [
    ("a project's look: name, color, picture and emoji, saved and back; the old picture goes", {
        let (a, _) = folders()
        let file = tempFile()
        let projects = controller(file, window: window())
        projects.start(folder: a) { _ in nil }
        // A 300×200 image of the Mac.
        let source = tempDir().appendingPathComponent("photo.png")
        let image = NSImage(size: NSSize(width: 300, height: 200))
        image.lockFocus(); NSColor.systemPink.setFill(); NSRect(x: 0, y: 0, width: 300, height: 200).fill(); image.unlockFocus()
        try? NSBitmapImageRep(data: image.tiffRepresentation!)!.representation(using: .png, properties: [:])!.write(to: source)
        let first = projects.storeImage(from: source)
        expect(first != nil && projects.imageURL(first) != nil, "the picture is copied in")
        let stored = NSImage(contentsOf: projects.imageURL(first)!)!
        let rep = stored.representations.first!
        let drawn = NSBitmapImageRep(data: image.tiffRepresentation!)!
        expect(rep.pixelsWide == drawn.pixelsHigh && rep.pixelsHigh == drawn.pixelsHigh, "square, at the image's own resolution: \(rep.pixelsWide)×\(rep.pixelsHigh)")
        expect(projects.original(of: first)?.image.width == drawn.pixelsWide, "the original is kept whole")
        projects.setLook(ProjectLook(name: "  Cadex app  ", color: "magenta", image: first, emoji: " 🦊 "), for: a)
        expect(projects.look(of: a) == ProjectLook(name: "Cadex app", color: "magenta", image: first, emoji: "🦊"))
        let second = projects.storeImage(from: source)
        projects.setLook(ProjectLook(name: "", color: nil, image: second, emoji: ""), for: a)
        expect(projects.imageURL(first) == nil, "the replaced picture leaves the folder")
        expect((try? FileManager.default.contentsOfDirectory(atPath: projects.imagesFolder.path))?.count == 3, "with its original and its crop")
        expect(projects.look(of: a) == ProjectLook(name: (a as NSString).lastPathComponent, color: nil, image: second, emoji: nil),
               "an empty name is the folder's again; an empty emoji is none")
        projects.saveNow()
        projects.projects.forEach { $0.tabs.closeAll() }
        let again = controller(file, window: window())
        again.start(folder: a) { _ in nil }
        expect(again.look(of: a)?.image == second, "back after a restart")
        expect(projects.storeImage(from: tempDir().appendingPathComponent("nope.png")) == nil, "a file that is no image: nothing")
        again.projects.forEach { $0.tabs.closeAll() }
    }),
    ("a picture's crop: moved and zoomed inside the image, whole with its ground, back to edit after saving", {
        // Red on the left half, blue on the right; 200×100.
        let context = PictureCrop.canvas(200, 100)!
        context.setFillColor(CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1)); context.fill(CGRect(x: 0, y: 0, width: 100, height: 100))
        context.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 1, alpha: 1)); context.fill(CGRect(x: 100, y: 0, width: 100, height: 100))
        let image = context.makeImage()!
        @MainActor func color(_ image: CGImage?, _ x: Int, _ y: Int) -> [Int] {
            guard let c = image.flatMap({ NSBitmapImageRep(cgImage: $0).colorAt(x: x, y: y) }) else { return [] }
            return [c.redComponent, c.greenComponent, c.blueComponent, c.alphaComponent].map { Int(($0 * 255).rounded()) }
        }
        var crop = PictureCrop()
        crop.x = 0; crop.zoom = 9
        crop.clamp(width: 200, height: 100)
        expect(crop.zoom == 4 && crop.x == 0.0625, "kept inside: \(crop)")
        crop.zoom = 1; crop.clamp(width: 200, height: 100)
        let left = crop.render(image)
        expect(left?.width == 100 && color(left, 95, 50) == [255, 0, 0, 255], "the left square, all red: \(color(left, 95, 50))")
        var whole = PictureCrop()
        whole.whole = true
        expect(color(whole.render(image), 100, 5) == [0, 0, 0, 0] && color(whole.render(image), 5, 100) == [255, 0, 0, 255], "whole: the project's color shows above it")
        whole.ground = .white
        expect(color(whole.render(image), 100, 5) == [255, 255, 255, 255])
        let projects = controller(tempFile(), window: window())
        let name = projects.storeImage(image, crop: crop)
        expect(projects.original(of: name)?.crop == crop && projects.original(of: name)?.image.width == 200)
    }),
    ("the Edit project sheet: moving, zooming, Whole and Remove, each told to the app", {
        let context = PictureCrop.canvas(400, 200)!
        context.setFillColor(CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1)); context.fill(CGRect(x: 0, y: 0, width: 400, height: 200))
        let form = ProjectEditForm(name: "bkdg", color: nil, colors: [], picture: (context.makeImage()!, PictureCrop()), emoji: nil, folder: nil)
        form.frame = NSRect(x: 0, y: 0, width: 604, height: 480)
        form.layoutSubtreeIfNeeded()
        var told = 0
        form.onChange = { told += 1 }
        if case .kept = form.chosenPicture {} else { expect(false, "untouched: kept") }
        form.picture.square.move(x: 40, y: 0)
        expect(told == 1 && form.picture.crop.x < 0.5, "dragged right, the image's left shows: \(form.picture.crop.x)")
        form.picture.square.zoom(by: 2)
        expect(told == 2 && form.picture.slider.doubleValue == 2)
        form.picture.mode.press(1)
        expect(form.picture.crop.whole && !form.picture.square.movable && form.shownPicture != nil)
        if let dir = ProcessInfo.processInfo.environment["CADEX_SNAPSHOT_DIR"], let bitmap = form.bitmapImageRepForCachingDisplay(in: form.bounds) {
            form.picture.mode.press(0)
            form.layoutSubtreeIfNeeded()
            form.cacheDisplay(in: form.bounds, to: bitmap)
            try? bitmap.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: dir + "/project-edit.png"))
        }
        form.picture.take(nil)
        if case .removed = form.chosenPicture {} else { expect(false, "removed") }
        expect(form.shownPicture == nil)
    }),
    ("pinned: the last terminal closing leaves it in the list without tabs; unpinned it goes; a file of before is pinned", {
        let (a, b) = folders()
        let file = tempFile()
        let projects = controller(file, window: window())
        projects.start(folder: a) { _ in nil }
        projects.open(folder: b)
        expect(!projects.isPinned(a) && !projects.isPinned(b), "opened folders are not pinned")
        projects.setPinned(true, for: b)
        projects.closeTerminals(folder: b)
        expect(projects.projects.map(\.folder) == [a, b] && projects.projects[1].tabs.count == 0, "pinned stays, with no tab")
        expect(projects.activeFolder == a, "the one with terminals shows")
        projects.setPinned(false, for: b)
        expect(projects.projects.map(\.folder) == [a], "unpinned with no terminal: gone")
        projects.open(folder: b)
        projects.setPinned(true, for: b)
        projects.closeTerminals(folder: b)
        projects.saveNow()
        projects.projects.forEach { $0.tabs.closeAll() }
        let again = controller(file, window: window())
        again.start(folder: a) { _ in nil }
        expect(again.projects.count == 2 && again.isPinned(b) && again.projects[1].tabs.count == 0, "back pinned and empty")
        again.removeFromRail(folder: b)
        expect(again.projects.map(\.folder) == [a], "Remove from the Sidebar")
        again.projects.forEach { $0.tabs.closeAll() }
        // A file saved before plan 36 has no "pinned": its projects stay.
        let old = SavedProjects(projects: [.init(name: "a", folder: a, tabs: TabsSnapshot(items: [], active: 0))], active: 0)
        let oldFile = tempFile()
        try? ProjectsFile.save(old, to: oldFile)
        let before = controller(oldFile, window: window())
        before.start(folder: a) { _ in nil }
        expect(before.isPinned(a))
        before.projects.forEach { $0.tabs.closeAll() }
    }),
    ("the rail's order (plan 36 E): dragged, kept; the shown one stays; above the line pins, an empty one never unpins", {
        let (a, b) = folders()
        let projects = controller(tempFile(), window: window())
        projects.start(folder: a) { _ in nil }
        projects.open(folder: b)
        expect(projects.activeFolder == b)
        projects.arrange([b, a], moved: b, pinned: true)
        expect(projects.projects.map(\.folder) == [b, a] && projects.activeFolder == b, "\(projects.projects.map(\.folder))")
        expect(projects.isPinned(b) && !projects.isPinned(a), "dragged above the line: pinned")
        projects.arrange([a, b], moved: a, pinned: true)
        projects.arrange([b, a], moved: a, pinned: false)
        expect(!projects.isPinned(a), "below the line with terminals: not pinned")
        projects.closeTerminals(folder: b)
        projects.arrange([a, b], moved: b, pinned: false)
        expect(projects.isPinned(b) && projects.projects.count == 2, "pinned and empty stays pinned")
        projects.projects.forEach { $0.tabs.closeAll() }
    }),
    ("the project's Settings: Edit Name and Image… and the pinned box (plan 36 E)", {
        var edits = 0
        var pins: [Bool] = []
        let look = ProjectSettingsLook(picture: nil, name: "cadex", pinned: true, edit: { edits += 1 }, pinned: { pins.append($0) })
        expect(look.pinShown)
        look.clickPin()
        expect(pins == [false] && !look.pinShown, "\(pins)")
    }),
]
