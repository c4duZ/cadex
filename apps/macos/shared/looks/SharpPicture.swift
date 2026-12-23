import AppKit
import ImageIO

/// A small picture (a project's avatar) reduced once, from the file straight to the pixels of the
/// screen it is on. The image view it replaces reduced it with the softest filter, from a copy
/// already reduced to 128 px: on a 1x display a logo came out blurred (measured on the owner's print,
/// 2026-12-23).
@MainActor
public enum SharpPicture {
    /// The tiles made, by file and size: the sidebar builds its lines again at each change. A
    /// picture's file never changes (a new crop is a new file).
    private static let tiles: NSCache<NSString, CGImage> = {
        let cache = NSCache<NSString, CGImage>()
        cache.countLimit = 200
        return cache
    }()

    public static func load(_ path: String) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    static func tile(path: String, pixels: Int) -> CGImage? {
        let key = "\(pixels) \(path)" as NSString
        // A file deleted under the app shows the letters again, not the kept tile.
        guard FileManager.default.fileExists(atPath: path) else { return nil }
        if let kept = tiles.object(forKey: key) { return kept }
        guard let image = load(path), let made = tile(image, pixels: pixels) else { return nil }
        tiles.setObject(made, forKey: key)
        return made
    }

    /// `image` in a square of `pixels`, whole and centered; reduced, its edges get a light sharpening.
    static func tile(_ image: CGImage, pixels: Int) -> CGImage? {
        guard pixels > 0, let context = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: pixels * 4,
                                                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        let long = CGFloat(max(image.width, image.height)), side = CGFloat(pixels)
        let size = CGSize(width: CGFloat(image.width) / long * side, height: CGFloat(image.height) / long * side)
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: (side - size.width) / 2, y: (side - size.height) / 2, width: size.width, height: size.height))
        if long > side, let data = context.data { sharpen(data.assumingMemoryBound(to: UInt8.self), side: pixels) }
        return context.makeImage()
    }

    /// Each pixel pushed a little away from its four neighbors; a color never passes its alpha
    /// (premultiplied).
    private static func sharpen(_ pixels: UnsafeMutablePointer<UInt8>, side: Int) {
        let amount = 0.08, row = side * 4
        let before = Array(UnsafeBufferPointer(start: pixels, count: row * side))
        for y in 0..<side {
            for x in 0..<side {
                let at = y * row + x * 4
                let up = y > 0 ? at - row : at, down = y < side - 1 ? at + row : at
                let left = x > 0 ? at - 4 : at, right = x < side - 1 ? at + 4 : at
                let alpha = Double(before[at + 3])
                for c in 0..<3 {
                    let around = Double(before[up + c]) + Double(before[down + c]) + Double(before[left + c]) + Double(before[right + c])
                    let value = Double(before[at + c]) * (1 + 4 * amount) - around * amount
                    pixels[at + c] = UInt8(min(max(value.rounded(), 0), alpha))
                }
            }
        }
    }

    /// The picture for a list that takes an NSImage (the palette), with a tile for each screen.
    public static func image(path: String, side: CGFloat) -> NSImage? {
        let image = NSImage(size: NSSize(width: side, height: side))
        for scale in [1, 2] as [CGFloat] {
            guard let tile = tile(path: path, pixels: Int((side * scale).rounded())) else { return nil }
            let rep = NSBitmapImageRep(cgImage: tile)
            rep.size = image.size
            image.addRepresentation(rep)
        }
        return image
    }
}

/// Draws a picture at the exact pixels of its square, again when the window changes screens.
@MainActor
public final class SharpPictureView: NSView {
    /// The picture's file, or a picture in memory (a crop being made).
    public var path: String? { didSet { needsDisplay = true } }
    public var picture: CGImage? { didSet { needsDisplay = true } }

    public override func hitTest(_ point: NSPoint) -> NSView? { nil }

    public override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        needsDisplay = true
    }

    public override func setFrameSize(_ size: NSSize) {
        super.setFrameSize(size)
        needsDisplay = true
    }

    public override func draw(_ dirtyRect: NSRect) {
        let pixels = Int(convertToBacking(bounds).width.rounded())
        let tile = picture.flatMap { SharpPicture.tile($0, pixels: pixels) } ?? path.flatMap { SharpPicture.tile(path: $0, pixels: pixels) }
        guard let tile, let context = NSGraphicsContext.current?.cgContext else { return }
        context.interpolationQuality = .none
        context.draw(tile, in: bounds)
    }
}
