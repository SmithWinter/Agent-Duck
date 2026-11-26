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
        var registerExit: Int32 = 0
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
            if recorder.registerExit != 0 {
                return ToolResult(
                    exitCode: recorder.registerExit,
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
        recorder.registerExit = 1

        let failure = error {
            _ = try Installer.install(app: app, into: destination(), launcher: launcher(recorder))
        }

        XCTAssertEqual(failure?.code, .installFailed)
        XCTAssertEqual(failure?.message, "the app was copied but not registered")
    }

    func testTheDefaultDestinationIsTheUsersOwnApplicationsFolder() {
        let home = URL(fileURLWithPath: "/Users/example")
        XCTAssertEqual(
            Installer.Destination.userApplications(home: home).directory.path,
            "/Users/example/Applications"
        )
    }
}
