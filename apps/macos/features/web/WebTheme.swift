import Foundation

/// The Mac's theme for the phone (plan 44, the owner, 2026-12-24: the page follows it, Vidro too).
/// The page derives the rest from `chrome` and `text` as DesignTokens does.
public struct WebTheme: Equatable, Sendable {
    /// Only with a translucent window: the desktop already blurred and the Mac's alphas.
    public struct Glass: Equatable, Sendable {
        public var wallpaper: String
        public var opacity: Double
        public var tint: Double
        public var card: Double
        public var page: Double
        public var boardCard: Double

        public init(wallpaper: String, opacity: Double, tint: Double, card: Double, page: Double, boardCard: Double) {
            (self.wallpaper, self.opacity, self.tint) = (wallpaper, opacity, tint)
            (self.card, self.page, self.boardCard) = (card, page, boardCard)
        }

        var json: [String: Any] {
            ["wallpaper": wallpaper, "opacity": opacity, "tint": tint, "card": card, "page": page, "boardCard": boardCard]
        }
    }

    public var dark: Bool
    /// Cadex Night: the Mac uses the mockups' values as they are, not the recipes.
    public var standard: Bool
    /// "#RRGGBB".
    public var chrome: String
    public var text: String
    public var accent: String
    public var glass: Glass?

    public init(dark: Bool, standard: Bool, chrome: String, text: String, accent: String, glass: Glass? = nil) {
        (self.dark, self.standard, self.chrome, self.text, self.accent, self.glass) = (dark, standard, chrome, text, accent, glass)
    }

    func message() -> [String: Any] {
        var out: [String: Any] = ["type": "theme", "dark": dark, "standard": standard, "chrome": chrome, "text": text, "accent": accent]
        if let glass { out["glass"] = glass.json }
        return out
    }
}
