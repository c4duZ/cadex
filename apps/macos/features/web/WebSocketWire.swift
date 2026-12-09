import CryptoKit
import Foundation

/// The WebSocket wire (RFC 6455), only what the Cadex Web needs: the
/// handshake's accept key, the server's frames (never masked) and the
/// phone's frames (always masked; an unmasked one is refused, as the RFC
/// asks). Pure, for the tests.
public enum WebSocketWire {
    public enum Opcode: UInt8, Sendable {
        case continuation = 0x0, text = 0x1, binary = 0x2, close = 0x8, ping = 0x9, pong = 0xA
    }

    public struct Frame: Equatable, Sendable {
        public let fin: Bool
        public let opcode: Opcode
        public let payload: Data
    }

    public enum Decoded: Equatable, Sendable {
        case frame(Frame, consumed: Int)
        /// Not all of the frame is in the buffer yet.
        case needMore
        /// Over the limit: the connection closes with 1009.
        case tooBig
        /// Unmasked, an unknown opcode, reserved bits: the connection closes with 1002.
        case bad
    }

    /// The RFC's fixed GUID, appended to the phone's key before the SHA-1.
    static let guid = "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"

    /// `Sec-WebSocket-Accept` for the phone's `Sec-WebSocket-Key`.
    public static func acceptKey(_ key: String) -> String {
        let digest = Insecure.SHA1.hash(data: Data((key.trimmingCharacters(in: .whitespaces) + guid).utf8))
        return Data(digest).base64EncodedString()
    }

    /// One whole frame from the server: FIN set, no mask.
    public static func encode(_ opcode: Opcode, _ payload: Data) -> Data {
        var out = Data([0x80 | opcode.rawValue])
        let count = payload.count
        if count < 126 {
            out.append(UInt8(count))
        } else if count <= 0xFFFF {
            out.append(126)
            out.append(contentsOf: [UInt8(count >> 8), UInt8(count & 0xFF)])
        } else {
            out.append(127)
            out.append(contentsOf: (0..<8).reversed().map { UInt8((UInt64(count) >> (UInt64($0) * 8)) & 0xFF) })
        }
        out.append(payload)
        return out
    }

    /// A close frame with its status code (1000 normal, 1002 protocol, 1009 too big).
    public static func close(_ code: UInt16) -> Data {
        encode(.close, Data([UInt8(code >> 8), UInt8(code & 0xFF)]))
    }

    /// The first frame of `buffer`, if all of it is there.
    public static func decode(_ buffer: Data, maxPayload: Int) -> Decoded {
        let bytes = [UInt8](buffer.prefix(14))
        guard bytes.count >= 2 else { return .needMore }
        let fin = bytes[0] & 0x80 != 0
        guard bytes[0] & 0x70 == 0, let opcode = Opcode(rawValue: bytes[0] & 0x0F) else { return .bad }
        guard bytes[1] & 0x80 != 0 else { return .bad }
        var length = UInt64(bytes[1] & 0x7F)
        var at = 2
        if length == 126 {
            guard bytes.count >= 4 else { return .needMore }
            length = UInt64(bytes[2]) << 8 | UInt64(bytes[3])
            at = 4
        } else if length == 127 {
            guard bytes.count >= 10 else { return .needMore }
            length = (2..<10).reduce(UInt64(0)) { $0 << 8 | UInt64(bytes[$1]) }
            at = 10
        }
        // Control frames are short and whole (RFC 6455, 5.5).
        if opcode.rawValue >= 0x8, length > 125 || !fin { return .bad }
        guard length <= UInt64(maxPayload) else { return .tooBig }
        guard bytes.count >= at + 4 else { return .needMore }
        let mask = Array(bytes[at..<(at + 4)])
        at += 4
        let total = at + Int(length)
        guard buffer.count >= total else { return .needMore }
        let start = buffer.startIndex
        var payload = [UInt8](buffer[(start + at)..<(start + total)])
        for index in payload.indices { payload[index] ^= mask[index & 3] }
        return .frame(Frame(fin: fin, opcode: opcode, payload: Data(payload)), consumed: total)
    }
}
