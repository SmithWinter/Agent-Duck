@testable import EngineCore
import XCTest

/// Stage 7's two checks: the identity the app will register, and the signature
/// macOS will accept.
///
/// Most cases use a fake launcher because the interesting decisions here are
/// "which error code does this produce", and a real `codesign` cannot produce an
/// unsigned bundle on demand. The last test runs the real tools once, so the
/// argument lists and the output parsing are proven against the actual binaries
/// rather than against my guess at their output.
final class VerifierTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("vibeduck-verify-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    // MARK: - Fixtures

    /// A bundle with a real `Info.plist`, because `bundleID(of:)` checks the file
    /// exists before it asks `plutil` about it.
    @discardableResult
    private func makeBundle(
        name: String,
        bundleID: String?,
        plist: Bool = true
    ) throws -> URL {
        let bundle = root.appendingPathComponent(name, isDirectory: true)
        let contents = bundle.appendingPathComponent("Contents", isDirectory: true)
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        guard plist else { return bundle }

        var entries = [
            "<key>CFBundlePackageType</key><string>APPL</string>",
        ]
        if let bundleID {
            entries.insert(
                "<key>CFBundleIdentifier</key><string>\(bundleID)</string>",
                at: 0
            )
        }
        let document = """
            <?xml version="1.0" encoding="UTF-8"?>
            <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" \
            "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
            <plist version="1.0"><dict>
            \(entries.joined(separator: "\n"))
            </dict></plist>

            """
        try document.write(
            to: contents.appendingPathComponent("Info.plist"),
            atomically: true,
            encoding: .utf8
        )
        return bundle
    }

    /// Answers `plutil` from a table and pretends the signature is good.
    private func fakeLauncher(
        bundleIDs: [String: String],
        verifyExit: Int32 = 0,
        verifyOutput: String = "",
        display: String = "Signature=adhoc\nTeamIdentifier=not set"
    ) -> ToolLauncher {
        { tool, arguments, _, _, _ in
            if tool == Verifier.plutil {
                guard let path = arguments.last else {
                    return ToolResult(exitCode: 1, stdout: "", stderr: "no path")
                }
                if let identifier = bundleIDs[path] {
                    return ToolResult(exitCode: 0, stdout: identifier + "\n", stderr: "")
                }
                return ToolResult(
                    exitCode: 1,
                    stdout: "",
                    stderr: "Could not extract value, error: No value at that key path"
                )
            }
            if arguments.first == "--verify" {
                return ToolResult(exitCode: verifyExit, stdout: "", stderr: verifyOutput)
            }
            return ToolResult(exitCode: 0, stdout: "", stderr: display)
        }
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

    // MARK: - Identity

    func testReadsTheBundleIDFromTheBuiltPlist() throws {
        let app = try makeBundle(name: "Demo.app", bundleID: "com.agentduck.demo")
        let verifier = Verifier(
            launcher: fakeLauncher(bundleIDs: [app.appendingPathComponent("Contents/Info.plist").path: "com.agentduck.demo"])
        )

        let verification = try verifier.verify(app: app)

        XCTAssertEqual(verification.bundleID, "com.agentduck.demo")
        XCTAssertTrue(verification.signed)
        XCTAssertTrue(verification.adhoc, "an ad-hoc signature must not be reported as a team one")
    }

    func testAWrongBundleIDIsAMismatch() throws {
        let app = try makeBundle(name: "Demo.app", bundleID: "com.agentduck.demo")
        let verifier = Verifier(
            launcher: fakeLauncher(bundleIDs: [app.appendingPathComponent("Contents/Info.plist").path: "com.agentduck.demo"])
        )

        let failure = error { _ = try verifier.verify(app: app, expectedBundleID: "com.other.demo") }

        XCTAssertEqual(failure?.code, .bundleIDMismatch)
        XCTAssertTrue(failure?.message.contains("com.agentduck.demo") == true, failure?.message ?? "")
    }

    /// Safari only loads an extension whose bundle id is nested under the app's,
    /// so a flat id is a failed build, not a cosmetic difference.
    func testAnAppexWhoseIDIsNotNestedUnderTheAppFails() throws {
        let app = try makeBundle(name: "Demo.app", bundleID: "com.agentduck.demo")
        let appex = try makeBundle(name: "Demo.appex", bundleID: "com.somewhere.else")
        let verifier = Verifier(
            launcher: fakeLauncher(
                bundleIDs: [
                    app.appendingPathComponent("Contents/Info.plist").path: "com.agentduck.demo",
                    appex.appendingPathComponent("Contents/Info.plist").path: "com.somewhere.else",
                ]
            )
        )

        let failure = error { _ = try verifier.verify(app: app, appex: appex) }

        XCTAssertEqual(failure?.code, .bundleIDMismatch)
        XCTAssertEqual(failure?.message, "appex bundle id does not match the app")
    }

    func testAnAppexNestedUnderTheAppPasses() throws {
        // Safari loads an appex whose id is nested under the app's, with the
        // engine's own extension suffix (XcodeProject.extensionSuffix).
        let app = try makeBundle(name: "Demo.app", bundleID: "com.agentduck.demo")
        let appex = try makeBundle(name: "Demo.appex", bundleID: "com.agentduck.demo" + XcodeProject.extensionSuffix)
        let verifier = Verifier(
            launcher: fakeLauncher(
                bundleIDs: [
                    app.appendingPathComponent("Contents/Info.plist").path: "com.agentduck.demo",
                    appex.appendingPathComponent("Contents/Info.plist").path: "com.agentduck.demo" + XcodeProject.extensionSuffix,
                ]
            )
        )

        let verification = try verifier.verify(app: app, appex: appex)

        XCTAssertEqual(verification.appexBundleID, "com.agentduck.demo" + XcodeProject.extensionSuffix)
    }

    func testAMissingInfoPlistIsNotABundle() throws {
        let app = try makeBundle(name: "Broken.app", bundleID: nil, plist: false)
        let verifier = Verifier(launcher: fakeLauncher(bundleIDs: [:]))

        let failure = error { _ = try verifier.verify(app: app) }

        XCTAssertEqual(failure?.code, .packagerNoOutput)
        XCTAssertTrue(failure?.message.contains("no Info.plist") == true, failure?.message ?? "")
    }

    func testAPlistWithoutABundleIdentifierIsNotABundle() throws {
        let app = try makeBundle(name: "Demo.app", bundleID: nil)
        let verifier = Verifier(launcher: fakeLauncher(bundleIDs: [:]))

        let failure = error { _ = try verifier.verify(app: app) }

        XCTAssertEqual(failure?.code, .packagerNoOutput)
        XCTAssertTrue(
            failure?.message.contains("no CFBundleIdentifier") == true,
            failure?.message ?? ""
        )
    }

    // MARK: - Signature

    func testAnUnsignedBundleIsASigningFailure() throws {
        let app = try makeBundle(name: "Demo.app", bundleID: "com.agentduck.demo")
        let verifier = Verifier(
            launcher: fakeLauncher(
                bundleIDs: [app.appendingPathComponent("Contents/Info.plist").path: "com.agentduck.demo"],
                verifyExit: 1,
                verifyOutput: "code object is not signed at all"
            )
        )

        let failure = error { _ = try verifier.verify(app: app) }

        XCTAssertEqual(failure?.code, .signingFailed)
        XCTAssertEqual(failure?.message, "codesign exited 1")
        XCTAssertEqual(failure?.fix, .openXcodeSettings)
        XCTAssertTrue(failure?.detail?.contains("not signed") == true, failure?.detail ?? "")
    }

    func testATeamSignatureIsReportedWithItsAuthority() throws {
        let app = try makeBundle(name: "Demo.app", bundleID: "com.agentduck.demo")
        let verifier = Verifier(
            launcher: fakeLauncher(
                bundleIDs: [app.appendingPathComponent("Contents/Info.plist").path: "com.agentduck.demo"],
                display: "Authority=Apple Development: A Person (ABCD1234)\nAuthority=Apple Worldwide Developer Relations"
            )
        )

        let verification = try verifier.verify(app: app)

        XCTAssertFalse(verification.adhoc)
        XCTAssertEqual(verification.authorities.first, "Apple Development: A Person (ABCD1234)")
    }

    func testAuthoritiesAreReadFromTheSignatureDescription() {
        let description = """
            Executable=/tmp/Demo.app/Contents/MacOS/Demo
            Identifier=com.agentduck.demo
            Signature=adhoc
            Authority=Developer ID Application: Example Ltd (ABCDE12345)
            """
        XCTAssertEqual(
            Verifier.authorities(in: description),
            ["Developer ID Application: Example Ltd (ABCDE12345)"]
        )
    }

    // MARK: - The real tools

    /// One end-to-end check against `plutil` and `codesign` themselves.
    ///
    /// It proves the argument lists, the exit-code reading and the `-dvv` parsing
    /// against the binaries rather than against my idea of their output. It signs
    /// ad-hoc, which needs no certificate and therefore runs anywhere.
    func testTheRealToolsConfirmAnAdhocSignedFixture() throws {
        let app = try makeBundle(name: "Demo.app", bundleID: "com.agentduck.demo")
        let contents = app.appendingPathComponent("Contents", isDirectory: true)
        let executable = contents.appendingPathComponent("MacOS/Demo")
        try FileManager.default.createDirectory(
            at: executable.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try "#!/bin/sh\nexit 0\n".write(to: executable, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o755],
            ofItemAtPath: executable.path
        )
        // The executable has to be in the plist for codesign to seal the bundle.
        let plist = contents.appendingPathComponent("Info.plist")
        let document = """
            <?xml version="1.0" encoding="UTF-8"?>
            <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" \
            "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
            <plist version="1.0"><dict>
            <key>CFBundleIdentifier</key><string>com.agentduck.demo</string>
            <key>CFBundleExecutable</key><string>Demo</string>
            <key>CFBundlePackageType</key><string>APPL</string>
            </dict></plist>

            """
        try document.write(to: plist, atomically: true, encoding: .utf8)

        let signing = try Subprocess.run(
            SystemTool.codesign,
            ["--force", "--deep", "--sign", "-", app.path]
        )
        XCTAssertEqual(signing.exitCode, 0, signing.stderr)

        let verification = try Verifier().verify(app: app)

        XCTAssertEqual(verification.bundleID, "com.agentduck.demo")
        XCTAssertTrue(verification.signed)
        XCTAssertTrue(verification.adhoc)
        XCTAssertTrue(verification.authorities.isEmpty, "ad-hoc signing has no authority")
    }
}
