import XCTest
@testable import Vibeduck

/// The engine argv for one conversion: the version gate on each flag sits at its
/// exact release, and the optional parts are left out rather than sent empty.
final class ConversionArgumentsTests: XCTestCase {
    private var scratch: URL!

    override func setUpWithError() throws {
        scratch = FileManager.default.temporaryDirectory
            .appendingPathComponent("conversion-args-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: scratch)
    }

    private func request(team: String = "auto", appName: String = "Ext", force: Bool = false,
                         advanced: AdvancedConversionSettings = AdvancedConversionSettings(),
                         backgroundLaunch: Bool = false) -> ConversionRequest {
        ConversionRequest(inputPath: "/src/Ext.crx", appName: appName, team: team, force: force,
                          advanced: advanced, backgroundLaunch: backgroundLaunch)
    }

    // MARK: - Base argv

    func testPlainConversionIsInputInstallAndTeam() {
        XCTAssertEqual(request(appName: "").arguments(cliVersion: "1.0.0"), [
            "/src/Ext.crx", "--install", "--team", "auto",
        ])
    }

    func testAppNameAndForceAreAddedOnlyWhenSet() {
        XCTAssertEqual(request(appName: "Dark Reader", force: true).arguments(cliVersion: "1.18.0"), [
            "/src/Ext.crx", "--install", "--team", "auto", "--app-name", "Dark Reader",
            "--bundle-id", "com.agentduck.DarkReaderef0fb140", "--force",
        ])
    }

    func testNamedTeamIsPassedThrough() {
        XCTAssertEqual(request(team: "ABCDE12345").arguments(cliVersion: "1.18.0"),
                       ["/src/Ext.crx", "--install", "--team", "ABCDE12345",
                        "--app-name", "Ext", "--bundle-id", "com.agentduck.Ext"])
    }

    func testAppNameReachesTheEngineSanitized() {
        // Separators and the leading dots of a path are dropped, so the engine
        // only ever receives one plain file-name component.
        XCTAssertEqual(request(appName: "../evil/Name: x").arguments(cliVersion: "1.18.0"), [
            "/src/Ext.crx", "--install", "--team", "auto", "--app-name", "evilName x",
            "--bundle-id", "com.agentduck.evilNamex9b14451c",
        ])
    }

    func testSanitizedAppNameIsUsedEvenWhenItIsOnlyDots() {
        XCTAssertEqual(request(appName: "...").arguments(cliVersion: "1.18.0"), [
            "/src/Ext.crx", "--install", "--team", "auto", "--app-name", SafeName.fallback,
            "--bundle-id", "com.agentduck.extension",
        ])
    }

    // MARK: - The bundle id the converted app gets

    /// A name that is already a valid id segment is used as it is, so the app
    /// Safari already has keeps its identity across a re-convert.
    func testAPlainNameBecomesTheBundleIdUnchanged() {
        XCTAssertEqual(ConversionRequest.bundleID(for: "OneTab"), "com.agentduck.OneTab")
    }

    /// Two distinct names can reduce to the same slug, and LaunchServices would
    /// let one app shadow the other, so a lossy name carries a digest.
    func testALossyNameCarriesADigestSoTwoNamesStayDistinct() {
        XCTAssertEqual(ConversionRequest.bundleID(for: "Dark Reader"),
                       "com.agentduck.DarkReaderef0fb140")
        XCTAssertNotEqual(ConversionRequest.bundleID(for: "Café"),
                          ConversionRequest.bundleID(for: "Cafe"))
    }

    /// Apple rejects a segment that starts with a digit.
    func testALeadingDigitIsDroppedFromTheSegment() {
        let id = ConversionRequest.bundleID(for: "123App")
        XCTAssertTrue(id.hasPrefix("com.agentduck.App"), id)
    }

    /// A name with nothing ASCII left still gets a usable id.
    func testANameWithNoAsciiLeftStillGetsAnId() {
        let id = ConversionRequest.bundleID(for: "日本語")
        XCTAssertTrue(id.hasPrefix("com.agentduck.ext"), id)
        XCTAssertGreaterThan(id.count, "com.agentduck.ext".count)
    }

    func testTheSameNameAlwaysGetsTheSameId() {
        XCTAssertEqual(ConversionRequest.bundleID(for: "Voz Next"),
                       ConversionRequest.bundleID(for: "Voz Next"))
    }

    /// The same display name in its NFC and NFD spellings must yield one bundle
    /// id: the id is what makes a re-convert update the installed app instead of
    /// registering a second one, and ids compare byte for byte.
    func testTheSameNameInEitherUnicodeSpellingGetsTheSameId() {
        let nfc = "Mua Th\u{00F4}ng Minh"
        let nfd = "Mua Tho\u{0302}ng Minh"
        XCTAssertNotEqual(Array(nfc.utf8), Array(nfd.utf8))
        XCTAssertEqual(ConversionRequest.bundleID(for: nfd),
                       ConversionRequest.bundleID(for: nfc))
    }

    func testBundleIDStartsAtItsRelease() {
        let req = request(appName: "Ext")
        XCTAssertFalse(req.arguments(cliVersion: "1.17.9").contains("--bundle-id"))
        XCTAssertTrue(req.arguments(cliVersion: "1.18.0").contains("--bundle-id"))
    }

    // MARK: - Version gates at their exact release

    func testDebugFlagStartsAtItsRelease() {
        var advanced = AdvancedConversionSettings()
        advanced.debugBuild = true
        let req = request(advanced: advanced)
        XCTAssertFalse(req.arguments(cliVersion: "1.11.9").contains("--debug"))
        XCTAssertTrue(req.arguments(cliVersion: "1.12.0").contains("--debug"))
    }

    func testPanelQueryStartsAtItsReleaseAndEmptyValueIsSent() {
        var advanced = AdvancedConversionSettings()
        advanced.overridePanelQuery = true
        let req = request(advanced: advanced)
        XCTAssertFalse(req.arguments(cliVersion: "1.14.9").contains("--panel-query"))
        let args = req.arguments(cliVersion: "1.15.0")
        guard let index = args.firstIndex(of: "--panel-query") else {
            return XCTFail("the panel query flag is missing")
        }
        XCTAssertEqual(args[index + 1], "")
    }

    func testBackgroundLaunchStartsAtItsRelease() {
        let req = request(backgroundLaunch: true)
        XCTAssertFalse(req.arguments(cliVersion: "1.11.7").contains("--background-launch"))
        XCTAssertTrue(req.arguments(cliVersion: "1.11.8").contains("--background-launch"))
    }

    func testBackgroundLaunchIsOmittedWhenNotRequested() {
        XCTAssertFalse(request(backgroundLaunch: false).arguments(cliVersion: "99.0.0")
            .contains("--background-launch"))
    }

    func testPageScriptNeedsItsReleaseAndAnExistingFile() throws {
        let script = scratch.appendingPathComponent("page.js")
        try "console.log(1)".write(to: script, atomically: true, encoding: .utf8)

        var advanced = AdvancedConversionSettings()
        advanced.pageScriptPath = script.path
        let req = request(advanced: advanced)

        XCTAssertFalse(req.arguments(cliVersion: "1.17.9").contains("--page-script"))
        let args = req.arguments(cliVersion: "1.18.0")
        guard let index = args.firstIndex(of: "--page-script") else {
            return XCTFail("the page script flag is missing")
        }
        XCTAssertEqual(args[index + 1], script.path)
    }

    func testPageScriptThatWasDeletedIsSkippedNotSent() {
        var advanced = AdvancedConversionSettings()
        advanced.pageScriptPath = scratch.appendingPathComponent("gone.js").path
        XCTAssertFalse(request(advanced: advanced).arguments(cliVersion: "1.18.0")
            .contains("--page-script"))
    }

    func testEmptyPageScriptPathIsSkipped() {
        var advanced = AdvancedConversionSettings()
        advanced.pageScriptPath = ""
        XCTAssertFalse(request(advanced: advanced).arguments(cliVersion: "1.18.0")
            .contains("--page-script"))
    }

    func testEveryAdvancedFlagIsLeftOutWhenTheEngineIsNotInstalled() throws {
        let script = scratch.appendingPathComponent("page.js")
        try "x".write(to: script, atomically: true, encoding: .utf8)
        var advanced = AdvancedConversionSettings()
        advanced.debugBuild = true
        advanced.overridePanelQuery = true
        advanced.panelQuery = "q"
        advanced.pageScriptPath = script.path
        let args = request(advanced: advanced, backgroundLaunch: true).arguments(cliVersion: nil)
        XCTAssertEqual(args, ["/src/Ext.crx", "--install", "--team", "auto", "--app-name", "Ext"])
    }

    func testAllFlagsTogetherKeepTheirOrder() throws {
        let script = scratch.appendingPathComponent("page.js")
        try "x".write(to: script, atomically: true, encoding: .utf8)
        var advanced = AdvancedConversionSettings()
        advanced.debugBuild = true
        advanced.overridePanelQuery = true
        advanced.panelQuery = "q"
        advanced.pageScriptPath = script.path
        let args = request(team: "TEAM", force: true, advanced: advanced, backgroundLaunch: true)
            .arguments(cliVersion: "1.18.0")
        XCTAssertEqual(args, [
            "/src/Ext.crx", "--install", "--team", "TEAM", "--app-name", "Ext",
            "--bundle-id", "com.agentduck.Ext", "--force",
            "--debug", "--panel-query", "q", "--page-script", script.path, "--background-launch",
        ])
    }

    // MARK: - Team and options

    func testTeamArgumentFallsBackToAutoForNilOrEmpty() {
        XCTAssertEqual(ConversionRequest.teamArgument(for: nil), "auto")
        XCTAssertEqual(ConversionRequest.teamArgument(for: ""), "auto")
        XCTAssertEqual(ConversionRequest.teamArgument(for: "ABCDE12345"), "ABCDE12345")
    }

    func testUseTeamWithNoIdLeavesDetectionToTheEngine() {
        var options = ConvertOptions()
        options.useTeam("ABCDE12345")
        XCTAssertEqual(options.team, "ABCDE12345")
        options.useTeam(nil)
        XCTAssertEqual(options.team, "auto")
    }

    func testOptionsBuildTheRequestAndSeededInputReplacesTheForm() {
        var options = ConvertOptions()
        options.inputPath = "/form/Ext.crx"
        options.appName = "Ext"
        options.force = true

        let formInput = options.request(backgroundLaunch: false)
        XCTAssertEqual(formInput.inputPath, "/form/Ext.crx")
        XCTAssertEqual(formInput.appName, "Ext")
        XCTAssertTrue(formInput.force)
        XCTAssertFalse(formInput.backgroundLaunch)

        let seeded = options.request(inputPath: "/seeded/Ext", backgroundLaunch: true)
        XCTAssertEqual(seeded.inputPath, "/seeded/Ext")
        XCTAssertTrue(seeded.backgroundLaunch)
    }

    // MARK: - Engine version comparison

    func testCLIAtLeastIsFalseWithoutAnInstalledEngine() {
        XCTAssertFalse(CLIRunner.cliAtLeast("1.0.0", version: nil))
    }

    func testCLIAtLeastIsInclusiveOfTheMinimum() {
        XCTAssertTrue(CLIRunner.cliAtLeast("1.18.0", version: "1.18.0"))
        XCTAssertTrue(CLIRunner.cliAtLeast("1.18.0", version: "1.18.1"))
        XCTAssertFalse(CLIRunner.cliAtLeast("1.18.0", version: "1.17.99"))
    }
}
