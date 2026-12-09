import Darwin
import Foundation

/// A server on this Mac's own address (`localhost:3000`) seen from the phone
/// (plan 41 E, docs/spec/web.md, Abrir o que o terminal mostra): the app
/// listens on a port of the tailnet address, for the owner's devices only
/// (WhoIs), and each connection is joined byte for byte to the local server,
/// the way the preview reaches it. Bytes only: HTTP, its WebSocket (a dev
/// server's reload) and anything else pass as they are.
public enum WebForward {
    /// The tailnet ports a local server may get, one each, from the first free: the 20 after
    /// `page + 7` (47110 to 47129 with the page on 47102), so web.port moves them along.
    public static func ports(after page: UInt16) -> ClosedRange<UInt16> {
        let first = page &+ 8
        return first...(first &+ 19)
    }

    /// `client` (a phone, already let in) joined to `port` on this Mac; returns at once.
    public static func join(_ client: Int32, toLocal port: UInt16) {
        DispatchQueue.global(qos: .userInitiated).async {
            guard let server = connectLocal(port) else {
                let words = "HTTP/1.1 502 Bad Gateway\r\nContent-Type: text/plain; charset=utf-8\r\nConnection: close\r\n\r\n"
                    + "Nothing answers on localhost:\(port) on the Mac.\n"
                _ = words.withCString { write(client, $0, strlen($0)) }
                close(client)
                return
            }
            let done = DispatchGroup()
            for (from, to) in [(client, server), (server, client)] {
                done.enter()
                DispatchQueue.global(qos: .userInitiated).async {
                    pump(from, to)
                    done.leave()
                }
            }
            done.notify(queue: .global()) {
                close(client)
                close(server)
            }
        }
    }

    /// 127.0.0.1, then ::1: a dev server on "localhost" may listen on IPv6 only (Vite on macOS).
    static func connectLocal(_ port: UInt16) -> Int32? {
        var v4 = sockaddr_in()
        v4.sin_family = sa_family_t(AF_INET)
        v4.sin_port = port.bigEndian
        v4.sin_addr.s_addr = inet_addr("127.0.0.1")
        if let fd = connectTo(AF_INET, &v4, MemoryLayout<sockaddr_in>.size) { return fd }
        var v6 = sockaddr_in6()
        v6.sin6_family = sa_family_t(AF_INET6)
        v6.sin6_port = port.bigEndian
        v6.sin6_addr = in6addr_loopback
        return connectTo(AF_INET6, &v6, MemoryLayout<sockaddr_in6>.size)
    }

    private static func connectTo<T>(_ family: Int32, _ address: inout T, _ size: Int) -> Int32? {
        let fd = socket(family, SOCK_STREAM, 0)
        guard fd >= 0 else { return nil }
        var on: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
        let ok = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(fd, $0, socklen_t(size)) == 0 }
        }
        if ok { return fd }
        close(fd)
        return nil
    }

    /// Copies until one side ends, then ends the other's writing half, so a reply still in
    /// flight the other way finishes.
    static func pump(_ from: Int32, _ to: Int32) {
        var on: Int32 = 1
        setsockopt(to, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
        var buffer = [UInt8](repeating: 0, count: 64 * 1024)
        while true {
            let count = buffer.withUnsafeMutableBytes { read(from, $0.baseAddress, $0.count) }
            if count <= 0 { break }
            var sent = 0
            while sent < count {
                let wrote = buffer.withUnsafeBytes { write(to, $0.baseAddress! + sent, count - sent) }
                if wrote <= 0 { shutdown(from, SHUT_RD); shutdown(to, SHUT_WR); return }
                sent += wrote
            }
        }
        shutdown(to, SHUT_WR)
    }

    /// The local server of a URL the terminal showed: `localhost:3000/x`, `http://127.0.0.1:5173`;
    /// nil when it is not this Mac's or has no port.
    public static func localPort(_ url: String) -> (port: UInt16, path: String)? {
        let text = url.contains("://") ? url : "http://" + url
        guard let parts = URLComponents(string: text), let host = parts.host?.lowercased(),
              ["localhost", "127.0.0.1", "0.0.0.0", "::1", "[::1]"].contains(host), let port = parts.port,
              port > 0, port < 65_536 else { return nil }
        var path = parts.percentEncodedPath.isEmpty ? "/" : parts.percentEncodedPath
        if let query = parts.percentEncodedQuery { path += "?" + query }
        return (UInt16(port), path)
    }
}
