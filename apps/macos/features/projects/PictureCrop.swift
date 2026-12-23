import AppKit
import ImageIO

/// How a project's picture sits in its square (docs/spec/projects.md): cut (the square moved and
/// zoomed over the image) or whole, and what shows behind it. Kept next to the original, so the
/// crop can be made again.
public struct PictureCrop: Codable, Equatable, Sendable {
    public enum Ground: String, Codable, CaseIterable, Sendable { case project, white, black }
    public static let zooms: ClosedRange<Double> = 1...4

    public var whole = false
    /// 1: the largest square the image holds.
    public var zoom = 1.0
    /// The square's center, 0 to 1 from the image's left and top.
    public var x = 0.5
    public var y = 0.5
    /// Behind the image; `project`: transparent, the avatar's own color shows.
    public var ground = Ground.project

    public init() {}

    /// The square in the image's pixels, from its top left.
    func square(width: Int, height: Int) -> CGRect {
        let side = Double(min(width, height)) / zoom
        return CGRect(x: x * Double(width) - side / 2, y: y * Double(height) - side / 2, width: side, height: side)
    }

    /// The zoom in its range and the square inside the image.
    mutating func clamp(width: Int, height: Int) {
        zoom = min(max(zoom, Self.zooms.lowerBound), Self.zooms.upperBound)
        let side = Double(min(width, height)) / zoom
        let halfX = side / 2 / Double(width), halfY = side / 2 / Double(height)
        x = min(max(x, halfX), 1 - halfX)
        y = min(max(y, halfY), 1 - halfY)
    }

    /// The square as a picture, at the image's own resolution up to `limit` pixels (never enlarged).
    public func render(_ image: CGImage, limit: Int = 1024) -> CGImage? {
        let width = image.width, height = image.height
        let long = Double(max(width, height))
        let area = whole ? CGRect(x: (Double(width) - long) / 2, y: (Double(height) - long) / 2, width: long, height: long)
            : square(width: width, height: height)
        let pixels = max(1, min(limit, Int(area.width.rounded())))
        guard let context = Self.canvas(pixels, pixels) else { return nil }
        if ground != .project {
            context.setFillColor(ground == .white ? .white : .black)
            context.fill(CGRect(x: 0, y: 0, width: pixels, height: pixels))
        }
        let scale = Double(pixels) / area.width
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: -area.minX * scale, y: (area.maxY - Double(height)) * scale,
                                       width: Double(width) * scale, height: Double(height) * scale))
        return context.makeImage()
    }

    static func canvas(_ width: Int, _ height: Int) -> CGContext? {
        CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    }
}

/// Reading the image the owner picked.
enum PictureSource {
    /// The original kept: plenty for the largest square, and a camera photo does not weigh the folder.
    static let limit = 2048

    /// The image at `url`, turned as the camera held it, at most `limit` pixels long; a drawing (SVG,
    /// PDF) made large, not at its small nominal size. nil: not an image.
    static func read(_ url: URL) -> CGImage? {
        if ["svg", "pdf"].contains(url.pathExtension.lowercased()) { return drawing(url) }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return drawing(url) }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: limit,
        ] as CFDictionary) ?? drawing(url)
    }

    private static func drawing(_ url: URL) -> CGImage? {
        guard let image = NSImage(contentsOf: url), image.size.width > 0, image.size.height > 0 else { return nil }
        let scale = 1024 / max(image.size.width, image.size.height)
        let size = NSSize(width: max(1, (image.size.width * scale).rounded()), height: max(1, (image.size.height * scale).rounded()))
        guard let context = PictureCrop.canvas(Int(size.width), Int(size.height)) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        image.draw(in: NSRect(origin: .zero, size: size))
        return context.makeImage()
    }

    /// Whether anything shows through the image (then its ground can be chosen).
    static func seesThrough(_ image: CGImage) -> Bool {
        guard let context = PictureCrop.canvas(32, 32) else { return false }
        context.draw(image, in: CGRect(x: 0, y: 0, width: 32, height: 32))
        guard let data = context.data?.assumingMemoryBound(to: UInt8.self) else { return false }
        return (0..<32).contains { y in (0..<32).contains { x in data[y * context.bytesPerRow + x * 4 + 3] < 250 } }
    }

    static func png(_ image: CGImage) -> Data? { NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) }
}
