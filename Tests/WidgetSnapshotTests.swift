import XCTest
@testable import Vibeduck

/// The snapshot the widget reads: what the app writes into the app group, what a
/// missing or half-written file reads back as, and the launch refresh that must not
/// rewrite the last run.
final class WidgetSnapshotTests: XCTestCase {
    private var folder: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("vibeduck-widget-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let folder { try? FileManager.default.removeItem(at: folder) }
        try super.tearDownWithError()
    }

    /// A store in a temporary folder, so no test touches the real container.
    private func store() -> WidgetSnapshotStore {
        WidgetSnapshotStore(directory: folder)
    }

    private func snapshot(_ status: WidgetSnapshot.Status = .done,
                          name: String = "Dark Reader",
                          at date: Date = Date(timeIntervalSince1970: 1_800_000_000),
                          total: Int = 12) -> WidgetSnapshot {
        WidgetSnapshot(lastRun: .init(name: name, status: status, finishedAt: date),
                       totalCount: total)
    }

    // MARK: - Round trip

    func testSnapshotSurvivesTheFileAndKeepsEveryField() {
        let written = snapshot(.failed, name: "uBlock Origin", total: 3)
        store().write(written)

        XCTAssertEqual(store().read(), written)
    }

    func testTheLastWriteWins() {
        let directory = self.folder!
        let first = snapshot(.done, name: "First", total: 1)
        let second = snapshot(.failed, name: "Second", total: 2)
        WidgetSnapshotStore(directory: directory).write(first)
        WidgetSnapshotStore(directory: directory).write(second)

        XCTAssertEqual(WidgetSnapshotStore(directory: directory).read(), second)
    }

    func testNoSnapshotYetReadsAsNil() {
        XCTAssertNil(store().read(), "a widget added before any run must find nothing, not fail")
    }

    func testAHalfWrittenFileReadsAsNil() throws {
        try Data("{ not json".utf8).write(to: store().fileURL)

        XCTAssertNil(store().read())
    }

    func testAFileOfTheWrongShapeReadsAsNil() throws {
        try Data(#"{"lastRun": "Dark Reader"}"#.utf8).write(to: store().fileURL)

        XCTAssertNil(store().read())
    }

    // MARK: - Injected container

    func testTwoContainersDoNotSeeEachOther() throws {
        let other = folder.appendingPathComponent("other", isDirectory: true)
        try FileManager.default.createDirectory(at: other, withIntermediateDirectories: true)
        WidgetSnapshotStore(directory: folder).write(snapshot(.done, name: "Mine"))

        XCTAssertNil(WidgetSnapshotStore(directory: other).read())
        XCTAssertEqual(WidgetSnapshotStore(directory: folder).read()?.lastRun?.name, "Mine")
    }

    func testWriteCreatesTheContainerFolderWhenItIsMissing() {
        let missing = folder.appendingPathComponent("not-created-yet", isDirectory: true)
        let store = WidgetSnapshotStore(directory: missing)
        let written = snapshot()

        store.write(written)

        XCTAssertTrue(FileManager.default.fileExists(atPath: missing.path))
        XCTAssertEqual(store.read(), written)
    }

    // MARK: - Where the app writes and the widget reads

    func testTheWidgetBundleIDIsTheAppsPlusOneSegment() {
        XCTAssertEqual(WidgetSnapshotStore.widgetBundleID(forAppBundleID: "com.smithwinter.agentduck"),
                       "com.smithwinter.agentduck.widget")
        // The Dev build's widget is a Dev id too, so it reads its own container
        // and never the release build's conversions.
        XCTAssertEqual(WidgetSnapshotStore.widgetBundleID(forAppBundleID: "com.smithwinter.agentduck.dev"),
                       "com.smithwinter.agentduck.dev.widget")
        XCTAssertNil(WidgetSnapshotStore.widgetBundleID(forAppBundleID: nil))
        XCTAssertNil(WidgetSnapshotStore.widgetBundleID(forAppBundleID: ""))
    }

    func testTheAppWritesIntoTheWidgetsOwnContainer() throws {
        let home = folder.appendingPathComponent("home", isDirectory: true)
        let data = home
            .appendingPathComponent("Library/Containers", isDirectory: true)
            .appendingPathComponent("com.smithwinter.agentduck.widget", isDirectory: true)
            .appendingPathComponent("Data", isDirectory: true)
        try FileManager.default.createDirectory(at: data, withIntermediateDirectories: true)

        let store = try XCTUnwrap(WidgetSnapshotStore.forWidget(ofApp: "com.smithwinter.agentduck", home: home))

        XCTAssertEqual(store.directory.lastPathComponent, "Application Support")
        XCTAssertEqual(store.directory.deletingLastPathComponent().lastPathComponent, "Library")
        XCTAssertEqual(store.directory.deletingLastPathComponent().deletingLastPathComponent(),
                       data)
        let written = snapshot(.done, name: "Dark Reader")
        store.write(written)
        XCTAssertEqual(store.read(), written)
    }

    func testNoWidgetContainerMeansNowhereToWriteYet() {
        let home = folder.appendingPathComponent("home-without-container", isDirectory: true)

        XCTAssertNil(WidgetSnapshotStore.forWidget(ofApp: "com.smithwinter.agentduck", home: home),
                     "the container is the system's to create, so the app must not invent one")
    }

    func testTheDevBuildWritesIntoTheDevWidgetsContainer() throws {
        let home = folder.appendingPathComponent("home-dev", isDirectory: true)
        let data = home
            .appendingPathComponent("Library/Containers", isDirectory: true)
            .appendingPathComponent("com.smithwinter.agentduck.dev.widget", isDirectory: true)
            .appendingPathComponent("Data", isDirectory: true)
        try FileManager.default.createDirectory(at: data, withIntermediateDirectories: true)

        let store = try XCTUnwrap(WidgetSnapshotStore.forWidget(ofApp: "com.smithwinter.agentduck.dev",
                                                                home: home))

        XCTAssertTrue(store.directory.path.hasPrefix(data.path + "/"),
                      "the Dev snapshot must land in the Dev widget's container")
        XCTAssertNil(WidgetSnapshotStore.forWidget(ofApp: "com.smithwinter.agentduck", home: home))
    }

    func testTheWidgetReadsItsOwnApplicationSupportFolder() {
        let store = WidgetSnapshotStore.current()

        XCTAssertNotNil(store, "a sandboxed extension always has an Application Support folder")
        XCTAssertEqual(store?.fileURL.lastPathComponent, WidgetSnapshotStore.fileName)
    }

    // MARK: - The launch refresh

    func testLaunchRefreshKeepsTheLastRunItAlreadyHad() {
        let previous = snapshot(.failed, name: "Broken One", total: 4)

        let refreshed = WidgetSnapshot.refreshed(previous: previous,
                                                 newestName: "Some Older Build",
                                                 newestDate: Date(timeIntervalSince1970: 1_700_000_000),
                                                 totalCount: 5)

        XCTAssertEqual(refreshed.lastRun, previous.lastRun,
                       "a restart must not turn a failed run into a delivered one")
        XCTAssertEqual(refreshed.totalCount, 5, "the count comes from the history, so it moves")
    }

    func testFirstLaunchRefreshFallsBackToTheNewestRecord() {
        let newest = Date(timeIntervalSince1970: 1_700_000_000)

        let refreshed = WidgetSnapshot.refreshed(previous: nil,
                                                 newestName: "Dark Reader",
                                                 newestDate: newest,
                                                 totalCount: 2)

        XCTAssertEqual(refreshed.lastRun,
                       .init(name: "Dark Reader", status: .done, finishedAt: newest))
    }

    func testRefreshWithNoHistoryAndNoSnapshotStaysEmpty() {
        let refreshed = WidgetSnapshot.refreshed(previous: nil,
                                                 newestName: nil,
                                                 newestDate: nil,
                                                 totalCount: 0)

        XCTAssertNil(refreshed.lastRun)
        XCTAssertEqual(refreshed.totalCount, 0)
    }

    // MARK: - What the timeline entry draws

    func testReadBackSnapshotCarriesTheEntryFields() {
        let finished = Date(timeIntervalSince1970: 1_800_000_000)
        store().write(snapshot(.failed, name: "Broken One", at: finished, total: 7))

        // The widget's entry is the snapshot it reads, so these are the fields the
        // small and medium views draw.
        let entry = store().read()

        XCTAssertEqual(entry?.lastRun?.name, "Broken One")
        XCTAssertEqual(entry?.lastRun?.status, .failed)
        XCTAssertEqual(entry?.lastRun?.finishedAt, finished)
        XCTAssertEqual(entry?.totalCount, 7)
    }

    func testStatusRawValuesSurviveTheFile() {
        for status in [WidgetSnapshot.Status.done, .failed] {
            store().write(snapshot(status))
            XCTAssertEqual(store().read()?.lastRun?.status, status)
            XCTAssertEqual(store().read()?.lastRun?.status.rawValue, status.rawValue)
        }
    }
}
