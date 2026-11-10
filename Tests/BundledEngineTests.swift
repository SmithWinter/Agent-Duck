import XCTest
@testable import Vibeduck

/// The engine ships inside the app, so these cover how the app finds it in a
/// bundle-shaped folder and what it does when that folder has no engine.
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

    /// Writes an engine package the way the build copies it: `package.json` and `dist/cli.js`.
    private func makeEngine(version: String?) throws -> URL {
        let engine = root.appendingPathComponent("Resources/engine", isDirectory: true)
        let dist = engine.appendingPathComponent("dist", isDirectory: true)
        try FileManager.default.createDirectory(at: dist, withIntermediateDirectories: true)
        try "".write(to: dist.appendingPathComponent("cli.js"), atomically: true, encoding: .utf8)
        let manifest = version.map { #"{"name":"viaduct","version":"\#($0)"}"# } ?? #"{"name":"viaduct"}"#
        try manifest.write(to: engine.appendingPathComponent("package.json"), atomically: true, encoding: .utf8)
        return engine
    }

    func testEntryScriptResolvesFromABundleLikeFolder() throws {
        let engine = try makeEngine(version: "1.18.0")

        let script = try XCTUnwrap(CLIRunner.cliScript(inEngineDir: engine))
        XCTAssertEqual(script.lastPathComponent, "cli.js")
        XCTAssertEqual(script.deletingLastPathComponent().lastPathComponent, "dist")
        XCTAssertEqual(CLIRunner.engineVersion(inEngineDir: engine), "1.18.0")
    }

    func testMissingEngineFolderHasNoScriptOrVersion() {
        let engine = root.appendingPathComponent("Resources/engine", isDirectory: true)

        XCTAssertNil(CLIRunner.cliScript(inEngineDir: engine))
        XCTAssertNil(CLIRunner.engineVersion(inEngineDir: engine))
    }

    func testEngineWithoutAVersionReportsNoVersion() throws {
        let engine = try makeEngine(version: nil)

        XCTAssertNotNil(CLIRunner.cliScript(inEngineDir: engine))
        XCTAssertNil(CLIRunner.engineVersion(inEngineDir: engine))
    }

    func testMissingBundledEngineGivesTheReinstallError() {
        let error = CLIRunner.RunError.cliNotFound

        XCTAssertEqual(error.errorDescription, "Engine missing from the app bundle — reinstall Agent Duck.")
    }

    func testFeatureGatesUseTheBundledVersion() {
        XCTAssertTrue(CLIRunner.cliAtLeast(CLIRunner.Feature.pageScript, version: "1.18.0"))
        XCTAssertTrue(CLIRunner.cliAtLeast(CLIRunner.Feature.backgroundLaunch, version: "1.11.8"))
        XCTAssertFalse(CLIRunner.cliAtLeast(CLIRunner.Feature.backgroundLaunch, version: "1.11.8-beta"))
        XCTAssertFalse(CLIRunner.cliAtLeast(CLIRunner.Feature.backgroundLaunch, version: nil))
    }
}
