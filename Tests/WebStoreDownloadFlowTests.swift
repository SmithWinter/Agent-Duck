import XCTest
@testable import Vibeduck

/// Runs the Chrome Web Store download-to-convert path with an injected downloader. The
/// downloader serves a .crx built at test time, so no request leaves the machine, no
/// browser profile is read, and the archive and history live under a temporary folder.
@MainActor
final class WebStoreDownloadFlowTests: XCTestCase {
    private let extensionId = ChromeExtensionID("cjpalhdlnbpafiamejdnhcphjbkeiagm")!
    private var root: URL!
    private var suiteName: String!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("webstore-download-flow-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        suiteName = "webstore-download-flow-\(UUID().uuidString)"
        ExtensionUpdater.root = root.appendingPathComponent("archive", isDirectory: true)
    }

    override func tearDownWithError() throws {
        WebStoreDownloadState.shared.cancel()
        WebStoreDownloadState.shared.finish()
        WebStoreDownloadState.shared.notice = nil
        InstallProgressBridge.shared.downloading = false
        ExtensionUpdater.root = nil
        UserDefaults.standard.removePersistentDomain(forName: suiteName)
        try? FileManager.default.removeItem(at: root)
    }

    // MARK: - Conversion on the downloaded package

    func testDownloadedPackageIsTheInputOfTheConversion() async throws {
        let engine = RecordingEngine()
        let harness = try makeHarness(engine: engine)
        let package = try makeCRX(named: "Store")
        var requested: [String] = []

        VibeduckApp.downloadAndConvert(extensionId: extensionId, displayName: "Store Name", vm: harness.vm,
                                       download: { id in
                                           requested.append(id)
                                           return package
                                       },
                                       carriesSettings: false)
        let done = await waitUntil { harness.vm.phase == .done }

        XCTAssertTrue(done, "the download never converted")
        XCTAssertEqual(requested, [extensionId.rawValue], "the downloader asked for a different id")
        XCTAssertEqual(engine.runs.count, 1)
        XCTAssertTrue(engine.runs.first?.contains(package.path) ?? false, "the run did not convert the download")
        XCTAssertEqual(harness.vm.options.inputPath, package.path)
        XCTAssertEqual(harness.history.records.first?.storeId, extensionId.rawValue)
        XCTAssertEqual(harness.history.records.first?.resolvedAppName, "Store Name",
                       "the store name must name the app, not the manifest's name")
        XCTAssertFalse(WebStoreDownloadState.shared.isDownloading)
        XCTAssertNil(WebStoreDownloadState.shared.notice)
    }

    /// A pick is refused for as long as the download runs, through the same guard the
    /// picker, the drop and the File menu all use. The completion then converts the download.
    func testPickArrivingMidDownloadIsDroppedAndTheDownloadConverts() async throws {
        let engine = RecordingEngine()
        let harness = try makeHarness(engine: engine)
        let package = try makeCRX(named: "Store")
        let gate = DownloadGate()

        VibeduckApp.downloadAndConvert(extensionId: extensionId, displayName: nil, vm: harness.vm,
                                       download: gatedDownloader(gate, serving: package),
                                       carriesSettings: false)
        XCTAssertTrue(WebStoreDownloadState.shared.isDownloading)
        XCTAssertFalse(harness.vm.canPickInput, "a pick must not be offered mid-download")
        XCTAssertFalse(WebStoreLinkInstall.canStart(harness.vm))

        // Returns at its guard, before the open panel, so no panel is shown in the test.
        harness.vm.pickInput(allowBatch: true)
        XCTAssertTrue(harness.vm.options.inputPath.isEmpty, "a pick mid-download changed the input")

        gate.open()
        let done = await waitUntil { harness.vm.phase == .done }
        XCTAssertTrue(done)
        XCTAssertEqual(engine.runs.count, 1)
        XCTAssertTrue(engine.runs.first?.contains(package.path) ?? false)
    }

    // MARK: - Completion while another run owns the window

    /// The download finishes while an attempt is checking the toolchain. The attempt keeps its
    /// input and phase and runs to its own end. The download reports instead of converting.
    func testDownloadEndingDuringAnAttemptReportsWithoutTouchingIt() async throws {
        let engine = RecordingEngine()
        let releaseCheck = DispatchSemaphore(value: 0)
        defer { releaseCheck.signal() }
        let harness = try makeHarness(engine: engine, gate: releaseCheck)
        let package = try makeCRX(named: "Store")
        let folder = try makeExtension("Alpha")
        let gate = DownloadGate()

        VibeduckApp.downloadAndConvert(extensionId: extensionId, displayName: nil, vm: harness.vm,
                                       download: gatedDownloader(gate, serving: package),
                                       carriesSettings: false)
        harness.vm.selectInput(path: folder.path)
        harness.vm.userConvert()
        XCTAssertEqual(harness.vm.phase, .checking)

        gate.open()
        let reported = await waitUntil { !WebStoreDownloadState.shared.isDownloading }
        XCTAssertTrue(reported)

        XCTAssertEqual(harness.vm.phase, .checking, "the download changed the running attempt's phase")
        XCTAssertTrue(harness.vm.hasActiveAttempt)
        XCTAssertEqual(harness.vm.options.inputPath, folder.path, "the download replaced the running input")
        XCTAssertEqual(WebStoreDownloadState.shared.notice,
                       WebStoreNotice(title: T("webstore.download.failed.title"),
                                      message: T("webstore.download.blocked")))

        releaseCheck.signal()
        let done = await waitUntil { harness.vm.phase == .done }
        XCTAssertTrue(done)
        XCTAssertEqual(engine.runs.count, 1, "the download started a second run")
        XCTAssertTrue(engine.runs.first?.contains(folder.path) ?? false, "the attempt converted the wrong input")
        XCTAssertFalse(engine.runs.contains { $0.contains(package.path) })
    }

    // MARK: - Failure and log

    /// A failed download's log shows only that download. The attempt before it is not shown.
    func testFailedDownloadShowsOnlyItsOwnLog() async throws {
        let harness = try makeHarness(engine: RecordingEngine())
        // The log an earlier attempt left behind, written the way that attempt wrote it.
        harness.vm.beginLogAttempt()
        harness.vm.appendLog("line of the earlier attempt")
        harness.vm.publishLog()
        XCTAssertEqual(harness.vm.logLines, ["line of the earlier attempt"])

        let error = ChromeStore.DownloadError(status: 404)
        let summary = try XCTUnwrap(error.errorDescription)
        VibeduckApp.downloadAndConvert(extensionId: extensionId, displayName: nil, vm: harness.vm,
                                       download: { _ in throw error },
                                       carriesSettings: false)
        let failed = await waitUntil { harness.vm.phase == .failed }

        XCTAssertTrue(failed)
        XCTAssertEqual(harness.vm.failureSummary, summary)
        XCTAssertEqual(harness.vm.logLines, ["✗ \(summary)"])
        XCTAssertEqual(harness.vm.retryAction,
                       .storeDownload(ConverterViewModel.StoreRequest(id: extensionId, name: nil)))
        XCTAssertNil(WebStoreDownloadState.shared.notice, "a failure with nothing running needs no alert")
        XCTAssertFalse(WebStoreDownloadState.shared.isDownloading)
    }

    // MARK: - Cancel

    func testCancelStopsTheDownloadWithoutAFailure() async throws {
        let engine = RecordingEngine()
        let harness = try makeHarness(engine: engine)
        let package = try makeCRX(named: "Store")

        VibeduckApp.downloadAndConvert(extensionId: extensionId, displayName: nil, vm: harness.vm,
                                       download: { _ in
                                           try await Task.sleep(nanoseconds: 30_000_000_000)
                                           return package
                                       },
                                       carriesSettings: false)
        XCTAssertTrue(WebStoreDownloadState.shared.isDownloading)

        WebStoreDownloadState.shared.cancel()
        let ended = await waitUntil { !WebStoreDownloadState.shared.isDownloading }

        XCTAssertTrue(ended, "cancel did not end the download")
        XCTAssertEqual(harness.vm.phase, .idle, "a cancelled download must not fail or convert")
        XCTAssertNil(harness.vm.failureSummary)
        XCTAssertTrue(engine.runs.isEmpty)
        XCTAssertNil(WebStoreDownloadState.shared.notice)
        XCTAssertFalse(InstallProgressBridge.shared.downloading)
    }

    // MARK: - Helpers

    private struct Harness {
        let vm: ConverterViewModel
        let history: ConversionHistory
    }

    /// A view model wired to fakes. `gate` holds the toolchain check until it is signalled.
    private func makeHarness(engine: ConversionEngine, gate: DispatchSemaphore? = nil) throws -> Harness {
        let store = HistoryStore(root: root.appendingPathComponent("history", isDirectory: true))
        let history = ConversionHistory(store: store, defaults: try XCTUnwrap(UserDefaults(suiteName: suiteName)))
        let teams = [SigningAccount.Team(id: "TEAMTEST01", account: nil)]
        let probe = ToolchainProbe(measure: {
            gate?.wait()
            return ToolchainProbe.Snapshot(xcode: .ready, teams: teams, xcodeAccountPresent: true)
        })
        let vm = ConverterViewModel(history: history,
                                    engine: engine,
                                    updater: try makeUpdater(),
                                    lease: CLILease(),
                                    probe: probe)
        return Harness(vm: vm, history: history)
    }

    /// An engine folder that counts as installed at the pinned version, so a run starts at once.
    private func makeUpdater() throws -> CLIUpdater {
        let cli = root.appendingPathComponent("cli", isDirectory: true)
        let dist = cli.appendingPathComponent("dist", isDirectory: true)
        try FileManager.default.createDirectory(at: dist, withIntermediateDirectories: true)
        try "".write(to: dist.appendingPathComponent("cli.js"), atomically: true, encoding: .utf8)
        try CLIUpdater.EngineRelease.pinned.version.write(to: cli.appendingPathComponent("version.txt"),
                                                          atomically: true, encoding: .utf8)
        return CLIUpdater(cliDir: cli)
    }

    /// An unpacked extension folder with a manifest the inspector can read.
    private func makeExtension(_ name: String) throws -> URL {
        let dir = root.appendingPathComponent(name, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try manifest(name).write(to: dir.appendingPathComponent("manifest.json"), atomically: true, encoding: .utf8)
        return dir
    }

    private func manifest(_ name: String) -> String {
        #"{"manifest_version":3,"name":"\#(name)","version":"1.0"}"#
    }

    /// A .crx built at test time: a CRX2 header over a zip of a one-file extension. The
    /// inspector and the engine read it as a store download would be read.
    private func makeCRX(named name: String) throws -> URL {
        let source = root.appendingPathComponent("source-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        try manifest(name).write(to: source.appendingPathComponent("manifest.json"), atomically: true, encoding: .utf8)

        let zip = root.appendingPathComponent("\(UUID().uuidString).zip")
        let zipper = Process()
        zipper.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
        zipper.arguments = ["-q", "-j", zip.path, "manifest.json"]
        zipper.currentDirectoryURL = source
        try zipper.run()
        zipper.waitUntilExit()
        guard zipper.terminationStatus == 0 else {
            throw CocoaError(.fileWriteUnknown)
        }

        var crx = Data("Cr24".utf8)
        crx.append(littleEndian32(2))   // format version
        crx.append(littleEndian32(0))   // public key length
        crx.append(littleEndian32(0))   // signature length
        crx.append(try Data(contentsOf: zip))
        let output = root.appendingPathComponent("\(name).crx")
        try crx.write(to: output)
        return output
    }

    private func littleEndian32(_ value: UInt32) -> Data {
        withUnsafeBytes(of: value.littleEndian) { Data($0) }
    }

    /// A downloader that holds its answer until `gate` opens, then serves `package`.
    private func gatedDownloader(_ gate: DownloadGate, serving package: URL) -> (String) async throws -> URL {
        { _ in
            await gate.wait()
            return package
        }
    }

    /// Polls on the main actor until `condition` holds or the timeout passes.
    private func waitUntil(timeout: TimeInterval = 15, _ condition: () -> Bool) async -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition() {
            if Date() > deadline { return false }
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        return true
    }
}

/// Holds a download until the test opens it, so the test can act while the download is in flight.
@MainActor
private final class DownloadGate {
    private var opened = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func wait() async {
        guard !opened else { return }
        await withCheckedContinuation { waiters.append($0) }
    }

    func open() {
        opened = true
        let pending = waiters
        waiters = []
        pending.forEach { $0.resume() }
    }
}

/// Stands in for the engine. Each run records its arguments and exits 0 on the main
/// queue, as the real engine's exit does.
// Invariant: `recorded` is read and written only under `lock`.
private final class RecordingEngine: ConversionEngine, @unchecked Sendable {
    private let lock = NSLock()
    private var recorded: [[String]] = []

    var runs: [[String]] {
        lock.lock()
        defer { lock.unlock() }
        return recorded
    }

    func run(args: [String],
             onLine: @escaping (String) -> Void,
             onExit: @escaping (Int32) -> Void) throws {
        lock.lock()
        recorded.append(args)
        lock.unlock()
        DispatchQueue.main.async { onExit(0) }
    }

    func cancel() {}
}
