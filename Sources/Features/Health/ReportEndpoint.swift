import Foundation

/// Where a one-click report goes.
///
/// The app has no server of its own. A report is posted to a form endpoint the
/// maintainer owns — a Formspree form or a Google Apps Script web app — and that
/// endpoint forwards it to the maintainer's inbox. Nothing else is contacted, and
/// nothing is posted publicly.
///
/// `urlString` is a Formspree form id, not a credential. It sits in the binary, so
/// anyone who looks can read it, and it is committed so every build can send. It is
/// not a secret and hiding it would buy nothing. While it is empty every caller
/// falls back to the mail path, which needs no endpoint at all.
enum ReportEndpoint {
    /// The form endpoint, e.g. `https://formspree.io/f/xxxxxxxx`.
    /// Empty it to keep the mail path.
    static let urlString = "https://formspree.io/f/moedaylg"

    /// The endpoint as a URL, or nil when it is unset or is not a URL. A value
    /// with no scheme is not a URL a request can be built from, so it counts as
    /// unset rather than as a failure at send time.
    static var url: URL? {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let url = URL(string: trimmed),
              url.scheme != nil,
              url.host != nil else { return nil }
        return url
    }

    /// True when a report can be posted. False sends every caller down the mail
    /// path, which is the behaviour the app had before the endpoint existed.
    static var isConfigured: Bool { url != nil }
}
