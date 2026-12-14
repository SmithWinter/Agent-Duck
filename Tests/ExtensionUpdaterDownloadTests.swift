import XCTest
@testable import Vibeduck

/// The store download the weekly check runs on. Two properties matter and neither
/// is visible from the app: the request is bounded, and it can be stopped. Without
/// them a server that goes quiet holds `isRunning` up for as long as the session
/// allows, and the quit guard, Sparkle and the next sweep all read that flag.
@MainActor
final class ExtensionUpdaterDownloadTests: XCTestCase {
    private var base: URL!
    private var suiteName: String!
    private var defaults: UserDefaults!
    private var history: ConversionHistory!

    override func setUpWithError() throws {
        try super.setUpWithError()
        base = FileManager.default.temporaryDirectory
            .appendingPathComponent("extension-updater-download-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        ExtensionUpdater.root = base.appendingPathComponent("sources", isDirectory: true)
        suiteName = "extension-updater-download-\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        history = ConversionHistory(
            store: HistoryStore(root: base.appendingPathComponent("history", isDirectory: true)),
            defaults: defaults
        )
    }

    override func tearDownWithError() throws {
        ExtensionUpdater.root = nil
        defaults.removePersistentDomain(forName: suiteName)
        try? FileManager.default.removeItem(at: base)
        try super.tearDownWithError()
    }

    /// `URLSession.shared` answers with a resource timeout of a week, so a store
    /// that stops answering reads as "still updating" for that long. The download
    /// runs on the same two bounds a link download does.
    func testTheStoreDownloadRunsOnABoundedSession() {
        let configuration = ChromeStore.session.configuration
        XCTAssertLessThanOrEqual(configuration.timeoutIntervalForRequest, 60)
        XCTAssertLessThanOrEqual(configuration.timeoutIntervalForResource, 300)
    }

    /// A response that never arrives ends when the update is cancelled: the flag
    /// the whole app reads goes back down in seconds rather than at the resource
    /// timeout, and the poll is left unstamped so the next launch checks again.
    func testCancellingEndsAHungDownload() async throws {
        let record = try makeRecord()
        let updater = ExtensionUpdater(
            history: history,
            engine: NativeEngine(),
            lease: CLILease(),
            download: { id in
                try await ChromeStore.downloadCRX(id: id, session: HangingURLProtocol.session())
            }
        )

        let outcome = Slot<ExtensionUpdater.StoreCheck?>()
        let job = Task { outcome.set(await updater.checkNow(record)) }
        let downloading = await waitFor { updater.isRunning }
        XCTAssertTrue(downloading, "the check never started")

        updater.cancelRunningUpdate()
        let stopped = await waitFor { !updater.isRunning }
        XCTAssertTrue(stopped, "a cancelled download left the updater busy")
        await job.value

        XCTAssertEqual(outcome.value, .cancelled)
        let stored = try XCTUnwrap(history.records.first)
        XCTAssertNil(stored.lastUpdateCheck, "a cancelled download must not stamp the poll")
    }

    // MARK: - What a failed download means

    /// Three kinds of failure used to be one: the app said it could not reach the
    /// store and pushed the next check out a week. Only the store's own failures
    /// earn that; a file the app could not keep says nothing about the extension.
    func testAFailedDownloadIsClassifiedByItsCause() {
        XCTAssertEqual(
            ExtensionUpdater.downloadFailure(CocoaError(.fileWriteNoPermission), stopping: false),
            .local
        )
        XCTAssertEqual(
            ExtensionUpdater.downloadFailure(ChromeStore.DownloadError(status: 404), stopping: false),
            .store
        )
        XCTAssertEqual(
            ExtensionUpdater.downloadFailure(URLError(.cannotFindHost), stopping: false),
            .store
        )
        XCTAssertEqual(
            ExtensionUpdater.downloadFailure(CancellationError(), stopping: false),
            .cancelled
        )
        XCTAssertEqual(
            ExtensionUpdater.downloadFailure(URLError(.cannotFindHost), stopping: true),
            .cancelled
        )
    }

    /// The same thing through the flow: a local failure is reported as a failure,
    /// and the record stays due, so the next launch checks it instead of waiting
    /// out the week on a disk error.
    func testALocalFailureDoesNotStampThePoll() async throws {
        let record = try makeRecord()
        let updater = ExtensionUpdater(
            history: history,
            engine: NativeEngine(),
            lease: CLILease(),
            download: { _ in throw CocoaError(.fileWriteNoPermission) }
        )

        let result = await updater.checkNow(record)

        XCTAssertEqual(result, .failed)
        let stored = try XCTUnwrap(history.records.first)
        XCTAssertNil(stored.lastUpdateCheck, "a local failure must not push the next check out a week")
        XCTAssertNil(stored.lastUpdateFailed, "the extension is fine; nothing about it failed")
    }

    // MARK: - Helpers

    private func makeRecord() throws -> ConversionRecord {
        let source = base.appendingPathComponent("Sample.crx")
        try Data("Cr24 fixture".utf8).write(to: source)
        history.add(name: "Sample", sourcePath: source.path, appName: "Sample", installedPath: nil,
                    build: SigningAccount.Build(adHoc: false), iconData: nil,
                    storeId: "abcdefghijklmnopabcdefghijklmnop", version: "1.0")
        return try XCTUnwrap(history.records.first)
    }

    private func waitFor(timeout: TimeInterval = 10, _ condition: () -> Bool) async -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition() {
            if Date() > deadline { return false }
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        return true
    }
}

/// A response that never arrives: the wait hangs until something cancels it.
private final class HangingURLProtocol: URLProtocol {
    static func session() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [HangingURLProtocol.self]
        return URLSession(configuration: configuration)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {}
    override func stopLoading() {}
}

/// A thread-safe slot for a result a task fills in.
private final class Slot<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: Value?

    var value: Value? {
        lock.lock()
        defer { lock.unlock() }
        return stored
    }

    func set(_ newValue: Value) {
        lock.lock()
        defer { lock.unlock() }
        stored = newValue
    }
}
