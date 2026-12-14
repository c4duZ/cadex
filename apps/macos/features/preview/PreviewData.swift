import Foundation
import WebKit

/// Where the preview keeps what sites store: cookies, localStorage, IndexedDB and the HTTP cache
/// (docs/adr/0047-preview-keeps-site-data.md). One store for every page of every preview, the
/// owner's and the agents', so logged in once is logged in everywhere; on disk, in a profile of
/// Cadex's own, so a closed page, a closed Cadex or a restarted Mac keeps the logins (the owner,
/// 2026-12-14: "loguei com o Google lá… fechei uma aba, abri de novo, tem que estar logado"). Each
/// page had a store of its own in memory only (ADR 0018): a closed tab lost its login.
@MainActor
public enum PreviewData {
    /// preview.keepData, set by the app: false keeps the data only while Cadex is open (still one
    /// store for all pages).
    public static var keepsData = true {
        didSet { if keepsData != oldValue { shared = nil } }
    }

    /// The profile's id: fixed, so every launch opens the same one.
    static let profile = UUID(uuidString: "C4D3C0DE-0000-4E00-8000-0000000C4DE7")!

    private static var shared: WKWebsiteDataStore?

    /// The store a new page uses.
    static var store: WKWebsiteDataStore {
        if let shared { return shared }
        let made: WKWebsiteDataStore
        if !keepsData {
            made = .nonPersistent()
        } else if #available(macOS 14, *) {
            made = WKWebsiteDataStore(forIdentifier: profile)
        } else {
            // macOS 13 has no profiles: the app's own default store, apart from Safari's all the same.
            made = .default()
        }
        shared = made
        return made
    }

    /// Everything sites stored, logins included, gone (preview.clear-data); pages open keep
    /// running and are logged out at their next request.
    public static func clear(done: @escaping @MainActor () -> Void = {}) {
        store.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast) {
            MainActor.assumeIsolated { done() }
        }
    }

    /// Whether a page's address is this Mac (localhost, 127.0.0.1, ::1, *.localhost): its tokens are
    /// the owner's test backend's, free for browser_secret; any other site's ask first.
    static func isLocal(_ url: URL?) -> Bool {
        guard let host = url?.host?.lowercased() else { return false }
        return host == "localhost" || host.hasSuffix(".localhost") || host == "127.0.0.1" || host == "::1" || host == "[::1]"
    }
}
