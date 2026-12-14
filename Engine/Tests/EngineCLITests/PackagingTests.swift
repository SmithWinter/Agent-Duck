import EngineManifest
import XCTest
@testable import EngineCore

/// The packaging stage with the tools scripted.
///
/// What is asserted here is everything the stage owns: the command lines it
/// builds, the order of the phases and artifacts it emits, how it maps a tool
/// failure onto a contract code, and what it refuses to accept from the build.
/// The packaging itself — packager, `xcodebuild`, `codesign` — is exercised for
/// real by `PackagingToolchainTests`.
final class PackagingTests: XCTestCase {
    private var workspace: URL!
    private var extensionRoot: URL!
    private var lines: [String] = []
    private var toolchain: ScriptedToolchain!

    override func setUpWithError() throws {
        workspace = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("vibeduck-packaging-\(UUID().uuidString)")
        extensionRoot = workspace.appendingPathComponent("staged", isDirectory: true)
        try FileManager.default.createDirectory(at: extensionRoot, withIntermediateDirectories: true)
        try """
        {"manifest_version":3,"name":"Demo","version":"2.1.0.4",
         "background":{"service_worker":"bg.js"}}
        """.write(
            to: extensionRoot.appendingPathComponent("manifest.json"),
            atomically: true,
            encoding: .utf8
        )
        try "console.log(1)".write(
            to: extensionRoot.appendingPathComponent("bg.js"),
            atomically: true,
            encoding: .utf8
        )
        lines = []
        toolchain = ScriptedToolchain()
        addTeardownBlock { [workspace] in
            if let workspace { try? FileManager.default.removeItem(at: workspace) }
        }
    }

    private func model() throws -> ExtensionModel {
        ExtensionModel(root: extensionRoot, manifest: try Manifest.load(from: extensionRoot))
    }

    /// These tests are about the packager and `xcodebuild`, so the stage they ask
    /// for is the xcodebuild route by name rather than the engine's default.
    private func stage(_ options: PackagingOptions = PackagingOptions(packaging: .xcode)) -> PackagingStage {
        PackagingStage(options: options, emitter: emitter(), launcher: toolchain.launcher)
    }

    private func emitter() -> Emitter {
        Emitter(version: 1) { [self] line in lines.append(line) }
    }

    private func events() throws -> [[String: Any]] {
        try lines.map { line in
            let data = Data(line.utf8)
            let object = try JSONSerialization.jsonObject(with: data)
            return try XCTUnwrap(object as? [String: Any])
        }
    }

    // MARK: - Command lines

    /// `--bundle-identifier` is the flag the tool documents; `--bundle-id` does not
    /// exist, and passing it makes the packager exit without a project.
    func testPackagerArgvUsesTheDocumentedFlags() {
        let arguments = PackagingStage.packagerArguments(
            root: URL(fileURLWithPath: "/tmp/staged"),
            projectLocation: URL(fileURLWithPath: "/tmp/project"),
            appName: "Demo",
            bundleID: "com.example.demo"
        )

        XCTAssertEqual(arguments.first, "safari-web-extension-packager")
        XCTAssertEqual(arguments.last, "/tmp/staged")
        XCTAssertTrue(arguments.contains("--bundle-identifier"))
        XCTAssertFalse(arguments.contains("--bundle-id"))
        XCTAssertEqual(arguments[arguments.firstIndex(of: "--bundle-identifier")! + 1], "com.example.demo")
        XCTAssertEqual(arguments[arguments.firstIndex(of: "--app-name")! + 1], "Demo")
        XCTAssertEqual(
            arguments[arguments.firstIndex(of: "--project-location")! + 1],
            "/tmp/project"
        )
        // Without --copy-resources the project references the staging tree, which
        // is deleted when the run ends.
        XCTAssertTrue(arguments.contains("--copy-resources"))
        XCTAssertTrue(arguments.contains("--macos-only"))
        for flag in ["--no-open", "--no-prompt", "--force"] {
            XCTAssertTrue(arguments.contains(flag), flag)
        }
    }

    /// Signing is off during the build so that the stage signs explicitly and a
    /// signature failure maps to SIGNING_FAILED instead of a generic build error.
    func testBuildArgvNamesTheSchemeAndDisablesImplicitSigning() {
        let arguments = PackagingStage.buildArguments(
            project: URL(fileURLWithPath: "/tmp/project/Demo.xcodeproj"),
            name: "Demo",
            derivedData: URL(fileURLWithPath: "/tmp/derived")
        )

        XCTAssertEqual(arguments[arguments.firstIndex(of: "-scheme")! + 1], "Demo")
        XCTAssertEqual(arguments[arguments.firstIndex(of: "-project")! + 1], "/tmp/project/Demo.xcodeproj")
        XCTAssertEqual(arguments[arguments.firstIndex(of: "-derivedDataPath")! + 1], "/tmp/derived")
        XCTAssertEqual(arguments[arguments.firstIndex(of: "-configuration")! + 1], "Release")
        XCTAssertTrue(arguments.contains("CODE_SIGNING_ALLOWED=NO"))
        XCTAssertEqual(arguments.last, "build")
    }

    // MARK: - The happy path

    func testStageEmitsPackagingThenBuildingThenArtifacts() throws {
        var ledger = Ledger()
        let product = try stage().run(
            root: extensionRoot,
            workspace: workspace,
            model: try model(),
            ledger: &ledger
        )

        let phases = try events().filter { $0["type"] as? String == "phase" }
            .compactMap { $0["phase"] as? String }
        XCTAssertEqual(phases, ["packaging", "building"])

        let artifacts = try events().filter { $0["type"] as? String == "artifact" }
        XCTAssertEqual(artifacts.compactMap { $0["kind"] as? String }, ["appex", "app"])
        XCTAssertEqual(artifacts[0]["bundleID"] as? String, "com.agentduck.demo.appex")
        XCTAssertEqual(artifacts[1]["bundleID"] as? String, "com.agentduck.demo")
        XCTAssertEqual(artifacts[0]["path"] as? String, product.appexPath)
        XCTAssertEqual(artifacts[1]["path"] as? String, product.appPath)
        XCTAssertEqual(artifacts.allSatisfy { $0["signed"] as? Bool == true }, true)
        XCTAssertEqual(artifacts.allSatisfy { $0["adhoc"] as? Bool == true }, true)

        XCTAssertEqual(product.bundleID, "com.agentduck.demo")
        XCTAssertEqual(product.appexBundleID, "com.agentduck.demo.appex")
        XCTAssertTrue(product.adhoc)
        XCTAssertFalse(product.installed)
        XCTAssertTrue(FileManager.default.fileExists(atPath: product.appPath))
    }

    /// The manifest's version is what the project declares, so the converted app
    /// stops claiming Apple's hardcoded `1.0`.
    func testStageWritesTheManifestVersionIntoTheProject() throws {
        var ledger = Ledger()
        _ = try stage().run(
            root: extensionRoot,
            workspace: workspace,
            model: try model(),
            ledger: &ledger
        )

        let project = try XCTUnwrap(XcodeProject.project(in: workspace.appendingPathComponent("packaging")))
        let document = try JSONC.parse(
            String(contentsOf: project.appendingPathComponent("project.xcproj"), encoding: .utf8)
        )
        for target in document["targets"]?.arrayValue ?? [] {
            XCTAssertEqual(target["build-settings"]?["MARKETING_VERSION"]?.stringValue, "2.1.0")
            XCTAssertEqual(target["build-settings"]?["CURRENT_PROJECT_VERSION"]?.stringValue, "2.1.0.4")
        }
    }

    /// Every external tool goes through the launcher, so PATH pinning is not
    /// bypassed by an absolute path chosen at the call site.
    func testStageRunsOnlyToolsFromTheSafePath() throws {
        var ledger = Ledger()
        _ = try stage().run(
            root: extensionRoot,
            workspace: workspace,
            model: try model(),
            ledger: &ledger
        )

        let tools = Set(toolchain.invocations.map(\.tool))
        XCTAssertEqual(tools, [SystemTool.xcodebuild, SystemTool.security, SystemTool.xcrun, SystemTool.codesign])
        let safePath = Subprocess.safePATH.components(separatedBy: ":")
        for tool in tools {
            XCTAssertTrue(
                safePath.contains((tool as NSString).deletingLastPathComponent),
                "\(tool) is outside \(Subprocess.safePATH)"
            )
        }
    }

    func testRequestedNamesBecomeTheBundleIDs() throws {
        let options = PackagingOptions(
            appName: "My Demo: Two",
            bundleID: "com.example.mine",
            packaging: .xcode
        )
        var ledger = Ledger()
        let product = try stage(options).run(
            root: extensionRoot,
            workspace: workspace,
            model: try model(),
            ledger: &ledger
        )

        XCTAssertEqual(product.bundleID, "com.example.mine")
        XCTAssertEqual(product.appexBundleID, "com.example.mine.appex")
        // A colon is not a legal file-name character and would break the scheme name.
        let packager = try XCTUnwrap(
            toolchain.invocation(of: SystemTool.xcrun, containing: "safari-web-extension-packager")
        )
        XCTAssertFalse(packager.arguments.contains("My Demo: Two"))
        XCTAssertTrue(packager.arguments.contains("My Demo Two"))
    }

    // MARK: - Signing

    func testAdhocSignatureWhenNoIdentityIsAvailable() throws {
        toolchain.identities = []
        var ledger = Ledger()
        _ = try stage(PackagingOptions(team: "auto", packaging: .xcode)).run(
            root: extensionRoot,
            workspace: workspace,
            model: try model(),
            ledger: &ledger
        )

        let sign = try XCTUnwrap(toolchain.invocation(of: SystemTool.codesign))
        XCTAssertEqual(sign.arguments[sign.arguments.firstIndex(of: "--sign")! + 1], "-")
    }

    /// Explicit ad-hoc beats an identity that is sitting right there: a Mac with a
    /// real certificate still has to be able to ask for an ad-hoc build, and nil
    /// team is how `--team adhoc` arrives here.
    func testNilTeamSignsAdhocEvenWithAnIdentity() throws {
        let identities = PackagingStage.parseIdentities("""
          1) 8B40E8ABFFCEF284AA29509642507AC600AFEE33 "Apple Development: Jane Doe (CS3U3MX3Z4)"
        """)

        let signing = PackagingStage.signingIdentity(team: nil, identities: identities)

        XCTAssertNil(signing.hash)
        XCTAssertNil(signing.team)
        XCTAssertTrue(signing.adhoc)
        XCTAssertNil(signing.fellBackFrom)
    }

    /// The appex is signed with entitlements that switch the sandbox on: the build
    /// runs unsigned (CODE_SIGNING_ALLOWED=NO), so a plain `--sign` would leave the
    /// appex without com.apple.security.app-sandbox — which is what Safari hides
    /// the extension for. The app itself stays signed without entitlements.
    func testAppexIsSignedWithSandboxedEntitlements() throws {
        var ledger = Ledger()
        _ = try stage().run(
            root: extensionRoot,
            workspace: workspace,
            model: try model(),
            ledger: &ledger
        )

        let signs = toolchain.invocations.filter { $0.tool == SystemTool.codesign }
        let appexSign = try XCTUnwrap(signs.first { $0.arguments.last?.hasSuffix(".appex") == true })
        let flag = try XCTUnwrap(appexSign.arguments.firstIndex(of: "--entitlements"))
        let plist = try XCTUnwrap(
            try PropertyListSerialization.propertyList(
                from: Data(contentsOf: URL(fileURLWithPath: appexSign.arguments[flag + 1])),
                format: nil
            ) as? [String: Any]
        )
        XCTAssertEqual(plist["com.apple.security.app-sandbox"] as? Bool, true)

        let appSign = try XCTUnwrap(signs.first { $0.arguments.last?.hasSuffix(".app") == true })
        XCTAssertFalse(appSign.arguments.contains("--entitlements"))
    }

    /// The packager's own entitlements file wins when the generated project has
    /// one, but the sandbox key is forced on even if the file omits it.
    func testAppexEntitlementsPreferThePackagerFileButForceSandboxOn() throws {
        let package = workspace.appendingPathComponent("pkg/Demo/macOS (Extension)", isDirectory: true)
        try FileManager.default.createDirectory(at: package, withIntermediateDirectories: true)
        let file = package.appendingPathComponent("Demo Extension.entitlements")
        try PropertyListSerialization
            .data(fromPropertyList: ["com.apple.security.network.client": true] as [String: Any],
                  format: .xml, options: 0)
            .write(to: file)

        let out = try PackagingStage.appexEntitlements(
            packageDir: workspace.appendingPathComponent("pkg"), workspace: workspace)
        let plist = try XCTUnwrap(
            try PropertyListSerialization.propertyList(from: Data(contentsOf: out), format: nil) as? [String: Any]
        )
        XCTAssertEqual(plist["com.apple.security.app-sandbox"] as? Bool, true)
        XCTAssertEqual(plist["com.apple.security.network.client"] as? Bool, true)
    }

    /// The Safari set is what an extension gets when it declares nothing. An
    /// extension that does declare entitlements signs with those and the sandbox,
    /// and no more: granting network access or file access it never asked for is a
    /// permission the user never saw in the extension's own listing.
    func testAppexEntitlementsDoNotAddWhatTheExtensionNeverDeclared() throws {
        let package = workspace.appendingPathComponent("pkg/Demo/macOS (Extension)", isDirectory: true)
        try FileManager.default.createDirectory(at: package, withIntermediateDirectories: true)
        let file = package.appendingPathComponent("Demo Extension.entitlements")
        try PropertyListSerialization
            .data(fromPropertyList: ["com.apple.security.app-sandbox": false] as [String: Any],
                  format: .xml, options: 0)
            .write(to: file)

        let out = try PackagingStage.appexEntitlements(
            packageDir: workspace.appendingPathComponent("pkg"), workspace: workspace)
        let plist = try XCTUnwrap(
            try PropertyListSerialization.propertyList(from: Data(contentsOf: out), format: nil) as? [String: Any]
        )
        XCTAssertEqual(plist["com.apple.security.app-sandbox"] as? Bool, true,
                       "the sandbox is the one key the file cannot switch off")
        XCTAssertNil(plist["com.apple.security.network.client"],
                     "network access is granted only when the extension declares it")
        XCTAssertNil(plist["com.apple.security.files.user-selected.read-only"])
    }

    /// With no file to read, the fallback still has to sandbox the appex — that is
    /// the whole point of signing it with entitlements when the build is unsigned.
    func testAppexEntitlementsFallBackToTheSafariSetWithNoFile() throws {
        let out = try PackagingStage.appexEntitlements(
            packageDir: workspace.appendingPathComponent("missing"), workspace: workspace)
        let plist = try XCTUnwrap(
            try PropertyListSerialization.propertyList(from: Data(contentsOf: out), format: nil) as? [String: Any]
        )
        XCTAssertEqual(plist["com.apple.security.app-sandbox"] as? Bool, true)
        XCTAssertEqual(plist["com.apple.security.network.client"] as? Bool, true)
    }

    func testNamedTeamIsTheIdentityThatSigns() throws {
        var ledger = Ledger()
        _ = try stage(PackagingOptions(team: "CS3U3MX3Z4", packaging: .xcode)).run(
            root: extensionRoot,
            workspace: workspace,
            model: try model(),
            ledger: &ledger
        )

        let signs = toolchain.invocations.filter { $0.tool == SystemTool.codesign }
        XCTAssertEqual(signs.count, 2)
        for sign in signs {
            XCTAssertEqual(
                sign.arguments[sign.arguments.firstIndex(of: "--sign")! + 1],
                "8B40E8ABFFCEF284AA29509642507AC600AFEE33"
            )
        }
        // The extension is signed before the app that embeds it.
        XCTAssertTrue(signs[0].arguments.last?.hasSuffix(".appex") == true)
        XCTAssertTrue(signs[1].arguments.last?.hasSuffix(".app") == true)
    }

    /// A team id that no identity matches is Xcode's account cache outliving the
    /// certificate. The run still finishes, on the identity the Mac does have,
    /// and says so out loud.
    func testUnknownTeamFallsBackToTheAvailableIdentity() throws {
        var ledger = Ledger()
        let product = try stage(PackagingOptions(team: "ZZZZZZZZZZ", packaging: .xcode)).run(
            root: extensionRoot,
            workspace: workspace,
            model: try model(),
            ledger: &ledger
        )

        let signs = toolchain.invocations.filter { $0.tool == SystemTool.codesign }
        XCTAssertEqual(signs.count, 2)
        for sign in signs {
            XCTAssertEqual(
                sign.arguments[sign.arguments.firstIndex(of: "--sign")! + 1],
                "8B40E8ABFFCEF284AA29509642507AC600AFEE33"
            )
        }
        XCTAssertFalse(product.adhoc)

        let warnings = try events().filter {
            $0["type"] as? String == "issue"
                && $0["severity"] as? String == "warning"
                && $0["category"] as? String == "signing"
        }
        XCTAssertEqual(warnings.count, 1)
        let message = try XCTUnwrap(warnings.first?["message"] as? String)
        XCTAssertTrue(message.contains("ZZZZZZZZZZ"), message)
        XCTAssertTrue(message.contains("CS3U3MX3Z4"), message)

        // The same warning has to reach the ledger: `counts` in the result event
        // and the report are built from it, so an emitted-only issue makes both
        // under-count the session.
        XCTAssertEqual(ledger.counts.issues, 1)
        XCTAssertEqual(ledger.counts.blockingIssues, 0)
        let recorded = try XCTUnwrap(ledger.issues.first)
        XCTAssertEqual(recorded.category, "signing")
        XCTAssertTrue(recorded.message.contains("ZZZZZZZZZZ"), recorded.message)
    }

    /// The same stale team on a Mac with no identities at all: ad-hoc, still a
    /// finished run, still a warning.
    func testUnknownTeamWithNoIdentitiesFallsBackToAdhoc() throws {
        toolchain.identities = []

        var ledger = Ledger()
        let product = try stage(PackagingOptions(team: "ZZZZZZZZZZ", packaging: .xcode)).run(
            root: extensionRoot,
            workspace: workspace,
            model: try model(),
            ledger: &ledger
        )

        let sign = try XCTUnwrap(toolchain.invocation(of: SystemTool.codesign))
        XCTAssertEqual(sign.arguments[sign.arguments.firstIndex(of: "--sign")! + 1], "-")
        XCTAssertTrue(product.adhoc)

        let warnings = try events().filter {
            $0["type"] as? String == "issue"
                && $0["severity"] as? String == "warning"
                && $0["category"] as? String == "signing"
        }
        XCTAssertEqual(warnings.count, 1)
        let message = try XCTUnwrap(warnings.first?["message"] as? String)
        XCTAssertTrue(message.contains("ZZZZZZZZZZ"), message)
        XCTAssertTrue(message.contains("ad-hoc"), message)

        XCTAssertEqual(ledger.counts.issues, 1)
        XCTAssertEqual(ledger.counts.blockingIssues, 0)
        let recorded = try XCTUnwrap(ledger.issues.first)
        XCTAssertEqual(recorded.category, "signing")
        XCTAssertTrue(recorded.message.contains("ZZZZZZZZZZ"), recorded.message)
    }

    /// The fallback itself, without the tools in the way.
    func testUnknownTeamReportsWhatItFellBackFrom() {
        let identities = PackagingStage.parseIdentities("""
          1) 8B40E8ABFFCEF284AA29509642507AC600AFEE33 "Apple Development: Jane Doe (CS3U3MX3Z4)"
        """)

        let fellBack = PackagingStage.signingIdentity(team: "ZZZZZZZZZZ", identities: identities)

        XCTAssertEqual(fellBack.fellBackFrom, "ZZZZZZZZZZ")
        XCTAssertFalse(fellBack.adhoc)
        XCTAssertEqual(fellBack.team, "CS3U3MX3Z4")
        XCTAssertEqual(fellBack.hash, "8B40E8ABFFCEF284AA29509642507AC600AFEE33")

        let adhoc = PackagingStage.signingIdentity(team: "ZZZZZZZZZZ", identities: [])

        XCTAssertEqual(adhoc.fellBackFrom, "ZZZZZZZZZZ")
        XCTAssertTrue(adhoc.adhoc)
        XCTAssertNil(adhoc.team)
        XCTAssertNil(adhoc.hash)
    }

    /// A team that does match is not a fallback, so nothing is warned about.
    func testNamedTeamDoesNotReportAFallback() {
        let identities = PackagingStage.parseIdentities("""
          1) 8B40E8ABFFCEF284AA29509642507AC600AFEE33 "Apple Development: Jane Doe (CS3U3MX3Z4)"
        """)

        let signing = PackagingStage.signingIdentity(team: "CS3U3MX3Z4", identities: identities)

        XCTAssertNil(signing.fellBackFrom)
        XCTAssertEqual(signing.team, "CS3U3MX3Z4")
    }

    /// `security find-identity` output is parsed, not pattern-guessed.
    func testIdentityOutputIsParsedWithItsTeam() {
        let identities = PackagingStage.parseIdentities("""
          1) 8B40E8ABFFCEF284AA29509642507AC600AFEE33 "Apple Development: Jane Doe (CS3U3MX3Z4)"
          2) 1111111111111111111111111111111111111111 "Developer ID Application: Acme (ABCDE12345)"
             2 valid identities found
        """)

        XCTAssertEqual(identities.count, 2)
        XCTAssertEqual(identities[0].teamID, "CS3U3MX3Z4")
        XCTAssertEqual(identities[0].hash, "8B40E8ABFFCEF284AA29509642507AC600AFEE33")
        XCTAssertEqual(identities[1].teamID, "ABCDE12345")
        XCTAssertTrue(identities[1].name.contains("Developer ID Application"))
    }

    // MARK: - Failure mapping

    func testPackagerFailureIsPackagerNoOutput() throws {
        toolchain.fail(.packager("error: could not read the extension"))

        var ledger = Ledger()
        XCTAssertThrowsError(
            try stage().run(
                root: extensionRoot,
                workspace: workspace,
                model: try model(),
                ledger: &ledger
            )
        ) { error in
            guard let error = error as? EngineError else { return XCTFail("\(error)") }
            XCTAssertEqual(error.code, .packagerNoOutput)
            XCTAssertEqual(error.phase, .packaging)
            XCTAssertEqual(error.fix, .retryOrReport)
            XCTAssertTrue(error.detail?.contains("could not read the extension") == true, error.detail ?? "")
        }
    }

    /// A packager that names the developer directory is the "install Xcode" card,
    /// which has a different fix from a refusal.
    func testPackagerTalkingAboutXcodeIsXcodeNotReady() throws {
        toolchain.fail(.packager("xcode-select: error: tool 'safari-web-extension-packager' requires Xcode"))

        var ledger = Ledger()
        XCTAssertThrowsError(
            try stage().run(
                root: extensionRoot,
                workspace: workspace,
                model: try model(),
                ledger: &ledger
            )
        ) { error in
            guard let error = error as? EngineError else { return XCTFail("\(error)") }
            XCTAssertEqual(error.code, .xcodeNotReady)
            XCTAssertEqual(error.fix, .openXcodeSettings)
        }
    }

    func testBuildFailureKeepsTheToolOutput() throws {
        toolchain.fail(.build("error: no such module 'SafariServices'"))

        var ledger = Ledger()
        XCTAssertThrowsError(
            try stage().run(
                root: extensionRoot,
                workspace: workspace,
                model: try model(),
                ledger: &ledger
            )
        ) { error in
            guard let error = error as? EngineError else { return XCTFail("\(error)") }
            XCTAssertEqual(error.code, .buildFailed)
            XCTAssertEqual(error.message, "xcodebuild exited 65")
            XCTAssertTrue(error.detail?.contains("no such module") == true, error.detail ?? "")
            XCTAssertEqual(error.phase, .building)
        }
    }

    /// A build that failed while signing is a signing problem however it phrases
    /// it, and the fix button is different.
    func testSigningFailureInTheBuildIsSigningNoIdentity() throws {
        toolchain.fail(.build("error: No signing certificate \"Mac Development\" found"))

        var ledger = Ledger()
        XCTAssertThrowsError(
            try stage(PackagingOptions(team: "CS3U3MX3Z4", packaging: .xcode)).run(
                root: extensionRoot,
                workspace: workspace,
                model: try model(),
                ledger: &ledger
            )
        ) { error in
            guard let error = error as? EngineError else { return XCTFail("\(error)") }
            XCTAssertEqual(error.code, .signingNoIdentity)
            XCTAssertTrue(error.message.contains("CS3U3MX3Z4"), error.message)
        }
    }

    func testCodesignFailureIsSigningFailed() throws {
        toolchain.fail(.codesign("codesign: not signed at all"))

        var ledger = Ledger()
        XCTAssertThrowsError(
            try stage().run(
                root: extensionRoot,
                workspace: workspace,
                model: try model(),
                ledger: &ledger
            )
        ) { error in
            guard let error = error as? EngineError else { return XCTFail("\(error)") }
            XCTAssertEqual(error.code, .signingFailed)
            XCTAssertEqual(error.fix, .openXcodeSettings)
        }
    }

    /// The build is the authority on what it produced. An appex that came out with
    /// a different id would install and then never load, so it is refused here
    /// rather than at verify time.
    func testWrongAppexBundleIDIsBUNDLE_IDMismatch() throws {
        toolchain.appexBundleIDOverride = "com.agentduck.demo.Extension"

        var ledger = Ledger()
        XCTAssertThrowsError(
            try stage().run(
                root: extensionRoot,
                workspace: workspace,
                model: try model(),
                ledger: &ledger
            )
        ) { error in
            guard let error = error as? EngineError else { return XCTFail("\(error)") }
            XCTAssertEqual(error.code, .bundleIDMismatch)
            XCTAssertTrue(error.detail?.contains("com.agentduck.demo.Extension") == true, error.detail ?? "")
        }
    }

    // MARK: - Install

    func testInstallCopiesTheAppAndClaimsTheInstallingPhase() throws {
        let destination = workspace.appendingPathComponent("Applications", isDirectory: true)
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
        let options = PackagingOptions(
            install: true,
            installDirectory: destination,
            packaging: .xcode
        )

        var ledger = Ledger()
        let product = try stage(options).run(
            root: extensionRoot,
            workspace: workspace,
            model: try model(),
            ledger: &ledger
        )

        XCTAssertTrue(product.installed)
        XCTAssertEqual(product.appPath, destination.appendingPathComponent("Demo.app").path)
        XCTAssertTrue(FileManager.default.fileExists(atPath: product.appPath))

        let phases = try events().filter { $0["type"] as? String == "phase" }
            .compactMap { $0["phase"] as? String }
        XCTAssertEqual(phases, ["packaging", "building", "installing"])
        // The app artifact is reported at the installed path, which is what the
        // app writes into history.
        let artifacts = try events().filter { $0["type"] as? String == "artifact" }
        XCTAssertEqual(artifacts[1]["path"] as? String, product.appPath)
    }

    /// The copy step of the install swap can fail — a full disk mid-copy is the
    /// realistic case. The previously installed app must survive and no staging
    /// folder is left behind, the same guarantee the ditto-based installer's
    /// failure test pins.
    func testAFailedInstallCopyKeepsThePreviouslyInstalledCopy() throws {
        try runFailingInstall(failCopy: true) { error in
            XCTAssertEqual((error as? EngineError)?.code, .installFailed)
        }
    }

    /// The swap itself (`replaceItemAt`) can fail after a successful copy: same
    /// guarantee — the old install stays, the staging folder is cleaned.
    func testAFailedInstallSwapKeepsThePreviouslyInstalledCopy() throws {
        try runFailingInstall(failCopy: false) { error in
            XCTAssertEqual((error as? EngineError)?.code, .installFailed)
        }
    }

    /// Runs the stage with an install whose copy or swap is made to fail, against
    /// a pre-existing working install, and hands the thrown error to `check`.
    private func runFailingInstall(
        failCopy: Bool,
        check: (Error) -> Void
    ) throws {
        let destination = workspace.appendingPathComponent("Applications", isDirectory: true)
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
        let options = PackagingOptions(
            install: true,
            installDirectory: destination,
            packaging: .xcode
        )

        // A previous, working install.
        let stale = destination.appendingPathComponent("Demo.app", isDirectory: true)
        try FileManager.default.createDirectory(at: stale, withIntermediateDirectories: true)
        try "old".write(to: stale.appendingPathComponent("stale.txt"), atomically: true, encoding: .utf8)

        var ops = InstallFileOps.default
        if failCopy {
            ops.copyItem = { _, _ in throw NSError(domain: "test", code: Int(ENOSPC)) }
        } else {
            ops.replaceItem = { _, _ in throw NSError(domain: "test", code: Int(ENOSPC)) }
        }
        let stage = PackagingStage(options: options, emitter: emitter(),
                                   launcher: toolchain.launcher, fileOps: ops)

        var ledger = Ledger()
        XCTAssertThrowsError(try stage.run(
            root: extensionRoot,
            workspace: workspace,
            model: try model(),
            ledger: &ledger
        )) { error in check(error) }

        XCTAssertTrue(
            FileManager.default.fileExists(atPath: stale.appendingPathComponent("stale.txt").path),
            "the previously working extension must survive a failed reinstall"
        )
        let leftovers = try FileManager.default.contentsOfDirectory(atPath: destination.path)
        XCTAssertEqual(leftovers, ["Demo.app"], "no staging folder is left behind: \(leftovers)")
    }

    // MARK: - Naming

    func testAppNameIsUsableAsAFileNameTargetAndScheme() {
        XCTAssertEqual(PackagingStage.resolveAppName(nil, displayName: "Demo"), "Demo")
        XCTAssertEqual(PackagingStage.resolveAppName("A/B:C", displayName: "Demo"), "ABC")
        XCTAssertEqual(PackagingStage.resolveAppName("   ", displayName: "Demo"), "Extension")
        XCTAssertEqual(
            PackagingStage.resolveAppName(String(repeating: "x", count: 200), displayName: "Demo").count,
            60
        )
    }

    /// A non-ASCII display name arrives from the manifest in either Unicode
    /// spelling (NFC or NFD — same string visually, different bytes), and the
    /// resolved name becomes a folder, a `.app` and a scheme name, all compared
    /// byte for byte downstream. Both spellings must resolve to one name.
    func testAppNameIsNormalizedToOneUnicodeSpelling() {
        let nfc = "Mua Th\u{00F4}ng Minh"
        let nfd = "Mua Tho\u{0302}ng Minh"
        XCTAssertNotEqual(Array(nfc.utf8), Array(nfd.utf8))
        XCTAssertEqual(PackagingStage.resolveAppName(nfd, displayName: "Demo"), nfc)
        XCTAssertEqual(PackagingStage.resolveAppName(nfc, displayName: "Demo"), nfc)
        XCTAssertEqual(PackagingStage.resolveAppName(nil, displayName: nfd), nfc)
    }

    func testDerivedBundleIDIsAValidSegment() {
        XCTAssertEqual(
            PackagingStage.resolveBundleID(nil, appName: "My Demo"),
            "com.agentduck.my-demo"
        )
        // Apple rejects a segment starting with a digit, so the slug is lexical.
        XCTAssertEqual(
            PackagingStage.resolveBundleID(nil, appName: "1Password"),
            "com.agentduck.1password"
        )
        XCTAssertEqual(
            PackagingStage.resolveBundleID("com.example.mine", appName: "whatever"),
            "com.example.mine"
        )
    }

    // MARK: - Scheme names read back from the generated project

    /// "Mua Thông Minh" written precomposed (NFC) and decomposed (NFD): one
    /// string visually, two byte strings on the wire.
    private static let nfcName = "Mua Th\u{00F4}ng Minh"
    private static let nfdName = "Mua Tho\u{0302}ng Minh"

    func testParseSchemeListReadsOnlyTheSchemesSection() {
        let output = """
        Project 'Demo':
            Targets:
                Demo
                Demo Extension
            Build configurations:
                Debug
                Release
            Schemes:
                Demo
        """
        XCTAssertEqual(PackagingStage.parseSchemeList(output), ["Demo"])
        XCTAssertEqual(PackagingStage.parseSchemeList("no sections here"), [])
    }

    func testResolveSchemeMatchesModuloUnicodeNormalization() {
        XCTAssertNotEqual(
            Array(Self.nfcName.utf8), Array(Self.nfdName.utf8),
            "the two forms must differ on the wire for this test to mean anything"
        )
        XCTAssertEqual(PackagingStage.resolveScheme(Self.nfcName, in: [Self.nfcName]), Self.nfcName)
        // The packager stored the NFD form; the build must be told that exact
        // string, not the NFC one from argv.
        XCTAssertEqual(PackagingStage.resolveScheme(Self.nfcName, in: [Self.nfdName]), Self.nfdName)
        XCTAssertEqual(
            PackagingStage.resolveScheme(Self.nfcName, in: ["Other", Self.nfdName]),
            Self.nfdName
        )
        XCTAssertEqual(PackagingStage.resolveScheme(Self.nfcName, in: ["Only"]), "Only")
        XCTAssertEqual(
            PackagingStage.resolveScheme(Self.nfcName, in: ["Other", "Another"]),
            Self.nfcName
        )
    }

    /// The regression for the reported failure: a Vietnamese app name whose
    /// scheme the packager stores in the other Unicode normalization form.
    /// xcodebuild's scheme lookup is byte-exact, so building with the argv name
    /// dies with "does not contain a scheme named …" quoting the same name
    /// twice. The stage must read the scheme back and build that.
    func testStageBuildsTheSchemeTheProjectActuallyHas() throws {
        toolchain.packagerWritesSchemeInNFD = true
        let options = PackagingOptions(
            appName: Self.nfcName,
            bundleID: "com.agentduck.mua-thong-minh",
            packaging: .xcode
        )

        var ledger = Ledger()
        let product = try stage(options).run(
            root: extensionRoot,
            workspace: workspace,
            model: try model(),
            ledger: &ledger
        )

        let build = try XCTUnwrap(toolchain.invocation(of: SystemTool.xcodebuild, containing: "build"))
        XCTAssertEqual(
            build.arguments[build.arguments.firstIndex(of: "-scheme")! + 1],
            Self.nfdName
        )
        // The product's file name follows the project's normalization, not the
        // argv one, and the stage still finds it.
        XCTAssertTrue(FileManager.default.fileExists(atPath: product.appPath))
        XCTAssertEqual(product.bundleID, "com.agentduck.mua-thong-minh")
    }

    /// When the scheme listing fails, the stage falls back to the app name —
    /// the pre-fix behavior — instead of failing the conversion outright.
    func testStageFallsBackToTheAppNameWhenTheListingFails() throws {
        toolchain.fail(.list("boom"))
        let options = PackagingOptions(
            appName: Self.nfcName,
            bundleID: "com.agentduck.mua-thong-minh",
            packaging: .xcode
        )

        var ledger = Ledger()
        _ = try stage(options).run(
            root: extensionRoot,
            workspace: workspace,
            model: try model(),
            ledger: &ledger
        )

        let build = try XCTUnwrap(toolchain.invocation(of: SystemTool.xcodebuild, containing: "build"))
        XCTAssertEqual(
            build.arguments[build.arguments.firstIndex(of: "-scheme")! + 1],
            Self.nfcName
        )
    }
}
