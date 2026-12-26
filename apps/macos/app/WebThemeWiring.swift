import AppKit
import Themes
import UILooks
import Web

/// The Mac's theme on the phone (plan 44, the owner, 2026-12-24): its colors, and with a
/// translucent window over a wallpaper, Vidro: the wallpaper blurred once on the Mac and the
/// Mac's alphas. Read with the home while a phone is connected; the picture is made once.
extension AppDelegate {
    /// The wallpaper's width on the phone, and its blur: about the size on screen of the window's
    /// own blur (WindowBlur.strong, some 12 pixels of the Mac's screen, 6 points).
    private static let webWallWidth = 390
    private static let webWallBlur = 6.0

    func startWebTheme() {
        WebPublisher.shared.theme = { [weak self] in self?.webTheme() }
    }

    func webTheme() -> WebTheme {
        let theme = ThemeStore.shared.current
        var web = WebTheme(dark: theme.dark, standard: theme.interface == Theme.cadexNight.interface,
                           chrome: theme.interface.chrome.hex, text: theme.interface.text.hex, accent: theme.interface.accent.hex)
        guard let opacity = Glass.opacity, let tint = Glass.opacity.map(Glass.tint(for:)), let picture = webWallpaper() else { return web }
        web.glass = .init(wallpaper: picture, opacity: Double(opacity), tint: Double(tint), card: Double(DesignTokens.cardOpacity),
                          page: Double(DesignTokens.Board.Glass.page), boardCard: Double(DesignTokens.Board.Glass.card))
        return web
    }

    /// The window's background image when the owner set one, else the desktop's picture.
    private func webWallpaper() -> String? {
        let own = settings.store.settings.appearance.backgroundImage.map(SettingsBridge.expand)
        let screen = sessions.first?.window.screen ?? NSScreen.main
        guard let path = own ?? screen.flatMap({ NSWorkspace.shared.desktopImageURL(for: $0)?.path }) else { return nil }
        return WebPicture.blurred(path, width: Self.webWallWidth, radius: Self.webWallBlur)
    }
}
