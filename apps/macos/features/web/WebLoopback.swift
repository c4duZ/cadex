import Darwin
import Foundation

/// The HTTPS side of the Cadex Web (ADR 0044): a port on 127.0.0.1 only, for
/// the owner's `tailscale serve`, which takes the phone's HTTPS and passes it
/// here with the user it saw (`Tailscale-User-Login`, which it does not let
/// a client forge; tested 2026-12-09). WebServer refuses a request without
/// the owner's login. The only part of the Cadex Web on the loopback.
public final class WebLoopback: @unchecked Sendable {
    public var onAccepted: (@Sendable (Int32) -> Void)?
    private let lock = NSLock()
    private var listener: Int32 = -1

    public init() {}

    public var isListening: Bool {
        lock.lock()
        defer { lock.unlock() }
        return listener >= 0
    }

    /// Listens on 127.0.0.1:`port`; false when the port is taken.
    public func start(port: UInt16) -> Bool {
        stop()
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { return false }
        _ = fcntl(fd, F_SETFD, FD_CLOEXEC)
        var on: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &on, socklen_t(MemoryLayout<Int32>.size))
        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = port.bigEndian
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        let bound = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) == 0 }
        }
        guard bound, listen(fd, 16) == 0 else { close(fd); return false }
        lock.lock()
        listener = fd
        lock.unlock()
        Thread.detachNewThread { [weak self] in self?.acceptLoop(fd) }
        return true
    }

    public func stop() {
        lock.lock()
        let fd = listener
        listener = -1
        lock.unlock()
        if fd >= 0 { shutdown(fd, SHUT_RDWR); close(fd) }
    }

    private func acceptLoop(_ fd: Int32) {
        while true {
            let client = accept(fd, nil, nil)
            if client < 0 {
                if errno == EINTR { continue }
                return
            }
            _ = fcntl(client, F_SETFD, FD_CLOEXEC)
            guard let onAccepted else { close(client); continue }
            onAccepted(client)
        }
    }
}
