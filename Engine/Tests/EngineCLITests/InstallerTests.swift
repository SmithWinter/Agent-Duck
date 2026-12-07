@testable import EngineCore
import XCTest

/// The install step: a bundle the user can open, and a Launch Services entry so
/// Safari lists it.
///
/// The launcher is faked for two reasons: a real `ditto` plus `lsregister` would
/// register a junk app in the developer's Launch Services database, and the
/// interesting behaviour — replacing a previous copy, and treating a failed
/// registration as a failed install — needs `ditto` and `lsregister` to fail on
/// cue.
final class InstallerTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("vibeduck-install-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    /// A bundle to install, and a destination directory that is not the real one.
    private func makeApp() throws -> URL {
        let app = root.appendingPathComponent("Built/Demo.app", isDirectory: true)
        try FileManager.default.createDirectory(at: app, withIntermediateDirectories: true)
        try "marker".write(
            to: app.appendingPathComponent("marker.txt"),
            atomically: true,
            encoding: .utf8
        )
        return app
    }

    /// Records every call, and really copies on `ditto` so the destination can be
    /// inspected afterwards.
    private final class Recorder: @unchecked Sendable {
        var calls: [(tool: String, arguments: [String])] = []
        var copyExit: Int32 = 0
        var pluginkitExit: Int32 = 0
        var lsregisterExit: Int32 = 0
    }

    private func launcher(_ recorder: Recorder) -> ToolLauncher {
        { tool, arguments, _, _, _ in
            recorder.calls.append((tool, arguments))
            if tool == Installer.ditto {
                guard recorder.copyExit == 0 else {
                    return ToolResult(
                        exitCode: recorder.copyExit,
                        stdout: "",
                        stderr: "ditto: /path: Permission denied"
                    )
                }
                try FileManager.default.copyItem(
                    at: URL(fileURLWithPath: arguments[0]),
                    to: URL(fileURLWithPath: arguments[1])
                )
                return ToolResult(exitCode: 0, stdout: "", stderr: "")
            }
            if tool == Installer.pluginkit, recorder.pluginkitExit != 0 {
                return ToolResult(
                    exitCode: recorder.pluginkitExit,
                    stdout: "",
                    stderr: "pluginkit: failed"
                )
            }
            if tool == Installer.lsregister, recorder.lsregisterExit != 0 {
                return ToolResult(
                    exitCode: recorder.lsregisterExit,
                    stdout: "",
                    stderr: "lsregister: failed"
                )
            }
            return ToolResult(exitCode: 0, stdout: "", stderr: "")
        }
    }

    private func destination() -> Installer.Destination {
        Installer.Destination(directory: root.appendingPathComponent("Applications"))
    }

    private func error(_ body: () throws -> Void) -> EngineError? {
        do {
            try body()
            return nil
        } catch let error as EngineError {
            return error
        } catch {
            return nil
        }
    }

    func testCopiesThenRegisters() throws {
        let app = try makeApp()
        let recorder = Recorder()

        let installed = try Installer.install(
            app: app,
            into: destination(),
            launcher: launcher(recorder)
        )

        let expected = root.appendingPathComponent("Applications/Demo.app", isDirectory: true)
        XCTAssertEqual(installed.app.path, expected.path)
        XCTAssertTrue(installed.registered)
        XCTAssertTrue(
            FileManager.default.fileExists(atPath: expected.appendingPathComponent("marker.txt").path),
            "the copy is the bundle, not just the directory"
        )

        XCTAssertEqual(recorder.calls.count, 2)
        XCTAssertEqual(recorder.calls[0].tool, Installer.ditto)
        XCTAssertEqual(recorder.calls[0].arguments.first, app.path)
        XCTAssertNotEqual(recorder.calls[0].arguments.last, expected.path,
                          "the copy lands in a staging folder, not straight on the target")
        XCTAssertEqual(recorder.calls[1].tool, Installer.lsregister)
        XCTAssertEqual(recorder.calls[1].arguments, ["-f", expected.path])
    }

    /// Converting the same extension twice is the normal case, not an error: the
    /// second run replaces the first copy instead of colliding with it.
    func testReplacesAnExistingCopy() throws {
        let app = try makeApp()
        let recorder = Recorder()

        let stale = root.appendingPathComponent("Applications/Demo.app", isDirectory: true)
        try FileManager.default.createDirectory(at: stale, withIntermediateDirectories: true)
        try "old".write(
            to: stale.appendingPathComponent("stale.txt"),
            atomically: true,
            encoding: .utf8
        )

        _ = try Installer.install(app: app, into: destination(), launcher: launcher(recorder))

        XCTAssertFalse(
            FileManager.default.fileExists(atPath: stale.appendingPathComponent("stale.txt").path),
            "the previous conversion must not survive inside the new copy"
        )
        XCTAssertTrue(FileManager.default.fileExists(atPath: stale.appendingPathComponent("marker.txt").path))
    }

    func testACopyFailureIsInstallFailed() throws {
        let app = try makeApp()
        let recorder = Recorder()
        recorder.copyExit = 1

        let failure = error {
            _ = try Installer.install(app: app, into: destination(), launcher: launcher(recorder))
        }

        XCTAssertEqual(failure?.code, .installFailed)
        XCTAssertEqual(failure?.fix, .retryOrReport)
        XCTAssertTrue(failure?.detail?.contains("Permission denied") == true, failure?.detail ?? "")
        // No registration attempt for a copy that did not land.
        XCTAssertEqual(recorder.calls.count, 1)
    }

    /// The copy goes to a staging folder first, so a copy that fails midway —
    /// a full disk is the realistic cause — must leave the previously installed
    /// extension untouched, and must not leave the staging folder behind.
    func testACopyFailureKeepsThePreviouslyInstalledCopy() throws {
        let app = try makeApp()
        let recorder = Recorder()
        recorder.copyExit = 1

        let stale = root.appendingPathComponent("Applications/Demo.app", isDirectory: true)
        try FileManager.default.createDirectory(at: stale, withIntermediateDirectories: true)
        try "old".write(
            to: stale.appendingPathComponent("stale.txt"),
            atomically: true,
            encoding: .utf8
        )

        let failure = error {
            _ = try Installer.install(app: app, into: destination(), launcher: launcher(recorder))
        }

        XCTAssertEqual(failure?.code, .installFailed)
        XCTAssertTrue(
            FileManager.default.fileExists(atPath: stale.appendingPathComponent("stale.txt").path),
            "the previously working extension must survive a failed reinstall"
        )
        let leftovers = try FileManager.default.contentsOfDirectory(
            atPath: root.appendingPathComponent("Applications").path
        )
        XCTAssertEqual(leftovers, ["Demo.app"], "no staging folder is left behind: \(leftovers)")
    }

    /// The bytes are in place but Safari will not see the extension. From the
    /// user's side that is a failed install, so it is not reported as success.
    func testARegistrationFailureIsInstallFailed() throws {
        let app = try makeApp()
        let recorder = Recorder()
        recorder.lsregisterExit = 1

        let failure = error {
            _ = try Installer.install(app: app, into: destination(), launcher: launcher(recorder))
        }

        XCTAssertEqual(failure?.code, .installFailed)
        XCTAssertEqual(failure?.message, "the app was copied but not registered")
    }

    /// Safari reads extensions from the PlugInKit database, so every appex of
    /// the installed app is added to it — before Launch Services, which is the
    /// order the app's own re-register uses — and a copy whose appex cannot be
    /// added is not reported as installed.
    func testEveryAppexIsAddedToPlugInKitBeforeLaunchServices() throws {
        let app = try makeApp()
        let plugIns = app.appendingPathComponent("Contents/PlugIns", isDirectory: true)
        try FileManager.default.createDirectory(
            at: plugIns.appendingPathComponent("Demo.appex", isDirectory: true),
            withIntermediateDirectories: true
        )
        // Not an appex: must not be registered.
        try "x".write(to: plugIns.appendingPathComponent("notes.txt"), atomically: true, encoding: .utf8)
        let recorder = Recorder()

        _ = try Installer.install(app: app, into: destination(), launcher: launcher(recorder))

        let expected = root.appendingPathComponent("Applications/Demo.app", isDirectory: true)
        let appex = expected.appendingPathComponent("Contents/PlugIns/Demo.appex", isDirectory: true)
        XCTAssertEqual(recorder.calls.count, 3)
        XCTAssertEqual(recorder.calls[0].tool, Installer.ditto)
        XCTAssertEqual(recorder.calls[1].tool, Installer.pluginkit)
        XCTAssertEqual(recorder.calls[1].arguments, ["-a", appex.path])
        XCTAssertEqual(recorder.calls[2].tool, Installer.lsregister)
        XCTAssertEqual(recorder.calls[2].arguments, ["-f", expected.path])
    }

    func testAPlugInKitFailureIsInstallFailedAndSkipsLaunchServices() throws {
        let app = try makeApp()
        try FileManager.default.createDirectory(
            at: app.appendingPathComponent("Contents/PlugIns/Demo.appex", isDirectory: true),
            withIntermediateDirectories: true
        )
        let recorder = Recorder()
        recorder.pluginkitExit = 1

        let failure = error {
            _ = try Installer.install(app: app, into: destination(), launcher: launcher(recorder))
        }

        XCTAssertEqual(failure?.code, .installFailed)
        XCTAssertEqual(failure?.message, "the app was copied but not registered")
        XCTAssertTrue(failure?.detail?.contains("pluginkit") == true, failure?.detail ?? "")
        XCTAssertEqual(recorder.calls.map(\.tool), [Installer.ditto, Installer.pluginkit],
                       "Launch Services is not told about a copy PlugInKit refused")
    }

    func testAppexPathsListsOnlyAppexBundlesInThePlugInsFolder() throws {
        let app = try makeApp()
        let plugIns = app.appendingPathComponent("Contents/PlugIns", isDirectory: true)
        try FileManager.default.createDirectory(
            at: plugIns.appendingPathComponent("B.appex", isDirectory: true),
            withIntermediateDirectories: true
        )
        try FileManager.default.createDirectory(
            at: plugIns.appendingPathComponent("A.appex", isDirectory: true),
            withIntermediateDirectories: true
        )
        try "x".write(to: plugIns.appendingPathComponent("icon.png"), atomically: true, encoding: .utf8)

        XCTAssertEqual(
            Installer.appexPaths(in: app).map(\.lastPathComponent),
            ["A.appex", "B.appex"]
        )
        XCTAssertTrue(Installer.appexPaths(in: root.appendingPathComponent("NoPlugIns.app")).isEmpty)
    }

    func testTheDefaultDestinationIsTheUsersOwnApplicationsFolder() {
        let home = URL(fileURLWithPath: "/Users/example")
        XCTAssertEqual(
            Installer.Destination.userApplications(home: home).directory.path,
            "/Users/example/Applications"
        )
    }
}
