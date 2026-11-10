import Foundation

/// Sends the entries `ConversionStatsStore` collected, when the user opted in and
/// the build carries an endpoint.
///
/// A build without `VDStatsEndpoint` in Info.plist never sends anything and never
/// shows the switch, so the feature stays inert until a feed exists. The Dev build
/// never sends either: its entries describe a build nobody else runs.
@MainActor
final class StatsUploader: ObservableObject {
    static let shared = StatsUploader()

    /// Where the opt-in lives. Off unless the user turned it on.
    static let optInKey = "stats.shareConversions"

    /// The endpoint, next to SUFeedURL in Info.plist.
    static let endpointKey = "VDStatsEndpoint"

    /// How many entries one request carries. A first flush after a long gap sends
    /// the rest on the following passes rather than one large body.
    static let batchSize = 100

    /// True when the user asked for sharing. Turning it off empties the file, so
    /// nothing collected under the old choice is sent later.
    @Published var optedIn: Bool {
        didSet {
            guard optedIn != oldValue else { return }
            UserDefaults.standard.set(optedIn, forKey: Self.optInKey)
            if optedIn {
                flushSoon()
            } else {
                store.clear()
            }
        }
    }

    private let store: ConversionStatsStore
    private let session: URLSession
    /// Set while a request is in flight, so a burst of conversions sends one batch
    /// at a time instead of racing.
    private var sending = false

    init(store: ConversionStatsStore = .application, session: URLSession = .shared) {
        self.store = store
        self.session = session
        optedIn = UserDefaults.standard.bool(forKey: Self.optInKey)
    }

    /// The endpoint this build carries, or nil when it carries none.
    static var endpoint: URL? {
        guard let raw = Bundle.main.object(forInfoDictionaryKey: endpointKey) as? String,
              !raw.isEmpty else { return nil }
        return URL(string: raw)
    }

    /// True when the switch is worth showing: a build with an endpoint, outside the
    /// Dev build.
    static var isAvailable: Bool {
        endpoint != nil && !AppPaths.isDevBuild
    }

    /// Records one attempt and, when sharing is on, sends what is waiting. Called
    /// from the conversion's own end, so a failed write never reaches the user.
    func record(_ stat: ConversionStat) {
        store.append(stat)
        flushSoon()
    }

    /// Sends the oldest batch that is waiting. Does nothing when sharing is off, the
    /// build has no endpoint, or a request is already in flight.
    func flushSoon() {
        Task { await flush() }
    }

    /// One request. A failure leaves the entries pending, so the next flush retries
    /// them; nothing is reported to the user, because a stats upload is not
    /// something they asked to watch.
    func flush() async {
        guard optedIn, Self.isAvailable, let endpoint = Self.endpoint, !sending else { return }
        let batch = Array(store.pending().prefix(Self.batchSize))
        guard !batch.isEmpty, let body = ConversionStatsPayload.encode(batch, pretty: false) else { return }

        sending = true
        defer { sending = false }

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.httpBody = body
        request.timeoutInterval = 15
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(String(ConversionStatsStore.schemaVersion), forHTTPHeaderField: "X-Stats-Schema")

        do {
            let (_, response) = try await session.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard (200..<300).contains(status) else {
                NSLog("Vibeduck stats: upload refused with status %d", status)
                return
            }
            store.markUploaded(Set(batch.map(\.id)))
        } catch {
            NSLog("Vibeduck stats: upload failed: %@", error.localizedDescription)
        }
    }
}
