import CoreGraphics
import CoreText
import Metal

/// Where one rasterized glyph sits in the atlas texture.
struct AtlasGlyph {
    /// Pixel rectangle in the atlas.
    var x: Int
    var y: Int
    var width: Int
    var height: Int
    /// Emoji and other color glyphs are drawn as-is; the rest are a coverage
    /// mask tinted with the cell's foreground color.
    var isColor: Bool
}

/// Rasterizes each (text, style, width) once with CoreText and keeps it in
/// a GPU texture: letters as coverage, a byte a pixel; emoji, which have colors, in a second one made
/// with the first of them. One RGBA texture for both held 16 MB in every window for letters that use
/// one of its four channels (make perf, 2026-12-23). Glyphs are drawn at whole-pixel positions into a bitmap
/// exactly the cell size (plus padding for overhangs), so sampling is 1:1.
final class GlyphAtlas {
    private struct Key: Hashable {
        var text: String
        var bold: Bool
        var italic: Bool
        var cells: Int
    }

    /// The letters' texture (4 MB) and the emoji's (4 MB, four bytes a pixel), by side.
    static let size = 2048
    static let colorSize = 1024
    let texture: MTLTexture
    private(set) var colorTexture: MTLTexture?
    let font: TerminalFont
    /// Room around the cell for italic and bold overhangs.
    let padX: Int
    let padY: Int

    private var glyphs: [Key: AtlasGlyph] = [:]
    /// Runs of symbols already shaped: whether the font joins them.
    private var joined: [Key: Bool] = [:]
    private var letters = Shelves(side: size)
    private var colors = Shelves(side: colorSize)

    init?(device: MTLDevice, font: TerminalFont) {
        guard let texture = Self.texture(device, .r8Unorm, side: Self.size) else { return nil }
        self.texture = texture
        self.font = font
        padX = max(2, font.metrics.width / 2)
        padY = max(2, font.metrics.height / 4)
    }

    private static func texture(_ device: MTLDevice, _ format: MTLPixelFormat, side: Int) -> MTLTexture? {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: side, height: side, mipmapped: false)
        descriptor.usage = .shaderRead
        return device.makeTexture(descriptor: descriptor)
    }

    func glyph(text: String, bold: Bool, italic: Bool, cells: Int) -> AtlasGlyph? {
        let key = Key(text: text, bold: bold, italic: italic, cells: cells)
        if let hit = glyphs[key] { return hit }
        guard let glyph = rasterize(key) else { return nil }
        glyphs[key] = glyph
        return glyph
    }

    private func rasterize(_ key: Key) -> AtlasGlyph? {
        let m = font.metrics
        let width = m.width * key.cells + padX * 2
        let height = m.height + padY * 2

        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { return false }
            // White text: monochrome glyphs become a coverage mask in alpha;
            // color fonts (emoji) ignore the fill and keep their colors.
            let line = Self.line(key.text, font: font.font(bold: key.bold, italic: key.italic), kern: m.width - m.advance)
            // CoreGraphics' origin is bottom-left: baseline measured from the bottom.
            context.textPosition = CGPoint(x: padX + m.glyphOffset, y: height - padY - m.baseline)
            CTLineDraw(line, context)
            return true
        }
        guard drawn else { return nil }

        return place(pixels, width: width, height: height)
    }

    /// The drawn glyph into its texture: its colors, or its alpha alone (the coverage).
    private func place(_ pixels: [UInt8], width: Int, height: Int) -> AtlasGlyph? {
        let isColor = Self.hasColor(pixels)
        if isColor, colorTexture == nil { colorTexture = Self.texture(texture.device, .rgba8Unorm, side: Self.colorSize) }
        guard let target = isColor ? colorTexture : texture,
              let slot = allocate(width: width, height: height, isColor: isColor) else { return nil }
        let bytes = isColor ? pixels : stride(from: 3, to: pixels.count, by: 4).map { pixels[$0] }
        target.replace(region: MTLRegionMake2D(slot.x, slot.y, width, height), mipmapLevel: 0,
                       withBytes: bytes, bytesPerRow: isColor ? width * 4 : width)
        return AtlasGlyph(x: slot.x, y: slot.y, width: width, height: height, isColor: isColor)
    }

    /// White text in `font`, each letter spaced to the cell's width (the
    /// letter spacing), so a run of several cells keeps them in their cells.
    private static func line(_ text: String, font: CTFont, kern: Int) -> CTLine {
        var attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 1, alpha: 1),
        ]
        if kern != 0 { attributes[NSAttributedString.Key(kCTKernAttributeName as String)] = kern }
        return CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes))
    }

    /// Whether the font sets `text` (a run of symbols, one per cell) with
    /// other glyphs than letter by letter: a ligature or contextual
    /// alternates, as Fira Code and JetBrains Mono do for "->" and "!=".
    func joins(_ text: String, bold: Bool, italic: Bool) -> Bool {
        let key = Key(text: text, bold: bold, italic: italic, cells: text.utf16.count)
        if let known = joined[key] { return known }
        let ctFont = font.font(bold: bold, italic: italic)
        var shaped: [CGGlyph] = []
        for run in (CTLineGetGlyphRuns(Self.line(text, font: ctFont, kern: 0)) as? [CTRun]) ?? [] {
            var glyphs = [CGGlyph](repeating: 0, count: CTRunGetGlyphCount(run))
            CTRunGetGlyphs(run, CFRange(location: 0, length: 0), &glyphs)
            shaped += glyphs
        }
        var plain = [CGGlyph](repeating: 0, count: text.utf16.count)
        CTFontGetGlyphsForCharacters(ctFont, Array(text.utf16), &plain, plain.count)
        let result = shaped != plain
        joined[key] = result
        return result
    }

    /// When a texture is full, it starts over; glyphs still needed are rasterized again on demand.
    private func allocate(width: Int, height: Int, isColor: Bool) -> (x: Int, y: Int)? {
        if let slot = isColor ? colors.take(width, height) : letters.take(width, height) { return slot }
        glyphs = glyphs.filter { $0.value.isColor != isColor }
        if isColor { colors = Shelves(side: Self.colorSize) } else { letters = Shelves(side: Self.size) }
        return isColor ? colors.take(width, height) : letters.take(width, height)
    }

    /// Shelf packing: rows filled left to right, top to bottom.
    private struct Shelves {
        let side: Int
        private var x = 0, y = 0, rowHeight = 0

        init(side: Int) { self.side = side }

        /// nil: no room left.
        mutating func take(_ width: Int, _ height: Int) -> (x: Int, y: Int)? {
            if x + width > side {
                y += rowHeight
                x = 0
                rowHeight = 0
            }
            guard width <= side, y + height <= side else { return nil }
            defer {
                x += width
                rowHeight = max(rowHeight, height)
            }
            return (x, y)
        }
    }

    /// A glyph drawn in white has r == g == b everywhere; anything else came
    /// from a color font.
    private static func hasColor(_ rgba: [UInt8]) -> Bool {
        var i = 0
        while i < rgba.count {
            if rgba[i] != rgba[i + 1] || rgba[i + 1] != rgba[i + 2] { return true }
            i += 4
        }
        return false
    }
}
