import AppKit
import CoreGraphics
import ScreenCaptureKit
import TempImages

/// The picture of one window of an app: the front one, or the one chosen
/// (docs/adr/0026-computer-use.md), by ScreenCaptureKit; kept in the
/// temporary folder as the preview's pictures.
@MainActor
enum ComputerUseShot {
    static let pictures = TempImageStore(folder: "cadex-computer", prefix: "window")

    /// One of the app's windows as the system lists it, for `pick`.
    struct Candidate: Equatable {
        var title: String
        var frame: CGRect
        var layer: Int
        var onScreen: Bool
    }

    /// The window computer_get_state reads (`front`: its title and frame from the accessibility
    /// API), among all of the app's windows, on screen or not. Only on-screen ones, the biggest,
    /// was "no window on screen" for Chrome on another Space while get_state read its window,
    /// and the biggest was another of its windows anyway (the owner, 2026-12-14: Chrome's 21
    /// windows, all off screen, the agenda one of them). Nil: none like a window.
    static func pick(_ windows: [Candidate], front: (title: String, frame: CGRect?)?) -> Int? {
        let real = windows.indices.filter { windows[$0].layer == 0 && windows[$0].frame.width > 40 && windows[$0].frame.height > 40 }
        if let front {
            if let frame = front.frame, let same = real.first(where: { close(windows[$0].frame, frame) }) { return same }
            // The system cuts long titles in the middle with "…": its start is the full title's start.
            let start = { (i: Int) in String(windows[i].title.prefix { $0 != "…" }) }
            if !front.title.isEmpty, let same = real.first(where: { !start($0).isEmpty && front.title.hasPrefix(start($0)) }) { return same }
        }
        let area = { (i: Int) in windows[i].frame.width * windows[i].frame.height }
        return real.filter { windows[$0].onScreen }.max { area($0) < area($1) } ?? real.max { area($0) < area($1) }
    }

    private static func close(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) <= 2 && abs(a.minY - b.minY) <= 2 && abs(a.width - b.width) <= 2 && abs(a.height - b.height) <= 2
    }

    /// The PNG's path, or the reason it could not be taken. `front`: the window get_state reads,
    /// and its number when known (two full-screen windows have the same frame). `chosen`: that
    /// window and no other.
    static func window(of pid: pid_t, front: (title: String, frame: CGRect?)?, frontID: CGWindowID? = nil, chosen id: CGWindowID? = nil,
                       then done: @escaping @MainActor (Result<String, ComputerUseError>) -> Void) {
        guard CGPreflightScreenCaptureAccess() else { return done(.failure(.permission("Screen Recording"))) }
        guard #available(macOS 14.0, *) else { return done(.failure(.failed("window pictures need macOS 14"))) }
        // The async calls, awaited on the main actor: the completion-handler ones run their closure
        // on ScreenCaptureKit's own queue, and a closure made in this @MainActor type is checked to
        // be on the main actor when it runs, so Cadex stopped with a trap (EXC_BREAKPOINT in
        // _swift_task_checkIsolatedSwift, under SCShareableContent's reply, 2026-12-15, twice).
        Task { @MainActor in
            let content = try? await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: false)
            let windows = content?.windows.filter { $0.owningApplication?.processID == pid } ?? []
            let candidates = windows.map { Candidate(title: $0.title ?? "", frame: $0.frame, layer: $0.windowLayer, onScreen: $0.isOnScreen) }
            let numbered = (id ?? frontID).flatMap { wanted in windows.firstIndex { $0.windowID == wanted } }
            if let id, numbered == nil { return done(.failure(.failed("w\(id) is not open: call computer_list_windows again"))) }
            guard let chosen = numbered ?? pick(candidates, front: front) else { return done(.failure(.failed("the app has no window"))) }
            let window = windows[chosen]
            let away = !window.isOnScreen
            let filter = SCContentFilter(desktopIndependentWindow: window)
            let config = SCStreamConfiguration()
            // The display's own scale: always 2 left the window in a quarter of
            // the picture on a display that is not Retina (2026-12-28).
            let scale = CGFloat(filter.pointPixelScale)
            config.width = Int(window.frame.width * scale)
            config.height = Int(window.frame.height * scale)
            let image = try? await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
            guard let image, let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]),
                  let url = try? pictures.save(TempImageStore.fitted(png)) else {
                // Say why: a window on another Space or minimized has no picture to give.
                return done(.failure(.failed(away ? "the app's window is not on the screen the owner sees (another Space or minimized): read it with computer_get_state, or ask the owner to bring it up"
                                                 : "the picture could not be taken")))
            }
            done(.success(url.path))
        }
    }
}

public enum ComputerUseError: Error, Equatable, Sendable {
    case permission(String)
    case failed(String)
}
