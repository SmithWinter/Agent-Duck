import XCTest
@testable import Vibeduck

/// What a failed run leaves behind for the failure card: the stderr trail with its
/// prefix, the exit status, the step it stopped at, and a technical detail that
/// stays out of the user-facing summary.
@MainActor
final class FailureDetailTests: XCTestCase {
    private var root: URL!
    private var suiteName: String!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("failure-detail-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        suiteName = "failure-detail-\(UUID().uuidString)"
        ExtensionUpdater.root = root.appendingPathComponent("sources", isDirectory: true)
    }

    override func tearDownWithError() throws {
        ExtensionUpdater.root = nil
        UserDefaults.standard.removePersistentDomain(forName: suiteName)
        try? FileManager.default.removeItem(at: root)
    }

    /// stderr is the build tools' channel. It carries a prefix into the log so a
    /// reader can tell it apart, and stdout keeps the engine's own text as-is.
    func testStderrLinesArePrefixedAndStdoutIsNot() {
        XCTAssertEqual(NativeEngine.logLine("error: no signing certificate", stream: .stderr),
                       "[stderr] error: no signing certificate")
        XCTAssertEqual(NativeEngine.logLine(#"{"v":1,"seq":1,"type":"phase"}"#, stream: .stdout),
                       #"{"v":1,"seq":1,"type":"phase"}"#)
    }

    /// A failed run keeps its exit status, the step it reached, and the technical
    /// detail — with the exit verdict inside the log that was published.
    func testAFailedRunKeepsItsExitCodePhaseAndTechnicalDetail() async throws {
        let vm = try makeViewModel()
        let folder = try makeExtension("Alpha")
        vm.options.inputPath = folder.path
        vm.options.appName = "Alpha"

        vm.userConvert()

        let failed = await waitUntil { vm.phase == .failed }
        XCTAssertTrue(failed, "the run never reached the failed card")

        XCTAssertEqual(vm.lastFailureExitCode, 65)
        XCTAssertEqual(vm.lastReachedTrackPhase, .building)

        XCTAssertTrue(vm.logLines.contains { $0.hasPrefix("[stderr] error: no signing certificate") },
                      "the stderr line was dropped from the log")
        // The verdict is written before the log is published, so the published log
        // a failure card reads already ends with it.
        XCTAssertTrue(vm.logLines.contains("✗ Exit 65."),
                      "the published log is missing the exit verdict")

        let detail = try XCTUnwrap(vm.failureTechnicalDetail)
        XCTAssertTrue(detail.contains("Xcode could not build the extension."))
        XCTAssertTrue(detail.contains("error: Signing for \"Foo\" requires a development team."))
        XCTAssertTrue(detail.contains("[stderr] error: no signing certificate"))

        // The summary speaks to the user; none of the engine's technical text is
        // folded into it.
        let summary = try XCTUnwrap(vm.failureSummary)
        XCTAssertEqual(summary, ConversionPipeline.failureText(for: Self.buildFailure))
        XCTAssertFalse(summary.contains("error:"), summary)
        XCTAssertFalse(summary.contains("[stderr]"), summary)
    }

    /// A deadline stop has no exit status to report: the process was killed, and
    /// the card must not blame a code the engine never returned.
    func testATimedOutRunHasNoExitCode() async throws {
        let vm = try makeViewModel(engine: TimedOutEngine())
        let folder = try makeExtension("Alpha")
        vm.options.inputPath = folder.path
        vm.options.appName = "Alpha"

        vm.userConvert()

        let failed = await waitUntil { vm.phase == .failed }
        XCTAssertTrue(failed, "the run never reached the failed card")
        XCTAssertNil(vm.lastFailureExitCode)
    }

    // MARK: - Helpers

    private static let buildFailure = FailureReason(
        raw: "Xcode could not build the extension.",
        causeKey: "failure.cause.build_failed",
        fixKey: "failure.fix.build_failed",
        detail: "error: Signing for \"Foo\" requires a development team.")

    private func makeViewModel(engine: ConversionEngine = BuildFailingEngine()) throws -> ConverterViewModel {
        let store = HistoryStore(root: root.appendingPathComponent("history", isDirectory: true))
        let history = ConversionHistory(store: store,
                                        defaults: try XCTUnwrap(UserDefaults(suiteName: suiteName)))
        let probe = ToolchainProbe(measure: {
            ToolchainProbe.Snapshot(xcode: .ready,
                                    teams: [SigningAccount.Team(id: "TEAMTEST01", account: nil)],
                                    xcodeAccountPresent: true)
        })
        return ConverterViewModel(history: history, engine: engine, lease: CLILease(), probe: probe)
    }

    private func makeExtension(_ name: String) throws -> URL {
        let dir = root.appendingPathComponent(name, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let manifest = #"{"manifest_version":3,"name":"\#(name)","version":"1.0"}"#
        try manifest.write(to: dir.appendingPathComponent("manifest.json"),
                           atomically: true, encoding: .utf8)
        return dir
    }

    private func waitUntil(timeout: TimeInterval = 15, _ condition: () -> Bool) async -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition() {
            if Date() > deadline { return false }
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        return true
    }
}

/// An engine that builds no further: it reports the step it reached, the build
/// tool's complaint on stderr, the contract error the native engine would send,
/// then exits non-zero.
private final class BuildFailingEngine: ConversionEngine, @unchecked Sendable {
    func run(args: [String],
             onLine: @escaping (String) -> Void,
             onExit: @escaping (Int32) -> Void) throws {
        onLine(#"{"v":1,"seq":1,"type":"phase","phase":"building"}"#)
        onLine("[stderr] error: no signing certificate found")
        onLine(#"{"v":1,"seq":2,"type":"error","phase":"building","code":"BUILD_FAILED","message":"Xcode could not build the extension.","detail":"error: Signing for \"Foo\" requires a development team.","blocking":true,"fix":"CHOOSE_TEAM"}"#)
        onExit(65)
    }

    func cancel() {}
}

/// An engine stopped by its deadline: it reports the killed status and a
/// `.timedOut` outcome, the way `NativeEngine` does when the supervisor's
/// deadline fires.
private final class TimedOutEngine: ConversionEngine {
    var lastOutcome: ProcessOutcome { .timedOut }

    func run(args: [String],
             onLine: @escaping (String) -> Void,
             onExit: @escaping (Int32) -> Void) throws {
        onLine(#"{"v":1,"seq":1,"type":"phase","phase":"packaging"}"#)
        onExit(128 + 15)
    }

    func cancel() {}
}
