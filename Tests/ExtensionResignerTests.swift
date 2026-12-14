import XCTest
@testable import Vibeduck

/// Builds throwaway app bundles at run time and signs them ad-hoc, so the health
/// checks are exercised against real signatures instead of stubs. Ad-hoc signing
/// needs no certificate, so these run anywhere.
enum AppFixture {
    /// A minimal app bundle with one extension per name in `appexes`. The default
    /// identifier is one this app builds, so a fixture stands for a converted
    /// extension; pass `bundleID` for another developer's.
    static func makeApp(in base: URL, name: String = "Fixture.app",
                        appexes: [String] = ["Ext.appex"],
                        bundleID: String = "com.agentduck.fixture.\(UUID().uuidString)") throws -> URL {
        let fm = FileManager.default
        let app = base.appendingPathComponent(name, isDirectory: true)
        let macos = app.appendingPathComponent("Contents/MacOS", isDirectory: true)
        try fm.createDirectory(at: macos, withIntermediateDirectories: true)
        try writeInfoPlist(at: app.appendingPathComponent("Contents/Info.plist"),
                           identifier: bundleID,
                           executable: "Fixture", packageType: "APPL")
        try copyExecutable(to: macos.appendingPathComponent("Fixture"))

        let plugIns = app.appendingPathComponent("Contents/PlugIns", isDirectory: true)
        try fm.createDirectory(at: plugIns, withIntermediateDirectories: true)
        for appex in appexes {
            try makeAppex(at: plugIns.appendingPathComponent(appex, isDirectory: true))
        }
        return app
    }

    /// A minimal extension bundle with one resource file, which is what a broken
    /// seal is made of.
    static func makeAppex(at appex: URL) throws {
        let fm = FileManager.default
        let macos = appex.appendingPathComponent("Contents/MacOS", isDirectory: true)
        let resources = appex.appendingPathComponent("Contents/Resources", isDirectory: true)
        try fm.createDirectory(at: macos, withIntermediateDirectories: true)
        try fm.createDirectory(at: resources, withIntermediateDirectories: true)
        try writeInfoPlist(at: appex.appendingPathComponent("Contents/Info.plist"),
                           identifier: "com.example.vibeduck.\(UUID().uuidString)",
                           executable: "Ext", packageType: "XPC!")
        try copyExecutable(to: macos.appendingPathComponent("Ext"))
        try "payload".write(to: resources.appendingPathComponent("data.txt"),
                            atomically: true, encoding: .utf8)
    }

    private static func writeInfoPlist(at url: URL, identifier: String,
                                       executable: String, packageType: String) throws {
        let plist: [String: Any] = [
            "CFBundleIdentifier": identifier,
            "CFBundleExecutable": executable,
            "CFBundlePackageType": packageType,
            "CFBundleName": executable,
            "CFBundleShortVersionString": "1.0",
            "CFBundleVersion": "1",
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try data.write(to: url)
    }

    /// A real Mach-O, so codesign accepts the bundle. /bin/echo is the smallest
    /// one that is always there.
    private static func copyExecutable(to url: URL) throws {
        try FileManager.default.copyItem(at: URL(fileURLWithPath: "/bin/echo"), to: url)
    }

    /// Signs `target` ad-hoc with `entitlements`, or with none when it is nil.
    static func sign(_ target: URL, entitlements: [String: Any]? = nil, in base: URL) throws {
        var args = ["--force", "--sign", "-", "--timestamp=none"]
        if let entitlements {
            let file = base.appendingPathComponent("entitlements-\(UUID().uuidString).plist")
            let data = try PropertyListSerialization.data(fromPropertyList: entitlements,
                                                          format: .xml, options: 0)
            try data.write(to: file)
            args += ["--entitlements", file.path]
        }
        args.append(target.path)
        try run("/usr/bin/codesign", args)
    }

    /// Signs every extension, then the app, the way the resigner does.
    static func signApp(_ app: URL, appexEntitlements: [String: Any]?, in base: URL) throws {
        for appex in appexes(in: app) {
            try sign(appex, entitlements: appexEntitlements, in: base)
        }
        try sign(app, entitlements: nil, in: base)
    }

    static func appexes(in app: URL) -> [URL] {
        let plugIns = app.appendingPathComponent("Contents/PlugIns")
        let names = (try? FileManager.default.contentsOfDirectory(atPath: plugIns.path)) ?? []
        return names.filter { $0.hasSuffix(".appex") }.sorted()
            .map { plugIns.appendingPathComponent($0) }
    }

    static let sandboxOn: [String: Any] = ["com.apple.security.app-sandbox": true]

    @discardableResult
    static func run(_ tool: String, _ arguments: [String]) throws -> Int32 {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw NSError(domain: "AppFixture", code: Int(process.terminationStatus),
                          userInfo: [NSLocalizedDescriptionKey: "\(tool) exited \(process.terminationStatus)"])
        }
        return process.terminationStatus
    }
}

final class ExtensionResignerTests: XCTestCase {
    private var base: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        base = FileManager.default.temporaryDirectory
            .appendingPathComponent("vibeduck-resign-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: base)
        try super.tearDownWithError()
    }

    // MARK: - Health

    /// The false-positive guard: a bundle that is signed and sandboxed must not be
    /// reported as broken. The fixture's identifier is not registered with
    /// PlugInKit, so the walk stops at `.notRegistered` — which is past both the
    /// validity check and the sandbox check, and is the point.
    func testHealthyBundleIsNotReportedAsBroken() throws {
        let app = try AppFixture.makeApp(in: base)
        try AppFixture.signApp(app, appexEntitlements: AppFixture.sandboxOn, in: base)

        XCTAssertEqual(ExtensionResigner.health(appPath: app.path), .notRegistered)
    }

    /// The registration decision is pinned without spawning pluginkit: only a clean
    /// exit with an empty listing proves "not registered". A non-zero exit must not
    /// read as a problem (a tool failure fail-opens), and a non-empty listing proves
    /// the extension is registered — even one line for a copy elsewhere.
    func testUnregisteredListingRequiresACleanEmptyAnswer() {
        XCTAssertTrue(ExtensionResigner.isUnregisteredListing(status: 0, stdout: Data()))
        XCTAssertTrue(ExtensionResigner.isUnregisteredListing(status: 0, stdout: Data("  \n ".utf8)))
        XCTAssertFalse(ExtensionResigner.isUnregisteredListing(status: 0, stdout: Data("com.example.ext(1.0)\n".utf8)))
        XCTAssertFalse(ExtensionResigner.isUnregisteredListing(status: 1, stdout: Data()))
        XCTAssertFalse(ExtensionResigner.isUnregisteredListing(status: 1, stdout: Data("com.example.ext(1.0)\n".utf8)))
    }

    /// Registration is matched by the appex's own path in the listing, not by the
    /// bundle id alone: a listing that names only a copy at another path does NOT
    /// prove this install is registered. A non-zero exit fail-opens. The `Path = `
    /// lines of `-mAvvv` output are parsed, other lines ignored.
    func testRegisteredCopyRequiresTheAppexPathInTheListing() {
        let listing = Data("""
        com.example.ext(1.0)
          Path = /Applications/Old Copy.app/Contents/PlugIns/ext.appex
          BundleID = com.example.ext

        """.utf8)
        XCTAssertTrue(ExtensionResigner.registeredPaths(in: String(decoding: listing, as: UTF8.self))
            .contains("/Applications/Old Copy.app/Contents/PlugIns/ext.appex"))
        XCTAssertFalse(ExtensionResigner.isRegisteredCopy(
            appexPath: "/Applications/New.app/Contents/PlugIns/ext.appex", status: 0, stdout: listing))
        XCTAssertTrue(ExtensionResigner.isRegisteredCopy(
            appexPath: "/Applications/Old Copy.app/Contents/PlugIns/ext.appex", status: 0, stdout: listing))
        // A tool failure proves nothing and fail-opens.
        XCTAssertTrue(ExtensionResigner.isRegisteredCopy(
            appexPath: "/Applications/New.app/Contents/PlugIns/ext.appex", status: 1, stdout: Data()))
        // An empty clean listing is not registered either.
        XCTAssertFalse(ExtensionResigner.isRegisteredCopy(
            appexPath: "/Applications/New.app/Contents/PlugIns/ext.appex", status: 0, stdout: Data()))
    }

    /// The appex path this app holds and the path pluginkit prints can spell a
    /// non-ASCII app name in different Unicode forms (NFC vs NFD); the bytes
    /// differ, the file is one, so the registration match must still hit.
    func testRegisteredCopyMatchesAcrossUnicodeSpellings() {
        let nfc = "/Applications/Mua Th\u{00F4}ng Minh.app/Contents/PlugIns/ext.appex"
        let nfd = "/Applications/Mua Tho\u{0302}ng Minh.app/Contents/PlugIns/ext.appex"
        XCTAssertNotEqual(Array(nfc.utf8), Array(nfd.utf8))
        let listing = Data("""
        com.example.ext(1.0)
          Path = \(nfd)
          BundleID = com.example.ext

        """.utf8)
        XCTAssertTrue(ExtensionResigner.isRegisteredCopy(appexPath: nfc, status: 0, stdout: listing))
        XCTAssertTrue(ExtensionResigner.isRegisteredCopy(appexPath: nfd, status: 0, stdout: listing))
    }

    /// Safari's own on/off switch is read from the WebExtensions plist: an explicit
    /// false is "off", an explicit true is "on", and anything else — missing file,
    /// missing key, unreadable bytes — is unknown (nil), never a problem.
    func testSafariEnabledStateParsing() throws {
        func plist(_ entries: [String: [String: Any]]) throws -> Data {
            try PropertyListSerialization.data(fromPropertyList: entries, format: .xml, options: 0)
        }
        let on = try plist(["com.example.ext": ["Enabled": true]])
        let off = try plist(["com.example.ext": ["Enabled": false]])
        let noKey = try plist(["com.example.ext": ["AddedDate": Date(timeIntervalSince1970: 0)]])
        XCTAssertEqual(ExtensionResigner.safariEnabled(bundleID: "com.example.ext", plistData: on), true)
        XCTAssertEqual(ExtensionResigner.safariEnabled(bundleID: "com.example.ext", plistData: off), false)
        XCTAssertNil(ExtensionResigner.safariEnabled(bundleID: "com.example.ext", plistData: noKey))
        XCTAssertNil(ExtensionResigner.safariEnabled(bundleID: "com.other.ext", plistData: off))
        XCTAssertNil(ExtensionResigner.safariEnabled(bundleID: "com.example.ext", plistData: nil))
        XCTAssertNil(ExtensionResigner.safariEnabled(bundleID: "com.example.ext", plistData: Data("not a plist".utf8)))
    }

    /// The disabled-in-Safari scan works off the plist bytes read ONCE per health
    /// check (the read is TCC-gated, so one open per appex would be one gated open
    /// per extension): `disabledAppex` gets the shared bytes and answers per appex.
    func testDisabledAppexUsesTheSharedPlistBytesForEveryAppex() throws {
        let app = try AppFixture.makeApp(in: base, appexes: ["A.appex", "B.appex"])
        let appexes = ExtensionResigner.appexPaths(in: app.path)
        XCTAssertEqual(appexes.count, 2)
        let ids = appexes.map { Bundle(path: $0)?.bundleIdentifier }
        XCTAssertTrue(ids.allSatisfy { $0 != nil })

        func plist(_ entries: [String: [String: Any]]) throws -> Data {
            try PropertyListSerialization.data(fromPropertyList: entries, format: .xml, options: 0)
        }
        // The second appex is off: it is found, and only it.
        let off = try plist([ids[1]!: ["Enabled": false]])
        XCTAssertEqual(ExtensionResigner.disabledAppex(in: appexes, plistData: off), appexes[1])
        // Everything on, or the plist unreadable: no disabled appex, no false pill.
        let on = try plist([ids[0]!: ["Enabled": true], ids[1]!: ["Enabled": true]])
        XCTAssertNil(ExtensionResigner.disabledAppex(in: appexes, plistData: on))
        XCTAssertNil(ExtensionResigner.disabledAppex(in: appexes, plistData: nil))
    }

    /// A bundle whose contents changed after signing still has a readable
    /// signature, so the old check called it fine. Only the validity check
    /// notices the broken seal.
    func testBundleModifiedAfterSigningIsNotHealthy() throws {
        let app = try AppFixture.makeApp(in: base)
        try AppFixture.signApp(app, appexEntitlements: AppFixture.sandboxOn, in: base)
        let resource = AppFixture.appexes(in: app)[0]
            .appendingPathComponent("Contents/Resources/data.txt")
        let handle = try FileHandle(forWritingTo: resource)
        try handle.seekToEnd()
        try handle.write(contentsOf: Data("tampered".utf8))
        try handle.close()

        XCTAssertEqual(ExtensionResigner.health(appPath: app.path), .invalidSignature)
    }

    /// `app-sandbox = false` contains the key, so the old substring check passed
    /// it. Safari hides an extension that is not sandboxed, so this has to fail.
    func testAppexWithSandboxFalseIsNotHealthy() throws {
        let app = try AppFixture.makeApp(in: base)
        try AppFixture.signApp(app, appexEntitlements: ["com.apple.security.app-sandbox": false],
                               in: base)

        XCTAssertEqual(ExtensionResigner.health(appPath: app.path), .missingSandbox)
    }

    func testAppexWithNoSandboxKeyIsNotHealthy() throws {
        let app = try AppFixture.makeApp(in: base)
        try AppFixture.signApp(app, appexEntitlements: nil, in: base)

        XCTAssertEqual(ExtensionResigner.health(appPath: app.path), .missingSandbox)
    }

    /// Safari's own extension is signed by its own developer and sandboxed by its
    /// own entitlements. Its state is decided before any of that is read: signing
    /// it would fail on their receipt, and reporting it as ad-hoc or unregistered
    /// would be a row the user cannot act on.
    func testAnotherDevelopersExtensionIsReportedAsNative() throws {
        let app = try AppFixture.makeApp(in: base, bundleID: "com.example.native.\(UUID().uuidString)")
        try AppFixture.signApp(app, appexEntitlements: AppFixture.sandboxOn, in: base)

        XCTAssertEqual(ExtensionResigner.health(appPath: app.path), .native)
    }

    /// An extension this app built keeps the signature walk, so a fixture that
    /// would otherwise be healthy is still not reported as native.
    func testThisAppsExtensionIsNotReportedAsNative() throws {
        let app = try AppFixture.makeApp(in: base)
        try AppFixture.signApp(app, appexEntitlements: AppFixture.sandboxOn, in: base)

        XCTAssertNotEqual(ExtensionResigner.health(appPath: app.path), .native)
    }

    // MARK: - Registration

    /// A fix confirms each extension by reading the listing back, not by trusting
    /// that `pluginkit -a` worked: exit 0 only queues the add, so an empty answer
    /// is retried, a listing that names this copy ends the wait, and one that never
    /// arrives leaves the fix unconfirmed. The reads are scripted, so this spawns
    /// no pluginkit and waits out no real delay.
    func testRegistrationIsConfirmedOnlyByAReadBackThatNamesTheCopy() {
        let appex = "/Applications/Demo.app/Contents/PlugIns/ext.appex"
        func registered(_ path: String) -> (status: Int32, stdout: Data) {
            (0, Data("com.example.ext(1.0)\n  Path = \(path)\n  BundleID = com.example.ext\n".utf8))
        }
        let empty: (status: Int32, stdout: Data) = (0, Data())
        let failed: (status: Int32, stdout: Data) = (1, Data())

        func outcome(attempts: Int, _ answers: [(status: Int32, stdout: Data)])
            -> (confirmed: Bool, reads: Int, sleeps: Int) {
            var reads = 0
            var sleeps = 0
            let confirmed = ExtensionResigner.confirmRegistration(
                appexPath: appex,
                attempts: attempts,
                delay: 0,
                sleep: { _ in sleeps += 1 },
                read: {
                    let answer = answers[min(reads, answers.count - 1)]
                    reads += 1
                    return answer
                }
            )
            return (confirmed, reads, sleeps)
        }

        // The daemon already knows this copy: one read, no waiting.
        let first = outcome(attempts: 3, [registered(appex)])
        XCTAssertTrue(first.confirmed)
        XCTAssertEqual(first.reads, 1, "a listing that names the copy ends the wait")
        XCTAssertEqual(first.sleeps, 0)

        // The database was mid-rescan: an empty answer is retried, not failed.
        let retried = outcome(attempts: 3, [empty, registered(appex)])
        XCTAssertTrue(retried.confirmed)
        XCTAssertEqual(retried.reads, 2)
        XCTAssertEqual(retried.sleeps, 1)

        // Never listed: the fix did not work, and it has to say so.
        let never = outcome(attempts: 3, [empty])
        XCTAssertFalse(never.confirmed)
        XCTAssertEqual(never.reads, 3)
        XCTAssertEqual(never.sleeps, 2, "the last read is not followed by a wait")

        // A listing for a copy at another path proves nothing about this one.
        XCTAssertFalse(
            outcome(attempts: 2, [registered("/Applications/Old.app/Contents/PlugIns/ext.appex")]).confirmed
        )

        // A tool that cannot be asked proves nothing either: it must never read as
        // "unregistered", or a failed tool would fail a working extension.
        XCTAssertTrue(outcome(attempts: 3, [failed]).confirmed)
    }

    /// The read-back that matters after an in-place swap: `pluginkit -a` is a no-op
    /// on a record that already exists, so the record the re-sign invalidated sits
    /// at the same path and answers the read-back without the daemon ever having
    /// picked up the new bundle. The fix has to tell that record from its own.
    func testAFixDoesNotAcceptTheRecordTheLastSignLeftBehind() {
        let appex = "/Applications/Demo.app/Contents/PlugIns/ext.appex"
        let other = "/Applications/Old.app/Contents/PlugIns/ext.appex"
        func record(_ path: String, uuid: String?) -> (status: Int32, stdout: Data) {
            let body = "com.example.ext(1.0)\n  Path = \(path)\n"
                + (uuid.map { "  UUID = \($0)\n" } ?? "")
                + "  BundleID = com.example.ext\n"
            return (0, Data(body.utf8))
        }

        // The record that was there before the add never stands in for it.
        XCTAssertFalse(ExtensionResigner.provesRegistration(
            appexPath: appex, status: record(appex, uuid: "OLD-RECORD").status,
            stdout: record(appex, uuid: "OLD-RECORD").stdout, stale: ["OLD-RECORD"]))
        // Which is the whole point: the path-only rule the fix used to answer with
        // says yes to that very listing.
        XCTAssertTrue(ExtensionResigner.isRegisteredCopy(
            appexPath: appex, status: 0, stdout: record(appex, uuid: "OLD-RECORD").stdout))
        // The record the run's own add created does.
        XCTAssertTrue(ExtensionResigner.provesRegistration(
            appexPath: appex, status: record(appex, uuid: "NEW-RECORD").status,
            stdout: record(appex, uuid: "NEW-RECORD").stdout, stale: ["OLD-RECORD"]))
        // A listing with no UUID at all proves nothing once there was a record to
        // invalidate — that is exactly the shape a same-path record takes.
        XCTAssertFalse(ExtensionResigner.provesRegistration(
            appexPath: appex, status: record(appex, uuid: nil).status,
            stdout: record(appex, uuid: nil).stdout, stale: ["OLD-RECORD"]))
        // With nothing at the path to invalidate, a record naming this copy is this
        // run's, which keeps the first-ever fix working.
        XCTAssertTrue(ExtensionResigner.provesRegistration(
            appexPath: appex, status: record(appex, uuid: nil).status,
            stdout: record(appex, uuid: nil).stdout))
        // The freshness rule does not cross paths: a fresh record for another copy
        // says nothing about this one.
        XCTAssertFalse(ExtensionResigner.provesRegistration(
            appexPath: appex, status: record(other, uuid: "NEW-RECORD").status,
            stdout: record(other, uuid: "NEW-RECORD").stdout, stale: ["OLD-RECORD"]))
        // A failed tool still fails open.
        XCTAssertTrue(ExtensionResigner.provesRegistration(
            appexPath: appex, status: 1, stdout: Data(), stale: ["OLD-RECORD"]))

        // And the polling loop carries the same rule, so an unchanged listing is
        // retried to the end instead of confirming on the first read.
        var reads = 0
        let confirmed = ExtensionResigner.confirmRegistration(
            appexPath: appex,
            attempts: 2,
            delay: 0,
            sleep: { _ in },
            stale: ["OLD-RECORD"],
            read: {
                reads += 1
                return record(appex, uuid: "OLD-RECORD")
            }
        )
        XCTAssertFalse(confirmed)
        XCTAssertEqual(reads, 2)
    }

    /// What the fix has to know before it touches the record: the UUIDs at this
    /// appex's path, and nothing else.
    func testStaleUUIDsAreTheRecordsAtThisPath() {
        let appex = "/Applications/Demo.app/Contents/PlugIns/ext.appex"
        let listing = Data("""
        com.example.ext(1.0)
          Path = \(appex)
          UUID = FIRST-RECORD
          BundleID = com.example.ext

        com.example.ext(1.0)
          Path = \(appex)
          UUID = SECOND-RECORD

        com.example.ext(1.0)
          Path = /Applications/Old Copy.app/Contents/PlugIns/ext.appex
          UUID = ANOTHER-COPY

        com.example.ext(1.0)
          Path = \(appex)
          BundleID = com.example.ext

        """.utf8)

        XCTAssertEqual(
            ExtensionResigner.staleUUIDs(listing: (0, listing), appexPath: appex),
            ["FIRST-RECORD", "SECOND-RECORD"],
            "the other copy's UUID and the record with no UUID are not this run's problem"
        )
        // A listing that cannot be read leaves nothing to exclude, which is the
        // fail-open the rest of this file uses.
        XCTAssertEqual(
            ExtensionResigner.staleUUIDs(listing: (1, Data()), appexPath: appex),
            []
        )
        // A record at another path carries nothing for this one.
        XCTAssertEqual(
            ExtensionResigner.staleUUIDs(
                listing: (0, Data("  Path = /elsewhere/ext.appex\n  UUID = X\n".utf8)),
                appexPath: appex
            ),
            []
        )
    }

    // MARK: - Re-sign

    /// A failure halfway through used to leave the installed app with one
    /// extension signed and the rest untouched. The copy-then-swap keeps the
    /// original byte for byte.
    func testResignFailureLeavesTheOriginalAppUntouched() async throws {
        // A.appex sorts first and signs cleanly; Z.appex is a plain file, so
        // codesign refuses it and the run stops after A was already signed.
        let app = try AppFixture.makeApp(in: base, appexes: ["A.appex"])
        try AppFixture.signApp(app, appexEntitlements: AppFixture.sandboxOn, in: base)
        try "not a bundle".write(to: app.appendingPathComponent("Contents/PlugIns/Z.appex"),
                                 atomically: true, encoding: .utf8)
        let before = try treeDigest(app)

        do {
            _ = try await ExtensionResigner.resign(appPath: app.path)
            XCTFail("resigning an app with an unreadable extension must fail")
        } catch {
            // Expected: the point is what the failure left behind.
        }

        XCTAssertEqual(try treeDigest(app), before, "the installed app must be untouched")
        // The extension that would have been re-signed first still verifies. The
        // app as a whole cannot, because Z.appex is deliberately not a bundle.
        XCTAssertNoThrow(try AppFixture.run("/usr/bin/codesign",
                                            ["--verify", AppFixture.appexes(in: app)[0].path]))
    }

    // MARK: - Re-sign errors

    /// Another developer's extension carries a PlugIns folder too, so the old
    /// guard let it through to a codesign pass that fails on their receipt. It is
    /// refused up front, and the refusal leaves no staging copy behind: a run that
    /// never starts must not touch the app or its folder.
    func testResigningAnotherDevelopersExtensionIsRefusedBeforeAnythingIsCopied() async throws {
        let app = try AppFixture.makeApp(in: base, bundleID: "com.example.native.\(UUID().uuidString)")
        try AppFixture.signApp(app, appexEntitlements: AppFixture.sandboxOn, in: base)
        let before = try treeDigest(app)
        let folderBefore = try FileManager.default.contentsOfDirectory(atPath: base.path).sorted()

        do {
            _ = try await ExtensionResigner.resign(appPath: app.path)
            XCTFail("re-signing another developer's extension must be refused")
        } catch let error as ExtensionResigner.ResignError {
            guard case .notConverted = error else {
                return XCTFail("expected .notConverted, got \(error)")
            }
        }

        XCTAssertEqual(try treeDigest(app), before, "the app must be untouched")
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: base.path).sorted(),
                       folderBefore, "a refused run must not leave a staging copy behind")
    }

    /// A step the supervisor stopped has to name the tool. Its own message says only
    /// that "the process didn't finish in time", and that message is all the alert
    /// has: the user cannot tell whether the copy, the signing, the verify or the
    /// swap hung, which is the one thing they could act on.
    func testAStoppedToolNamesTheToolInItsError() throws {
        let timeout = ProcessError.timedOut(seconds: 300)
        guard let error = ExtensionResigner.toolError("/usr/bin/codesign", timeout)
                as? ExtensionResigner.ResignError else {
            return XCTFail("a stopped tool must be reported as a tool failure")
        }
        let text = try XCTUnwrap(error.errorDescription)
        // The tool name leads the message in every locale ("%@ failed: %@" and its
        // translations all put the tool first), so assert on that, not on the
        // English words: this key is translated, and a translated run must pass too.
        XCTAssertTrue(text.hasPrefix("codesign"), text)
        XCTAssertTrue(text.contains(timeout.localizedDescription), text)
    }

    /// The same for a tool that cannot be started at all: the supervisor's message
    /// names the reason but not the step, so the step has to come from here.
    func testAToolThatCannotStartNamesTheToolInItsError() throws {
        let launch = ProcessError.launchFailed(tool: "ditto", code: EPERM)
        guard let error = ExtensionResigner.toolError("/usr/bin/ditto", launch)
                as? ExtensionResigner.ResignError else {
            return XCTFail("a tool that cannot start must be reported as a tool failure")
        }
        let text = try XCTUnwrap(error.errorDescription)
        // Locale-independent for the same reason as the stopped-tool test above.
        XCTAssertTrue(text.hasPrefix("ditto"), text)
    }

    // MARK: - inspectBuild

    /// `health` walks every extension, so `inspectBuild` has to as well: the
    /// optimistic answer is the one the user sees right after a conversion.
    func testInspectBuildReportsAdHocWhenAnyAppexIsAdHoc() throws {
        let app = try AppFixture.makeApp(in: base, appexes: ["A.appex", "B.appex"])
        let appexes = AppFixture.appexes(in: app)
        // A stays unsigned, B is ad-hoc: reading only the first extension would
        // report a team signature that is not there.
        try AppFixture.sign(appexes[1], entitlements: AppFixture.sandboxOn, in: base)
        try AppFixture.sign(app, entitlements: nil, in: base)

        XCTAssertTrue(SigningAccount.inspectBuild(installedAppPath: app.path).adHoc)
    }

    // MARK: - Re-sign under load

    /// The re-sign parks its thread on every tool it runs. Run on a cooperative-pool
    /// thread, that thread is gone for the whole re-sign, and the extensions page
    /// parks one per row it checks the same way; enough of them and the run has no
    /// thread left to continue on. The loader stops on the last step of the first
    /// record and stays there. Its work belongs on a thread of its own.
    func testResignRunsOnAThreadOfItsOwn() async throws {
        let app = try AppFixture.makeApp(in: base)
        try AppFixture.signApp(app, appexEntitlements: AppFixture.sandboxOn, in: base)
        let threads = ThreadNames()

        _ = try await ExtensionResigner.resign(appPath: app.path) { _ in
            threads.record(Thread.current.name)
        }

        XCTAssertFalse(threads.names.isEmpty, "the run reported no progress at all")
        XCTAssertEqual(Set(threads.names), ["com.smithwinter.agentduck.off-pool"],
                       "the run parked a cooperative-pool thread for its whole length")
    }

    /// The last step of a re-sign reads the finished bundle's signature in-process,
    /// where no tool timeout applies: a read that never returns holds a run that has
    /// already swapped the app in, and the loader never moves again. It gets a
    /// deadline instead.
    func testReadBackGivesUpRatherThanHoldAFinishedResign() throws {
        let app = try AppFixture.makeApp(in: base)
        try AppFixture.signApp(app, appexEntitlements: AppFixture.sandboxOn, in: base)

        // The signature is read on a normal deadline: ad-hoc, because the fixture is.
        let signed = try XCTUnwrap(ExtensionResigner.readBack(appPath: app.path, timeout: 10))
        XCTAssertTrue(signed.adHoc)

        // A deadline that has already passed reports "not read" and returns, which
        // is what a hung Security call must end as.
        let started = Date()
        XCTAssertNil(ExtensionResigner.readBack(appPath: app.path, timeout: 0))
        XCTAssertLessThan(Date().timeIntervalSince(started), 1)
    }

    /// A re-sign or an engine install that was killed before it could clean up
    /// leaves its staging folder beside the apps. The launch sweep removes exactly
    /// those dot-folders and nothing else.
    func testTheStagingSweepRemovesOnlyOurDotFolders() throws {
        let fm = FileManager.default
        let apps = base.appendingPathComponent("Applications", isDirectory: true)
        try fm.createDirectory(at: apps, withIntermediateDirectories: true)
        let app = try AppFixture.makeApp(in: apps, name: "Demo.app")
        let resignStaging = apps.appendingPathComponent(".vibeduck-resign-\(UUID().uuidString)", isDirectory: true)
        let installStaging = apps.appendingPathComponent(".vibeduck-install-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: resignStaging, withIntermediateDirectories: true)
        try fm.createDirectory(at: installStaging, withIntermediateDirectories: true)
        try "keep".write(to: apps.appendingPathComponent(".keep"), atomically: true, encoding: .utf8)

        ExtensionResigner.removeStaleStagingFolders(in: [apps])

        XCTAssertFalse(fm.fileExists(atPath: resignStaging.path), "resign staging is swept")
        XCTAssertFalse(fm.fileExists(atPath: installStaging.path), "engine install staging is swept")
        XCTAssertTrue(fm.fileExists(atPath: app.path), "the installed app is not staging")
        XCTAssertTrue(fm.fileExists(atPath: apps.appendingPathComponent(".keep").path),
                      "unrelated dot-files stay")
    }

    // MARK: - Helpers

    /// Path, size and modification time of everything under `root`, so a rewrite
    /// of any file shows up as a difference.
    private func treeDigest(_ root: URL) throws -> String {
        let keys: [URLResourceKey] = [.isDirectoryKey, .fileSizeKey, .contentModificationDateKey]
        guard let walker = FileManager.default.enumerator(at: root, includingPropertiesForKeys: keys) else {
            return ""
        }
        var lines: [String] = []
        for case let url as URL in walker {
            let values = try? url.resourceValues(forKeys: Set(keys))
            let relative = String(url.path.dropFirst(root.path.count))
            let stamp = values?.contentModificationDate?.timeIntervalSince1970 ?? 0
            lines.append("\(relative) \(values?.fileSize ?? 0) \(stamp)")
        }
        return lines.sorted().joined(separator: "\n")
    }
}

/// The threads a run reported progress from, in order. The callback arrives on the
/// thread doing the work, so its name says which thread that was.
private final class ThreadNames: @unchecked Sendable {
    private let lock = NSLock()
    private var recorded: [String] = []

    var names: [String] {
        lock.lock()
        defer { lock.unlock() }
        return recorded
    }

    func record(_ name: String?) {
        guard let name, !name.isEmpty else { return }
        lock.lock()
        defer { lock.unlock() }
        if recorded.last != name { recorded.append(name) }
    }
}
