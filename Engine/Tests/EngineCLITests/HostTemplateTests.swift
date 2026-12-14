import EngineManifest
import XCTest
@testable import EngineCLI
@testable import EngineCore

/// The template route of the emit stage: copying the prebuilt wrapper app instead
/// of building one per conversion (ADR-0007).
///
/// Two things are asserted here that the xcodebuild route cannot: that the
/// assembly writes the names and version the stage resolved into the copied
/// template, and that it never asks the toolchain to build or package anything.
/// The second is the whole point of the route — `xcodebuild` is the dependency it
/// removes — so it is a test, not a comment.
///
/// The stub the template carries is written by the fixture, not compiled: what
/// matters here is that the assembly copies it rather than reproducing
/// something like it. `PackagingToolchainTests` covers the tools themselves.
final class HostTemplateTests: XCTestCase {
    private var workspace: URL!
    private var extensionRoot: URL!
    private var templateDirectory: URL!
    private var lines: [String] = []
    private var toolchain: ScriptedToolchain!

    override func setUpWithError() throws {
        let base = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("vibeduck-template-\(UUID().uuidString)")
        workspace = base
        templateDirectory = base.appendingPathComponent(HostTemplate.directoryName, isDirectory: true)
        extensionRoot = base.appendingPathComponent("staged", isDirectory: true)
        try FileManager.default.createDirectory(at: extensionRoot, withIntermediateDirectories: true)
        try """
        {"manifest_version":3,"name":"Demo","version":"2.1.0.4",
         "background":{"service_worker":"bg.js"},
         "icons":{"16":"icons/16.png","128":"icons/128.png"}}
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
        try FileManager.default.createDirectory(
            at: extensionRoot.appendingPathComponent("icons", isDirectory: true),
            withIntermediateDirectories: true
        )
        for size in ["16", "128"] {
            try Data("png\(size)".utf8).write(
                to: extensionRoot.appendingPathComponent("icons/\(size).png")
            )
        }
        lines = []
        toolchain = ScriptedToolchain()
        try makeTemplate(in: templateDirectory)
        addTeardownBlock { [base] in try? FileManager.default.removeItem(at: base) }
    }

    // MARK: - Fixture

    /// A template shaped like the one the app build stages: an app with one appex
    /// inside, the version stamp, and a stub executable per bundle. The bytes are
    /// deliberate — they are what proves the assembly copies rather than builds.
    private func makeTemplate(in directory: URL, version: Int = HostTemplate.version) throws {
        let app = directory.appendingPathComponent(HostTemplate.appFileName, isDirectory: true)
        let appex = app
            .appendingPathComponent("Contents/PlugIns", isDirectory: true)
            .appendingPathComponent("HostTemplate Extension.appex", isDirectory: true)
        try FileManager.default.createDirectory(
            at: app.appendingPathComponent("Contents/MacOS", isDirectory: true),
            withIntermediateDirectories: true
        )
        try FileManager.default.createDirectory(
            at: appex.appendingPathComponent("Contents/MacOS", isDirectory: true),
            withIntermediateDirectories: true
        )
        try FileManager.default.createDirectory(
            at: appex.appendingPathComponent("Contents/Resources", isDirectory: true),
            withIntermediateDirectories: true
        )
        try FileManager.default.createDirectory(
            at: app.appendingPathComponent("Contents/Resources/Base.lproj", isDirectory: true),
            withIntermediateDirectories: true
        )

        try stubMachO.write(to: app.appendingPathComponent("Contents/MacOS/HostTemplate"))
        try stubAppexMachO.write(
            to: appex.appendingPathComponent("Contents/MacOS/HostTemplate Extension")
        )
        try #"{"manifest_version":3,"name":"HostTemplate","version":"1.0"}"#
            .write(to: appex.appendingPathComponent("Contents/Resources/manifest.json"),
                   atomically: true, encoding: .utf8)
        try "<p>HostTemplate’s extension is off.</p>"
            .write(to: app.appendingPathComponent("Contents/Resources/Base.lproj/Main.html"),
                   atomically: true, encoding: .utf8)
        // The welcome page's copy is in two files, as it is in the template the
        // app ships: the page, and the script that rewrites every line of it once
        // Safari's state is known (the shape the packager writes).
        try #"""
        function show(enabled, useSettingsInsteadOfPreferences) {
            if (useSettingsInsteadOfPreferences) {
                document.getElementsByClassName('state-on')[0].innerText = "HostTemplate’s extension is currently on.";
            }
        }
        """#
            .write(to: app.appendingPathComponent("Contents/Resources/Script.js"),
                   atomically: true, encoding: .utf8)

        try writePlist(
            [
                "CFBundleIdentifier": "com.agentduck.hosttemplate",
                "CFBundleExecutable": "HostTemplate",
                "CFBundleName": "HostTemplate",
                "CFBundlePackageType": "APPL",
                "LSMinimumSystemVersion": "15.0",
                HostTemplate.versionKey: String(version),
            ],
            to: app.appendingPathComponent("Contents/Info.plist")
        )
        try writePlist(
            [
                "CFBundleIdentifier": "com.agentduck.hosttemplate.appex",
                "CFBundleExecutable": "HostTemplate Extension",
                "CFBundlePackageType": "XPC!",
                "LSMinimumSystemVersion": "15.0",
                "NSExtension": [
                    "NSExtensionPointIdentifier": "com.apple.Safari.web-extension",
                    "NSExtensionPrincipalClass": "HostTemplate_Extension.SafariWebExtensionHandler",
                ],
            ],
            to: appex.appendingPathComponent("Contents/Info.plist")
        )
    }

    private func writePlist(_ values: [String: Any], to url: URL) throws {
        let data = try PropertyListSerialization.data(
            fromPropertyList: values,
            format: .xml,
            options: 0
        )
        try data.write(to: url)
    }

    private let stubMachO = Data("stub-macho-arm64-x86_64-2CE8C7A8".utf8)
    private let stubAppexMachO = Data("stub-appex-macho".utf8)

    // MARK: - Helpers

    private func model() throws -> ExtensionModel {
        ExtensionModel(root: extensionRoot, manifest: try Manifest.load(from: extensionRoot))
    }

    private func stage(_ options: PackagingOptions) -> PackagingStage {
        PackagingStage(options: options, emitter: emitter(), launcher: toolchain.launcher)
    }

    private func templateStage(team: String? = nil, install: Bool = false) -> PackagingStage {
        stage(PackagingOptions(
            team: team,
            install: install,
            installDirectory: workspace.appendingPathComponent("Applications", isDirectory: true),
            packaging: .template,
            hostTemplate: templateDirectory
        ))
    }

    private func emitter() -> Emitter {
        Emitter(version: 1) { [self] line in lines.append(line) }
    }

    private func events() throws -> [[String: Any]] {
        try lines.map { line in
            let object = try JSONSerialization.jsonObject(with: Data(line.utf8))
            return try XCTUnwrap(object as? [String: Any])
        }
    }

    private func plist(at url: URL) throws -> [String: Any] {
        let data = try Data(contentsOf: url)
        let object = try PropertyListSerialization.propertyList(from: data, options: [], format: nil)
        return try XCTUnwrap(object as? [String: Any])
    }

    // MARK: - What the assembly writes

    func testAssemblyWritesResolvedNamesAndVersionIntoBothPlists() throws {
        var ledger = Ledger()
        let product = try templateStage().run(
            root: extensionRoot,
            workspace: workspace,
            model: try model(),
            ledger: &ledger
        )

        let app = try plist(at: URL(fileURLWithPath: product.appPath).appendingPathComponent("Contents/Info.plist"))
        XCTAssertEqual(app["CFBundleIdentifier"] as? String, "com.agentduck.demo")
        XCTAssertEqual(app["CFBundleName"] as? String, "Demo")
        XCTAssertEqual(app["CFBundleDisplayName"] as? String, "Demo")
        XCTAssertEqual(app["CFBundleShortVersionString"] as? String, "2.1.0")
        XCTAssertEqual(app["CFBundleVersion"] as? String, "2.1.0.4")
        // The template's own floor and stamp survive: this app runs where the app
        // it came from runs, and the stamp is what a support engineer reads.
        XCTAssertEqual(app["LSMinimumSystemVersion"] as? String, "15.0")
        XCTAssertEqual(app["VDTemplateVersion"] as? String, "1")

        let appex = try plist(
            at: URL(fileURLWithPath: product.appexPath).appendingPathComponent("Contents/Info.plist")
        )
        XCTAssertEqual(appex["CFBundleIdentifier"] as? String, "com.agentduck.demo.appex")
        XCTAssertEqual(appex["CFBundleDisplayName"] as? String, "Demo Extension")
        XCTAssertEqual(appex["CFBundleShortVersionString"] as? String, "2.1.0")
        XCTAssertEqual(appex["CFBundleVersion"] as? String, "2.1.0.4")
        // The principal class names the template's own module, which is why the
        // assembly never renames the executable.
        let extensionKeys = try XCTUnwrap(appex["NSExtension"] as? [String: Any])
        XCTAssertEqual(
            extensionKeys["NSExtensionPrincipalClass"] as? String,
            "HostTemplate_Extension.SafariWebExtensionHandler"
        )
    }

    func testAssemblyMakesTheAppexResourcesTheStagedExtension() throws {
        var ledger = Ledger()
        let product = try templateStage().run(
            root: extensionRoot,
            workspace: workspace,
            model: try model(),
            ledger: &ledger
        )

        let resources = URL(fileURLWithPath: product.appexPath)
            .appendingPathComponent("Contents/Resources", isDirectory: true)
        let entries = try FileManager.default
            .contentsOfDirectory(atPath: resources.path)
            .sorted()
        XCTAssertEqual(entries, ["bg.js", "icons", "manifest.json"])

        // The template's placeholder manifest is gone, not overlaid: two manifests
        // in one bundle is one too many, and Safari reads whichever it finds first.
        let manifest = try String(
            contentsOf: resources.appendingPathComponent("manifest.json"),
            encoding: .utf8
        )
        XCTAssertFalse(manifest.contains("HostTemplate"))
        XCTAssertTrue(manifest.contains("Demo"))
    }

    /// AC5: a stub of two conversions is one stub. The bytes come from the
    /// template because the assembly copies it, not because it built something
    /// that happens to look like it.
    func testAssemblyCopiesTheStubExecutablesByteForByte() throws {
        var ledger = Ledger()
        let first = try templateStage().run(
            root: extensionRoot,
            workspace: workspace,
            model: try model(),
            ledger: &ledger
        )
        let appStub = try Data(contentsOf: URL(fileURLWithPath: first.appPath)
            .appendingPathComponent("Contents/MacOS/HostTemplate"))
        let appexStub = try Data(contentsOf: URL(fileURLWithPath: first.appexPath)
            .appendingPathComponent("Contents/MacOS/HostTemplate Extension"))
        XCTAssertEqual(appStub, stubMachO)
        XCTAssertEqual(appexStub, stubAppexMachO)
    }

    func testAssemblyBuildsTheIconFromTheLargestDeclaredIcon() throws {
        var ledger = Ledger()
        let product = try templateStage().run(
            root: extensionRoot,
            workspace: workspace,
            model: try model(),
            ledger: &ledger
        )

        // One resize per size `iconutil` expects, then the `.icns` itself.
        let resizes = toolchain.invocations.filter { $0.tool == SystemTool.sips }
        XCTAssertEqual(resizes.count, HostTemplate.iconSizes.count)
        let iconutil = toolchain.invocation(of: SystemTool.iconutil)
        XCTAssertNotNil(iconutil)

        let icns = URL(fileURLWithPath: product.appPath)
            .appendingPathComponent("Contents/Resources/AppIcon.icns")
        XCTAssertTrue(FileManager.default.fileExists(atPath: icns.path))
        let app = try plist(at: URL(fileURLWithPath: product.appPath)
            .appendingPathComponent("Contents/Info.plist"))
        XCTAssertEqual(app["CFBundleIconFile"] as? String, "AppIcon")

        // The 128px declaration is the largest, so it is what every size is built
        // from — a 16px icon blown up would be worse than the generic one.
        let source = extensionRoot.appendingPathComponent("icons/128.png").path
        XCTAssertTrue(resizes.allSatisfy { $0.arguments.contains(source) })
    }

    func testAssemblySkipsTheIconWhenTheManifestDeclaresNone() throws {
        try """
        {"manifest_version":3,"name":"Demo","version":"1.0",
         "background":{"service_worker":"bg.js"}}
        """.write(
            to: extensionRoot.appendingPathComponent("manifest.json"),
            atomically: true,
            encoding: .utf8
        )

        var ledger = Ledger()
        let product = try templateStage().run(
            root: extensionRoot,
            workspace: workspace,
            model: try model(),
            ledger: &ledger
        )

        XCTAssertNil(toolchain.invocation(of: SystemTool.sips))
        XCTAssertNil(toolchain.invocation(of: SystemTool.iconutil))
        let app = try plist(at: URL(fileURLWithPath: product.appPath)
            .appendingPathComponent("Contents/Info.plist"))
        XCTAssertNil(app["CFBundleIconFile"])
    }

    /// `icons` comes out of a manifest written by someone else, so a path in it
    /// may point anywhere on the user's disk. The extension is what the user asked
    /// for and the picture is decoration: a path that climbs out of the staged
    /// tree is dropped, and the app wears the system's icon instead of publishing
    /// a file from outside the package.
    func testAnIconPathThatClimbsOutOfTheExtensionIsSkipped() throws {
        try Data("not-an-icon".utf8).write(to: workspace.appendingPathComponent("ngoai.png"))
        try """
        {"manifest_version":3,"name":"Demo","version":"1.0",
         "background":{"service_worker":"bg.js"},
         "icons":{"128":"../ngoai.png"}}
        """.write(
            to: extensionRoot.appendingPathComponent("manifest.json"),
            atomically: true,
            encoding: .utf8
        )

        var ledger = Ledger()
        let product = try templateStage().run(
            root: extensionRoot,
            workspace: workspace,
            model: try model(),
            ledger: &ledger
        )

        XCTAssertNil(toolchain.invocation(of: SystemTool.sips))
        XCTAssertNil(toolchain.invocation(of: SystemTool.iconutil))
        let app = try plist(at: URL(fileURLWithPath: product.appPath)
            .appendingPathComponent("Contents/Info.plist"))
        XCTAssertNil(app["CFBundleIconFile"])
    }

    /// An icon the tools cannot read is a warning, not a failed conversion. The
    /// xcodebuild route builds the same extension into a working app with a
    /// generic icon, so the default route must not be the one that gives up: the
    /// extension is what the user asked for, the picture inside it is decoration.
    func testAnUnreadableIconWarnsInsteadOfFailingTheConversion() throws {
        // The shape the real tool answers with: the two paths first, then what
        // went wrong.
        toolchain.fail(.icon(
            "/tmp/staged/128.png\n  /tmp/AppIcon.iconset/icon_16x16.png\n"
                + "Error: Cannot extract image from file.\nError 13: unknown error"
        ))

        var ledger = Ledger()
        let product = try templateStage().run(
            root: extensionRoot,
            workspace: workspace,
            model: try model(),
            ledger: &ledger
        )

        let app = try plist(at: URL(fileURLWithPath: product.appPath)
            .appendingPathComponent("Contents/Info.plist"))
        XCTAssertNil(app["CFBundleIconFile"])
        XCTAssertFalse(
            FileManager.default.fileExists(
                atPath: URL(fileURLWithPath: product.appPath)
                    .appendingPathComponent("Contents/Resources/AppIcon.icns").path
            )
        )

        let issues = try events().filter { $0["type"] as? String == "issue" }
        XCTAssertEqual(issues.count, 1)
        XCTAssertEqual(issues[0]["severity"] as? String, "warning")
        XCTAssertEqual(issues[0]["category"] as? String, "icon")
        XCTAssertEqual(issues[0]["blocking"] as? Bool, false)
        XCTAssertEqual(issues[0]["file"] as? String, "128.png")
        // The one line of the tool's output, not the whole dump.
        XCTAssertTrue((issues[0]["message"] as? String)?.contains("Cannot extract image") == true)

        // Emitted and counted: the result event's counts come from this ledger.
        XCTAssertEqual(ledger.counts.issues, 1)
        XCTAssertEqual(ledger.counts.blockingIssues, 0)

        // A standard-shaped app, signed and delivered.
        XCTAssertTrue(product.signed)
        XCTAssertEqual(
            toolchain.invocations.filter {
                $0.tool == SystemTool.codesign && $0.arguments.contains("--force")
            }.count,
            2
        )
    }

    /// The template's welcome page names the template; a converted app that says
    /// "HostTemplate's extension is off" while the user looks at Safari's settings
    /// is worse than one that says nothing.
    func testAssemblyNamesTheAppInTheWelcomePage() throws {
        var ledger = Ledger()
        let product = try templateStage().run(
            root: extensionRoot,
            workspace: workspace,
            model: try model(),
            ledger: &ledger
        )

        let page = try String(
            contentsOf: URL(fileURLWithPath: product.appPath)
                .appendingPathComponent("Contents/Resources/Base.lproj/Main.html"),
            encoding: .utf8
        )
        XCTAssertTrue(page.contains("Demo’s extension is off."))
        XCTAssertFalse(page.contains("HostTemplate"))
    }

    /// The page is not what the user ends up reading: on macOS 13+ the welcome
    /// window asks the extension for its state and hands the answer to `show()`,
    /// which rewrites every line of copy from its own literals. A name left in that
    /// script is the name on screen.
    func testAssemblyNamesTheAppInTheScriptThatRewritesTheWelcomePage() throws {
        var ledger = Ledger()
        let product = try templateStage().run(
            root: extensionRoot,
            workspace: workspace,
            model: try model(),
            ledger: &ledger
        )

        let script = try String(
            contentsOf: URL(fileURLWithPath: product.appPath)
                .appendingPathComponent("Contents/Resources/Script.js"),
            encoding: .utf8
        )
        XCTAssertTrue(script.contains("\"Demo’s extension is currently on.\""), script)
        XCTAssertFalse(script.contains("HostTemplate"), script)
    }

    /// A name that can end a JavaScript literal, or an HTML attribute, is written
    /// as a literal and as text — not as one escape for both: HTML entities inside a
    /// string literal would put `&quot;` on screen, and a bare quote would end the
    /// literal and take the page's script with it.
    func testANameWithAQuoteIsWrittenAsTextInThePageAndAsALiteralInTheScript() throws {
        var ledger = Ledger()
        let product = try stage(PackagingOptions(
            appName: "Say \"Hi\"",
            installDirectory: workspace.appendingPathComponent("Applications", isDirectory: true),
            packaging: .template,
            hostTemplate: templateDirectory
        )).run(root: extensionRoot, workspace: workspace, model: try model(), ledger: &ledger)

        let resources = URL(fileURLWithPath: product.appPath)
            .appendingPathComponent("Contents/Resources", isDirectory: true)
        let page = try String(
            contentsOf: resources.appendingPathComponent("Base.lproj/Main.html"),
            encoding: .utf8
        )
        XCTAssertTrue(page.contains("Say &quot;Hi&quot;’s extension is off."), page)

        let script = try String(
            contentsOf: resources.appendingPathComponent("Script.js"),
            encoding: .utf8
        )
        XCTAssertTrue(script.contains(#""Say \"Hi\"’s extension is currently on."#), script)
    }

    /// Markup in a name is the other half of the same guard: `resolveAppName` only
    /// removes path characters, so `<`, `>` and `&` arrive here intact and the page
    /// must show them as text rather than let them open a tag inside its own copy.
    /// A `/` never reaches this point, so the fixture carries no closing tag.
    func testANameWithMarkupCannotOpenATagOnTheWelcomePage() throws {
        var ledger = Ledger()
        let product = try stage(PackagingOptions(
            appName: "Demo <b>bold & co",
            installDirectory: workspace.appendingPathComponent("Applications", isDirectory: true),
            packaging: .template,
            hostTemplate: templateDirectory
        )).run(root: extensionRoot, workspace: workspace, model: try model(), ledger: &ledger)

        let resources = URL(fileURLWithPath: product.appPath)
            .appendingPathComponent("Contents/Resources", isDirectory: true)
        let page = try String(
            contentsOf: resources.appendingPathComponent("Base.lproj/Main.html"),
            encoding: .utf8
        )
        XCTAssertTrue(
            page.contains("Demo &lt;b&gt;bold &amp; co’s extension is off."),
            page
        )
        XCTAssertFalse(page.contains("<b>bold"), page)

        let script = try String(
            contentsOf: resources.appendingPathComponent("Script.js"),
            encoding: .utf8
        )
        XCTAssertTrue(
            script.contains(#""Demo <b>bold & co’s extension is currently on.""#),
            script
        )
    }

    // MARK: - Signing

    func testTemplateStageSignsTheAppexBeforeTheAppWithEntitlements() throws {
        var ledger = Ledger()
        let product = try templateStage().run(
            root: extensionRoot,
            workspace: workspace,
            model: try model(),
            ledger: &ledger
        )

        let signs = toolchain.invocations.filter {
            $0.tool == SystemTool.codesign && $0.arguments.contains("--force")
        }
        XCTAssertEqual(signs.count, 2)
        // The appex first, and with entitlements: a sandbox-less appex is one
        // Safari hides, and signing the app first would seal a modified bundle.
        XCTAssertEqual(signs[0].arguments.last, product.appexPath)
        XCTAssertTrue(signs[0].arguments.contains("--entitlements"))
        XCTAssertEqual(signs[1].arguments.last, product.appPath)
        XCTAssertFalse(signs[1].arguments.contains("--entitlements"))
    }

    func testTemplateStageFallsBackToAdhocWhenNoIdentityExists() throws {
        toolchain.identities = []
        var ledger = Ledger()
        let product = try templateStage(team: "CS3U3MX3Z4").run(
            root: extensionRoot,
            workspace: workspace,
            model: try model(),
            ledger: &ledger
        )

        XCTAssertTrue(product.adhoc)
        let signs = toolchain.invocations.filter {
            $0.tool == SystemTool.codesign && $0.arguments.contains("--force")
        }
        XCTAssertEqual(signs.first?.arguments.firstIndex(of: "--sign").map { signs[0].arguments[$0 + 1] }, "-")

        // A stale team id is a warning, and the warning lands in the report.
        let issues = try events().filter { $0["type"] as? String == "issue" }
        XCTAssertEqual(issues.count, 1)
        XCTAssertTrue((issues[0]["message"] as? String ?? "").contains("CS3U3MX3Z4"))
    }

    // MARK: - What it refuses

    func testTemplateStageNeverBuildsOrPackages() throws {
        var ledger = Ledger()
        _ = try templateStage().run(
            root: extensionRoot,
            workspace: workspace,
            model: try model(),
            ledger: &ledger
        )

        // AC1: the two tools the route exists to stop needing.
        XCTAssertNil(toolchain.invocation(of: SystemTool.xcodebuild))
        XCTAssertNil(toolchain.invocation(of: SystemTool.xcrun))
    }

    func testTemplateStageRefusesATemplateFromAnotherVersion() throws {
        try FileManager.default.removeItem(at: templateDirectory)
        try makeTemplate(in: templateDirectory, version: HostTemplate.version + 1)

        var ledger = Ledger()
        let error = try assertThrows(
            try templateStage().run(
                root: extensionRoot,
                workspace: workspace,
                model: try model(),
                ledger: &ledger
            )
        )
        XCTAssertEqual(error.code, .engineMissing)
        XCTAssertTrue(error.message.contains("version"), error.message)
        // Refused before anything was copied: a half-assembled app is worse than
        // no app, because the next run installs it.
        XCTAssertFalse(
            FileManager.default.fileExists(
                atPath: workspace.appendingPathComponent("assemble").path
            )
        )
    }

    /// A template whose appex went missing is a damaged install, not a packager
    /// that came back empty: `PACKAGER_NO_OUTPUT` told the reader to read an
    /// `xcodebuild` log this route never writes, and its fix was "retry".
    func testTemplateStageRefusesATemplateWithoutItsAppex() throws {
        try FileManager.default.removeItem(
            at: templateDirectory
                .appendingPathComponent(HostTemplate.appFileName, isDirectory: true)
                .appendingPathComponent("Contents/PlugIns", isDirectory: true)
                .appendingPathComponent("HostTemplate Extension.appex", isDirectory: true)
        )

        var ledger = Ledger()
        let error = try assertThrows(
            try templateStage().run(
                root: extensionRoot,
                workspace: workspace,
                model: try model(),
                ledger: &ledger
            )
        )
        XCTAssertEqual(error.code, .engineMissing)
        XCTAssertEqual(error.code.defaultFix, .reinstallApp)
        XCTAssertTrue(error.message.contains("appex"), error.message)
        XCTAssertNil(toolchain.invocation(of: SystemTool.xcodebuild))
    }

    /// Same for an `.app` that lost its `Info.plist`: the file that is wrong is
    /// in the app the user installed, so the fix is the same one.
    func testTemplateStageRefusesATemplateWithoutItsInfoPlist() throws {
        try FileManager.default.removeItem(
            at: templateDirectory
                .appendingPathComponent(HostTemplate.appFileName, isDirectory: true)
                .appendingPathComponent("Contents/Info.plist")
        )

        var ledger = Ledger()
        let error = try assertThrows(
            try templateStage().run(
                root: extensionRoot,
                workspace: workspace,
                model: try model(),
                ledger: &ledger
            )
        )
        XCTAssertEqual(error.code, .engineMissing)
        XCTAssertEqual(error.code.defaultFix, .reinstallApp)
        XCTAssertTrue(error.detail.contains("Info.plist"), error.detail)
    }

    func testTemplateStageRefusesAPathThatIsNotATemplate() throws {
        let stage = stage(PackagingOptions(
            packaging: .template,
            hostTemplate: workspace.appendingPathComponent("nowhere", isDirectory: true)
        ))
        var ledger = Ledger()
        let error = try assertThrows(
            try stage.run(
                root: extensionRoot,
                workspace: workspace,
                model: try model(),
                ledger: &ledger
            )
        )
        XCTAssertEqual(error.code, .engineMissing)
        XCTAssertTrue(error.detail.contains("nowhere"))
    }

    // MARK: - Which route a run takes

    /// Leaving `--packaging` out is the template route: the app never passes the
    /// flag, so this is what every conversion runs — assemble, no build.
    func testTemplateStageIsTheDefaultRoute() throws {
        var ledger = Ledger()
        _ = try stage(PackagingOptions(hostTemplate: templateDirectory)).run(
            root: extensionRoot,
            workspace: workspace,
            model: try model(),
            ledger: &ledger
        )

        XCTAssertNotNil(toolchain.invocation(of: SystemTool.sips))
        XCTAssertNotNil(toolchain.invocation(of: SystemTool.iconutil))
        XCTAssertNil(toolchain.invocation(of: SystemTool.xcodebuild))
        XCTAssertNil(toolchain.invocation(of: SystemTool.xcrun))
    }

    /// The other route stays a real route: asked for `xcode` by name, the stage
    /// asks the packager for a project and builds it, exactly as before.
    func testXcodeStageStillBuildsWhenAskedFor() throws {
        var ledger = Ledger()
        _ = try stage(PackagingOptions(packaging: .xcode)).run(
            root: extensionRoot,
            workspace: workspace,
            model: try model(),
            ledger: &ledger
        )

        XCTAssertNotNil(toolchain.invocation(of: SystemTool.xcrun))
        XCTAssertNotNil(toolchain.invocation(of: SystemTool.xcodebuild, containing: "build"))
        XCTAssertNil(toolchain.invocation(of: SystemTool.sips))
    }

    /// The default route with nothing to assemble from: refused before any tool
    /// runs, naming the file that is missing and both ways to get past it. A
    /// silent fall back to xcodebuild from here would convert on a machine that
    /// has no Xcode with an error about Xcode.
    func testDefaultRouteWithoutATemplateRefusesWithBothFixes() throws {
        var ledger = Ledger()
        let error = try assertThrows(
            try stage(PackagingOptions()).run(
                root: extensionRoot,
                workspace: workspace,
                model: try model(),
                ledger: &ledger
            )
        )

        XCTAssertEqual(error.code, .engineMissing)
        XCTAssertTrue(error.detail.contains(HostTemplate.appFileName), error.detail)
        XCTAssertTrue(error.detail.contains("--host-template"), error.detail)
        XCTAssertTrue(error.detail.contains("--packaging xcode"), error.detail)
        // Refused early: no template build, no packager, no signing.
        XCTAssertTrue(toolchain.invocations.isEmpty)
    }

    // MARK: - Through the CLI

    /// AC1 at the level the app and batch-test drive: the flag reaches the stage,
    /// and a whole session finishes with `xcodebuild` never spawned.
    func testTemplateSessionRunsWithoutXcodebuild() throws {
        var builder = ZipBuilder()
        builder.add(
            "manifest.json",
            #"{"manifest_version":3,"name":"Demo","version":"1.0","background":{"service_worker":"bg.js"}}"#
        )
        builder.add("bg.js", "console.log(chrome.runtime.id)")
        let input = workspace.appendingPathComponent("demo.zip")
        try Data(builder.build()).write(to: input)

        var stdout: [String] = []
        let reports = workspace.appendingPathComponent("reports", isDirectory: true)
        let runner = Runner(
            stdout: { stdout.append($0) },
            stderr: { _ in },
            launcher: toolchain.launcher,
            reportDirectory: reports,
            installDirectory: workspace.appendingPathComponent("Applications", isDirectory: true)
        )
        let code = runner.run(arguments: [
            input.path,
            "--contract-version", "1",
            "--packaging", "template",
            "--host-template", templateDirectory.path,
        ])

        XCTAssertEqual(code, .ok)
        XCTAssertNil(toolchain.invocation(of: SystemTool.xcodebuild))
        XCTAssertNil(toolchain.invocation(of: SystemTool.xcrun))

        let result = try XCTUnwrap(
            stdout.compactMap { line -> [String: Any]? in
                guard let object = try? JSONSerialization.jsonObject(with: Data(line.utf8))
                    as? [String: Any] else { return nil }
                return object["type"] as? String == "result" ? object : nil
            }.last
        )
        XCTAssertEqual(result["bundleID"] as? String, "com.agentduck.demo")
    }

    // MARK: - Assertion helper

    private struct ThrownError {
        let code: ErrorCode
        let message: String
        let detail: String
    }

    private func assertThrows<T>(
        _ body: @autoclosure () throws -> T,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws -> ThrownError {
        do {
            _ = try body()
            XCTFail("expected an EngineError", file: file, line: line)
            return ThrownError(code: .internalError, message: "", detail: "")
        } catch let error as EngineError {
            return ThrownError(
                code: error.code,
                message: error.message,
                detail: error.detail ?? ""
            )
        }
    }
}
