import CryptoKit
import Foundation

/// This Mac's VAPID key and the phones that said yes to notices (ADR 0044),
/// in one file only the owner reads (0600): web-push.json beside the
/// settings. The key is made the first time a phone asks for it.
public final class WebPushStore: @unchecked Sendable {
    struct Saved: Codable {
        var key: String
        var subscriptions: [WebPush.Subscription]
    }

    let path: String
    private let lock = NSLock()

    public init(path: String) {
        self.path = path
    }

    /// The signing key, made and saved now if there is none.
    public var key: P256.Signing.PrivateKey {
        lock.lock()
        defer { lock.unlock() }
        if let saved = read(), let data = Data(base64URL: saved.key),
           let key = try? P256.Signing.PrivateKey(rawRepresentation: data) { return key }
        let key = P256.Signing.PrivateKey()
        write(Saved(key: key.rawRepresentation.base64URL, subscriptions: read()?.subscriptions ?? []))
        return key
    }

    /// What the page passes to the browser to subscribe (applicationServerKey).
    public var publicKey: String { key.publicKey.x963Representation.base64URL }

    public var subscriptions: [WebPush.Subscription] {
        lock.lock()
        defer { lock.unlock() }
        return read()?.subscriptions ?? []
    }

    /// A phone's subscription, kept once per push address.
    public func add(_ subscription: WebPush.Subscription) {
        _ = key
        lock.lock()
        defer { lock.unlock() }
        guard var saved = read() else { return }
        saved.subscriptions.removeAll { $0.endpoint == subscription.endpoint }
        saved.subscriptions.append(subscription)
        write(saved)
    }

    /// A push address the service said is gone (the phone removed the page or turned notices off).
    public func remove(endpoint: String) {
        lock.lock()
        defer { lock.unlock() }
        guard var saved = read() else { return }
        saved.subscriptions.removeAll { $0.endpoint == endpoint }
        write(saved)
    }

    private func read() -> Saved? {
        guard let data = FileManager.default.contents(atPath: path) else { return nil }
        return try? JSONDecoder().decode(Saved.self, from: data)
    }

    private func write(_ saved: Saved) {
        guard let data = try? JSONEncoder().encode(saved) else { return }
        let url = URL(fileURLWithPath: path)
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: path)
    }
}

/// Sends a notice to every phone that subscribed; a push address the service answers 404 or 410
/// for is forgotten.
public enum WebPushSender {
    /// `request`: the agent waits on the owner (the tap opens its card on Início, plan 43 G);
    /// `waiting`: how many wait now, for the number on the page's icon.
    public static func send(title: String, body: String, terminal: String?, store: WebPushStore,
                            request: Bool = false, waiting: Int? = nil, session: URLSession = .shared) {
        var payload: [String: Any] = ["title": title, "body": body]
        if let terminal { payload["terminal"] = terminal }
        if request { payload["request"] = true }
        if let waiting { payload["waiting"] = waiting }
        guard let data = try? JSONSerialization.data(withJSONObject: payload) else { return }
        let key = store.key
        for subscription in store.subscriptions {
            guard let request = try? WebPush.request(data, to: subscription, key: key) else {
                store.remove(endpoint: subscription.endpoint)
                continue
            }
            session.dataTask(with: request) { _, response, _ in
                let status = (response as? HTTPURLResponse)?.statusCode ?? 0
                if status == 404 || status == 410 { store.remove(endpoint: subscription.endpoint) }
            }.resume()
        }
    }
}
