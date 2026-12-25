import AppKit
import Menus

/// CADEX_PERF_CARDS=<folder>: every status bar item's card opened in turn and saved as <id>.png, with
/// the item itself as item-<id>.png: the bar's cards side by side, to compare them (2026-12-25).
extension WindowSession {
    func startPerfCards(_ folder: String) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in
            Task { @MainActor in
                guard let self, let bar = self.workspace?.statusBar else { return }
                for id in bar.left + bar.right {
                    guard let view = bar.itemView(id) else { continue }
                    Self.savePerf(view, folder + "/item-" + id + ".png")
                    guard let card = HoverCard.over(view) else { continue }
                    card.openPinned()
                    try? await Task.sleep(for: .milliseconds(2500))
                    if let shot = card.picture() {
                        try? shot.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: folder + "/" + id + ".png"))
                    }
                    card.close()
                    try? await Task.sleep(for: .milliseconds(200))
                }
            }
        }
    }

    private static func savePerf(_ view: NSView, _ path: String) {
        guard let shot = view.bitmapImageRepForCachingDisplay(in: view.bounds), view.bounds.width > 0 else { return }
        view.cacheDisplay(in: view.bounds, to: shot)
        try? shot.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
    }
}
