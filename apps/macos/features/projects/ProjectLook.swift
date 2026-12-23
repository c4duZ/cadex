import AppKit
import UILooks

/// How a project shows itself (plan 36 phase B; docs/adr/0038-rail-and-side-column.md): the name
/// the owner gave (not the folder's), its color, and a picture or an emoji in place of the letter.
public struct ProjectLook: Equatable, Sendable {
    public var name: String
    /// A work color's name ("blue"); nil: none.
    public var color: String?
    /// The picture's file name in `ProjectsController.imagesFolder`.
    public var image: String?
    public var emoji: String?

    public init(name: String, color: String? = nil, image: String? = nil, emoji: String? = nil) {
        self.name = name
        self.color = color
        self.image = image
        self.emoji = emoji
    }
}

extension ProjectsController {
    /// The pictures' folder: project-images next to the projects file (the owner's Application
    /// Support/Cadex, or a test instance's own folder). A copy, so a picture moved or deleted at
    /// its origin stays.
    public var imagesFolder: URL {
        (fileURL ?? ProjectsFile.defaultURL).deletingLastPathComponent().appendingPathComponent("project-images")
    }

    /// The file of a picture's name; nil without one or when it is gone.
    public func imageURL(_ name: String?) -> URL? {
        guard let name, !name.isEmpty else { return nil }
        let url = imagesFolder.appendingPathComponent(name)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    public func look(of folder: String) -> ProjectLook? {
        projects.first { $0.folder == folder }.map { ProjectLook(name: $0.name, color: $0.color, image: $0.image, emoji: $0.emoji) }
    }

    /// The project of `folder` takes the look; an empty name goes back to the folder's, and a
    /// picture replaced leaves the folder.
    public func setLook(_ look: ProjectLook, for folder: String) {
        guard let project = projects.first(where: { $0.folder == folder }) else { return }
        let trimmed = look.name.trimmingCharacters(in: .whitespaces)
        project.name = trimmed.isEmpty ? Self.name(of: folder) : trimmed
        project.color = look.color
        if let old = project.image, !old.isEmpty, old != look.image { removeImage(old) }
        project.image = look.image
        let emoji = look.emoji?.trimmingCharacters(in: .whitespaces)
        project.emoji = emoji?.isEmpty == false ? emoji : nil
        onChange?()
        scheduleSave()
    }

    /// The picture at `url` as the project's, cut square from its middle; its name, or nil when it
    /// does not read as an image.
    public func storeImage(from url: URL) -> String? {
        PictureSource.read(url).flatMap { storeImage($0, crop: PictureCrop()) }
    }

    /// The picture as `crop` leaves it, a new file in `imagesFolder` (nobody keeps an old one drawn),
    /// with the original and the crop next to it; its name.
    public func storeImage(_ original: CGImage, crop: PictureCrop) -> String? {
        let name = UUID().uuidString + ".png"
        guard let shown = crop.render(original).flatMap(PictureSource.png), let source = PictureSource.png(original),
              let how = try? JSONEncoder().encode(crop) else { return nil }
        let files = pictureFiles(name)
        do {
            try FileManager.default.createDirectory(at: imagesFolder, withIntermediateDirectories: true)
            try source.write(to: files.original, options: .atomic)
            try how.write(to: files.crop, options: .atomic)
            try shown.write(to: files.shown, options: .atomic)
            return name
        } catch {
            removeImage(name)
            return nil
        }
    }

    /// The original of a picture and its crop, to edit it; one stored before 2026-12-23 has only its
    /// small square, which is then the original.
    public func original(of name: String?) -> (image: CGImage, crop: PictureCrop)? {
        guard let name, let shown = imageURL(name) else { return nil }
        let files = pictureFiles(name)
        if let image = SharpPicture.load(files.original.path), let data = try? Data(contentsOf: files.crop),
           let crop = try? JSONDecoder().decode(PictureCrop.self, from: data) {
            return (image, crop)
        }
        return SharpPicture.load(shown.path).map { ($0, PictureCrop()) }
    }

    private func pictureFiles(_ name: String) -> (shown: URL, original: URL, crop: URL) {
        let base = (name as NSString).deletingPathExtension
        return (imagesFolder.appendingPathComponent(name), imagesFolder.appendingPathComponent(base + "-original.png"),
                imagesFolder.appendingPathComponent(base + "-crop.json"))
    }

    private func removeImage(_ name: String) {
        let files = pictureFiles(name)
        for url in [files.shown, files.original, files.crop] { try? FileManager.default.removeItem(at: url) }
    }
}

/// A project's tile as the pages draw it (the Projects cards, the project page's head): the
/// picture's file, the emoji, the color; the app gathers it from the look.
public struct ProjectPicture: Equatable {
    public var image: String?
    public var emoji: String?
    public var tint: NSColor?

    public init(image: String? = nil, emoji: String? = nil, tint: NSColor? = nil) {
        self.image = image
        self.emoji = emoji
        self.tint = tint
    }
}
