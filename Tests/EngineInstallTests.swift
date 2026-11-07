import CryptoKit
import XCTest
@testable import Vibeduck

/// Engine install behavior against a fixture tarball. The downloader serves the
/// fixture from disk and the version probe is injected, so no test touches the
/// network or runs node.
final class EngineInstallTests: XCTestCase {
    private final class DownloadRecorder {
        var calls = 0
    }

    /// What the version check saw of the engine folder when it ran.
    private final class CheckRecorder {
        var cliPresent = false
        var versionAtCheck: String?
    }

    private let fixtureVersion = "9.9.9"
    private var root: URL!
    private var cliDir: URL!
    private var fixtureTarball: URL!
    private var fixtureIntegrity: String!

    override func setUpWithError() throws {
        let fm = FileManager.default
        root = fm.temporaryDirectory.appendingPathComponent("engine-tests-\(UUID().uuidString)", isDirectory: true)
        cliDir = root.appendingPathComponent("Vibeduck/cli", isDirectory: true)
        try fm.createDirectory(at: root, withIntermediateDirectories: true)

        let package = root.appendingPathComponent("fixture/package", isDirectory: true)
        let dist = package.appendingPathComponent("dist", isDirectory: true)
        try fm.createDirectory(at: dist, withIntermediateDirectories: true)
        try "{\"name\":\"@magicelk235/viaduct\",\"version\":\"\(fixtureVersion)\"}"
            .write(to: package.appendingPathComponent("package.json"), atomically: true, encoding: .utf8)
        try "fixture engine".write(to: dist.appendingPathComponent("cli.js"), atomically: true, encoding: .utf8)

        fixtureTarball = root.appendingPathComponent("viaduct.tgz")
        try runTar(["-czf", fixtureTarball.path, "-C", root.appendingPathComponent("fixture").path, "package"])
        fixtureIntegrity = "sha512-" + Data(SHA512.hash(data: try Data(contentsOf: fixtureTarball))).base64EncodedString()
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    // MARK: - Integrity

    func testIntegrityMismatchThrowsAndLeavesInstalledEngineUntouched() async throws {
        try installEngine(version: "1.0.0", marker: "installed")
        let wrongIntegrity = "sha512-" + Data(count: 64).base64EncodedString()
        let updater = makeUpdater(release: .init(version: fixtureVersion, integrity: wrongIntegrity))

        do {
            _ = try await updater.stagePinnedEngine(log: { _ in })
            XCTFail("A tarball that does not match the pin must not stage")
        } catch CLIUpdater.UpdateError.integrity(_) {
            // Expected: the pin rejects the tarball.
        }

        XCTAssertEqual(updater.installedVersion, "1.0.0")
        XCTAssertEqual(try cliScriptContents(), "installed")
        XCTAssertEqual(stagingDirectories(), [])
    }

    // MARK: - Swap and rollback

    func testFailedSmokeCheckRestoresPreviousEngine() async throws {
        try installEngine(version: "1.0.0", marker: "installed")
        let updater = makeUpdater(probe: { _ in "0.0.0" })
        let maybeStaged = try await updater.stagePinnedEngine(log: { _ in })
        let staged = try XCTUnwrap(maybeStaged)

        XCTAssertThrowsError(try updater.swapInstalledEngine(staged, log: { _ in })) { error in
            guard case CLIUpdater.UpdateError.install(let message) = error else {
                return XCTFail("Unexpected error: \(error)")
            }
            XCTAssertTrue(message.contains("previous engine was restored"))
        }

        XCTAssertEqual(updater.installedVersion, "1.0.0")
        XCTAssertEqual(try cliScriptContents(), "installed")
        XCTAssertFalse(FileManager.default.fileExists(atPath: previousDir.path))
        XCTAssertEqual(stagingDirectories(), [])
    }

    func testEngineFolderIsPresentWhileTheNewEngineIsChecked() async throws {
        try installEngine(version: "1.0.0", marker: "installed")
        let cliRoot = cliDir!
        let recorder = CheckRecorder()
        let updater = makeUpdater(probe: { _ in
            recorder.cliPresent = FileManager.default.fileExists(atPath: cliRoot.path)
            recorder.versionAtCheck = try? String(contentsOf: cliRoot.appendingPathComponent("version.txt"), encoding: .utf8)
            return "9.9.9"
        })
        let maybeStaged = try await updater.stagePinnedEngine(log: { _ in })
        let staged = try XCTUnwrap(maybeStaged)

        try updater.swapInstalledEngine(staged, log: { _ in })

        XCTAssertTrue(recorder.cliPresent)
        XCTAssertEqual(recorder.versionAtCheck, fixtureVersion)
        XCTAssertEqual(updater.installedVersion, fixtureVersion)
        XCTAssertEqual(try String(contentsOf: previousDir.appendingPathComponent("version.txt"), encoding: .utf8), "1.0.0")
        XCTAssertEqual(stagingDirectories(), [])
    }

    func testFailedCheckAfterSwapPutsPreviousEngineBackInPlace() async throws {
        try installEngine(version: "1.0.0", marker: "installed")
        let cliRoot = cliDir!
        let recorder = CheckRecorder()
        let updater = makeUpdater(probe: { _ in
            recorder.cliPresent = FileManager.default.fileExists(atPath: cliRoot.path)
            recorder.versionAtCheck = try? String(contentsOf: cliRoot.appendingPathComponent("version.txt"), encoding: .utf8)
            return "0.0.0"
        })
        let maybeStaged = try await updater.stagePinnedEngine(log: { _ in })
        let staged = try XCTUnwrap(maybeStaged)

        XCTAssertThrowsError(try updater.swapInstalledEngine(staged, log: { _ in }))

        XCTAssertTrue(recorder.cliPresent)
        XCTAssertEqual(recorder.versionAtCheck, fixtureVersion)
        XCTAssertEqual(updater.installedVersion, "1.0.0")
        XCTAssertEqual(try cliScriptContents(), "installed")
        XCTAssertFalse(FileManager.default.fileExists(atPath: previousDir.path))
        XCTAssertEqual(stagingDirectories(), [])
    }

    func testFreshInstallMovesEngineIntoPlaceWithoutPreviousEngine() async throws {
        let updater = makeUpdater()
        let maybeStaged = try await updater.stagePinnedEngine(log: { _ in })
        let staged = try XCTUnwrap(maybeStaged)

        try updater.swapInstalledEngine(staged, log: { _ in })

        XCTAssertEqual(updater.installedVersion, fixtureVersion)
        XCTAssertFalse(FileManager.default.fileExists(atPath: previousDir.path))
        XCTAssertEqual(stagingDirectories(), [])
    }

    // MARK: - Interrupted install recovery

    func testLeftoverStagingIsRemovedAndInstalledEngineIsKept() throws {
        try installEngine(version: "1.0.0", marker: "installed")
        let leftover = rootDirectory.appendingPathComponent("cli-staging-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: leftover, withIntermediateDirectories: true)
        try "partial".write(to: leftover.appendingPathComponent("viaduct.tgz"), atomically: true, encoding: .utf8)
        let updater = makeUpdater()

        try updater.recoverInterruptedInstall()

        XCTAssertEqual(stagingDirectories(), [])
        XCTAssertEqual(updater.installedVersion, "1.0.0")
        XCTAssertEqual(try cliScriptContents(), "installed")
    }

    func testMissingCliIsRestoredFromPreviousEngine() throws {
        try installEngine(at: previousDir, version: "1.0.0", marker: "previous")
        let updater = makeUpdater()

        try updater.recoverInterruptedInstall()

        XCTAssertEqual(updater.installedVersion, "1.0.0")
        XCTAssertEqual(try cliScriptContents(), "previous")
        XCTAssertFalse(FileManager.default.fileExists(atPath: previousDir.path))
    }

    func testSuccessfulSwapKeepsPreviousEngineAsLastKnownGood() async throws {
        try installEngine(version: "1.0.0", marker: "installed")
        let updater = makeUpdater()
        let maybeStaged = try await updater.stagePinnedEngine(log: { _ in })
        let staged = try XCTUnwrap(maybeStaged)

        try updater.swapInstalledEngine(staged, log: { _ in })

        XCTAssertEqual(updater.installedVersion, fixtureVersion)
        XCTAssertEqual(try String(contentsOf: previousDir.appendingPathComponent("version.txt"), encoding: .utf8), "1.0.0")
        XCTAssertEqual(stagingDirectories(), [])
    }

    func testFailedSmokeCheckOnFreshInstallLeavesNoEngine() async throws {
        let updater = makeUpdater(probe: { _ in nil })
        let maybeStaged = try await updater.stagePinnedEngine(log: { _ in })
        let staged = try XCTUnwrap(maybeStaged)

        XCTAssertThrowsError(try updater.swapInstalledEngine(staged, log: { _ in }))

        XCTAssertFalse(updater.isInstalled)
        XCTAssertFalse(FileManager.default.fileExists(atPath: cliDir.path))
        XCTAssertEqual(stagingDirectories(), [])
    }

    // MARK: - Network use

    func testInstalledPinnedEngineSkipsDownload() async throws {
        try installEngine(version: fixtureVersion, marker: "installed")
        let recorder = DownloadRecorder()
        let updater = makeUpdater(recorder: recorder)

        let staged = try await updater.stagePinnedEngine(log: { _ in })

        XCTAssertNil(staged)
        XCTAssertEqual(recorder.calls, 0)
        XCTAssertTrue(updater.isPinnedInstalled)
    }

    func testNewerInstalledEngineIsReplacedByThePin() async throws {
        try installEngine(version: "10.0.0", marker: "installed")
        let recorder = DownloadRecorder()
        let updater = makeUpdater(recorder: recorder)

        let staged = try await updater.stagePinnedEngine(log: { _ in })

        XCTAssertNotNil(staged)
        XCTAssertEqual(recorder.calls, 1)
        XCTAssertFalse(updater.isPinnedInstalled)
    }

    // MARK: - Semver

    func testSemverLessOrdersPrereleaseBeforeRelease() {
        XCTAssertTrue(CLIUpdater.semverLess("1.2.0-beta", "1.2.0"))
        XCTAssertFalse(CLIUpdater.semverLess("1.2.0", "1.2.0-beta"))
        XCTAssertTrue(CLIUpdater.semverLess("1.2.0-alpha", "1.2.0-beta"))
        XCTAssertTrue(CLIUpdater.semverLess("1.2.0-2", "1.2.0-10"))
        XCTAssertTrue(CLIUpdater.semverLess("1.2.0-2", "1.2.0-alpha"))
        XCTAssertFalse(CLIUpdater.semverLess("1.2.0+build", "1.2.0"))
        XCTAssertTrue(CLIUpdater.semverLess("1.9.0", "1.10.0"))
    }

    func testBackgroundLaunchGateRejectsPrereleaseOfItsVersion() {
        XCTAssertFalse(CLIRunner.cliAtLeast(CLIRunner.Feature.backgroundLaunch, version: "1.11.8-beta"))
        XCTAssertTrue(CLIRunner.cliAtLeast(CLIRunner.Feature.backgroundLaunch, version: "1.11.8"))
        XCTAssertFalse(CLIRunner.cliAtLeast(CLIRunner.Feature.backgroundLaunch, version: nil))
    }

    // MARK: - Helpers

    private var rootDirectory: URL { cliDir.deletingLastPathComponent() }
    private var previousDir: URL { rootDirectory.appendingPathComponent("cli.previous", isDirectory: true) }

    private func makeUpdater(release: CLIUpdater.EngineRelease? = nil,
                             probe: @escaping CLIUpdater.VersionProbe = { _ in "9.9.9" },
                             recorder: DownloadRecorder? = nil) -> CLIUpdater {
        let fixture = fixtureTarball!
        return CLIUpdater(
            cliDir: cliDir,
            release: release ?? .init(version: fixtureVersion, integrity: fixtureIntegrity),
            downloader: { _, destination in
                recorder?.calls += 1
                try FileManager.default.copyItem(at: fixture, to: destination)
            },
            versionProbe: probe
        )
    }

    private func installEngine(version: String, marker: String) throws {
        try installEngine(at: cliDir, version: version, marker: marker)
    }

    private func installEngine(at dir: URL, version: String, marker: String) throws {
        let dist = dir.appendingPathComponent("dist", isDirectory: true)
        try FileManager.default.createDirectory(at: dist, withIntermediateDirectories: true)
        try marker.write(to: dist.appendingPathComponent("cli.js"), atomically: true, encoding: .utf8)
        try version.write(to: dir.appendingPathComponent("version.txt"), atomically: true, encoding: .utf8)
    }

    private func cliScriptContents() throws -> String {
        try String(contentsOf: cliDir.appendingPathComponent("dist/cli.js"), encoding: .utf8)
    }

    private func stagingDirectories() -> [String] {
        let entries = (try? FileManager.default.contentsOfDirectory(atPath: cliDir.deletingLastPathComponent().path)) ?? []
        return entries.filter { $0.hasPrefix("cli-staging-") }
    }

    private func runTar(_ arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/tar")
        process.arguments = arguments
        try process.run()
        process.waitUntilExit()
        XCTAssertEqual(process.terminationStatus, 0, "tar \(arguments) failed")
    }
}
