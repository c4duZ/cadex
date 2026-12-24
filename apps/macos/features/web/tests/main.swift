import AppKit
import CoreImage
import Checks
import CommandPalette
import CryptoKit
import Darwin
@testable import Web

// Tests of the Cadex Web (plan 41 A). Run with `make macos-test`.

/// A masked frame as a browser sends it.
func clientFrame(_ opcode: UInt8, _ payload: Data, fin: Bool = true, masked: Bool = true) -> Data {
    var out = Data([(fin ? 0x80 : 0) | opcode])
    let mask: [UInt8] = [0x12, 0x34, 0x56, 0x78]
    let bit: UInt8 = masked ? 0x80 : 0
    if payload.count < 126 { out.append(bit | UInt8(payload.count)) } else {
        out.append(bit | 126)
        out.append(contentsOf: [UInt8(payload.count >> 8), UInt8(payload.count & 0xFF)])
    }
    if masked { out.append(contentsOf: mask) }
    out.append(contentsOf: payload.enumerated().map { masked ? $0.element ^ mask[$0.offset & 3] : $0.element })
    return out
}

/// The server on one end of a socket pair, the test on the other.
func pair() -> (server: Int32, phone: Int32) {
    var fds: [Int32] = [0, 0]
    socketpair(AF_UNIX, SOCK_STREAM, 0, &fds)
    var timeout = timeval(tv_sec: 3, tv_usec: 0)
    setsockopt(fds[1], SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
    return (fds[0], fds[1])
}

func readSome(_ fd: Int32, until marker: Data? = nil) -> Data {
    var data = Data()
    var buffer = [UInt8](repeating: 0, count: 65536)
    while true {
        let n = read(fd, &buffer, buffer.count)
        if n <= 0 { break }
        data.append(buffer, count: n)
        if let marker, data.range(of: marker) != nil { break }
    }
    return data
}

func server() -> WebServer {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("cadex-web-test-\(getpid())")
    try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try? Data("<p>page</p>".utf8).write(to: folder.appendingPathComponent("index.html"))
    let server = WebServer()
    server.pageFolder = folder
    server.macName = "Test Mac"
    return server
}

let upgradeHead = "GET /ws HTTP/1.1\r\nHost: mac.tail.ts.net:47102\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n"
    + "Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\nSec-WebSocket-Version: 13\r\n"

let inboxExit = await Checks.run(inboxChecks)
let exitCode = await Checks.run([
    ("the accept key is the RFC's own example", {
        expect(WebSocketWire.acceptKey("dGhlIHNhbXBsZSBub25jZQ==") == "s3pPLMBiTxaQ9kYGzzhZRbK+xOo=")
    }),
    ("the server's frames: short, 16-bit and 64-bit lengths, never masked", {
        expect(WebSocketWire.encode(.text, Data("hi".utf8)) == Data([0x81, 2]) + Data("hi".utf8))
        let mid = WebSocketWire.encode(.text, Data(count: 300))
        expect(mid.prefix(4) == Data([0x81, 126, 0x01, 0x2C]) && mid.count == 304)
        let big = WebSocketWire.encode(.binary, Data(count: 70_000))
        expect(big[1] == 127 && big.count == 70_010)
    }),
    ("a phone's frame: unmasked, needs more, too big, control too long", {
        let frame = clientFrame(0x1, Data("hello".utf8))
        expect(WebSocketWire.decode(frame, maxPayload: 100)
            == .frame(.init(fin: true, opcode: .text, payload: Data("hello".utf8)), consumed: frame.count))
        expect(WebSocketWire.decode(frame.prefix(5), maxPayload: 100) == .needMore)
        expect(WebSocketWire.decode(clientFrame(0x1, Data("x".utf8), masked: false), maxPayload: 100) == .bad)
        expect(WebSocketWire.decode(clientFrame(0x1, Data(count: 200)), maxPayload: 100) == .tooBig)
        expect(WebSocketWire.decode(clientFrame(0x9, Data(count: 130)), maxPayload: 1000) == .bad)
        expect(WebSocketWire.decode(Data([0x83, 0x80, 0, 0, 0, 0]), maxPayload: 10) == .bad)
    }),
    ("the request: the upgrade, and only the page's own origin", {
        guard let request = WebHTTP.parse(upgradeHead + "Origin: http://mac.tail.ts.net:47102") else { return expect(false) }
        expect(request.isUpgrade && WebHTTP.sameOrigin(request))
        let other = WebHTTP.parse(upgradeHead + "Origin: https://evil.example")!
        expect(!WebHTTP.sameOrigin(other))
        expect(!WebHTTP.sameOrigin(WebHTTP.parse(upgradeHead)!))
        expect(WebHTTP.parse("GET /x?y=1 HTTP/1.1")?.path == "/x")
        expect(WebHTTP.parse("nonsense") == nil)
    }),
    ("the page is served; nothing else of the disk", {
        let web = server()
        let (s, phone) = pair()
        DispatchQueue.global().async { web.serve(s) }
        _ = Data("GET / HTTP/1.1\r\nHost: x\r\n\r\n".utf8).withUnsafeBytes { write(phone, $0.baseAddress, $0.count) }
        let reply = String(decoding: readSome(phone), as: UTF8.self)
        expect(reply.hasPrefix("HTTP/1.1 200") && reply.contains("<p>page</p>") && reply.contains("text/html"))
        close(phone)
        let (s2, phone2) = pair()
        DispatchQueue.global().async { web.serve(s2) }
        _ = Data("GET /../../etc/passwd HTTP/1.1\r\n\r\n".utf8).withUnsafeBytes { write(phone2, $0.baseAddress, $0.count) }
        expect(String(decoding: readSome(phone2), as: UTF8.self).hasPrefix("HTTP/1.1 404"))
        close(phone2)
    }),
    ("a phone that takes gzip gets the page gzipped, and gzip -d gives the same bytes; the icons go as they are", {
        let text = Data(String(repeating: "<p>Cadex Web</p>\n", count: 400).utf8)
        let small = WebGzip.gzip(text)!
        expect(small.count < text.count / 10, "\(small.count) of \(text.count)")
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("cadex-web-\(UUID().uuidString).gz")
        try small.write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        let gunzip = Process()
        gunzip.executableURL = URL(fileURLWithPath: "/usr/bin/gzip")
        gunzip.arguments = ["-dc", file.path]
        let out = Pipe()
        gunzip.standardOutput = out
        try gunzip.run()
        let back = out.fileHandleForReading.readDataToEndOfFile()
        gunzip.waitUntilExit()
        expect(gunzip.terminationStatus == 0 && back == text, "gzip -d said \(gunzip.terminationStatus)")
        expect(WebGzip.crc32(Data("123456789".utf8)) == 0xCBF4_3926, "the CRC-32 check value")
        expect(WebGzip.accepted("gzip, deflate, br") && !WebGzip.accepted("br") && !WebGzip.accepted(nil))
        expect(WebGzip.worthIt("text/javascript; charset=utf-8") && !WebGzip.worthIt("image/png"))
        let web = server()
        let (s, phone) = pair()
        DispatchQueue.global().async { web.serve(s) }
        _ = Data("GET / HTTP/1.1\r\nHost: x\r\nAccept-Encoding: gzip, deflate\r\n\r\n".utf8).withUnsafeBytes { write(phone, $0.baseAddress, $0.count) }
        let reply = readSome(phone)
        expect(String(decoding: reply.prefix(300), as: UTF8.self).contains("Content-Encoding: gzip"))
        close(phone)
    }),
    ("the service worker keeps every script and style of the page, and only the page's own files", {
        let worker = try String(contentsOf: WebServer.findPage()!.appendingPathComponent("sw.js"), encoding: .utf8)
        let line = worker.components(separatedBy: "const PAGE_FILES = [")[1].components(separatedBy: "];")[0]
        let kept = Set(line.components(separatedBy: "\"").enumerated().filter { $0.offset % 2 == 1 }.map(\.element))
        let served = Set(WebServer.files.keys)
        let needed = served.filter { $0 == "/" || $0.hasSuffix(".js") || $0.hasSuffix(".css") }.subtracting(["/sw.js"])
        expect(needed.isSubset(of: kept), "not kept: \(needed.subtracting(kept).sorted())")
        expect(kept.isSubset(of: served), "kept but not served: \(kept.subtracting(served).sorted())")
    }),
    ("a phone connects: 101, hello with the Mac's name, ping answered, then it leaves", {
        let web = server()
        let (s, phone) = pair()
        DispatchQueue.global().async { web.serve(s) }
        let head = upgradeHead + "Origin: http://mac.tail.ts.net:47102\r\n\r\n"
        _ = Data(head.utf8).withUnsafeBytes { write(phone, $0.baseAddress, $0.count) }
        let first = readSome(phone, until: Data("Test Mac".utf8))
        let text = String(decoding: first, as: UTF8.self)
        expect(text.hasPrefix("HTTP/1.1 101") && text.contains("s3pPLMBiTxaQ9kYGzzhZRbK+xOo=") && text.contains("\"hello\"") && text.contains("\"page\""))
        expect(web.count == 1)
        let ping = clientFrame(0x1, Data(#"{"type":"ping"}"#.utf8))
        _ = ping.withUnsafeBytes { write(phone, $0.baseAddress, $0.count) }
        expect(String(decoding: readSome(phone, until: Data("pong".utf8)), as: UTF8.self).contains("pong"))
        let bye = clientFrame(0x8, Data([0x03, 0xE8]))
        _ = bye.withUnsafeBytes { write(phone, $0.baseAddress, $0.count) }
        _ = readSome(phone)
        try? await Task.sleep(nanoseconds: 50_000_000)
        expect(web.count == 0)
        close(phone)
    }),
    ("another site's page is refused; a message over 1 MB closes with 1009", {
        let web = server()
        let (s, phone) = pair()
        DispatchQueue.global().async { web.serve(s) }
        _ = Data((upgradeHead + "Origin: https://evil.example\r\n\r\n").utf8).withUnsafeBytes { write(phone, $0.baseAddress, $0.count) }
        expect(String(decoding: readSome(phone), as: UTF8.self).hasPrefix("HTTP/1.1 403"))
        close(phone)
        let (s2, phone2) = pair()
        DispatchQueue.global().async { web.serve(s2) }
        _ = Data((upgradeHead + "Origin: http://mac.tail.ts.net:47102\r\n\r\n").utf8).withUnsafeBytes { write(phone2, $0.baseAddress, $0.count) }
        _ = readSome(phone2, until: Data("Test Mac".utf8))
        // The header of a 2 MB text frame is enough: it is refused before the payload.
        let huge = Data([0x81, 0x80 | 127, 0, 0, 0, 0, 0, 0x20, 0, 0, 1, 2, 3, 4])
        _ = huge.withUnsafeBytes { write(phone2, $0.baseAddress, $0.count) }
        expect(readSome(phone2).suffix(4) == Data([0x88, 2, 0x03, 0xF1]))
        close(phone2)
    }),
    ("the address and its QR code", {
        expect(WebAddress.url(host: "mac.tail.ts.net") == "http://mac.tail.ts.net:47102/")
        // The phone's link depends only on the settings and the Mac's name, never on Serve's answer
        // nor on when it was asked: a home-screen app is bound to its origin (2026-12-14).
        let https = WebAddress.phoneLink(https: true, dnsName: "mac.tail.ts.net", ip: "100.1.2.3", port: 47102, httpsPort: 47103)
        expect(https == "https://mac.tail.ts.net:47103/", https)
        expect(WebAddress.phoneLink(https: true, dnsName: "mac.tail.ts.net", ip: "100.1.2.3", port: 47102, httpsPort: 443) == "https://mac.tail.ts.net/")
        expect(WebAddress.phoneLink(https: false, dnsName: "mac.tail.ts.net", ip: "100.1.2.3", port: 47102, httpsPort: 47103) == "http://mac.tail.ts.net:47102/")
        expect(WebAddress.phoneLink(https: true, dnsName: "", ip: "100.1.2.3", port: 47102, httpsPort: 47103) == "http://100.1.2.3:47102/",
               "no names on the tailnet: no https either, the 100.x")
        let image = WebAddress.qrImage("http://mac.tail.ts.net:47102/")
        expect(image != nil && (image?.size.width ?? 0) >= 150)
        // Read back as a camera would: the code says the address.
        guard let tiff = image?.tiffRepresentation, let picture = CIImage(data: tiff),
              let detector = CIDetector(ofType: CIDetectorTypeQRCode, context: nil, options: nil) else { return expect(false) }
        let found = detector.features(in: picture).compactMap { ($0 as? CIQRCodeFeature)?.messageString }
        expect(found == ["http://mac.tail.ts.net:47102/"])
    }),
    ("the QR code is a bitmap made once: drawn often it costs nearly nothing and the memory does not grow", {
        // As a CoreImage image it was worked out at each drawing: 6 ms each and 6 to 215 MB (2026-12-14).
        guard let image = WebAddress.qrImage("https://mac.tail.ts.net:47103/", side: 150) else { return expect(false) }
        expect(image.representations.allSatisfy { $0 is NSBitmapImageRep }, "\(image.representations)")
        expect(WebAddress.qrImage("https://mac.tail.ts.net:47103/", side: 150) === image, "a second pass of the pointer makes none")
        @MainActor func footprint() -> Double {
            var info = task_vm_info_data_t()
            var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
            _ = withUnsafeMutablePointer(to: &info) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) } }
            return Double(info.phys_footprint) / 1_048_576
        }
        guard let target = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 600, pixelsHigh: 600, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                            isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return expect(false) }
        let before = footprint(), start = Date()
        for _ in 0..<200 {
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: target)
            image.draw(in: NSRect(origin: .zero, size: image.size))
            NSGraphicsContext.restoreGraphicsState()
        }
        let each = Date().timeIntervalSince(start) / 200 * 1000, grew = footprint() - before
        expect(each < 0.5, "\(each) ms a drawing")
        expect(grew < 10, "the memory grew \(grew) MB")
    }),
    ("the address command waits for the Cadex Web on", {
        var on = false
        var toggled = 0
        let commands = Dictionary(uniqueKeysWithValues: WebCommands.all(.init(isOn: { on }, toggle: { toggled += 1 }, showAddress: {})).map { ($0.id, $0) })
        expect(commands["web.show-address"]?.unavailableReason() != nil)
        on = true
        expect(commands["web.show-address"]?.unavailableReason() == nil)
        if case .run(let run) = commands["web.toggle"]?.action { run() }
        expect(toggled == 1)
    }),
    ("the home message: projects, terminals, who waits; empty fields left out", {
        let home = WebHome(projects: [WebProject(id: "/p/cadex", name: "cadex", terminals: [
            WebTerminal(id: "7", name: "claude", state: "needs", waiting: "wants to run git push"),
            WebTerminal(id: "8", name: "macos"),
        ])], waiting: [WebWaiting(terminal: "7", who: "claude", project: "cadex", ask: "wants to run git push", since: 100.4)])
        let message = home.message()
        let data = try? JSONSerialization.data(withJSONObject: message)
        expect(data != nil)
        let terminals = (message["projects"] as? [[String: Any]])?.first?["terminals"] as? [[String: Any]]
        expect(terminals?.count == 2 && terminals?[0]["state"] as? String == "needs")
        expect(terminals?[1]["state"] == nil && terminals?[1]["note"] == nil)
        let waiting = (message["waiting"] as? [[String: Any]])?.first
        expect(waiting?["terminal"] as? String == "7" && waiting?["since"] as? Double == 100)
    }),
    ("a request is answered from the phone only as the last home showed it: Permitir on a waiting hook, an option it listed", { @MainActor in
        let publisher = WebPublisher()
        var done: [String] = []
        publisher.respond = { action, id, option in done.append("\(action) \(id) \(option.map(String.init) ?? "-")"); return true }
        publisher.last = WebHome(waiting: [
            WebWaiting(id: "p1", terminal: "7", who: "claude", project: "cadex", ask: "quer rodar rm -rf build", since: 1,
                       title: "Bash", detail: "rm -rf build", canAnswer: true),
            WebWaiting(id: "p2", terminal: "8", who: "claude", project: "cadex", ask: "quer rodar ls", since: 1, title: "Bash", detail: "ls"),
            WebWaiting(id: "q1", terminal: "9", who: "claude", project: "loja", ask: "Qual banco?", since: 1, kind: "question",
                       title: "Qual banco?", options: ["Postgres", "SQLite"]),
        ])
        expect(publisher.requestAnswer(["action": "approve", "id": "p1"])["ok"] as? Bool == true)
        expect(publisher.requestAnswer(["action": "approve", "id": "p2"])["ok"] as? Bool == false, "no hook waits: only in the terminal")
        expect(publisher.requestAnswer(["action": "deny", "id": "q1"])["ok"] as? Bool == false, "a question is not denied")
        expect(publisher.requestAnswer(["action": "answer", "id": "q1", "option": 2])["ok"] as? Bool == false, "an option it did not list")
        expect(publisher.requestAnswer(["action": "answer", "id": "q1", "option": 1])["ok"] as? Bool == true)
        expect(publisher.requestAnswer(["action": "approve", "id": "gone"])["error"] as? String == "Já respondido no Mac")
        expect(publisher.requestAnswer(["action": "run", "id": "p1"])["ok"] as? Bool == false)
        expect(done == ["approve p1 -", "answer q1 1"], "\(done)")
        publisher.respond = { _, _, _ in false }
        expect(publisher.requestAnswer(["action": "deny", "id": "p1"])["error"] as? String == "O pedido mudou no Mac")
        let json = publisher.last!.message()
        let first = (json["waiting"] as? [[String: Any]])?.first
        expect(first?["detail"] as? String == "rm -rf build" && first?["canAnswer"] as? Bool == true && first?["id"] as? String == "p1")
        let project = WebProject(id: "/p", name: "p", terminals: [WebTerminal(id: "1", name: "c", state: "done", doing: "Ran tests", unseen: true)],
                                 tint: "#5B9CF5", emoji: "⚡️").json
        let terminal = (project["terminals"] as? [[String: Any]])?.first
        expect(project["tint"] as? String == "#5B9CF5" && terminal?["doing"] as? String == "Ran tests" && terminal?["unseen"] as? Bool == true)
    }),
    ("the page may run only the allowed commands, with a project", { @MainActor in
        let publisher = WebPublisher()
        var asked: [String] = []
        publisher.run = { command, project in asked.append(command + " " + project); return ["ok": true] }
        let refused = publisher.answer(["type": "run", "command": "web.toggle", "project": "/p"])
        expect(refused["ok"] as? Bool == false && refused["type"] as? String == "ran")
        expect(publisher.answer(["type": "run", "command": "project.new-claude"])["ok"] as? Bool == false)
        let ran = publisher.answer(["type": "run", "command": "project.new-terminal", "project": "/p"])
        expect(ran["ok"] as? Bool == true && ran["type"] as? String == "ran" && asked == ["project.new-terminal /p"])
    }),
    ("the home carries the accounts (id, name, usage, the session's and the week's windows) and each terminal's account, nothing else", {
        let home = WebHome(projects: [WebProject(id: "/p", name: "p", terminals: [
            WebTerminal(id: "7", name: "claude", state: "idle", account: "/h/.claude-work", claude: true),
            WebTerminal(id: "8", name: "zsh"),
        ])], accounts: [WebAccount(id: "/h/.claude", name: "Pessoal", used: 42,
                                session: .init(used: 42, resets: Date(timeIntervalSince1970: 1_800_000_000)), week: .init(used: 12)),
                     WebAccount(id: "/h/.claude-work", name: "Trabalho")])
        let message = home.message()
        expect((try? JSONSerialization.data(withJSONObject: message)) != nil)
        let accounts = message["accounts"] as? [[String: Any]]
        expect(accounts?.count == 2 && accounts?[0]["used"] as? Int == 42 && accounts?[1]["used"] == nil)
        expect(accounts?.allSatisfy { Set($0.keys).isSubset(of: ["id", "name", "used", "session", "week"]) } == true)
        let session = accounts?[0]["session"] as? [String: Any]
        expect(session?["used"] as? Int == 42 && session?["resets"] as? Int == 1_800_000_000)
        expect((accounts?[0]["week"] as? [String: Any])?.keys.sorted() == ["used"] && accounts?[1]["session"] == nil)
        let terminals = (message["projects"] as? [[String: Any]])?.first?["terminals"] as? [[String: Any]]
        expect(terminals?[0]["account"] as? String == "/h/.claude-work" && terminals?[0]["claude"] as? Bool == true)
        expect(terminals?[1]["account"] == nil && terminals?[1]["claude"] == nil)
    }),
    ("the page may switch only a terminal it was shown to an account it was offered; a new terminal or the briefing only from a Claude", { @MainActor in
        let publisher = WebPublisher()
        publisher.home = { WebHome(projects: [WebProject(id: "/p", name: "p", terminals: [WebTerminal(id: "7", name: "claude", claude: true),
                                                                                         WebTerminal(id: "8", name: "zsh")])],
                                   accounts: [WebAccount(id: "/h/.claude-work", name: "Trabalho")]) }
        var asked: [String] = []
        publisher.switchAccount = { terminal, account, new, briefing in
            asked.append(terminal + " " + account + (new ? " new" : "") + (briefing ? " briefing" : ""))
            return ["ok": true, "text": "Continuando em Trabalho"]
        }
        let unknownTerminal = publisher.accountAnswer(["type": "account", "terminal": "9", "account": "/h/.claude-work"])
        let unknownAccount = publisher.accountAnswer(["type": "account", "terminal": "7", "account": "/etc"])
        let missing = publisher.accountAnswer(["type": "account", "terminal": "7"])
        expect([unknownTerminal, unknownAccount, missing].allSatisfy { $0["ok"] as? Bool == false && $0["type"] as? String == "switched" })
        expect(asked.isEmpty)
        let done = publisher.accountAnswer(["type": "account", "terminal": "7", "account": "/h/.claude-work"])
        expect(done["ok"] as? Bool == true && done["type"] as? String == "switched" && done["terminal"] as? String == "7")
        expect(done["text"] as? String == "Continuando em Trabalho" && asked == ["7 /h/.claude-work"])
        // "Terminal novo" only where a Claude runs: a plain shell has nothing to continue.
        let shell = publisher.accountAnswer(["type": "account", "terminal": "8", "account": "/h/.claude-work", "new": true])
        expect(shell["ok"] as? Bool == false && asked.count == 1)
        let fresh = publisher.accountAnswer(["type": "account", "terminal": "7", "account": "/h/.claude-work", "new": true])
        expect(fresh["ok"] as? Bool == true && asked.last == "7 /h/.claude-work new")
        // With the briefing, a new conversation from the memory: also only where a Claude runs.
        let shellBriefing = publisher.accountAnswer(["type": "account", "terminal": "8", "account": "/h/.claude-work", "carry": "briefing"])
        expect(shellBriefing["ok"] as? Bool == false && asked.count == 2)
        _ = publisher.accountAnswer(["type": "account", "terminal": "7", "account": "/h/.claude-work", "carry": "briefing"])
        _ = publisher.accountAnswer(["type": "account", "terminal": "7", "account": "/h/.claude-work", "new": true, "carry": "briefing"])
        expect(asked.suffix(2) == ["7 /h/.claude-work briefing", "7 /h/.claude-work new briefing"])
    }),
    ("the Leitura: the last entries at once, then only new ones, all again for a new conversation; once \"nothing to read\"", { @MainActor in
        let reading = WebReading()
        final class Box: @unchecked Sendable { var sent: [[String: Any]] = []; let lock = NSLock() }
        let box = Box()
        reading.send = { _, message in box.lock.lock(); box.sent.append(message); box.lock.unlock() }
        var log: String? = "/a.jsonl"
        final class Feed: @unchecked Sendable { var next: [[[String: Any]]] = [] }
        let feed = Feed()
        reading.path = { _ in log }
        reading.source = { _ in
            guard let log else { return nil }
            return WebReading.Source(path: log) { feed.next.isEmpty ? [] : feed.next.removeFirst() }
        }
        let ends = pair()
        let phone = WebConnection(fd: ends.server)
        feed.next = [(0..<400).map { ["k": "say", "text": "\($0)"] }, [["k": "me", "text": "oi"]]]
        expect(reading.received(["type": "read", "terminal": "7"], from: phone))
        func settle() async { try? await Task.sleep(nanoseconds: 100_000_000) }
        await settle()
        reading.tick()
        await settle()
        reading.tick()
        await settle()
        log = "/b.jsonl"
        feed.next = [[["k": "say", "text": "nova"]]]
        reading.tick()
        await settle()
        log = nil
        reading.tick(); reading.tick()
        await settle()
        let sent = box.sent
        expect(sent.count == 4, "\(sent.count) messages")
        let first = sent.first?["entries"] as? [[String: Any]]
        expect(sent.first?["full"] as? Bool == true && first?.count == WebReading.keep && first?.last?["text"] as? String == "399")
        expect(sent[1]["full"] as? Bool == false && (sent[1]["entries"] as? [[String: Any]])?.first?["text"] as? String == "oi")
        expect(sent[2]["full"] as? Bool == true && (sent[2]["entries"] as? [[String: Any]])?.count == 1, "a new conversation, all again")
        expect(sent[3]["none"] as? Bool == true, "nothing to read, said once")
        expect(reading.received(["type": "unread"], from: phone) && reading.readers.isEmpty)
        close(ends.server); close(ends.phone)
    }),
    ("the history the phone keeps: a screenful from a row, to that phone only, the Mac's view untouched", { @MainActor in
        let mirror = WebMirror()
        var sent: [[String: Any]] = []
        mirror.send = { _, message in sent.append(message) }
        var scrolled = 0
        mirror.scroll = { _, _ in scrolled += 1 }
        mirror.history = { _, top in
            var page = WebScreen(cols: 40, rows: 2, lines: [[.init(text: "row \(top)", fg: nil, bg: nil, style: 0)], []],
                                 background: 0, foreground: 0, cursorX: nil, cursorY: nil, atBottom: false)
            page.top = min(top, 98)
            page.total = 100
            return page
        }
        let ends = pair()
        let phone = WebConnection(fd: ends.server)
        expect(mirror.received(["type": "history", "terminal": "7", "top": 120], from: phone))
        let reply = sent.last
        expect(reply?["type"] as? String == "history" && reply?["top"] as? Int == 98 && reply?["total"] as? Int == 100, "\(String(describing: reply))")
        expect(((reply?["lines"] as? [[[Any]]])?.first?.first?.first as? String) == "row 120")
        expect(scrolled == 0 && mirror.viewers.isEmpty, "nothing scrolled, nobody made a viewer")
        close(ends.server); close(ends.phone)
    }),
    ("new work from the phone: a project and an account the last home showed, with words, only from its button", { @MainActor in
        let publisher = WebPublisher()
        var started: [String] = []
        publisher.start = { project, account, text in started.append("\(project) \(account ?? "-") \(text)"); return ["ok": true, "terminal": "9"] }
        publisher.last = WebHome(projects: [WebProject(id: "/p/loja", name: "loja", terminals: [])],
                                 accounts: [WebAccount(id: "/Users/x/.claude-a", name: "a", used: nil, session: nil, week: nil)])
        let ok = publisher.startAnswer(["project": "/p/loja", "account": "/Users/x/.claude-a", "text": "corrige o checkout", "id": "s1"])
        expect(ok["ok"] as? Bool == true && ok["terminal"] as? String == "9" && ok["id"] as? String == "s1" && ok["type"] as? String == "started")
        expect(publisher.startAnswer(["project": "/p/loja", "account": "", "text": "e o resto"])["ok"] as? Bool == true, "no account: the project's")
        expect(publisher.startAnswer(["project": "/p/outro", "text": "x"])["ok"] as? Bool == false, "a project not shown")
        expect(publisher.startAnswer(["project": "/p/loja", "account": "/Users/y", "text": "x"])["ok"] as? Bool == false, "an account not offered")
        expect(publisher.startAnswer(["project": "/p/loja", "text": "  "])["ok"] as? Bool == false, "no words")
        expect(started == ["/p/loja /Users/x/.claude-a corrige o checkout", "/p/loja - e o resto"], "\(started)")
    }),
    ("a Leitura message goes only to a Claude the last home showed, not empty, not over 64 KB", { @MainActor in
        let publisher = WebPublisher()
        var typed: [String] = []
        publisher.prompt = { terminal, text in typed.append(terminal + ": " + text); return true }
        publisher.last = WebHome(projects: [WebProject(id: "/p", name: "p", terminals: [
            WebTerminal(id: "7", name: "claude", state: "working", claude: true), WebTerminal(id: "8", name: "zsh")])])
        expect(publisher.promptAnswer(["terminal": "7", "text": "e o modo escuro?", "id": "m1"])["ok"] as? Bool == true)
        expect(publisher.promptAnswer(["terminal": "8", "text": "ls", "id": "m2"])["ok"] as? Bool == false, "no Claude there")
        expect(publisher.promptAnswer(["terminal": "9", "text": "oi"])["ok"] as? Bool == false, "not shown")
        expect(publisher.promptAnswer(["terminal": "7", "text": "  \n "])["ok"] as? Bool == false, "empty")
        expect(publisher.promptAnswer(["terminal": "7", "text": String(repeating: "a", count: 70_000)])["ok"] as? Bool == false, "too long")
        expect(typed == ["7: e o modo escuro?"], "\(typed)")
        expect(publisher.promptAnswer(["terminal": "7", "text": "oi", "id": "m3"])["id"] as? String == "m3")
    }),
    ("an account message from the phone is answered and never run as a command", { @MainActor in
        let publisher = WebPublisher()
        var ran = 0
        publisher.run = { _, _ in ran += 1; return ["ok": true] }
        publisher.home = { WebHome() }
        let ends = pair()
        let phone = WebConnection(fd: ends.server)
        publisher.received(["type": "account", "terminal": "7", "account": "x", "command": "project.new-terminal", "project": "/p"], from: phone)
        let reply = String(decoding: readSome(ends.phone, until: Data("switched".utf8)), as: UTF8.self)
        expect(reply.contains("switched") && ran == 0)
        close(ends.server); close(ends.phone)
    }),
    ("the home goes out only when it changed", { @MainActor in
        let publisher = WebPublisher()
        var home = WebHome(projects: [WebProject(id: "/p", name: "p", terminals: [])])
        var sent = 0
        publisher.home = { home }
        publisher.broadcast = { _ in sent += 1 }
        publisher.tick()
        publisher.tick()
        expect(sent == 1)
        home.projects[0].terminals.append(WebTerminal(id: "1", name: "zsh"))
        publisher.tick()
        expect(sent == 2)
    }),
    ("the page's files: tokens and the home screen are served", {
        let folder = WebServer.findPage()
        for name in ["index.html", "app.js", "home.js", "term.js", "keys.js", "menu.js", "account.js", "account.css", "viewer.js", "push.js", "sw.js", "manifest.webmanifest", "icon-180.png", "icon-192.png", "icon-512.png", "app.css", "tokens.css"] {
            expect(folder.map { FileManager.default.fileExists(atPath: $0.appendingPathComponent(name).path) } == true)
        }
        expect(WebServer.files["/tokens.css"] != nil && WebServer.files["/home.js"] != nil)
        expect(WebServer.files["/term.js"] != nil && WebServer.files["/keys.js"] != nil && WebServer.files["/menu.js"] != nil)
    }),
    ("the screen goes whole the first time and after a resize, then only the changed lines", {
        func screen(_ lines: [String], cols: Int = 40) -> WebScreen {
            WebScreen(cols: cols, rows: lines.count, lines: lines.map { [WebScreen.Run(text: $0, fg: nil, bg: 0x202020, style: 1)] },
                      background: 0x0C0D0F, foreground: 0xC9CCD1, cursorX: 2, cursorY: 1, atBottom: true)
        }
        let first = screen(["$ ls", "a b", ""])
        let whole = first.message(terminal: "7", before: nil)
        expect(whole?["full"] as? Bool == true && (whole?["lines"] as? [String: Any])?.count == 3)
        let run = ((whole?["lines"] as? [String: Any])?["0"] as? [[Any]])?.first
        expect(run?[0] as? String == "$ ls" && run?[1] as? Int == -1 && run?[2] as? Int == 0x202020 && run?[3] as? Int == 1)
        expect(first.message(terminal: "7", before: first) == nil)
        let next = screen(["$ ls", "a b", "$ "])
        let diff = next.message(terminal: "7", before: first)
        expect(diff?["full"] as? Bool == false && (diff?["lines"] as? [String: Any])?.keys.sorted() == ["2"])
        expect(screen(["$ ls", "a b", "$ "], cols: 44).message(terminal: "7", before: next)?["full"] as? Bool == true)
    }),
    ("a phone on a terminal: the size, the smallest of two, its own back when they leave", { @MainActor in
        let mirror = WebMirror()
        var sizes: [String] = []
        mirror.resize = { terminal, cols, rows in sizes.append("\(terminal) \(cols)x\(rows)") }
        mirror.release = { terminal in sizes.append("\(terminal) back") }
        mirror.screen = { _ in WebScreen(cols: 44, rows: 3, lines: [[], [], []], background: 0, foreground: 1, cursorX: nil, cursorY: nil, atBottom: true) }
        var sent: [[String: Any]] = []
        mirror.send = { _, message in sent.append(message) }
        let (a, b) = (pair(), pair())
        let one = WebConnection(fd: a.server), two = WebConnection(fd: b.server)
        mirror.received(["type": "view", "terminal": "7", "cols": 44, "rows": 30], from: one)
        mirror.received(["type": "view", "terminal": "7", "cols": 40, "rows": 35], from: two)
        expect(sizes == ["7 44x30", "7 40x30"])
        expect(sent.filter { $0["type"] as? String == "screen" }.count == 2)
        mirror.leave(two.id)
        mirror.received(["type": "leave"], from: one)
        expect(sizes.suffix(2) == ["7 44x30", "7 back"] && mirror.viewers.isEmpty)
        for fd in [a.server, a.phone, b.server, b.phone] { close(fd) }
    }),
    ("what the phone types reaches the terminal; too long or unknown is dropped", { @MainActor in
        let mirror = WebMirror()
        var got: [String] = []
        mirror.type = { got.append("text \($0) \($1)") }
        mirror.key = { got.append("key \($0) \($1) \($2)") }
        mirror.control = { got.append("ctrl \($0) \($1)") }
        mirror.scroll = { got.append("scroll \($0) \($1.map(String.init) ?? "end")") }
        let ends = pair()
        let phone = WebConnection(fd: ends.server)
        mirror.received(["type": "text", "terminal": "7", "text": "ls"], from: phone)
        mirror.received(["type": "key", "terminal": "7", "key": "tab", "shift": true], from: phone)
        mirror.received(["type": "ctrl", "terminal": "7", "letter": "c"], from: phone)
        mirror.received(["type": "scroll", "terminal": "7", "rows": -3], from: phone)
        mirror.received(["type": "scroll", "terminal": "7"], from: phone)
        mirror.received(["type": "text", "terminal": "7", "text": String(repeating: "x", count: 70_000)], from: phone)
        expect(mirror.received(["type": "rm", "terminal": "7"], from: phone) == false)
        expect(got == ["text 7 ls", "key 7 tab true", "ctrl 7 c", "scroll 7 -3", "scroll 7 end"])
        close(ends.server); close(ends.phone)
    }),
    ("a local address: localhost, 127.0.0.1 and ::1 with a port; anything else is not the Mac's", {
        expect(WebForward.localPort("localhost:3000")! == (3000, "/"))
        expect(WebForward.localPort("http://127.0.0.1:5173/app?x=1")! == (5173, "/app?x=1"))
        expect(WebForward.localPort("http://[::1]:8080/a")! == (8080, "/a"))
        expect(WebForward.localPort("https://example.com:3000") == nil && WebForward.localPort("http://localhost") == nil)
    }),
    ("a phone joined to a local server: its bytes there, the answer back; nothing there is a 502", {
        // A local server on a free port that answers what it reads, upper-cased.
        let listener = socket(AF_INET, SOCK_STREAM, 0)
        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        _ = withUnsafePointer(to: &address) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(listener, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) } }
        listen(listener, 1)
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        _ = withUnsafeMutablePointer(to: &address) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { getsockname(listener, $0, &length) } }
        let port = UInt16(bigEndian: address.sin_port)
        DispatchQueue.global().async {
            let client = accept(listener, nil, nil)
            var buffer = [UInt8](repeating: 0, count: 64)
            let count = read(client, &buffer, 64)
            let answer = String(decoding: buffer.prefix(max(count, 0)), as: UTF8.self).uppercased()
            _ = answer.withCString { write(client, $0, strlen($0)) }
            close(client)
        }
        let phone = pair()
        WebForward.join(phone.server, toLocal: port)
        _ = "get /".withCString { write(phone.phone, $0, 5) }
        expect(String(decoding: readSome(phone.phone), as: UTF8.self) == "GET /")
        close(phone.phone)
        close(listener)
        let nobody = pair()
        WebForward.join(nobody.server, toLocal: port)
        expect(String(decoding: readSome(nobody.phone), as: UTF8.self).hasPrefix("HTTP/1.1 502"))
        close(nobody.phone)
    }),
    ("the screen's links go with their lines, asked only for the lines that changed", {
        var asked: [Int] = []
        let links: (Int, [Int]) -> [[Any]] = { row, starts in asked.append(row); return row == 1 ? [[2, 9, "path", "/p/a.html"]] : [] }
        var screen = WebScreen(cols: 20, rows: 2, lines: [[], [WebScreen.Run(text: "  a.html", fg: nil, bg: nil, style: 0)]],
                               background: 0, foreground: 1, cursorX: nil, cursorY: nil, atBottom: true)
        screen.linkStarts = [[], [2]]
        let first = screen.message(terminal: "7", before: nil, links: links)
        let found = (first?["links"] as? [String: Any])?["1"] as? [[Any]]
        expect(found?.first?[3] as? String == "/p/a.html" && asked == [1])
        var next = screen
        next.lines[0] = [WebScreen.Run(text: "x", fg: nil, bg: nil, style: 0)]
        asked = []
        _ = next.message(terminal: "7", before: screen, links: links)
        expect(asked.isEmpty)
    }),
    ("a tapped link: the app's answer goes back to that phone as opened", { @MainActor in
        let mirror = WebMirror()
        var sent: [[String: Any]] = []
        mirror.send = { _, message in sent.append(message) }
        mirror.open = { terminal, col, row, reply in reply(["ok": true, "kind": "local", "url": "http://100.1.2.3:47110/", "at": "\(terminal) \(col) \(row)"]) }
        let ends = pair()
        mirror.received(["type": "open", "terminal": "7", "col": 3, "row": 4], from: WebConnection(fd: ends.server))
        expect(sent.first?["type"] as? String == "opened" && sent.first?["at"] as? String == "7 3 4")
        close(ends.server); close(ends.phone)
    }),
    ("a notice is encrypted exactly as RFC 8291's example (Appendix A)", {
        let subscription = WebPush.Subscription(endpoint: "https://push.example.net/push/JzLQ3raZJfFBR0aqvOMsLrt54w4rJUsV",
                                                p256dh: "BCVxsr7N_eNgVRqvHtD0zTZsEc6-VV-JvLexhqUzORcxaOzi6-AYWXvTBHm4bjyPjs7Vd8pZGH6SRpkNtoIAiw4",
                                                auth: "BTBZMqHH6r4Tts7J_aSIgg")
        let sender = try! P256.KeyAgreement.PrivateKey(rawRepresentation: Data(base64URL: "yfWPiYE-n46HLnH0KqZOF1fJJU3MYrct3AELtAQ-oRw")!)
        let body = try? WebPush.encrypt(Data("When I grow up, I want to be a watermelon".utf8), for: subscription,
                                        salt: Data(base64URL: "DGv6ra1nlYgDCS1FRnbzlw")!, sender: sender)
        expect(body?.base64URL == "DGv6ra1nlYgDCS1FRnbzlwAAEABBBP4z9KsN6nGRTbVYI_c7VJSPQTBtkgcy27mlmlMoZIIgDll6e3vCYLocInmYWAmS6TlzAC8wEqKK6PBru3jl7A_yl95bQpu6cVPTpK4Mqgkf1CXztLVBSt2Ks3oZwbuwXPXLWyouBWLVWGNWQexSgSxsj_Qulcy4a-fN",
               body?.base64URL ?? "nil")
    }),
    ("the VAPID token: ES256 over the push service's origin, verifiable with the Mac's public key", {
        let key = P256.Signing.PrivateKey()
        let token = try! WebPush.token(audience: "https://web.push.apple.com", key: key, now: Date(timeIntervalSince1970: 1_000))
        let parts = token.split(separator: ".").map(String.init)
        expect(parts.count == 3)
        let claims = (try? JSONSerialization.jsonObject(with: Data(base64URL: parts[1])!)) as? [String: Any]
        expect(claims?["aud"] as? String == "https://web.push.apple.com" && claims?["exp"] as? Int == 1_000 + 43_200)
        let signature = try? P256.Signing.ECDSASignature(rawRepresentation: Data(base64URL: parts[2])!)
        expect(signature.map { key.publicKey.isValidSignature($0, for: Data((parts[0] + "." + parts[1]).utf8)) } == true)
        let request = try? WebPush.request(Data("{}".utf8), to: .init(endpoint: "https://web.push.apple.com/abc",
            p256dh: P256.KeyAgreement.PrivateKey().publicKey.x963Representation.base64URL, auth: Data(count: 16).base64URL), key: key)
        expect(request?.value(forHTTPHeaderField: "Content-Encoding") == "aes128gcm")
        expect(request?.value(forHTTPHeaderField: "Authorization")?.hasPrefix("vapid t=") == true)
        expect((try? WebPush.request(Data(), to: .init(endpoint: "http://x/y", p256dh: "", auth: ""), key: key)) == nil)
    }),
    ("the push file: one key made once, a subscription per address, only the owner reads it", {
        let path = FileManager.default.temporaryDirectory.appendingPathComponent("cadex-web-push-\(getpid()).json").path
        try? FileManager.default.removeItem(atPath: path)
        let store = WebPushStore(path: path)
        let first = store.publicKey
        expect(first.count > 80 && store.publicKey == first && WebPushStore(path: path).publicKey == first)
        store.add(.init(endpoint: "https://web.push.apple.com/a", p256dh: "k", auth: "s"))
        store.add(.init(endpoint: "https://web.push.apple.com/a", p256dh: "k2", auth: "s2"))
        store.add(.init(endpoint: "https://web.push.apple.com/b", p256dh: "k", auth: "s"))
        expect(store.subscriptions.map(\.p256dh) == ["k2", "k"])
        store.remove(endpoint: "https://web.push.apple.com/a")
        expect(store.subscriptions.map(\.endpoint) == ["https://web.push.apple.com/b"])
        let mode = (try? FileManager.default.attributesOfItem(atPath: path)[.posixPermissions]) as? Int
        expect(mode == 0o600, "\(String(describing: mode))")
        try? FileManager.default.removeItem(atPath: path)
    }),
    ("through tailscale serve only the owner's login gets in; the tailnet listener needs none", {
        let server = WebServer()
        server.ownerLogin = "dono@example.com"
        let request = { (login: String?) -> WebHTTP.Request in
            WebHTTP.parse("GET / HTTP/1.1\r\nHost: mac.ts.net:8443\r\n" + (login.map { "Tailscale-User-Login: \($0)\r\n" } ?? "") + "\r\n")!
        }
        expect(server.allowed(request("dono@example.com"), viaServe: true) && server.allowed(request("Dono@Example.com"), viaServe: true))
        expect(!server.allowed(request("outro@example.com"), viaServe: true) && !server.allowed(request(nil), viaServe: true))
        expect(server.allowed(request(nil), viaServe: false))
    }),
    ("a phone's push subscription reaches the app; one without https is dropped", { @MainActor in
        let publisher = WebPublisher()
        var got: [String] = []
        publisher.subscribe = { got.append($0.endpoint) }
        let ends = pair()
        let phone = WebConnection(fd: ends.server)
        publisher.received(["type": "push-subscribe", "endpoint": "https://web.push.apple.com/x", "p256dh": "k", "auth": "a"], from: phone)
        publisher.received(["type": "push-subscribe", "endpoint": "http://evil/x", "p256dh": "k", "auth": "a"], from: phone)
        expect(got == ["https://web.push.apple.com/x"])
        close(ends.server); close(ends.phone)
    }),
])
let noticeExit = await Checks.run(noticeChecks)
exit([inboxExit, noticeExit, exitCode].first { $0 != 0 } ?? 0)
