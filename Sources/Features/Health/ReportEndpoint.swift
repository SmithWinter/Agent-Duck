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
/// not a secret and hiding it would buy nothing. While it is empty the report button
/// writes the report to disk instead of sending it.
enum ReportEndpoint {
    /// The form endpoint, e.g. `https://formspree.io/f/xxxxxxxx`.
    /// Empty it to keep every report on disk.
    static let urlString = "https://formspree.io/f/moedaylg"

    static var url: URL? { url(from: urlString) }

    /// The rule, on its own so a test can drive it without editing the constant.
    ///
    /// `https` only. A report carries the user's extension names and a log, and
    /// App Transport Security would refuse a plain `http` post anyway — but that is
    /// ATS protecting the user, not this code, and a build with ATS relaxed would
    /// send it in the clear.
    static func url(from string: String) -> URL? {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let url = URL(string: trimmed),
              url.scheme?.lowercased() == "https",
              url.host != nil else { return nil }
        return url
    }

    /// True when a report can be posted. False keeps every report on disk, which is
    /// the behaviour the app had before the endpoint existed.
    static var isConfigured: Bool { url != nil }
}
