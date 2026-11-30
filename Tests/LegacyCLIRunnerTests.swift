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

    // MARK: - Xcode version parsing

    func testParseXcodeVersionNormal() {
        let result = CLIRunner.parseXcodeVersion("Xcode 16.2")
        XCTAssertEqual(result?.0, 16)
        XCTAssertEqual(result?.1, 2)
    }

    func testParseXcodeVersionBeta() {
        let result = CLIRunner.parseXcodeVersion("Xcode 26.0 beta 1")
        XCTAssertEqual(result?.0, 26)
        XCTAssertEqual(result?.1, 0)
    }

    func testParseXcodeVersionBeta2() {
        let result = CLIRunner.parseXcodeVersion("Xcode 16.2 beta")
        XCTAssertEqual(result?.0, 16)
        XCTAssertEqual(result?.1, 2)
    }

    func testParseXcodeVersionRC() {
        let result = CLIRunner.parseXcodeVersion("Xcode 16.2 RC 2")
        XCTAssertEqual(result?.0, 16)
        XCTAssertEqual(result?.1, 2)
    }

    func testParseXcodeVersionEmpty() {
        XCTAssertNil(CLIRunner.parseXcodeVersion(""))
    }

    func testParseXcodeVersionWhitespace() {
        XCTAssertNil(CLIRunner.parseXcodeVersion("   "))
    }

    func testParseXcodeVersionNoPrefix() {
        XCTAssertNil(CLIRunner.parseXcodeVersion("16.2"))
    }

    func testParseXcodeVersionWrongPrefix() {
        XCTAssertNil(CLIRunner.parseXcodeVersion("Version 16.2"))
    }

    func testParseXcodeVersionSingleNumber() {
        XCTAssertNil(CLIRunner.parseXcodeVersion("Xcode 16"))
    }

    func testParseXcodeVersionTooManyParts() {
        let result = CLIRunner.parseXcodeVersion("Xcode 16.2.3")
        XCTAssertEqual(result?.0, 16)
        XCTAssertEqual(result?.1, 2)
    }

    func testParseXcodeVersionGarbage() {
        XCTAssertNil(CLIRunner.parseXcodeVersion("not a version"))
        XCTAssertNil(CLIRunner.parseXcodeVersion("Xcode abc.def"))
    }

    func testParseXcodeVersionRealXcodebuildOutput() {
        // `xcodebuild -version` prints a second "Build version ..." line; the
        // parser must read only the first line or real output parses as nil.
        let result = CLIRunner.parseXcodeVersion("Xcode 27.2\nBuild version 27B52\n")
        XCTAssertEqual(result?.0, 27)
        XCTAssertEqual(result?.1, 2)
        let old = CLIRunner.parseXcodeVersion("Xcode 15.4\nBuild version 15E204a\n")
        XCTAssertEqual(old?.0, 15)
        XCTAssertEqual(old?.1, 4)
        XCTAssertNil(CLIRunner.parseXcodeVersion("Build version 27B52\nXcode 27.2"))
        // CRLF line endings: the \r is trimmed with the first line.
        let crlf = CLIRunner.parseXcodeVersion("Xcode 16.2\r\nBuild version 16C5029f\r\n")
        XCTAssertEqual(crlf?.0, 16)
        XCTAssertEqual(crlf?.1, 2)
    }

    func testMinimumXcodeVersion() {
        let min = CLIRunner.minimumXcodeVersion
        XCTAssertEqual(min.0, 16)
        XCTAssertEqual(min.1, 0)
    }
}
