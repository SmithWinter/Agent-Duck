import Foundation

/// Where a one-click report goes.
///
/// The app has no server of its own. A report is posted to a form endpoint the
/// maintainer owns — a Formspree form or a Google Apps Script web app — and that
/// endpoint forwards it to the maintainer's inbox. Nothing else is contacted, and
/// nothing is posted publicly.
///
/// `urlString` is empty in the repository on purpose: the endpoint is a personal
/// address, so it is filled in for a release rather than committed. While it is
/// empty every caller falls back to the mail path, which needs no endpoint at all.
enum ReportEndpoint {
    /// Paste the form endpoint here, e.g. `https://formspree.io/f/xxxxxxxx`.
    /// Leave it empty to keep the mail path.
    static let urlString = ""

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
