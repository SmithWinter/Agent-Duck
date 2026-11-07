import Foundation

/// A Chrome Web Store extension id: exactly 32 letters, each from a through p.
///
/// Ids arrive from URLs, manifests, migration exports and browser profiles.
/// Validating them once, at the boundary, means an id can be put into a store
/// query string or a cache file name without any further escaping.
struct ChromeExtensionID: Hashable, Sendable, CustomStringConvertible {
    let rawValue: String

    init?(_ raw: String) {
        // Counting bytes, not characters: anything non-ASCII makes the count
        // differ and is refused without a separate check.
        guard raw.utf8.count == 32,
              raw.utf8.allSatisfy({ (UInt8(ascii: "a")...UInt8(ascii: "p")).contains($0) })
        else { return nil }
        rawValue = raw
    }

    var description: String { rawValue }
}

/// A request the `vibeduck://` scheme carries, after its parts are checked.
/// Anything malformed yields nil, so the caller ignores it.
enum VibeduckURLRequest: Equatable {
    /// `name` is cleaned with `SafeName`, so it is safe as an app name and as a
    /// file name. `token` is whatever the page sent, unverified: the caller
    /// decides what it is worth with `InstallAuthorization`.
    case install(ChromeExtensionID, name: String?, token: String?)
    case remove(ChromeExtensionID)

    init?(url: URL) {
        guard url.scheme == "vibeduck",
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        let items = components.queryItems ?? []
        func value(_ key: String) -> String? {
            guard let raw = items.first(where: { $0.name == key })?.value, !raw.isEmpty else { return nil }
            return raw
        }
        guard let raw = value("id"), let id = ChromeExtensionID(raw) else { return nil }
        switch url.host {
        case "install":
            let name = value("name").map(SafeName.fileName)
            self = .install(id, name: name, token: value("token"))
        case "remove":
            self = .remove(id)
        default:
            return nil
        }
    }
}

/// Decides whether an install request may run without asking the user.
///
/// The store page receives a per-launch token in the progress snapshot and
/// sends it back on `vibeduck://install`. A web page can open the URL but
/// cannot read the token, so a request without the right token has to be
/// confirmed in the app.
enum InstallAuthorization {
    enum Decision: Equatable {
        case headless
        case confirm
    }

    static func decide(presentedToken: String?, expectedToken: String) -> Decision {
        guard let presentedToken, !expectedToken.isEmpty, presentedToken == expectedToken else {
            return .confirm
        }
        return .headless
    }

    /// 128 random bits as 32 lowercase hex characters.
    static func makeToken() -> String {
        (0..<16).map { _ in String(format: "%02x", UInt8.random(in: .min ... .max)) }.joined()
    }
}
