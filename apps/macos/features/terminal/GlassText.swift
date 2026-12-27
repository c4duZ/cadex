import CCadex
import simd

/// The terminal's text over the window's glass: with no box behind it, text with no background of its
/// own is lightened (or darkened, on a light theme) until it reads where the wallpaper is worst for it
/// (the owner's choice C, 2026-12-26; docs/spec/terminal.md, "O texto sobre o vidro"). The shader does
/// it, per glyph, from the ground and the ratio given here.
struct GlassText {
    /// WCAG's ratio for small text.
    static let minimum: Float = 4.5
    /// Claude's shapes as veils of the text's color: solid, they were dark strips on the glass.
    /// The owner's message stronger than the input box: at 7% it read black over the wallpaper's dark
    /// parts (the owner, 2026-12-26); 11% is the sidebar's chosen row (DesignTokens.Opacity.veil).
    static let message: Float = 0.11, box: Float = 0.07, line: Float = 0.14
    /// A diff's rows, in its green and red: solid, they were white (or black) strips over the glass
    /// (the owner, 2026-12-26).
    static let diff: Float = 0.2

    let ground: UInt32
    let foreground: UInt32
    /// The drawn rows with a filled shape under them (the owner's message, the input box).
    private let filled: [Int: Float]

    init(ground: UInt32, foreground: UInt32, shapes: [ClaudeDress.Shape]) {
        self.ground = ground
        self.foreground = foreground
        filled = shapes.reduce(into: [:]) { rows, shape in
            if !shape.outline { for row in shape.top...max(shape.top, shape.bottom) { rows[row] = Self.fill(shape) } }
        }
    }

    /// The input box sits on its rules (`midRows`); the message fills its rows.
    private static func fill(_ shape: ClaudeDress.Shape) -> Float { shape.outline ? line : shape.midRows ? box : message }

    func fill(_ shape: ClaudeDress.Shape) -> SIMD4<Float> { rgba(foreground, alpha: Self.fill(shape)) }

    /// The color behind the text of a drawn row.
    func behind(row: Int) -> UInt32 { filled[row].map { mix(ground, foreground, Double($0)) } ?? ground }

    /// Faint text is see-through, over glass too: the shader lifts the color to the ratio first and this
    /// is a part of the result, so it always stays under the plain text. Mixed before, it was lifted
    /// back to 4.5 with everything else, and Claude's suggestion in the input box read as words the
    /// owner had typed (the owner, 2026-12-27).
    static let faint: Float = 0.5, faintOverGlass: Float = 0.55
    static func ink(_ color: UInt32, faint isFaint: Bool, behind: UInt32?) -> SIMD4<Float> {
        rgba(color, alpha: !isFaint ? 1 : behind == nil ? faint : faintOverGlass)
    }

    /// The ratio `text` keeps, 0 for none: lines, boxes, bars and prompt arrows are drawing, not text,
    /// and lifted to 4.5 every quiet rule would shout.
    static func contrast(_ text: String, behind: UInt32?) -> Float {
        guard behind != nil, let first = text.unicodeScalars.first?.value else { return 0 }
        return (0x2500...0x259F).contains(first) || (0xE0B0...0xE0D7).contains(first) ? 0 : minimum
    }
}
