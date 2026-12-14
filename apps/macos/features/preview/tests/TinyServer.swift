import Foundation
import Network

/// A one-route HTTP server on 127.0.0.1 for the DevTools' repeat (PreviewDevtoolsRepeat): every
/// request gets a 1×1 GIF with an `X-Test` header, and the length of the request's Cookie header in
/// `X-Seen-Length` (its value would come masked). Test only.
final class TinyServer: @unchecked Sendable {
    private let listener: NWListener
    private(set) var port: UInt16 = 0

    init() throws {
        listener = try NWListener(using: .tcp, on: .any)
        listener.newConnectionHandler = { connection in
            connection.start(queue: .global())
            connection.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { data, _, _, _ in
                let request = String(decoding: data ?? Data(), as: UTF8.self)
                let cookie = request.split(separator: "\r\n").first { $0.lowercased().hasPrefix("cookie:") }
                    .map { String($0.dropFirst(7)).trimmingCharacters(in: .whitespaces) } ?? "none"
                let gif = Data(base64Encoded: "R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7")!
                let head = "HTTP/1.1 200 OK\r\nContent-Type: image/gif\r\nContent-Length: \(gif.count)\r\nX-Test: yes\r\nX-Seen-Length: \(cookie == "none" ? 0 : cookie.count)\r\nConnection: close\r\n\r\n"
                connection.send(content: Data(head.utf8) + gif, completion: .contentProcessed { _ in connection.cancel() })
            }
        }
        let ready = DispatchSemaphore(value: 0)
        listener.stateUpdateHandler = { if case .ready = $0 { ready.signal() } }
        listener.start(queue: .global())
        _ = ready.wait(timeout: .now() + 5)
        port = listener.port?.rawValue ?? 0
    }

    deinit { listener.cancel() }
}
