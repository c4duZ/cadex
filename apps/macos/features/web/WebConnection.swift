import Darwin
import Foundation

/// One phone on the Cadex Web: a WebSocket that passed the handshake. Reads
/// on its own thread until the phone leaves; any thread may send. Messages
/// are JSON objects both ways ({"type": …}).
public final class WebConnection: @unchecked Sendable {
    /// A message from the phone is at most 1 MB (the longest is a text for
    /// the agent); over it, the connection closes with 1009.
    public static let maxMessage = 1 << 20
    /// The page pings every 20 s; a minute without a word is a phone gone
    /// (locked, out of the tailnet) and the thread is freed.
    static let silence: Int = 60

    public let id = UUID()
    let fd: Int32
    private let lock = NSLock()
    private var closed = false

    init(fd: Int32) {
        self.fd = fd
        var timeout = timeval(tv_sec: Self.silence, tv_usec: 0)
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
    }

    /// A JSON object to the phone; false once it is gone.
    @discardableResult
    public func send(_ object: [String: Any]) -> Bool {
        guard let data = try? JSONSerialization.data(withJSONObject: object) else { return false }
        return write(WebSocketWire.encode(.text, data))
    }

    public func close(_ code: UInt16 = 1000) {
        _ = write(WebSocketWire.close(code))
        lock.lock()
        let first = !closed
        closed = true
        lock.unlock()
        if first { shutdown(fd, SHUT_RDWR) }
    }

    private func write(_ data: Data) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard !closed else { return false }
        return WebHTTP.writeAll(fd, data)
    }

    /// Reads frames until the phone closes, goes silent or breaks the
    /// protocol; each whole text message goes to `message`. `pending`: bytes
    /// read with the handshake that already belong to the frames.
    func run(pending: Data, message: (Data) -> Void) {
        var buffer = pending
        var parts = Data()
        var chunk = [UInt8](repeating: 0, count: 16 * 1024)
        while true {
            switch WebSocketWire.decode(buffer, maxPayload: Self.maxMessage) {
            case .needMore:
                let n = read(fd, &chunk, chunk.count)
                if n <= 0 { return close(1001) }
                buffer.append(chunk, count: n)
                continue
            case .tooBig: return close(1009)
            case .bad: return close(1002)
            case .frame(let frame, let consumed):
                buffer = Data(buffer.dropFirst(consumed))
                switch frame.opcode {
                case .ping: _ = write(WebSocketWire.encode(.pong, frame.payload))
                case .pong: break
                case .close: return close(1000)
                case .binary: return close(1003)
                case .text, .continuation:
                    parts.append(frame.payload)
                    if parts.count > Self.maxMessage { return close(1009) }
                    if frame.fin {
                        message(parts)
                        parts = Data()
                    }
                }
            }
        }
    }
}
