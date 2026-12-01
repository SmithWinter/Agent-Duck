import XCTest
@testable import Vibeduck

/// What the delivered card can say about a carry-over: one entry per key the
/// extension will find restored, and the ones the browser held that could not be
/// carried, with the reason each stayed behind.
@MainActor
final class SettingsCarryReportTests: XCTestCase {
    private var base: URL!
    private var seeded: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        base = FileManager.default.temporaryDirectory
            .appendingPathComponent("vibeduck-carry-report-\(UUID().uuidString)", isDirectory: true)
        seeded = base.appendingPathComponent("seeded", isDirectory: true)
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: base)
        try super.tearDownWithError()
    }

    func testAKeyKeptInBothAreasIsOneSetting() {
        let snapshot = ExtensionStorageSnapshot(local: ["theme": "\"dark\"", "size": "3"],
                                                sync: ["size": "3", "alpha": "true"])

        XCTAssertEqual(SettingsCarryOver.orderedKeys(of: snapshot),
                       ["size", "theme", "alpha"],
                       "local first, each key once")
    }

    func testTheReportListsWhatCameAlongAndWhatStayedBehind() throws {
        let dropped = ExtensionStorageSnapshot.Dropped(key: "blob", area: .local, reason: .notJSON)
        let snapshot = ExtensionStorageSnapshot(local: ["theme": "\"dark\""],
                                                sync: ["size": "3"],
                                                dropped: [dropped])

        let outcome = SettingsCarryOver.seed(source: try makeExtension(), snapshot: snapshot,
                                             name: "Carried", browserName: "Chrome",
                                             seededRoot: seeded)
        let report = try XCTUnwrap(outcome.report)

        XCTAssertEqual(report.kept, ["theme", "size"])
        XCTAssertEqual(report.dropped, [dropped])
        XCTAssertFalse(report.overCap)
        XCTAssertFalse(report.isEmpty)
    }

    func testASnapshotOverTheCapReportsNoKeysAndSaysWhy() throws {
        let held = ExtensionStorageSnapshot.Dropped(key: "blob", area: .local, reason: .notJSON)
        let big = ExtensionStorageSnapshot(local: ["blob": String(repeating: "x", count: 6 * 1024 * 1024)],
                                           sync: [:], dropped: [held])

        let outcome = SettingsCarryOver.seed(source: try makeExtension(), snapshot: big,
                                             name: "Big", browserName: "Chrome", seededRoot: seeded)
        let report = try XCTUnwrap(outcome.report)

        XCTAssertTrue(report.overCap)
        XCTAssertEqual(report.kept, [])
        XCTAssertEqual(report.dropped, [held], "the reason the card shows is the whole set")
        XCTAssertFalse(report.isEmpty)
    }

    func testAReportWithNothingInItSaysNothing() {
        XCTAssertTrue(SettingsCarryReport().isEmpty)
        XCTAssertFalse(SettingsCarryReport(kept: ["theme"]).isEmpty)
        XCTAssertFalse(SettingsCarryReport(dropped: [.init(key: "blob", area: .sync, reason: .unreadableValue)]).isEmpty)
        XCTAssertFalse(SettingsCarryReport(overCap: true).isEmpty)
    }

    /// A minimal unpacked extension, the kind a Chrome store download unpacks to.
    private func makeExtension() throws -> URL {
        let ext = base.appendingPathComponent("ext-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: ext, withIntermediateDirectories: true)
        try #"{"manifest_version": 3, "name": "Ext", "version": "1.0", "background": {"service_worker": "sw.js"}}"#
            .write(to: ext.appendingPathComponent("manifest.json"), atomically: true, encoding: .utf8)
        try "console.log('ready');".write(to: ext.appendingPathComponent("sw.js"), atomically: true, encoding: .utf8)
        return ext
    }
}
