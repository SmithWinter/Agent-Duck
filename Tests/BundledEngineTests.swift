import XCTest
@testable import Vibeduck

/// The engine ships inside the app, so these cover how the app finds it in a
/// bundle-shaped folder, what it does when that folder has no engine, and the
/// version and argv it hands the engine it shipped with.
final class BundledEngineTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("bundled-engine-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    /// Writes an engine the way the build stages it: `Resources/engine/vibeduck-engine`,
    /// executable so a bundle-shaped folder can hand it back.
    private func makeEngine(executable: Bool = true) throws -> URL {
        let engine = root.appendingPathComponent("Resources/engine", isDirectory: true)
        try FileManager.default.createDirectory(at: engine, withIntermediateDirectories: true)
        let binary = engine.appendingPathComponent("vibeduck-engine")
        try "#!/bin/sh\n".write(to: binary, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes(
            [.posixPermissions: executable ? 0o755 : 0o644], ofItemAtPath: binary.path)
        return engine
    }

    private func bundle() throws -> Bundle {
        try XCTUnwrap(Bundle(url: root), "a folder is enough of a bundle to resolve resources in")
    }

    func testBinaryResolvesFromABundleLikeFolder() throws {
        try makeEngine()

        let binary = try XCTUnwrap(NativeEngine.binary(inBundle: try bundle()))
        XCTAssertEqual(binary.lastPathComponent, "vibeduck-engine")
        XCTAssertEqual(binary.deletingLastPathComponent().lastPathComponent, "engine")
    }

    func testMissingEngineFolderHasNoBinary() throws {
        XCTAssertNil(NativeEngine.binary(inBundle: try bundle()))
    }

    /// A binary the bundle cannot execute is not one the app offers to run, so it
    /// reads as missing rather than as a run that fails at launch.
    func testNonExecutableEngineIsNotResolved() throws {
        try makeEngine(executable: false)

        XCTAssertNil(NativeEngine.binary(inBundle: try bundle()))
    }

    func testMissingBundledEngineGivesTheReinstallError() {
        let error = NativeEngine.RunError.engineMissing

        XCTAssertEqual(error.errorDescription, "Engine missing from the app bundle — reinstall Agent Duck.")
    }

    func testEveryRunAsksForTheContractVersionOnce() {
        XCTAssertEqual(NativeEngine.arguments(["--install"]),
                       ["--install", "--contract-version", "1"])
        XCTAssertEqual(NativeEngine.arguments(["--install", "--contract-version", "1"]),
                       ["--install", "--contract-version", "1"],
                       "a caller that named a version keeps its own")
    }

    /// The engine is built from this repository into the bundle, so it sits at the
    /// app's own version: there is no second pin to read, and a version shown in the
    /// UI that disagreed with the app would be the bug.
    func testEngineVersionIsTheAppsOwnVersion() throws {
        try XCTSkipIf(NativeEngine.bundledBinary == nil,
                      "the test host carries no engine binary")
        XCTAssertEqual(NativeEngine.version,
                       Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)
    }

    /// A bundle with no engine reports no version, which is how the status bar and
    /// the report tell "no engine here" from a version string.
    func testMissingEngineReportsNoVersion() throws {
        try XCTSkipIf(NativeEngine.bundledBinary == nil,
                      "the test host carries no engine binary")
        XCTAssertNil(NativeEngine.version(inBundle: try bundle()))
    }

    /// A second run while one is active is refused instead of overwriting
    /// `activeRun` — that guard is what keeps two runs from sharing one engine.
    @MainActor
    func testSecondRunWhileOneIsActiveThrowsAlreadyRunning() throws {
        try XCTSkipIf(NativeEngine.bundledBinary == nil,
                      "the test host carries no engine binary")
        let engine = NativeEngine()
        let exited = expectation(description: "first run exits")
        try engine.run(args: ["--version"], onLine: { _ in }, onExit: { _ in exited.fulfill() })
        XCTAssertThrowsError(try engine.run(args: ["--version"], onLine: { _ in }, onExit: { _ in })) { error in
            guard case NativeEngine.RunError.alreadyRunning = error else {
                return XCTFail("expected alreadyRunning, got \(error)")
            }
        }
        engine.cancel()
        wait(for: [exited], timeout: 15)
    }
}
