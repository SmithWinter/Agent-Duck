import Foundation

/// Posts a report to the form endpoint in one press.
///
/// The user presses the button on the failure card and the report is on its way:
/// no mail client, no mail account, nothing to type. The body carries the same
/// diagnostics text the export writes to a file, so the maintainer reads the same
/// report either way.
///
/// One attempt, no retry. A report that fails is the user's to send again, and a
/// silent second request is a request they did not ask for.
enum ReportUploader {
    enum Outcome: Equatable {
        /// The endpoint answered 2xx.
        case sent
        /// No endpoint is set, so nothing was attempted. The caller falls back to
        /// writing the report to disk.
        case notConfigured
        /// The request failed, timed out, or the endpoint answered outside 2xx.
        case failed
    }

    /// Long enough for a slow form endpoint, short enough that a dead one does not
    /// leave the button spinning.
    static let timeout: TimeInterval = 15

    /// Gathers the report and posts it. The gathering is on the main actor because
    /// it reads the running app's state; the request itself is not.
    ///
    /// The endpoint and the session are parameters so a test can drive the whole
    /// path — including the guard — without an endpoint in the build and without a
    /// network. The app passes neither and gets `ReportEndpoint.url` and
    /// `URLSession.shared`.
    @MainActor
    static func upload(title: String,
                       whatHappened: String,
                       entries: [ConversionStat],
                       endpoint: URL? = ReportEndpoint.url,
                       session: URLSession = .shared) async -> Outcome {
        guard let endpoint else { return .notConfigured }
        let body = payload(title: title,
                           whatHappened: whatHappened,
                           entries: entries,
                           report: DiagnosticsExport.report(DiagnosticsExport.liveInput()))
        return await send(body, to: endpoint, session: session)
    }

    /// The JSON body: seven fields, all of them text. A form endpoint forwards the
    /// body as it arrives, so a nested object would reach the inbox as one line of
    /// JSON instead of as something to read.
    ///
    /// The title goes through the same redaction as the report body, because it is
    /// the same string: a failure summary can carry an absolute path, and the title
    /// is the most visible part of the report.
    ///
    /// `engineVersion` is the engine that actually ran, not the pin: the two differ
    /// whenever the bundled engine is missing or was replaced, and that difference
    /// is exactly what a report is read for.
    static func payload(title: String,
                        whatHappened: String,
                        entries: [ConversionStat],
                        report: String) -> [String: String] {
        [
            "title": StatsReport.subject(title),
            // User-typed, deliberately not redacted: they see it in the editor
            // before sending. Do not prefill this from failureSummary.
            "whatHappened": whatHappened,
            "report": report,
            "appVersion": StatsEnvironment.appVersion,
            "macOS": StatsEnvironment.macOS,
            "engineVersion": CLIRunner.cliVersion ?? "unknown",
            "stats": StatsReport.statsBlock(entries),
        ]
    }

    /// One POST, one answer. A 2xx is the only success: a form endpoint that
    /// rejects the body answers 4xx and the report never reached the inbox, so
    /// calling that sent would be a lie the user cannot see through.
    ///
    /// The session is a parameter so a test can hand in one backed by a stub
    /// protocol; the app always passes `URLSession.shared`.
    static func send(_ body: [String: String],
                     to url: URL,
                     session: URLSession = .shared) async -> Outcome {
        guard let data = try? JSONSerialization.data(withJSONObject: body) else { return .failed }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = timeout
        request.httpBody = data

        do {
            let (_, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else { return .failed }
            return (200..<300).contains(http.statusCode) ? .sent : .failed
        } catch {
            return .failed
        }
    }
}
