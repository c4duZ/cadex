import AppKit
import CoreGraphics
import ScreenCaptureKit
import TempImages

/// The picture of a display with only the windows of the apps the owner
/// allowed (docs/adr/0026-computer-use.md, 2026-12-28). The system gets the
/// exact windows to draw: the others are never in the image, not painted over.
@MainActor
enum ComputerUseScreen {
    static let pictures = TempImageStore(folder: "cadex-computer", prefix: "screen")

    /// Window by window, not by SCRunningApplication: programs without a bundle
    /// all have the same empty id there (2026-12-28).
    /// Which windows go in, by their app's identity (nil: unknown, left out).
    static func allowed(_ owners: [String?], rules: ComputerUseRules) -> [Int] {
        owners.indices.filter { i in owners[i].map { rules.decide($0) == .allowed } ?? false }
    }

    /// The app's identity in the rules, by its process.
    static func identity(of pid: pid_t) -> String? {
        NSRunningApplication(processIdentifier: pid).map { ComputerUseRules.identity(bundleID: $0.bundleIdentifier, executable: $0.executableURL) }
    }

    /// `number`: 1 is the main display, then the others as the system lists them.
    static func picture(display number: Int, rules: ComputerUseRules, then done: @escaping @MainActor (Result<String, ComputerUseError>) -> Void) {
        guard CGPreflightScreenCaptureAccess() else { return done(.failure(.permission("Screen Recording"))) }
        guard #available(macOS 14.0, *) else { return done(.failure(.failed("screen pictures need macOS 14"))) }
        // Awaited on the main actor, as in ComputerUseShot (the trap of 2026-12-15).
        Task { @MainActor in
            guard let content = try? await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true) else {
                return done(.failure(.failed("the picture could not be taken")))
            }
            let main = CGMainDisplayID()
            let displays = content.displays.filter { $0.displayID == main } + content.displays.filter { $0.displayID != main }
            guard displays.indices.contains(number - 1) else {
                return done(.failure(.failed("there is no display \(number): this Mac has \(displays.count)")))
            }
            let display = displays[number - 1]
            let here = content.windows.filter { $0.frame.intersects(display.frame) }
            let owners = here.map { $0.owningApplication.flatMap { identity(of: $0.processID) } }
            let windows = allowed(owners, rules: rules).map { here[$0] }
            guard !windows.isEmpty else {
                return done(.failure(.failed("no app the owner allowed has a window on this display (an app is allowed at its first use, by computer_get_state or computer_screenshot)")))
            }
            let filter = SCContentFilter(display: display, including: windows)
            if #available(macOS 14.2, *) { filter.includeMenuBar = false }
            let config = SCStreamConfiguration()
            let scale = CGFloat(filter.pointPixelScale)
            config.width = Int(display.frame.width * scale)
            config.height = Int(display.frame.height * scale)
            // Without it the system crops to the windows and moves them to the corner (2026-12-28).
            config.sourceRect = CGRect(origin: .zero, size: display.frame.size)
            config.showsCursor = false
            guard let image = try? await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config),
                  let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]),
                  let url = try? pictures.save(TempImageStore.fitted(png)) else {
                return done(.failure(.failed("the picture could not be taken")))
            }
            done(.success(url.path))
        }
    }
}
