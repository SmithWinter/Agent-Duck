import Foundation

/// The Chrome Web Store extension that a pasted, dropped or typed address names.
///
/// Parsing reads the address only. The id is checked by `ChromeExtensionID`, so
/// an uppercase or mis-sized id never gets through. The slug is a display hint,
/// cleaned by `SafeName` because it can become an app name and a file name.
struct WebStoreLink: Equatable {
    let id: ChromeExtensionID
    /// The store slug, cleaned for use as a file name. nil when the address has none.
    let nameHint: String?

    enum ParseError: Error, Equatable {
        /// Nothing but whitespace.
        case empty
        /// A web address on a site other than the Chrome Web Store.
        case notWebStore
        /// A store address without a valid id, or text that is neither an address nor an id.
        case invalid

        /// The copy key that explains this refusal. nil when there is nothing to explain.
        var messageKey: String? {
            switch self {
            case .empty:        return nil
            case .notWebStore:  return DropRejection.webAddress.messageKey
            case .invalid:      return "webstore.error.invalid"
            }
        }
    }

    /// Accepts a store address, with or without a scheme, or a bare id. Text is
    /// trimmed first. Query and fragment are ignored, and so is anything after the id.
    static func parse(_ raw: String) -> Result<WebStoreLink, ParseError> {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return .failure(.empty) }

        guard looksLikeAddress(text) else {
            guard let id = ChromeExtensionID(text) else { return .failure(.invalid) }
            return .success(WebStoreLink(id: id, nameHint: nil))
        }

        let withScheme = text.contains("://") ? text : "https://" + text
        guard let components = URLComponents(string: withScheme),
              let scheme = components.scheme?.lowercased(), scheme == "https" || scheme == "http",
              let host = components.host?.lowercased() else {
            return .failure(.notWebStore)
        }

        var segments = components.path.split(separator: "/").map(String.init)
        let bareHost = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        switch bareHost {
        case "chromewebstore.google.com":
            // /detail/<name>/<id>
            guard segments.first == "detail" else { return .failure(.invalid) }
            segments.removeFirst()
        case "chrome.google.com":
            // /webstore/detail/<name>/<id>
            guard Array(segments.prefix(2)) == ["webstore", "detail"] else { return .failure(.invalid) }
            segments.removeFirst(2)
        default:
            return .failure(.notWebStore)
        }

        // A bare /detail/<id> is accepted as well. With a slug present, the id is
        // the second segment, and any segments after it are ignored.
        let slug: String?
        let idText: String
        switch segments.count {
        case 0:
            return .failure(.invalid)
        case 1:
            slug = nil
            idText = segments[0]
        default:
            slug = segments[0]
            idText = segments[1]
        }
        guard let id = ChromeExtensionID(idText) else { return .failure(.invalid) }
        return .success(WebStoreLink(id: id, nameHint: slug.map(SafeName.fileName)))
    }

    /// True when the text has the shape of an address rather than a bare id. An id
    /// is only letters, so any separator means the text is meant as a URL.
    static func looksLikeAddress(_ text: String) -> Bool {
        text.contains { $0 == "/" || $0 == "." || $0 == ":" }
    }
}
