import Darwin
import Foundation

/// The little HTTP the Cadex Web speaks: a request's head, its headers, a
/// whole reply. Pure where it can be, for the tests.
enum WebHTTP {
    struct Request: Equatable {
        let method: String
        let path: String
        let headers: [String: String]

        func header(_ name: String) -> String? { headers[name.lowercased()] }

        /// A WebSocket upgrade on /ws.
        var isUpgrade: Bool {
            path == "/ws" && method == "GET"
                && header("upgrade")?.lowercased() == "websocket"
                && header("connection")?.lowercased().contains("upgrade") == true
                && header("sec-websocket-key") != nil
        }
    }

    /// The head up to the blank line; nil if it does not parse.
    static func parse(_ head: String) -> Request? {
        let lines = head.components(separatedBy: "\r\n")
        let words = (lines.first ?? "").split(separator: " ")
        guard words.count >= 2 else { return nil }
        var headers: [String: String] = [:]
        for line in lines.dropFirst() {
            let pair = line.split(separator: ":", maxSplits: 1)
            if pair.count == 2 { headers[pair[0].lowercased()] = pair[1].trimmingCharacters(in: .whitespaces) }
        }
        let path = String(words[1].split(separator: "?", maxSplits: 1).first ?? "")
        return Request(method: String(words[0]), path: path, headers: headers)
    }

    /// A page of another site open on the phone could reach the Mac's
    /// address too, and it passes WhoIs (it is the owner's phone): the
    /// socket is only for the Cadex Web's own page, whose Origin is the
    /// address it was opened at (cross-site WebSocket hijacking).
    static func sameOrigin(_ request: Request) -> Bool {
        guard let origin = request.header("origin"), let host = request.header("host"),
              let url = URL(string: origin), let originHost = url.host else { return false }
        let originAddress = url.port.map { "\(originHost):\($0)" } ?? originHost
        return originAddress.lowercased() == host.lowercased()
    }

    /// Reads the head (up to the blank line, at most 16 KB); what came after
    /// it in the same read is the start of the WebSocket frames.
    static func readHead(_ fd: Int32) -> (head: String, rest: Data)? {
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while data.count < 16 * 1024 {
            let n = read(fd, &buffer, buffer.count)
            if n <= 0 { return nil }
            data.append(buffer, count: n)
            if let end = data.range(of: Data("\r\n\r\n".utf8)) {
                guard let head = String(data: data[..<end.lowerBound], encoding: .utf8) else { return nil }
                return (head, Data(data[end.upperBound...]))
            }
        }
        return nil
    }

    static func reply(_ fd: Int32, _ status: Int, _ type: String, _ body: Data, head: Bool = false, gzipped: Bool = false) {
        let reason = [200: "OK", 400: "Bad Request", 403: "Forbidden", 404: "Not Found", 405: "Method Not Allowed"][status] ?? "OK"
        let encoding = gzipped ? "Content-Encoding: gzip\r\nVary: Accept-Encoding\r\n" : ""
        let text = "HTTP/1.1 \(status) \(reason)\r\nContent-Type: \(type)\r\nContent-Length: \(body.count)\r\n" + encoding
            + "Cache-Control: no-store\r\nX-Content-Type-Options: nosniff\r\nConnection: close\r\n\r\n"
        guard writeAll(fd, Data(text.utf8)), !head else { return }
        _ = writeAll(fd, body)
    }

    static func upgradeReply(key: String) -> Data {
        Data(("HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n"
            + "Sec-WebSocket-Accept: \(WebSocketWire.acceptKey(key))\r\n\r\n").utf8)
    }

    static func writeAll(_ fd: Int32, _ data: Data) -> Bool {
        data.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { return true }
            var sent = 0
            while sent < raw.count {
                let n = write(fd, base + sent, raw.count - sent)
                if n <= 0 { return false }
                sent += n
            }
            return true
        }
    }
}
