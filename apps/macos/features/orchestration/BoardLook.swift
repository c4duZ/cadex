import AppKit
import UILooks

typealias BD = DesignTokens.Board

/// The colors and heights of the board (components.board of tokens.json).
@MainActor
enum BoardLook {
    typealias C = BD.AgentCard

    static var glass: Bool { DesignTokens.Color.bgWindow.alphaComponent < 1 }
    /// Under a translucent window the page has a ground of its own and its cards are denser than the
    /// other pages', without closing it: the wallpaper disputed the text (the owner, 2026-12-23).
    static var page: NSColor { glass ? DesignTokens.Color.bgWindow.withAlphaComponent(BD.Glass.page) : DesignTokens.Color.bgWindow }
    static var card: NSColor { glass ? C.bg.withAlphaComponent(BD.Glass.card) : C.bg }
    /// The card's color with nothing behind: the ring around the state's knot.
    static var solidCard: NSColor { DesignTokens.solid(C.bg) }
    static var added: NSColor { DesignTokens.readable(DesignTokens.Color.accentGreenText, on: solidCard) }
    static var removed: NSColor { DesignTokens.readable(DesignTokens.Color.accentRedText, on: solidCard) }

    static var nameRoom: CGFloat { LineLook.room(C.Name.height, UILooks.font(C.Name.fontSize, weight: C.Name.unseenWeight)) }
    static var saysRoom: CGFloat { LineLook.room(C.Says.height, UILooks.font(C.Says.fontSize)) }
    static var footRoom: CGFloat { LineLook.room(C.Foot.height, UILooks.font(DesignTokens.Button.Compact.fontSize)) }
    /// Every card's height: 92 pt, by the zoom, the density and the font, never by what it says (the
    /// owner, 2026-12-23).
    static var height: CGFloat {
        UILooks.rowHeight(C.top) + nameRoom + saysRoom + UILooks.rowHeight(C.Foot.top) + footRoom + UILooks.rowHeight(C.bottom)
    }
}
