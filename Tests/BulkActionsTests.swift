import XCTest
@testable import Vibeduck

/// Which records a bulk re-sign may touch. The list is built on the main thread
/// while the page draws, so what it leaves out decides whether a click reaches an
/// app this app did not build.
@MainActor
final class BulkActionsTests: XCTestCase {
    private var base: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        base = FileManager.default.temporaryDirectory
            .appendingPathComponent("vibeduck-bulk-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: base)
        try super.tearDownWithError()
    }

    /// A record whose app is on disk under one of this app's bundle ids is a
    /// re-sign target.
    func testAConvertedExtensionOnDiskIsATarget() throws {
        let app = try AppFixture.makeApp(in: base, name: "OneTab.app")

        XCTAssertEqual(BulkActions.resignTargets([record(name: "OneTab", path: app.path)]).map(\.name),
                       ["OneTab"])
    }

    /// Another developer's extension is on disk too, and has a PlugIns folder, so
    /// the old check picked it up and the run failed on their signature. It is not
    /// a target.
    func testAnotherDevelopersExtensionIsNotATarget() throws {
        let app = try AppFixture.makeApp(in: base, name: "TwoFactor.app",
                                         bundleID: "com.example.native.\(UUID().uuidString)")

        XCTAssertTrue(BulkActions.resignTargets([record(name: "TwoFactor", path: app.path)]).isEmpty)
    }

    /// A record whose app is gone is still not a target: there is nothing to sign.
    func testARecordWhoseAppIsGoneIsNotATarget() {
        let missing = base.appendingPathComponent("Gone.app").path

        XCTAssertTrue(BulkActions.resignTargets([record(name: "Gone", path: missing)]).isEmpty)
        XCTAssertTrue(BulkActions.resignTargets([record(name: "NoPath", path: nil)]).isEmpty)
    }

    /// One list, both kinds: only this app's extensions come back, in order.
    func testTheListKeepsOnlyThisAppsExtensions() throws {
        let converted = try AppFixture.makeApp(in: base, name: "OneTab.app")
        let native = try AppFixture.makeApp(in: base, name: "TwoFactor.app",
                                            bundleID: "com.example.native.\(UUID().uuidString)")

        let targets = BulkActions.resignTargets([
            record(name: "OneTab", path: converted.path),
            record(name: "TwoFactor", path: native.path),
            record(name: "VozNext", path: converted.path),
        ])

        XCTAssertEqual(targets.map(\.name), ["OneTab", "VozNext"])
    }

    /// The re-sign guard is pure logic, so a test pins which flows block it: a
    /// store rebuild installing over the same bundles blocks a re-sign exactly
    /// like a user conversion or a batch does — overlapping them can swap the
    /// pre-update app back over the freshly installed one.
    func testNoExternalFlowBlocksResignWhenAnyFlowRuns() {
        XCTAssertTrue(BulkActions.noExternalFlow(hasActiveAttempt: false, batchActive: false,
                                                 updatingExtensions: false))
        XCTAssertFalse(BulkActions.noExternalFlow(hasActiveAttempt: true, batchActive: false,
                                                  updatingExtensions: false))
        XCTAssertFalse(BulkActions.noExternalFlow(hasActiveAttempt: false, batchActive: true,
                                                  updatingExtensions: false))
        XCTAssertFalse(BulkActions.noExternalFlow(hasActiveAttempt: false, batchActive: false,
                                                  updatingExtensions: true))
    }

    /// The reverse direction of the re-sign race: while a re-sign is in flight it
    /// takes no engine lease, so a user conversion of the same record could swap
    /// the old bundle back over the new one — picking new input must be blocked.
    func testPickingNewInputIsBlockedWhileAResignRuns() {
        XCTAssertTrue(ConverterViewModel.canPickInput(
            hasActiveAttempt: false, batchActive: false, downloading: false,
            promptUp: false, resignInFlight: false))
        XCTAssertFalse(ConverterViewModel.canPickInput(
            hasActiveAttempt: false, batchActive: false, downloading: false,
            promptUp: false, resignInFlight: true))
    }

    private func record(name: String, path: String?) -> ConversionRecord {
        ConversionRecord(name: name, sourcePath: "/archive/\(name).crx", appName: name,
                         installedPath: path, date: Date())
    }
}
