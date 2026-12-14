import XCTest
@testable import Vibeduck

/// The recent-extension panel of the main window: which record its dossier shows,
/// when the first-run checklist takes the list's place, and the record a finished
/// conversion hands on to the health monitor.
///
/// The panel is a SwiftUI view, so each rule is tested where it lives: the record
/// lookup on the history and the first-run decision on the view model. Both are
/// pure, and the view calls them on every pass, which is the point of moving them
/// out of the view's state.
@MainActor
final class RecentListTests: XCTestCase {
    private var base: URL!
    private var root: URL!
    private var sources: URL!
    private var suiteName: String!
    private var defaults: UserDefaults!
    private var history: ConversionHistory!

    override func setUpWithError() throws {
        try super.setUpWithError()
        base = FileManager.default.temporaryDirectory
            .appendingPathComponent("vibeduck-recent-tests-\(UUID().uuidString)", isDirectory: true)
        root = base.appendingPathComponent("Vibeduck", isDirectory: true)
        sources = root.appendingPathComponent("sources", isDirectory: true)
        try FileManager.default.createDirectory(at: sources, withIntermediateDirectories: true)
        suiteName = "vibeduck-recent-tests-\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        ExtensionUpdater.root = sources
        try FakeTrash.install(in: base.appendingPathComponent("trash", isDirectory: true))
        history = ConversionHistory(store: HistoryStore(root: root), defaults: defaults)
    }

    override func tearDownWithError() throws {
        history?.commitPendingRemoval()
        history = nil
        FakeTrash.restore()
        ExtensionUpdater.root = nil
        defaults.removePersistentDomain(forName: suiteName)
        try? FileManager.default.removeItem(at: base)
        try super.tearDownWithError()
    }

    // MARK: - The dossier follows the record it opened with

    /// A rebuild replaces the record in place, keeping its id. The sheet holds that id
    /// rather than the copy it opened with, so it shows the version the extension has
    /// now instead of the one it had when the sheet opened.
    func testTheDossierShowsTheRecordAsItIsNow() throws {
        let first = try add("Dark Reader", version: "4.7.1")

        let rebuilt = try add("Dark Reader", version: "4.8.0")

        XCTAssertEqual(rebuilt.id, first.id, "a rebuild keeps the record's id")
        let open = try XCTUnwrap(history.record(id: first.id))
        XCTAssertEqual(open.version, "4.8.0", "the sheet shows the version the record has now")
    }

    /// A record that leaves the list leaves the sheet with nothing to show, which is
    /// what closes it — the same rule Settings follows.
    func testTheDossierHasNothingToShowOnceTheRecordLeaves() throws {
        let record = try add("Dark Reader")

        history.remove(record)

        XCTAssertNil(history.record(id: record.id))
        XCTAssertNil(history.record(id: nil))
    }

    // MARK: - The first-run checklist

    /// Before the native list has been read it is empty because nothing has been
    /// looked at yet, not because nothing is installed. The checklist waits for that
    /// first read, so it never appears for a frame and gives way to the list.
    func testTheChecklistWaitsForTheNativeList() {
        XCTAssertFalse(ConverterViewModel.showsFirstRunChecklist(records: [],
                                                                 nativeExtensions: [],
                                                                 nativeLoaded: false,
                                                                 removalPending: false),
                       "an unread native list is not an empty install folder")
        XCTAssertTrue(ConverterViewModel.showsFirstRunChecklist(records: [],
                                                                nativeExtensions: [],
                                                                nativeLoaded: true,
                                                                removalPending: false))
    }

    /// After a removal the list really is empty, but the user did not just arrive:
    /// the undo panel is up and says what happened. The checklist would claim nothing
    /// has ever been converted, so it stays away.
    func testTheChecklistStaysAwayWhileARemovalWaits() {
        XCTAssertFalse(ConverterViewModel.showsFirstRunChecklist(records: [],
                                                                 nativeExtensions: [],
                                                                 nativeLoaded: true,
                                                                 removalPending: true),
                       "the list is empty because the user just took an extension off it")
    }

    /// Either kind of row keeps the checklist away: a converted record or a native
    /// host is what the list shows instead.
    func testARowOrANativeHostKeepsTheChecklistAway() throws {
        let record = try add("Dark Reader")
        XCTAssertFalse(ConverterViewModel.showsFirstRunChecklist(records: [record],
                                                                 nativeExtensions: [],
                                                                 nativeLoaded: true,
                                                                 removalPending: false))

        let native = NativeExtensionEntry(ExtensionRecovery.Found(
            name: "Passwords", appName: "Passwords",
            installedPath: "/Applications/Passwords.app",
            bundleID: "com.apple.Passwords", version: "1.0", date: Date(), origin: .native))
        XCTAssertFalse(ConverterViewModel.showsFirstRunChecklist(records: [],
                                                                 nativeExtensions: [native],
                                                                 nativeLoaded: true,
                                                                 removalPending: false))
    }

    // MARK: - The finished run clears the flag of its own record

    /// A conversion of a removed extension puts its app back, so the row must stop
    /// reading as gone at once. The record to clear is the one `add` returned; taking
    /// index 0 is only right while `add` inserts there, and clearing another row's
    /// flag would leave the rebuilt row reading as removed.
    func testAFinishedRunClearsTheFlagOfTheRecordItAdded() throws {
        let text = try sourceText("Sources/ConverterViewModel.swift")
        let run = try block(text, from: "let added = self.history.add(",
                            to: "self.recordStat(outcome: .ok,")

        XCTAssertTrue(run.contains("clearRemoved(added.id)"),
                      "the flag belongs to the record `add` stored")
        XCTAssertFalse(run.contains("records.first?.id"),
                       "index 0 is only right while `add` inserts there")
    }

    // MARK: - Helpers

    @discardableResult
    private func add(_ name: String, version: String? = nil) throws -> ConversionRecord {
        let source = try writeSource("\(name).crx")
        let app = try writeApp(name)
        return history.add(name: name, sourcePath: source, appName: name, installedPath: app,
                           build: SigningAccount.Build(adHoc: false), iconData: nil,
                           version: version)
    }

    private func writeApp(_ name: String) throws -> String {
        let folder = base.appendingPathComponent("Applications", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let app = folder.appendingPathComponent("\(name).app", isDirectory: true)
        try FileManager.default.createDirectory(at: app, withIntermediateDirectories: true)
        try Data("app".utf8).write(to: app.appendingPathComponent("Info.plist"))
        return app.path
    }

    private func writeSource(_ name: String) throws -> String {
        let folder = base.appendingPathComponent("incoming", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent(name)
        try Data("body".utf8).write(to: url)
        return url.path
    }

    /// Reads a source file from the repository root, for the guard on the caller.
    private func sourceText(_ relativePath: String) throws -> String {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent(relativePath)
        return try String(contentsOf: url, encoding: .utf8)
    }

    /// The slice of a source file between two markers, so a guard reads one region
    /// instead of the whole file.
    private func block(_ text: String, from start: String, to end: String) throws -> String {
        let lower = try XCTUnwrap(text.range(of: start), "missing marker: \(start)")
        let upper = try XCTUnwrap(text.range(of: end, range: lower.upperBound..<text.endIndex),
                                  "missing marker: \(end)")
        return String(text[lower.lowerBound..<upper.lowerBound])
    }
}
