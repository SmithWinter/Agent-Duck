import XCTest
@testable import Vibeduck

/// The node engine the app no longer ships. Only its readers are left — the prose
/// fixtures `ConversionPipelineTests` drives and the flag gates that read an engine
/// version — so these hold those readers to the package layout they were written
/// for, and to the answer they must give in a bundle that has no such package.
final class LegacyCLIRunnerTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("legacy-engine-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    /// Writes an engine package the way the build used to copy it: `package.json`
    /// and `dist/cli.js`.
    private func makeEngine(version: String?) throws -> URL {
        let engine = root.appendingPathComponent("engine", isDirectory: true)
        let dist = engine.appendingPathComponent("dist", isDirectory: true)
        try FileManager.default.createDirectory(at: dist, withIntermediateDirectories: true)
        try "".write(to: dist.appendingPathComponent("cli.js"), atomically: true, encoding: .utf8)
        let manifest = version.map { #"{"name":"viaduct","version":"\#($0)"}"# } ?? #"{"name":"viaduct"}"#
        try manifest.write(to: engine.appendingPathComponent("package.json"), atomically: true, encoding: .utf8)
        return engine
    }

    func testEntryScriptResolvesFromAPackageFolder() throws {
        let engine = try makeEngine(version: "1.18.0")

        let script = try XCTUnwrap(CLIRunner.cliScript(inEngineDir: engine))
        XCTAssertEqual(script.lastPathComponent, "cli.js")
        XCTAssertEqual(script.deletingLastPathComponent().lastPathComponent, "dist")
        XCTAssertEqual(CLIRunner.engineVersion(inEngineDir: engine), "1.18.0")
    }

    func testMissingPackageFolderHasNoScriptOrVersion() {
        let engine = root.appendingPathComponent("engine", isDirectory: true)

        XCTAssertNil(CLIRunner.cliScript(inEngineDir: engine))
        XCTAssertNil(CLIRunner.engineVersion(inEngineDir: engine))
    }

    func testPackageWithoutAVersionReportsNoVersion() throws {
        let engine = try makeEngine(version: nil)

        XCTAssertNotNil(CLIRunner.cliScript(inEngineDir: engine))
        XCTAssertNil(CLIRunner.engineVersion(inEngineDir: engine))
    }

    /// A flag gate that reads a version it cannot find stays closed, which is what
    /// keeps every flag the old engine took out of a run under the native engine.
    func testFlagGatesStayClosedWithoutAVersion() {
        XCTAssertFalse(CLIRunner.cliAtLeast(CLIRunner.Feature.pageScript, version: nil))
        XCTAssertTrue(CLIRunner.cliAtLeast(CLIRunner.Feature.pageScript, version: "1.18.0"))
        XCTAssertTrue(CLIRunner.cliAtLeast(CLIRunner.Feature.backgroundLaunch, version: "1.11.8"))
        XCTAssertFalse(CLIRunner.cliAtLeast(CLIRunner.Feature.backgroundLaunch, version: "1.11.8-beta"))
    }
}
