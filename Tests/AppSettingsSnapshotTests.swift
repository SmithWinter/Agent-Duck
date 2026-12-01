import XCTest
@testable import Vibeduck

/// The settings file: what it writes, what it reads back, and the rule that a
/// file only changes the settings it actually carries.
final class AppSettingsSnapshotTests: XCTestCase {
    private var suite: String!
    private var folder: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        suite = "vibeduck-settings-snapshot-\(UUID().uuidString)"
        folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("vibeduck-settings-file-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        defaults().removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: folder)
        try super.tearDownWithError()
    }

    /// The defaults one suite reads and writes, so a test never touches the
    /// settings of the machine it runs on.
    private func defaults() -> UserDefaults {
        UserDefaults(suiteName: suite) ?? .standard
    }

    private func allKeys() -> [String] {
        [AppSettingsSnapshot.Key.appMode,
         AppSettingsSnapshot.Key.language,
         AppSettingsSnapshot.Key.signingSelection,
         AppSettingsSnapshot.Key.autoUpdate,
         AppSettingsSnapshot.Key.betaChannel,
         AppSettingsSnapshot.Key.adhocAcknowledged,
         AppSettingsSnapshot.Key.debugBuild,
         AppSettingsSnapshot.Key.overridePanelQuery,
         AppSettingsSnapshot.Key.panelQuery,
         AppSettingsSnapshot.Key.pageScriptPath]
    }

    // MARK: - Round trip

    func testEverySettingSurvivesTheFileAndLandsOnTheOtherMac() throws {
        let source = defaults()
        source.set("agent", forKey: AppSettingsSnapshot.Key.appMode)
        source.set(["vi"], forKey: AppSettingsSnapshot.Key.language)
        source.set("ABCDE12345", forKey: AppSettingsSnapshot.Key.signingSelection)
        source.set(true, forKey: AppSettingsSnapshot.Key.autoUpdate)
        source.set(true, forKey: AppSettingsSnapshot.Key.betaChannel)
        source.set(true, forKey: AppSettingsSnapshot.Key.adhocAcknowledged)
        source.set(true, forKey: AppSettingsSnapshot.Key.debugBuild)
        source.set(true, forKey: AppSettingsSnapshot.Key.overridePanelQuery)
        source.set("?view=sidebar", forKey: AppSettingsSnapshot.Key.panelQuery)
        source.set("/tmp/page.js", forKey: AppSettingsSnapshot.Key.pageScriptPath)

        let exported = AppSettingsSnapshot.capture(from: source)
        XCTAssertEqual(exported.count, 10)
        let read = try AppSettingsSnapshot.decode(exported.encoded())
        XCTAssertEqual(read, exported)

        let destination = try XCTUnwrap(UserDefaults(suiteName: "\(suite!)-destination"))
        defer { destination.removePersistentDomain(forName: "\(suite!)-destination") }
        XCTAssertEqual(Set(read.apply(to: destination)), Set(allKeys()))
        XCTAssertEqual(AppSettingsSnapshot.capture(from: destination), exported)
    }

    func testWritingAndReadingAFileRoundTrips() throws {
        let url = folder.appendingPathComponent("Agent Duck settings.json")
        let snapshot = AppSettingsSnapshot(appMode: "agent", language: "vi",
                                           autoUpdate: true, panelQuery: "?view=sidebar")

        try snapshot.write(to: url)

        XCTAssertEqual(try AppSettingsSnapshot.read(from: url), snapshot)
    }

    func testAFileThatIsNotThereOrNotASettingsFileIsRefused() throws {
        XCTAssertThrowsError(try AppSettingsSnapshot.read(from: folder.appendingPathComponent("absent.json")))
        // A directory is not a file the app can read.
        XCTAssertThrowsError(try AppSettingsSnapshot.read(from: folder))

        let wrong = folder.appendingPathComponent("other.json")
        try Data(#"{"appMode": 3}"#.utf8).write(to: wrong)
        XCTAssertThrowsError(try AppSettingsSnapshot.read(from: wrong)) { error in
            guard case AppSettingsSnapshot.Failure.notASnapshot = error else {
                return XCTFail("a wrong value should read as not a settings file, got \(error)")
            }
        }
    }

    // MARK: - Version rule

    func testAFileFromANewerBuildIsRefusedWhole() throws {
        let data = Data(#"{"version": 99, "appMode": "agent"}"#.utf8)

        XCTAssertThrowsError(try AppSettingsSnapshot.decode(data)) { error in
            guard case let AppSettingsSnapshot.Failure.newerVersion(version) = error else {
                return XCTFail("expected a version refusal, got \(error)")
            }
            XCTAssertEqual(version, 99)
        }
    }

    func testAFileThatNamesNoVersionIsReadAtThisBuildsVersion() throws {
        let snapshot = try AppSettingsSnapshot.decode(Data(#"{"appMode": "agent"}"#.utf8))

        XCTAssertEqual(snapshot.version, AppSettingsSnapshot.currentVersion)
        XCTAssertEqual(snapshot.appMode, "agent")
    }

    func testAKeyThisBuildDoesNotKnowIsIgnored() throws {
        let snapshot = try AppSettingsSnapshot.decode(
            Data(#"{"version": 1, "fromTheFuture": true, "autoUpdate": true}"#.utf8))

        XCTAssertEqual(snapshot.autoUpdate, true)
        XCTAssertEqual(snapshot.count, 1, "the unknown key is not a setting")
    }

    // MARK: - Partial files

    func testAPartialFileChangesOnlyWhatItCarries() throws {
        let destination = defaults()
        destination.set("agent", forKey: AppSettingsSnapshot.Key.appMode)
        destination.set(true, forKey: AppSettingsSnapshot.Key.betaChannel)
        destination.set("?a=1", forKey: AppSettingsSnapshot.Key.panelQuery)

        let snapshot = try AppSettingsSnapshot.decode(Data(#"{"version": 1, "panelQuery": "?b=2"}"#.utf8))
        XCTAssertEqual(snapshot.apply(to: destination), [AppSettingsSnapshot.Key.panelQuery])

        XCTAssertEqual(destination.string(forKey: AppSettingsSnapshot.Key.panelQuery), "?b=2")
        XCTAssertEqual(destination.string(forKey: AppSettingsSnapshot.Key.appMode), "agent")
        XCTAssertEqual(destination.bool(forKey: AppSettingsSnapshot.Key.betaChannel), true)
    }

    func testAFileThatChangesNothingReportsNothing() throws {
        let destination = defaults()
        destination.set("agent", forKey: AppSettingsSnapshot.Key.appMode)
        let snapshot = AppSettingsSnapshot.capture(from: destination)

        XCTAssertEqual(snapshot.apply(to: destination), [],
                       "an import of the settings already in place has nothing to say")
        XCTAssertEqual(snapshot.apply(to: destination), [], "and stays that way")
    }

    func testALanguageThisAppDoesNotShipIsNotWritten() throws {
        let destination = defaults()
        destination.set(["vi"], forKey: AppSettingsSnapshot.Key.language)

        let snapshot = AppSettingsSnapshot(language: "de")

        XCTAssertEqual(snapshot.apply(to: destination), [])
        XCTAssertEqual(destination.stringArray(forKey: AppSettingsSnapshot.Key.language), ["vi"])
    }

    // MARK: - Language

    func testTheMachinesOwnLanguageListIsNotExportedAsAChoice() {
        let source = defaults()
        // What macOS puts in the app's domain when the app never picked one.
        source.set(["en-VN"], forKey: AppSettingsSnapshot.Key.language)

        XCTAssertNil(AppSettingsSnapshot.capture(from: source).language)
    }

    func testAPickedLanguageIsExported() {
        let source = defaults()
        source.set(["vi"], forKey: AppSettingsSnapshot.Key.language)

        XCTAssertEqual(AppSettingsSnapshot.capture(from: source).language, "vi")
    }
}
