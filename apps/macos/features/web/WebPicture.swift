import AppKit
import CoreImage
import ImageIO

/// Pictures for the phone, made small on the Mac and sent inside the message: the page never gets a
/// disk path (the server serves only its fixed list). Each is made once per file and change.
@MainActor
public enum WebPicture {
    /// A project's mark is 30 pt on the phone.
    static let thumbnailSide = 64
    private static var made: [String: (changed: Date, url: String)] = [:]

    /// The picture at `path` as a 64 px square PNG data URL, filled; nil when it cannot be read.
    public static func thumbnail(_ path: String) -> String? {
        once("thumbnail " + path, file: path) {
            guard let image = NSImage(contentsOfFile: path), image.size.width > 0, image.size.height > 0,
                  let bitmap = bitmap(width: thumbnailSide, height: thumbnailSide) else { return nil }
            let side = CGFloat(thumbnailSide)
            let scale = max(side / image.size.width, side / image.size.height)
            let width = image.size.width * scale, height = image.size.height * scale
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
            image.draw(in: NSRect(x: (side - width) / 2, y: (side - height) / 2, width: width, height: height))
            NSGraphicsContext.restoreGraphicsState()
            return bitmap.representation(using: .png, properties: [:]).map { "data:image/png;base64," + $0.base64EncodedString() }
        }
    }

    /// Vidro's background: the picture at `path` made `width` wide and blurred by `radius` pixels of
    /// that width, as a JPEG data URL (some 15 KB). The phone draws it once, with no live blur.
    public static func blurred(_ path: String, width: Int, radius: Double) -> String? {
        once("blurred \(width) \(radius) " + path, file: path) {
            guard let source = small(path, side: width * 4), source.width > 0 else { return nil }
            var image = CIImage(cgImage: source)
            let scale = Double(width) / Double(source.width)
            image = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            let extent = CGRect(x: 0, y: 0, width: width, height: Int(Double(source.height) * scale))
            // Clamped first so the edges do not fade out.
            let soft = image.clampedToExtent().applyingGaussianBlur(sigma: radius).cropped(to: extent)
            guard let out = CIContext(options: [.useSoftwareRenderer: true]).createCGImage(soft, from: extent) else { return nil }
            let data = NSBitmapImageRep(cgImage: out).representation(using: .jpeg, properties: [.compressionFactor: 0.6])
            return data.map { "data:image/jpeg;base64," + $0.base64EncodedString() }
        }
    }

    /// The file read already shrunk: a 4K wallpaper whole is 32 MB for a picture some 400 pixels wide.
    private static func small(_ path: String, side: Int) -> CGImage? {
        guard let file = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(file, CGImageSourceGetPrimaryImageIndex(file), [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: side,
        ] as CFDictionary)
    }

    private static func once(_ key: String, file: String, _ make: () -> String?) -> String? {
        guard let changed = (try? FileManager.default.attributesOfItem(atPath: file))?[.modificationDate] as? Date else { return nil }
        if let had = made[key], had.changed == changed { return had.url }
        guard let url = make() else { return nil }
        made[key] = (changed, url)
        return url
    }

    private static func bitmap(width: Int, height: Int) -> NSBitmapImageRep? {
        NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8, samplesPerPixel: 4,
                         hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
    }
}
