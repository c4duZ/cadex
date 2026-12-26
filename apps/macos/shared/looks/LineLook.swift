import AppKit

/// What a dense line of an agent looks like, the same on the sidebar and on the board (the owner,
/// 2026-12-23): thin veils of the text's own color, a quiet text that holds over glass, and words
/// that are one line whatever they are.
@MainActor
public enum LineLook {
    typealias V = DesignTokens.WorkSidebar.Veil

    public static func veil(_ amount: CGFloat) -> NSColor { DesignTokens.Color.textPrimary.withAlphaComponent(amount) }

    /// The Work | Files switch's fills, for the top bar too: solid chips were black boxes over the
    /// glass (the owner, 2026-12-26: "no padrão de work e files"). A field at rest, under the
    /// pointer, and the chosen one.
    public static var track: NSColor { veil(V.track) }
    public static var hover: NSColor { veil(V.hover) }
    public static var chosen: NSColor { veil(V.press) }

    /// The quiet text. Over glass it goes most of the way to the primary: the secondary gray vanished
    /// over a light wallpaper, and only the tertiary was lifted there (measured 2026-12-23).
    public static var soft: NSColor {
        let quiet = DesignTokens.Color.textSecondary
        guard DesignTokens.WorkSidebar.bg.alphaComponent < 1 else { return quiet }
        return quiet.usingColorSpace(.sRGB)?.blended(withFraction: V.soft, of: DesignTokens.Color.textPrimary) ?? quiet
    }

    /// A text on one line: every break, tab and control character is one space. What an agent reports
    /// may come in several lines, and a row never wraps (the owner, 2026-12-23: "não pode quebrar de
    /// jeito nenhum").
    public static func oneLine(_ text: String) -> String {
        text.split { $0.isWhitespace || $0.unicodeScalars.allSatisfy { $0.properties.generalCategory == .control } }.joined(separator: " ")
    }

    /// A label of one line that ends in "…"; its size is whoever places it's.
    public static func label(_ font: NSFont) -> NSTextField {
        let label = NSTextField(labelWithString: "")
        label.usesSingleLineMode = true
        label.maximumNumberOfLines = 1
        label.lineBreakMode = .byTruncatingTail
        label.cell?.wraps = false
        label.cell?.truncatesLastVisibleLine = true
        label.font = font
        return label
    }

    /// What the label takes to show all its words. Its own answer is some points short of them, and
    /// "Needs you" came out "Needs y…" (seen in the board's picture, 2026-12-23).
    public static func width(_ label: NSTextField) -> CGFloat {
        ceil(label.attributedStringValue.size().width) + UILooks.labelInset * 2
    }

    /// The room of a line of text: the design's, or the font's when the owner's is bigger.
    public static func room(_ design: CGFloat, _ font: NSFont) -> CGFloat {
        max(UILooks.rowHeight(design), ceil(font.ascender - font.descender + font.leading))
    }
}
