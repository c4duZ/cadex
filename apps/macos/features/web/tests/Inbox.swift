import AppKit
import Checks
@testable import Web

// Plan 44, phases A, B and D (the owner, 2026-12-24): the home loses nothing, the Leitura reads
// subagents, long messages arrive. Run with `make macos-test`.

@MainActor
let inboxChecks: [(name: String, body: Checks.Body)] = [
    ("the home of two windows and the drawer: one project per folder, every terminal once, no project last", {
        let merged = WebHome.merged([
            WebProject(id: "/h", name: "Sem projeto", terminals: [WebTerminal(id: "9", name: "drawer")]),
            WebProject(id: "/p/a", name: "a", terminals: [WebTerminal(id: "1", name: "one")]),
            WebProject(id: "/p/a", name: "a", terminals: [WebTerminal(id: "2", name: "two"), WebTerminal(id: "1", name: "one")]),
            WebProject(id: "/p/b", name: "b", terminals: []),
        ], last: "/h")
        expect(merged.map(\.id) == ["/p/a", "/p/b", "/h"], "\(merged.map(\.id))")
        expect(merged[0].terminals.map(\.id) == ["1", "2"], "\(merged[0].terminals.map(\.id))")
    }),
    ("a terminal that needs the owner and has no card waits too; one with a card is not said twice", {
        let home = WebHome(projects: [WebProject(id: "/p", name: "loja", terminals: [
            WebTerminal(id: "7", name: "claude", state: "needs", since: 100, ask: "Pergunta a você"),
            WebTerminal(id: "8", name: "codex", state: "needs"),
            WebTerminal(id: "9", name: "zsh", state: "working"),
        ])], waiting: [WebWaiting(id: "p1", terminal: "8", who: "codex", project: "loja", ask: "quer rodar ls", since: 1)]).addingBlocked()
        expect(home.waiting.map(\.id) == ["p1", "blocked:7"], "\(home.waiting.map(\.id))")
        let json = (home.message()["waiting"] as? [[String: Any]])?.last
        expect(json?["kind"] as? String == "blocked" && json?["terminal"] as? String == "7" && json?["ask"] as? String == "Pergunta a você")
        expect(json?["canAnswer"] == nil && json?["project"] as? String == "loja" && json?["who"] as? String == "claude")
    }),
    ("each line says what it does, asks, said last and runs; a project's picture goes as pixels, never a path", {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("cadex-pic-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("logo.png").path
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 300, pixelsHigh: 200, bitsPerSample: 8, samplesPerPixel: 4,
                                      hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: file))
        let picture = WebPicture.thumbnail(file)
        expect(picture?.hasPrefix("data:image/png;base64,") == true)
        let pixels = picture.flatMap { Data(base64Encoded: String($0.dropFirst(22))) }.flatMap { NSBitmapImageRep(data: $0) }
        expect(pixels?.pixelsWide == 64 && pixels?.pixelsHigh == 64, "\(String(describing: pixels?.pixelsWide))")
        expect(WebPicture.thumbnail(folder.path + "/none.png") == nil)
        let message = WebHome(projects: [WebProject(id: "/p", name: "p", terminals: [
            WebTerminal(id: "1", name: "c", state: "done", unseen: true, last: "Pronto: os testes passam."),
            WebTerminal(id: "2", name: "make", state: "working", since: 50, command: "make check"),
        ], picture: picture)]).message()
        let project = (message["projects"] as? [[String: Any]])?.first
        expect(project?["picture"] as? String == picture)
        let terminals = project?["terminals"] as? [[String: Any]]
        expect(terminals?[0]["last"] as? String == "Pronto: os testes passam." && terminals?[1]["command"] as? String == "make check")
        let text = String(decoding: try JSONSerialization.data(withJSONObject: message), as: UTF8.self)
        expect(!text.contains("cadex-pic-"), "a disk path left the Mac")
    }),
    ("the blurred wallpaper goes as a small JPEG", {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("cadex-wall-\(UUID().uuidString).png")
        defer { try? FileManager.default.removeItem(at: file) }
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1600, pixelsHigh: 1000, bitsPerSample: 8, samplesPerPixel: 4,
                                      hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        try bitmap.representation(using: .png, properties: [:])!.write(to: file)
        let url = WebPicture.blurred(file.path, width: 390, radius: 6)
        expect(url?.hasPrefix("data:image/jpeg;base64,") == true)
        let pixels = url.flatMap { Data(base64Encoded: String($0.dropFirst(23))) }.flatMap { NSBitmapImageRep(data: $0) }
        expect(pixels?.pixelsWide == 390, "\(String(describing: pixels?.pixelsWide))")
    }),
    ("the theme goes to a phone that enters, then only when it changed", { @MainActor in
        let publisher = WebPublisher()
        var theme = WebTheme(dark: true, standard: true, chrome: "#0C0D0F", text: "#E7E8EA", accent: "#5B9CF5")
        var sent: [[String: Any]] = []
        publisher.theme = { theme }
        publisher.broadcast = { sent.append($0) }
        publisher.tick()
        publisher.tick()
        expect(sent.filter { $0["type"] as? String == "theme" }.count == 1)
        theme.glass = .init(wallpaper: "data:image/jpeg;base64,x", opacity: 0.6, tint: 0.8, card: 0.5, page: 0.55, boardCard: 0.7)
        publisher.tick()
        let last = sent.last { $0["type"] as? String == "theme" }
        let glass = last?["glass"] as? [String: Any]
        expect(glass?["opacity"] as? Double == 0.6 && glass?["wallpaper"] as? String == "data:image/jpeg;base64,x")
        expect(last?["dark"] as? Bool == true && last?["standard"] as? Bool == true && last?["chrome"] as? String == "#0C0D0F")
    }),
    ("20 KB of message goes, from the Leitura and typed; past 64 KB it is refused and said", { @MainActor in
        let publisher = WebPublisher()
        var got = 0
        publisher.prompt = { _, text in got = text.utf8.count; return true }
        publisher.last = WebHome(projects: [WebProject(id: "/p", name: "p", terminals: [WebTerminal(id: "7", name: "c", claude: true)])])
        expect(publisher.promptAnswer(["terminal": "7", "text": String(repeating: "a", count: 20_000)])["ok"] as? Bool == true && got == 20_000)
        expect(publisher.promptAnswer(["terminal": "7", "text": String(repeating: "a", count: 70_000)])["ok"] as? Bool == false)
        let mirror = WebMirror()
        var typed: [Int] = []
        var sent: [[String: Any]] = []
        mirror.type = { _, text in typed.append(text.utf8.count) }
        mirror.send = { _, message in sent.append(message) }
        let ends = pair()
        let phone = WebConnection(fd: ends.server)
        mirror.received(["type": "text", "terminal": "7", "text": String(repeating: "a", count: 20_000)], from: phone)
        mirror.received(["type": "text", "terminal": "7", "text": String(repeating: "a", count: 70_000)], from: phone)
        expect(typed == [20_000], "\(typed)")
        expect(sent.last?["type"] as? String == "dropped" && sent.last?["error"] as? String != nil)
        close(ends.server); close(ends.phone)
    }),
    ("leaving a terminal or its Leitura says the phone saw it", { @MainActor in
        let mirror = WebMirror()
        var left: [String] = []
        mirror.left = { left.append($0) }
        mirror.send = { _, _ in }
        mirror.screen = { _ in WebScreen(cols: 40, rows: 1, lines: [[]], background: 0, foreground: 1, cursorX: nil, cursorY: nil, atBottom: true) }
        let ends = pair()
        let phone = WebConnection(fd: ends.server)
        mirror.received(["type": "view", "terminal": "7", "cols": 40, "rows": 30], from: phone)
        mirror.received(["type": "view", "terminal": "8", "cols": 40, "rows": 30], from: phone)
        mirror.received(["type": "leave"], from: phone)
        mirror.leave(phone.id)
        expect(left == ["7", "8"], "\(left)")
        let reading = WebReading()
        var read: [String] = []
        reading.left = { read.append($0) }
        reading.send = { _, _ in }
        reading.path = { _ in nil }
        reading.received(["type": "read", "terminal": "7"], from: phone)
        reading.received(["type": "read", "terminal": "7", "agent": "a1"], from: phone)
        expect(read.isEmpty, "a subagent of the same terminal is not leaving it")
        reading.received(["type": "read", "terminal": "8"], from: phone)
        reading.received(["type": "unread"], from: phone)
        reading.stop(phone.id)
        expect(read == ["7", "8"], "\(read)")
        close(ends.server); close(ends.phone)
    }),
    ("the Leitura sends the subagents when they change, and reads one's log", { @MainActor in
        let reading = WebReading()
        final class Box: @unchecked Sendable {
            var sent: [[String: Any]] = []
            var list: [[String: Any]] = [["id": "a1", "running": true]]
            let lock = NSLock()
        }
        let box = Box()
        reading.send = { _, message in box.lock.lock(); box.sent.append(message); box.lock.unlock() }
        reading.path = { _ in "/main.jsonl" }
        reading.source = { _ in WebReading.Source(path: "/main.jsonl", subagents: { box.list }) { [] } }
        reading.agentSource = { _, agent in
            guard agent == "a1" else { return nil }
            var given = false
            return WebReading.Source(path: "/a1.jsonl", subagents: { box.list }) {
                defer { given = true }
                return given ? [] : [["k": "say", "text": "sub"]]
            }
        }
        func settle() async { try? await Task.sleep(nanoseconds: 100_000_000) }
        let ends = pair()
        let phone = WebConnection(fd: ends.server)
        reading.received(["type": "read", "terminal": "7"], from: phone)
        await settle()
        reading.tick()
        await settle()
        func of(_ type: String) -> [[String: Any]] { box.sent.filter { $0["type"] as? String == type } }
        expect(of("subagents").count == 1 && of("subagents").first?["terminal"] as? String == "7", "\(box.sent)")
        box.list = [["id": "a1", "running": false, "duration": 12]]
        reading.tick()
        await settle()
        expect(of("subagents").count == 2)
        reading.received(["type": "read", "terminal": "7", "agent": "a1"], from: phone)
        await settle()
        let sub = of("transcript").last
        expect(sub?["agent"] as? String == "a1" && (sub?["entries"] as? [[String: Any]])?.first?["text"] as? String == "sub", "\(box.sent)")
        reading.received(["type": "read", "terminal": "7", "agent": "../../etc"], from: phone)
        await settle()
        expect(of("transcript").last?["none"] as? Bool == true)
        reading.stop(phone.id)
        close(ends.server); close(ends.phone)
    }),
]
