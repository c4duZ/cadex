import Foundation

/// The page's text files go gzipped: 72 KB of HTML, CSS and JavaScript became 22 KB, on a phone
/// that opens twelve files each time over the tailnet (2026-12-15). The system's zlib compression
/// is a bare DEFLATE stream; gzip is that between a ten-byte head and the CRC-32 and size (RFC 1952).
/// Pure, for the tests.
enum WebGzip {
    /// Worth gzipping: text. The PNG icons are compressed already.
    static func worthIt(_ type: String) -> Bool {
        type.hasPrefix("text/") || type.hasPrefix("application/manifest+json") || type.hasPrefix("application/json")
    }

    /// Whether the phone said it takes gzip.
    static func accepted(_ header: String?) -> Bool {
        (header ?? "").lowercased().split(separator: ",").contains { $0.trimmingCharacters(in: .whitespaces).hasPrefix("gzip") }
    }

    static func gzip(_ data: Data) -> Data? {
        guard let deflated = try? (data as NSData).compressed(using: .zlib) as Data else { return nil }
        var out = Data([0x1f, 0x8b, 0x08, 0, 0, 0, 0, 0, 0, 0x03])
        out.append(deflated)
        out.append(littleEndian(crc32(data)))
        out.append(littleEndian(UInt32(truncatingIfNeeded: data.count)))
        return out
    }

    private static func littleEndian(_ value: UInt32) -> Data {
        withUnsafeBytes(of: value.littleEndian) { Data($0) }
    }

    private static let table: [UInt32] = (0..<256).map { n in
        var c = UInt32(n)
        for _ in 0..<8 { c = c & 1 == 1 ? 0xEDB8_8320 ^ (c >> 1) : c >> 1 }
        return c
    }

    static func crc32(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFF_FFFF
        for byte in data { crc = table[Int((crc ^ UInt32(byte)) & 0xFF)] ^ (crc >> 8) }
        return crc ^ 0xFFFF_FFFF
    }
}
