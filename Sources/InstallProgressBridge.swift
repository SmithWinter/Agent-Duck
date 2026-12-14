import AppKit

/// Why a store-page install failed, as the store page sees it. The page shows
/// one fixed message per code. The details stay inside the app.
enum FailureCode: String, Equatable {
    case xcode
    case signing
    case network
    case incompatible
    case unknown

    /// The most specific cause wins. A download failure only counts when
    /// `failureSummary` is the same text the download step recorded, so a
    /// failure from some other flow never reads as a network failure.
    static func classify(needsXcode: Bool, needsAppleAccount: Bool, incompatible: Bool,
                         failureSummary: String?, downloadFailureSummary: String?) -> FailureCode {
        if needsXcode { return .xcode }
        if needsAppleAccount { return .signing }
        if incompatible { return .incompatible }
        if let failureSummary, failureSummary == downloadFailureSummary { return .network }
        return .unknown
    }
}

/// Answers progress polls from the Safari extension so the Chrome Web Store
/// page can render the install bar itself — the app window never comes forward.
///
/// The .appex is sandboxed and lives only for the duration of one
/// `beginRequest`, so it can't read our files or hold a connection. Instead it
/// posts a request notification per poll and we reply with a JSON snapshot on
/// the distributed notification center (unsandboxed sender may attach the
/// `object` string; the sandboxed appex may receive it).
///
/// SECURITY: DistributedNotificationCenter is a system-wide, unauthenticated
/// bus — any local process can post `requestNote` and read the `stateNote`
/// reply. There is no way to authenticate the appex over it, so the snapshot
/// (see `VibeduckApp.progressSnapshot`) MUST carry only non-sensitive progress
/// state: no filesystem paths, no account specifics, no secrets, and no free
/// text. Failures are sent as a `FailureCode`.
///
/// The install token in the snapshot stops web pages from installing or
/// removing without the user's say-so. A web page cannot read the bus. Local
/// processes already run as the user, so the token does not defend against
/// them.
final class InstallProgressBridge {
    static let shared = InstallProgressBridge()

    /// Names are scoped to this app's bundle id, so a Dev build and the release
    /// build never answer each other's extension polls. The appex derives the
    /// same prefix from its own id minus ".Extension".
    private static var channel: String {
        Bundle.main.bundleIdentifier ?? "com.smithwinter.agentduck"
    }

    static var requestNote: Notification.Name { Notification.Name(channel + ".progress.request") }
    static var stateNote: Notification.Name { Notification.Name(channel + ".progress.state") }

    /// Random for each launch. The store page reads it from the snapshot and
    /// passes it back on `vibeduck://install`.
    let installToken = InstallAuthorization.makeToken()

    /// True while the CRX is downloading from the store (before the CLI runs,
    /// while `vm.phase` is still `.idle`).
    var downloading = false

    /// The failure text the store-install download step set on the view model,
    /// so `FailureCode.classify` can tell a download failure from other ones.
    private(set) var downloadFailureSummary: String?

    func recordDownloadFailure(summary: String) {
        downloadFailureSummary = summary
    }

    /// Set by the app at launch; returns the JSON-serializable state dict for a
    /// poll. `queryId` is the CWS id of an installed-check (nil for a plain
    /// progress poll); the app adds `forId`/`installed` when it's present.
    /// Runs on the main actor (the observer hops there before calling).
    var snapshot: (String?) -> [String: Any] = { _ in ["state": "idle"] }

    private var started = false

    func start() {
        guard !started else { return }
        started = true
        DistributedNotificationCenter.default().addObserver(
            forName: Self.requestNote, object: nil, queue: nil
        ) { [weak self] note in
            let queryId = note.object as? String
            Task { @MainActor in self?.reply(queryId: queryId) }
        }
    }

    @MainActor
    private func reply(queryId: String?) {
        guard let data = try? JSONSerialization.data(withJSONObject: snapshot(queryId)),
              let json = String(data: data, encoding: .utf8) else { return }
        DistributedNotificationCenter.default().postNotificationName(
            Self.stateNote, object: json, userInfo: nil, deliverImmediately: true)
    }
}
