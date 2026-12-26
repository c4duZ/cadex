import AppKit

/// What lies behind the terminal's text when the window is glass: the wallpaper where it reads worst,
/// under the window's tint, and the least of the theme's ground (`veil`) that lets the plain text read
/// there. Most wallpapers need none; a light one takes up to `most` (the owner's choice C,
/// 2026-12-26). Another app's window behind Cadex shows its place but not its colors, so it counts
/// as the worst (`window`).
public struct GlassGround: Equatable, Sendable {
    public typealias RGB = SIMD3<Double>
    public var veil: Double
    public var color: RGB

    public static let most = 0.25
    /// Behind another window: white, a sixth brighter than white itself (over a white page the glass
    /// came out 137 of 255 where the tint alone gives 120; the owner's screenshot, 2026-12-26), or black.
    public static let window = [RGB(repeating: 1.16), RGB(repeating: 0)]
    public static let mostOverWindow = 0.35
    /// Under the terminal's 4.5 (GlassText) on purpose: the text lightens the rest of the way by
    /// itself. At 4.5 a veil came over the owner's own wallpaper and undid its lighter glass (2026-12-26).
    static let reads = 3.8

    /// `wallpaper`: its colors, 0 to 1; none (it could not be read) counts as white and black, the worst.
    public static func over(_ wallpaper: [RGB], ground: RGB, text: RGB, tint: Double, most: Double = most) -> GlassGround {
        let seen = (wallpaper.isEmpty ? [RGB(repeating: 1), RGB(repeating: 0)] : wallpaper).map { mix($0, ground, tint) }
        let worst = seen.min { ratio($0, text) < ratio($1, text) } ?? ground
        let veil = stride(from: 0, to: most, by: 0.01).first { ratio(mix(worst, ground, $0), text) >= reads } ?? most
        return GlassGround(veil: veil, color: mix(worst, ground, veil))
    }

    public var rgb: UInt32 {
        func part(_ v: Double) -> UInt32 { UInt32((min(max(v, 0), 1) * 255).rounded()) }
        return part(color.x) << 16 | part(color.y) << 8 | part(color.z)
    }

    public static func rgb(_ value: UInt32) -> RGB {
        RGB(Double(value >> 16 & 0xFF), Double(value >> 8 & 0xFF), Double(value & 0xFF)) / 255
    }

    static func mix(_ a: RGB, _ b: RGB, _ t: Double) -> RGB { a + (b - a) * t }

    /// WCAG's contrast ratio.
    static func ratio(_ a: RGB, _ b: RGB) -> Double {
        func light(_ c: RGB) -> Double {
            func part(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
            return 0.2126 * part(c.x) + 0.7152 * part(c.y) + 0.0722 * part(c.z)
        }
        let x = light(a), y = light(b)
        return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }

    /// A picture's colors at some 64 points a side, which the glass's blur leaves no finer.
    public static func colors(of url: URL) -> [RGB] {
        guard let image = BlurredPicture.covering(CGSize(width: 64, height: 64), url), let space = CGColorSpace(name: CGColorSpace.sRGB) else { return [] }
        let width = image.width, height = image.height
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        let drawn = bytes.withUnsafeMutableBytes { raw -> Bool in
            guard let context = CGContext(data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                          space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { return [] }
        return stride(from: 0, to: bytes.count, by: 4).map { RGB(Double(bytes[$0]), Double(bytes[$0 + 1]), Double(bytes[$0 + 2])) / 255 }
    }
}
