import AppKit

/// `make perf` only: words typed in ⌘K, one letter at a time as the field sends them, and how long
/// each held the main thread, written to CADEX_PERF_PALETTE_OUT.
extension WindowSession {
    func startPerfPalette(_ words: String) {
        let out = ProcessInfo.processInfo.environment["CADEX_PERF_PALETTE_OUT"] ?? "/dev/null"
        let rounds = ProcessInfo.processInfo.environment["CADEX_PERF_PALETTE_ROUNDS"].flatMap(Int.init) ?? 1
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in
            Task { @MainActor in
                var lines: [String] = []
                let clock = ContinuousClock()
                @MainActor func turn(_ what: String, _ body: @MainActor () -> Void) async {
                    let start = clock.now
                    body()
                    let done = clock.now
                    // The layout and the drawing it asked for come before the next turn's work.
                    CATransaction.flush()
                    let drawn = clock.now
                    // The longest stop while the results arrive, until the next letter.
                    var last = clock.now, stop = 0.0
                    let until = start.advanced(by: .milliseconds(180))
                    while clock.now < until {
                        try? await Task.sleep(for: .milliseconds(2))
                        let now = clock.now
                        stop = max(stop, last.duration(to: now) / .milliseconds(1))
                        last = now
                    }
                    lines.append("\(what)\t\(start.duration(to: done) / .milliseconds(1))\t\(done.duration(to: drawn) / .milliseconds(1))\t\(stop)")
                }
                await turn("open") { _ = self?.commands.run("palette.open") }
                guard let panel = NSApp.windows.first(where: { String(describing: type(of: $0)) == "CommandPalettePanel" }),
                      let field = panel.contentView?.subviews.compactMap({ $0 as? NSTextField }).first(where: \.isEditable) else { return }
                // CADEX_PERF_PALETTE_PICTURES: a folder for the list as each letter left it.
                @MainActor func picture(_ name: String) {
                    guard let folder = ProcessInfo.processInfo.environment["CADEX_PERF_PALETTE_PICTURES"], let content = panel.contentView,
                          let shot = content.bitmapImageRepForCachingDisplay(in: content.bounds) else { return }
                    content.cacheDisplay(in: content.bounds, to: shot)
                    try? shot.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: folder + "/" + name + ".png"))
                }
                picture("open")
                for _ in 0..<rounds {
                    for word in words.split(separator: ",").map(String.init) {
                        for end in 1...word.count {
                            let text = String(word.prefix(end))
                            await turn(text) {
                                field.stringValue = text
                                NotificationCenter.default.post(name: NSControl.textDidChangeNotification, object: field)
                            }
                            picture(text)
                        }
                        await turn("(empty)") {
                            field.stringValue = ""
                            NotificationCenter.default.post(name: NSControl.textDidChangeNotification, object: field)
                        }
                        picture(word + "-empty")
                    }
                }
                try? lines.joined(separator: "\n").write(toFile: out, atomically: true, encoding: .utf8)
            }
        }
    }
}
