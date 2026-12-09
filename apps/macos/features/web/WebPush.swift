import CryptoKit
import Foundation

/// A notice for a phone that put the page on its home screen (plan 41 F, ADR
/// 0044): encrypted for that phone alone (RFC 8291, aes128gcm) and signed
/// with this Mac's key (VAPID, RFC 8292), then posted to the push address the
/// phone gave, Apple's, which passes it on without reading it. CryptoKit
/// only. Pure, for the tests: the request is built here and sent by the app.
public enum WebPush {
    /// What a phone gave when it said yes to notices (the page's PushSubscription).
    public struct Subscription: Codable, Equatable, Sendable {
        public var endpoint: String
        /// The phone's P-256 public key (65 bytes, uncompressed), base64url.
        public var p256dh: String
        /// The phone's 16-byte secret, base64url.
        public var auth: String

        public init(endpoint: String, p256dh: String, auth: String) {
            self.endpoint = endpoint
            self.p256dh = p256dh
            self.auth = auth
        }
    }

    public enum Failure: Error, Equatable { case badKey, badEndpoint }

    /// Who the push service may write to about this sender (RFC 8292 `sub`): the project, never a
    /// person's address.
    static let contact = "https://github.com/c4duZ/cadex"

    /// The body to post (RFC 8291 §4): salt, record size, the sender's one-time public key, and
    /// the payload sealed for the phone. `salt` and `sender` are given only by the tests.
    public static func encrypt(_ payload: Data, for subscription: Subscription, salt: Data? = nil,
                               sender: P256.KeyAgreement.PrivateKey? = nil) throws -> Data {
        guard let phoneKeyData = Data(base64URL: subscription.p256dh), let auth = Data(base64URL: subscription.auth),
              let phoneKey = try? P256.KeyAgreement.PublicKey(x963Representation: phoneKeyData) else { throw Failure.badKey }
        let ephemeral = sender ?? P256.KeyAgreement.PrivateKey()
        let senderPublic = ephemeral.publicKey.x963Representation
        let shared = try ephemeral.sharedSecretFromKeyAgreement(with: phoneKey)
        let secret = shared.withUnsafeBytes { Data($0) }
        // The key's input from the shared secret and the phone's auth (§3.3, §3.4).
        let keyInfo = Data("WebPush: info".utf8) + [0] + phoneKeyData + senderPublic
        let ikm = expand(extract(salt: auth, secret), info: keyInfo, count: 32)
        let salt = salt ?? Data((0..<16).map { _ in UInt8.random(in: 0...255) })
        let prk = extract(salt: salt, ikm)
        let cek = expand(prk, info: Data("Content-Encoding: aes128gcm".utf8) + [0], count: 16)
        let nonce = expand(prk, info: Data("Content-Encoding: nonce".utf8) + [0], count: 12)
        // One record, the last: the payload and the delimiter 2 (§4, RFC 8188).
        let sealed = try AES.GCM.seal(payload + [2], using: SymmetricKey(data: cek), nonce: AES.GCM.Nonce(data: nonce))
        let recordSize: UInt32 = 4096
        var body = salt
        body.append(contentsOf: withUnsafeBytes(of: recordSize.bigEndian, Array.init))
        body.append(UInt8(senderPublic.count))
        body.append(senderPublic)
        body.append(sealed.ciphertext + sealed.tag)
        return body
    }

    /// The VAPID header's token (RFC 8292 §2): signed with this Mac's key for the push service's
    /// origin, good for 12 hours.
    public static func token(audience: String, key: P256.Signing.PrivateKey, now: Date = Date()) throws -> String {
        let header = Data(#"{"typ":"JWT","alg":"ES256"}"#.utf8).base64URL
        let claims: [String: Any] = ["aud": audience, "exp": Int(now.timeIntervalSince1970) + 12 * 3600, "sub": contact]
        let body = try JSONSerialization.data(withJSONObject: claims, options: [.sortedKeys]).base64URL
        let signing = header + "." + body
        let signature = try key.signature(for: Data(signing.utf8)).rawRepresentation.base64URL
        return signing + "." + signature
    }

    /// The POST for one notice: the encrypted body, the VAPID authorization, and how long the
    /// service may hold it for a phone that is off (an hour: an old "it waits for you" is noise).
    public static func request(_ payload: Data, to subscription: Subscription, key: P256.Signing.PrivateKey) throws -> URLRequest {
        guard let url = URL(string: subscription.endpoint), url.scheme == "https", let host = url.host else { throw Failure.badEndpoint }
        let audience = "https://" + host + (url.port.map { ":\($0)" } ?? "")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.httpBody = try encrypt(payload, for: subscription)
        request.setValue("aes128gcm", forHTTPHeaderField: "Content-Encoding")
        request.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
        request.setValue("3600", forHTTPHeaderField: "TTL")
        request.setValue("high", forHTTPHeaderField: "Urgency")
        let vapid = try token(audience: audience, key: key)
        request.setValue("vapid t=\(vapid), k=\(key.publicKey.x963Representation.base64URL)", forHTTPHeaderField: "Authorization")
        return request
    }

    static func extract(salt: Data, _ secret: Data) -> Data {
        Data(HKDF<SHA256>.extract(inputKeyMaterial: SymmetricKey(data: secret), salt: salt))
    }

    static func expand(_ prk: Data, info: Data, count: Int) -> Data {
        HKDF<SHA256>.expand(pseudoRandomKey: prk, info: info, outputByteCount: count).withUnsafeBytes { Data($0) }
    }
}

extension Data {
    /// Base64url without padding (RFC 4648 §5), as Web Push writes keys.
    public var base64URL: String {
        base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    public init?(base64URL text: String) {
        var plain = text.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while plain.count % 4 != 0 { plain += "=" }
        self.init(base64Encoded: plain)
    }
}
