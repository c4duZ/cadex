import AppKit
import CoreImage

/// The optional looks of the window (docs/spec/themes.md): a background
/// image behind the terminal area, with opacity and blur, and vibrancy that
/// frosts the frame over what is behind the window. Both off by default:
/// they cost compositing on every frame.
@MainActor
final class WindowBackdrop {
    struct Image: Equatable {
        var path: String
        var opacity: Double
        var blur: Double
    }

    /// What the settings ask of the window: the image, vibrancy and the window's opacity
    /// (appearance.windowOpacity; under 1 the window is glass, see WorkspaceView.apply).
    struct Looks: Equatable {
        var image: Image?
        var vibrancy = false
        var opacity = 1.0
        /// appearance.fullScreen: "auto", "system" or "cadex".
        var fullScreen = "auto"
        /// The strong glass (Glass.strong): on with a translucent window (SettingsBridge.looks).
        var strongGlass = false
        /// appearance.paneBorder "glow" (Glass.glow).
        var glowBorders = false

        var translucent: Bool { opacity < 1 }
        /// Cadex's full screen (CadexWindow), only when asked for ("cadex"): it covers the screen on
        /// the desktop's Space, and the owner wants full screen in a Space of its own (2026-11-27 and
        /// 2026-11-30: "ela tá na tela cheia no desktop. Essa porra não serve"); "auto" is the system's.
        var ownFullScreen: Bool { fullScreen == "cadex" }
    }

    /// The blurred image, made once per path and blur, not per frame.
    private var cache: (key: Image, image: CGImage)?

    /// The image ready to show, or nil when the file is gone (the area then
    /// shows the theme's color, as the spec says).
    func image(for setting: Image) -> CGImage? {
        if let cache, cache.key.path == setting.path, cache.key.blur == setting.blur { return cache.image }
        guard let source = NSImage(contentsOfFile: setting.path)?.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return nil
        }
        let image = setting.blur > 0 ? Self.blurred(source, radius: setting.blur) ?? source : source
        cache = (setting, image)
        return image
    }

    private static func blurred(_ image: CGImage, radius: Double) -> CGImage? {
        let input = CIImage(cgImage: image)
        guard let filter = CIFilter(name: "CIGaussianBlur") else { return nil }
        // Clamped first so the edges do not fade to transparent.
        filter.setValue(input.clampedToExtent(), forKey: kCIInputImageKey)
        filter.setValue(radius, forKey: kCIInputRadiusKey)
        guard let output = filter.outputImage?.cropped(to: input.extent) else { return nil }
        return CIContext().createCGImage(output, from: input.extent)
    }
}
