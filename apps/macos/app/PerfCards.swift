import AppKit
import Strings
import Tabs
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

    /// CADEX_PERF_HEADER=<png>: made-up words of an agent in every terminal's header, the first one as
    /// under the pointer and its card in the picture (2026-12-26).
    func startPerfHeader(_ path: String) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) { [weak self] in
            TabsController.paneDetail = { _ in
                PaneDetail(title: "Ajustar o cartão de máquinas", detail: "alfa · main", trailing: "39 min",
                           facts: [PaneFact(T("Project", "Projeto"), "alfa · main"), PaneFact(T("Model", "Modelo"), "Opus 5.6"),
                                   PaneFact(T("Account", "Conta"), "pessoal"), PaneFact(T("Cost", "Custo"), "US$ 63.74"), PaneFact(T("Time", "Tempo"), "39 min")],
                           accountSwitch: true)
            }
            self?.tabs?.refreshPaneHeaders()
            let card = self?.tabs?.showHeaderCard()
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                try? card?.picture()?.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
            }
        }
    }

    /// CADEX_PERF_SETTINGS=<folder>: the settings' sections in pictures, and what each one and each
    /// letter of a search cost, in times.txt (2026-12-26).
    func startPerfSettings(_ folder: String) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) { [weak self] in
            guard let app = self?.app else { return }
            let times = app.measureSettings(into: folder, words: ProcessInfo.processInfo.environment["CADEX_PERF_SETTINGS_WORDS"] ?? "contas")
            try? times.map { String(format: "%@ %.1f", $0.0, $0.1) }.joined(separator: "\n").write(toFile: folder + "/times.txt", atomically: true, encoding: .utf8)
        }
    }

    /// CADEX_PERF_PAGES=<folder>: with an agent's pages open (the file `hidden` there), the sidebar as
    /// it lists them, the picture under the pointer, then the click on the page named "phone", which
    /// shows it whole, and the click that hides it (2026-12-28). `owner` and `owner2` say each is done.
    func startPerfPages(_ folder: String) {
        Task { @MainActor [weak self] in
            let pause = { (seconds: Double) in try? await Task.sleep(for: .seconds(seconds)) }
            while !FileManager.default.fileExists(atPath: folder + "/hidden") { await pause(0.5) }
            await pause(1)
            @MainActor func line(_ view: NSView) -> NSView? {
                if view.accessibilityLabel()?.contains(", phone,") == true, HoverCard.over(view) != nil { return view }
                return view.subviews.lazy.compactMap(line).first
            }
            guard let self, let row = self.workspace?.sidebar.superview.flatMap(line) else { return }
            self.drawPerfSnapshot(folder + "/pages.png")
            if let card = HoverCard.over(row) {
                card.openPinned()
                await pause(2)
                try? card.picture()?.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: folder + "/peek.png"))
                card.close()
            }
            for (said, picture) in [("owner", "whole.png"), ("owner2", "again.png")] {
                _ = row.accessibilityPerformPress()
                await pause(2)
                self.drawPerfSnapshot(folder + "/" + picture)
                try? Data().write(to: URL(fileURLWithPath: folder + "/" + said))
                await pause(3)
            }
        }
    }

    private static func savePerf(_ view: NSView, _ path: String) {
        guard let shot = view.bitmapImageRepForCachingDisplay(in: view.bounds), view.bounds.width > 0 else { return }
        view.cacheDisplay(in: view.bounds, to: shot)
        try? shot.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
    }
}
