@testable import EngineCore
import XCTest

/// The install step: a bundle the user can open, and a Launch Services entry so
/// Safari lists it.
///
/// The launcher is faked because a real `ditto` plus `lsregister` would register
/// a junk app in the developer's Launch Services database, and because the
/// interesting behaviour — replacing a previous copy, and treating a
/// registration the daemon never confirms as a failed install — needs each tool
/// to answer on cue.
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

    /// An extension inside a bundle, with the plist the registration reads its
    /// identifier from.
    @discardableResult
    private func makeAppex(
        in app: URL,
        named name: String = "Demo.appex",
        bundleID: String = "com.example.demo.ext"
    ) throws -> URL {
        let plugIns = app.appendingPathComponent("Contents/PlugIns", isDirectory: true)
        let appex = plugIns.appendingPathComponent(name, isDirectory: true)
        try FileManager.default.createDirectory(
            at: appex.appendingPathComponent("Contents", isDirectory: true),
            withIntermediateDirectories: true
        )
        let data = try PropertyListSerialization.data(
            fromPropertyList: ["CFBundleIdentifier": bundleID],
            format: .xml,
            options: 0
        )
        try data.write(to: appex.appendingPathComponent("Contents/Info.plist"))
        return appex
    }

    /// Records every call, and really copies on `ditto` so the destination can be
    /// inspected afterwards.
    private final class Recorder: @unchecked Sendable {
        /// What the daemon's listing answers.
        enum Listing {
            /// The add is already resolved: the first read-back after it names the appex.
            case confirmed
            /// The first `empties` read-backs are empty, then the appex appears.
            case confirmedAfter(empties: Int)
            /// The daemon never lists the appex.
            case never
        }

        var calls: [(tool: String, arguments: [String])] = []
        var copyExit: Int32 = 0
        /// The exit a `-a` reports.
        var pluginkitExit: Int32 = 0
        /// The exit a `-mAvvv …` listing reports.
        var listingExit: Int32 = 0
        /// The exit a `-r` reports; the engine ignores it either way.
        var removeExit: Int32 = 0
        var lsregisterExit: Int32 = 0
        var listing: Listing = .confirmed
        /// Records the daemon already holds when the run starts: the re-install
        /// case, where the previous conversion's record sits at the same path
        /// the new bundle lands on.
        var staleRecords: [(path: String, uuid: String)] = []
        /// True when the daemon has not processed a `-r` yet, so the stale
        /// records keep answering the listing — the window the live run observed.
        var removalDeferred = false
        /// Read-backs asked for so far, the appex paths queued with `-a`, and
        /// the paths handed to `-r`, so the listing and the order assertions
        /// can name what the engine actually asked for.
        var readBacks = 0
        var added: [String] = []
        var removed: [String] = []
    }

    /// The UUID the scripted daemon assigns a fresh add, never one of the stale
    /// UUIDs a test seeds — the distinction the confirmation waits for.
    private static let freshUUID = "FRESH-ADD-UUID"

    /// No wall clock between read-backs: the retry path runs, the suite doesn't
    /// wait out the registration window.
    private func noWait(attempts: Int = 4) -> Installer.RegistrationWait {
        Installer.RegistrationWait(attempts: attempts, interval: 0, sleep: { _ in })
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
            if tool == Verifier.plutil {
                guard let path = arguments.last,
                      let data = FileManager.default.contents(atPath: path),
                      let plist = try? PropertyListSerialization.propertyList(from: data, format: nil)
                        as? [String: Any],
                      let identifier = plist["CFBundleIdentifier"] as? String
                else {
                    return ToolResult(exitCode: 1, stdout: "", stderr: "No value at that key path")
                }
                return ToolResult(exitCode: 0, stdout: identifier + "\n", stderr: "")
            }
            if tool == Installer.lsregister, recorder.lsregisterExit != 0 {
                return ToolResult(exitCode: recorder.lsregisterExit, stdout: "", stderr: "lsregister: failed")
            }
            if tool == Installer.pluginkit {
                switch arguments.first {
                case "-mAvvv":
                    recorder.readBacks += 1
                    if recorder.listingExit != 0 {
                        return ToolResult(exitCode: recorder.listingExit, stdout: "", stderr: "pluginkit: no listing")
                    }
                    let path = recorder.added.first ?? ""
                    let answers: Bool
                    switch recorder.listing {
                    case .confirmed: answers = true
                    case .confirmedAfter(let empties): answers = recorder.readBacks > empties
                    case .never: answers = false
                    }
                    var listing = ""
                    let stale = recorder.staleRecords.filter {
                        recorder.removalDeferred || !recorder.removed.contains($0.path)
                    }
                    for record in stale {
                        listing += "com.example.demo.ext(1.0)\n  Path = \(record.path)\n  UUID = \(record.uuid)\n"
                    }
                    if answers, !path.isEmpty {
                        listing += "com.example.demo.ext(1.0)\n  Path = \(path)\n  UUID = \(Self.freshUUID)\n"
                    }
                    return ToolResult(exitCode: 0, stdout: listing, stderr: "")
                case "-r":
                    recorder.removed.append(arguments.last ?? "")
                    if recorder.removeExit != 0 {
                        return ToolResult(
                            exitCode: recorder.removeExit, stdout: "", stderr: "pluginkit: nothing to remove"
                        )
                    }
                    return ToolResult(exitCode: 0, stdout: "", stderr: "")
                default:
                    recorder.added.append(arguments.last ?? "")
                    if recorder.pluginkitExit != 0 {
                        return ToolResult(exitCode: recorder.pluginkitExit, stdout: "", stderr: "pluginkit: failed")
                    }
                    return ToolResult(exitCode: 0, stdout: "", stderr: "")
                }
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
    /// the installed app is added to it — after Launch Services, whose record
    /// the daemon resolves the app through. The records already at the path are
    /// asked about and removed first, and each add is read back, because exit 0
    /// only means the add was queued.
    func testEveryAppexIsQueuedAfterLaunchServicesIsTold() throws {
        let app = try makeApp()
        try makeAppex(in: app)
        let plugIns = app.appendingPathComponent("Contents/PlugIns", isDirectory: true)
        // Not an appex: must not be registered.
        try "x".write(to: plugIns.appendingPathComponent("notes.txt"), atomically: true, encoding: .utf8)
        let recorder = Recorder()

        _ = try Installer.install(
            app: app,
            into: destination(),
            launcher: launcher(recorder),
            wait: noWait()
        )

        let expected = root.appendingPathComponent("Applications/Demo.app", isDirectory: true)
        let appex = expected.appendingPathComponent("Contents/PlugIns/Demo.appex", isDirectory: true)
        // The identifier read is not part of the order under test.
        let registration = recorder.calls.filter { $0.tool != Verifier.plutil }
        XCTAssertEqual(
            registration.map(\.tool),
            [Installer.ditto, Installer.lsregister, Installer.pluginkit, Installer.pluginkit,
             Installer.pluginkit, Installer.pluginkit],
            "Launch Services first, then per appex: ask what is registered, remove it, add it — "
                + "the daemon resolves an appex through the app's record"
        )
        XCTAssertEqual(registration[1].arguments, ["-f", expected.path])
        XCTAssertEqual(registration[2].arguments, ["-mAvvv", "-i", "com.example.demo.ext"])
        XCTAssertEqual(registration[3].arguments, ["-r", appex.path])
        XCTAssertEqual(registration[4].arguments, ["-a", appex.path])
        XCTAssertEqual(registration[5].arguments, ["-mAvvv", "-i", "com.example.demo.ext"])
    }

    /// The read-back is the proof: a daemon that already knows the appex needs
    /// one answer after the add, and the run reports the install as done. The
    /// query before the add — the one the removal is about — is not a
    /// read-back of this registration, so the run asks twice in total.
    func testTheFirstReadBackCanConfirmTheRegistration() throws {
        let app = try makeApp()
        try makeAppex(in: app)
        let recorder = Recorder()

        let installed = try Installer.install(
            app: app,
            into: destination(),
            launcher: launcher(recorder),
            wait: noWait()
        )

        XCTAssertTrue(installed.registered)
        XCTAssertEqual(recorder.readBacks, 2)
    }

    /// The daemon resolves an add in the background, so an empty listing is not a
    /// failure yet: the read-back polls, and one add halfway through puts the
    /// appex in front of whatever was rebuilding the database.
    func testTheRegistrationIsReadBackUntilTheDaemonListsIt() throws {
        let app = try makeApp()
        try makeAppex(in: app)
        let recorder = Recorder()
        recorder.listing = .confirmedAfter(empties: 3)

        let installed = try Installer.install(
            app: app,
            into: destination(),
            launcher: launcher(recorder),
            wait: noWait(attempts: 4)
        )

        XCTAssertTrue(installed.registered)
        XCTAssertEqual(recorder.readBacks, 4)
        XCTAssertEqual(recorder.added.count, 2, "the add is queued once more while the listing is empty")
    }

    /// A daemon that never lists the appex leaves the user with an extension
    /// Safari does not have. That is a failed install, not a silent success.
    func testARegistrationTheDaemonNeverConfirmsIsInstallFailed() throws {
        let app = try makeApp()
        try makeAppex(in: app)
        let recorder = Recorder()
        recorder.listing = .never

        let failure = error {
            _ = try Installer.install(
                app: app,
                into: destination(),
                launcher: launcher(recorder),
                wait: noWait(attempts: 4)
            )
        }

        XCTAssertEqual(failure?.code, .installFailed)
        XCTAssertEqual(failure?.message, "the app was copied but not registered")
        XCTAssertTrue(failure?.detail?.contains("Demo.appex") == true, failure?.detail ?? "")
        XCTAssertEqual(recorder.readBacks, 5)
    }

    /// A listing that names the same file spelled differently — symlinked
    /// temporary folder, decomposed non-ASCII name — still counts as the appex.
    func testTheReadBackComparesPathsTheWayTheAppDoes() {
        let appex = root.appendingPathComponent("Demo.app/Contents/PlugIns/Demo.appex").path
        let decomposed = "/Applications/Mua Tho\u{0302}ng Minh.app/Contents/PlugIns/ext.appex"
        XCTAssertTrue(
            Installer.registeredPaths(in: "x\n  Path = \(appex)\n  BundleID = y\n")
                .contains { Installer.normalizedPath($0) == Installer.normalizedPath(appex) }
        )
        XCTAssertEqual(
            Installer.normalizedPath(decomposed),
            Installer.normalizedPath("/Applications/Mua Th\u{00F4}ng Minh.app/Contents/PlugIns/ext.appex"),
            "NFC and NFD spellings of the same name must compare equal"
        )
        XCTAssertTrue(Installer.registeredPaths(in: "com.example.ext(1.0)\n").isEmpty)
    }

    func testAPlugInKitFailureIsInstallFailed() throws {
        let app = try makeApp()
        try makeAppex(in: app)
        let recorder = Recorder()
        recorder.pluginkitExit = 1

        let failure = error {
            _ = try Installer.install(
                app: app,
                into: destination(),
                launcher: launcher(recorder),
                wait: noWait()
            )
        }

        XCTAssertEqual(failure?.code, .installFailed)
        XCTAssertEqual(failure?.message, "the app was copied but not registered")
        XCTAssertTrue(failure?.detail?.contains("pluginkit") == true, failure?.detail ?? "")
        XCTAssertEqual(
            recorder.calls.filter { $0.tool != Verifier.plutil }.map(\.tool),
            [Installer.ditto, Installer.lsregister, Installer.pluginkit,
             Installer.pluginkit, Installer.pluginkit],
            "a failed add is not read back — the identifier read is not part of the order under test"
        )
        XCTAssertEqual(recorder.readBacks, 1, "only the pre-add query ran; the add never landed")
    }

    /// The live case this confirmation exists for: re-converting an extension
    /// leaves the previous registration at the same path, and a path alone no
    /// longer proves the daemon picked up the new bundle. While the daemon still
    /// holds the stale record — its removal not processed yet — and never
    /// registers the new copy, the run must fail rather than report success and
    /// leave Safari without the extension.
    func testAStaleRecordAtTheSamePathCannotConfirmTheRegistration() throws {
        let app = try makeApp()
        try makeAppex(in: app)
        let appex = root.appendingPathComponent(
            "Applications/Demo.app/Contents/PlugIns/Demo.appex", isDirectory: true
        )
        let recorder = Recorder()
        recorder.staleRecords = [(path: appex.path, uuid: "STALE-RECORD-UUID")]
        recorder.removalDeferred = true
        recorder.listing = .never

        let failure = error {
            _ = try Installer.install(
                app: app,
                into: destination(),
                launcher: launcher(recorder),
                wait: noWait(attempts: 4)
            )
        }

        XCTAssertEqual(failure?.code, .installFailed)
        XCTAssertTrue(failure?.detail?.contains("Demo.appex") == true, failure?.detail ?? "")
        XCTAssertEqual(recorder.removed, [appex.path], "the stale record is removed before the add")
        XCTAssertEqual(
            recorder.calls.first { $0.tool == Installer.pluginkit }?.arguments.first,
            "-mAvvv",
            "the stale UUIDs are read before anything is removed"
        )
    }

    /// The re-install that works: the stale record is removed, the new copy is
    /// added, and the read-back confirms the record whose UUID the run did not
    /// see before it added — one query before the add, one after.
    func testTheStaleRecordIsConfirmedOnlyWhenTheDaemonRegistersTheNewCopy() throws {
        let app = try makeApp()
        try makeAppex(in: app)
        let appex = root.appendingPathComponent(
            "Applications/Demo.app/Contents/PlugIns/Demo.appex", isDirectory: true
        )
        let recorder = Recorder()
        recorder.staleRecords = [(path: appex.path, uuid: "STALE-RECORD-UUID")]
        recorder.listing = .confirmedAfter(empties: 1)

        let installed = try Installer.install(
            app: app,
            into: destination(),
            launcher: launcher(recorder),
            wait: noWait(attempts: 4)
        )

        XCTAssertTrue(installed.registered)
        XCTAssertEqual(recorder.readBacks, 2)
        XCTAssertEqual(recorder.added.count, 1, "the fresh record answers; no re-add is needed")
        XCTAssertEqual(recorder.removed, [appex.path])
    }

    /// A fresh install has nothing to remove, and the refusal that answers a
    /// removal of nothing is the normal state — it must not fail the run.
    func testARemovalThatFindsNothingDoesNotFailTheInstall() throws {
        let app = try makeApp()
        try makeAppex(in: app)
        let recorder = Recorder()
        recorder.removeExit = 1

        let installed = try Installer.install(
            app: app,
            into: destination(),
            launcher: launcher(recorder),
            wait: noWait()
        )

        XCTAssertTrue(installed.registered)
        XCTAssertEqual(recorder.removed.count, 1)
    }

    /// A daemon that cannot be asked is a tool failure, reported as the tool's
    /// own error — never as a missing registration, and never as a success.
    func testAListingQueryFailureIsInstallFailed() throws {
        let app = try makeApp()
        try makeAppex(in: app)
        let recorder = Recorder()
        recorder.listingExit = 1

        let failure = error {
            _ = try Installer.install(
                app: app,
                into: destination(),
                launcher: launcher(recorder),
                wait: noWait()
            )
        }

        XCTAssertEqual(failure?.code, .installFailed)
        XCTAssertTrue(failure?.detail?.contains("-mAvvv") == true, failure?.detail ?? "")
        XCTAssertTrue(recorder.added.isEmpty, "nothing is added after the listing refused")
    }

    /// The listing is read as blocks: each path with the UUID the daemon
    /// assigned it, a record the listing gives no UUID kept uuid-less, so it
    /// can never stand for a fresh registration.
    func testRegisteredRecordsPairsEachPathWithItsUUID() {
        let listing = """
        com.example.demo.ext(1.0)
                Path = /Applications/A.app/Contents/PlugIns/A.appex
                UUID = UUID-A
                Parent Bundle = /Applications/A.app
        com.example.demo.ext(1.0)
                Path = /Applications/B.app/Contents/PlugIns/B.appex
                Parent Bundle = /Applications/B.app
        """
        XCTAssertEqual(
            Installer.registeredRecords(in: listing),
            [
                Installer.RegisteredRecord(path: "/Applications/A.app/Contents/PlugIns/A.appex", uuid: "UUID-A"),
                Installer.RegisteredRecord(path: "/Applications/B.app/Contents/PlugIns/B.appex", uuid: nil),
            ]
        )
        XCTAssertEqual(
            Installer.registeredPaths(in: listing),
            [
                "/Applications/A.app/Contents/PlugIns/A.appex",
                "/Applications/B.app/Contents/PlugIns/B.appex",
            ]
        )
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
