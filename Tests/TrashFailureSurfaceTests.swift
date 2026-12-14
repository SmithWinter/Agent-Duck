import XCTest
@testable import Vibeduck

/// Covers the surface for a removal whose app stayed on disk: the app is recorded
/// only when it is really still there, the banner is offered in both windows, the
/// retry and dismiss actions behave, and the warning clears itself once the app
/// leaves the disk.
///
/// The tests drive the undo window directly, so none of them waits for the real
/// clock. Every test owns its temporary folders, its UserDefaults suite and the
/// fake Trash, so the user's data is never touched.
@MainActor
final class TrashFailureSurfaceTests: XCTestCase {
    private var base: URL!
    private var root: URL!
    private var sources: URL!
    private var trash: URL!
    private var suiteName: String!
    private var defaults: UserDefaults!
    private var history: ConversionHistory!

    override func setUpWithError() throws {
        try super.setUpWithError()
        base = FileManager.default.temporaryDirectory
            .appendingPathComponent("vibeduck-trash-tests-\(UUID().uuidString)", isDirectory: true)
        root = base.appendingPathComponent("Vibeduck", isDirectory: true)
        sources = root.appendingPathComponent("sources", isDirectory: true)
        try FileManager.default.createDirectory(at: sources, withIntermediateDirectories: true)
        trash = base.appendingPathComponent("trash", isDirectory: true)
        suiteName = "vibeduck-trash-tests-\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        ExtensionUpdater.root = sources
        try FakeTrash.install(in: trash)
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

    // MARK: - Only an app that is still on disk is reported

    func testAFailedTrashOnAnAppStillOnDiskIsRecorded() throws {
        let record = try add("Dark Reader")
        let app = try XCTUnwrap(record.installedPath)
        // A volume without a Trash: the move cannot happen.
        FakeTrash.failure = CocoaError(.fileWriteNoPermission)

        history.remove(record)
        XCTAssertTrue(history.commitPendingRemoval())

        XCTAssertTrue(FileManager.default.fileExists(atPath: app))
        XCTAssertEqual(history.untrashedApps.count, 1)
        let entry = try XCTUnwrap(history.untrashedApps.first)
        XCTAssertEqual(entry.name, "Dark Reader")
        XCTAssertEqual(entry.path, standardized(app))
        XCTAssertFalse(entry.dismissed)
        XCTAssertEqual(history.visibleUntrashedApps.map(\.id), [entry.id])
    }

    func testAFailedTrashOnAnAppAlreadyGoneIsNotReported() throws {
        let record = try add("Dark Reader")
        let app = try XCTUnwrap(record.installedPath)
        // The user dragged the app to the Trash in Finder first, so the move fails
        // on a file that is no longer there: that is the expected end of a removal,
        // not a warning.
        try FileManager.default.removeItem(atPath: app)
        FakeTrash.failure = CocoaError(.fileNoSuchFile)

        history.remove(record)
        XCTAssertTrue(history.commitPendingRemoval())

        XCTAssertTrue(history.untrashedApps.isEmpty)
        XCTAssertTrue(history.visibleUntrashedApps.isEmpty)
    }

    // MARK: - Retry

    func testRetryClearsTheEntryWhenTheMoveWorks() throws {
        let record = try add("Dark Reader")
        let app = try XCTUnwrap(record.installedPath)
        FakeTrash.failure = CocoaError(.fileWriteNoPermission)
        history.remove(record)
        history.commitPendingRemoval()
        XCTAssertEqual(history.untrashedApps.count, 1)

        FakeTrash.failure = nil
        XCTAssertEqual(history.retryTrash(), 0)

        XCTAssertTrue(history.untrashedApps.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: app))
        XCTAssertFalse(history.isUntrashedApp(app))
    }

    func testRetryKeepsTheEntryWhenTheMoveStillFails() throws {
        let record = try add("Dark Reader")
        let app = try XCTUnwrap(record.installedPath)
        FakeTrash.failure = CocoaError(.fileWriteNoPermission)
        history.remove(record)
        history.commitPendingRemoval()

        XCTAssertEqual(history.retryTrash(), 1)

        XCTAssertEqual(history.untrashedApps.count, 1)
        XCTAssertTrue(FileManager.default.fileExists(atPath: app))
    }

    // MARK: - The retry says what it did

    /// The banner leaves the screen on a pass that clears the rest, so the spoken
    /// confirmation is the only word a VoiceOver user gets on whether the retry
    /// worked. The sentence is built, not drawn, so the test needs no banner.
    func testARetryThatClearsTheRestAnnouncesTheApps() {
        let cleared = [UntrashedApp(name: "Dark Reader", path: "/Applications/Dark Reader.app")]
        for mode in [AppMode.standard, AppMode.agent] {
            let text = TrashFailureBanner.retryAnnouncement(cleared: cleared, remaining: [], mode: mode)
            XCTAssertEqual(text, Vibeduck.copy("settings.extensions.trash_failed.retried_one", mode: mode,
                                               args: [NSString(string: "Dark Reader")]))
        }
    }

    func testARetryThatClearsSeveralAppsCountsThem() {
        let cleared = [UntrashedApp(name: "Dark Reader", path: "/Applications/Dark Reader.app"),
                       UntrashedApp(name: "Refined GitHub", path: "/Applications/Refined GitHub.app")]
        let text = TrashFailureBanner.retryAnnouncement(cleared: cleared, remaining: [], mode: .standard)
        XCTAssertEqual(text, Vibeduck.copy("settings.extensions.trash_failed.retried_many",
                                           mode: .standard, args: [2]))
    }

    /// The failed branch is unchanged: the warning is replayed with the names the
    /// retry returned, never with the confirmation.
    func testARetryThatLeavesAnAppBehindReplaysTheWarning() {
        let remaining = [UntrashedApp(name: "Dark Reader", path: "/Applications/Dark Reader.app")]
        for mode in [AppMode.standard, AppMode.agent] {
            let text = TrashFailureBanner.retryAnnouncement(cleared: [], remaining: remaining, mode: mode)
            XCTAssertEqual(text, Vibeduck.copy("settings.extensions.trash_failed.title_one", mode: mode,
                                               args: [NSString(string: "Dark Reader")]))
            XCTAssertFalse(text.contains(Vibeduck.copy("settings.extensions.trash_failed.retried_one",
                                                       mode: mode, args: [NSString(string: "Dark Reader")])),
                           "a pass that failed must not claim it cleared anything")
        }
    }

    func testARetryWithNothingOnEitherSideSaysNothing() {
        for mode in [AppMode.standard, AppMode.agent] {
            XCTAssertEqual(TrashFailureBanner.retryAnnouncement(cleared: [], remaining: [], mode: mode), "")
        }
    }

    // MARK: - Dismiss

    func testDismissHidesTheWarningWithoutLettingRecoveryAdoptTheApp() async throws {
        let record = try addConverted("Dark Reader")
        let app = try XCTUnwrap(record.installedPath)
        let folder = URL(fileURLWithPath: app).deletingLastPathComponent()
        FakeTrash.failure = CocoaError(.fileWriteNoPermission)
        history.remove(record)
        history.commitPendingRemoval()
        XCTAssertTrue(history.isUntrashedApp(app))

        history.dismissUntrashedAlerts()

        // The banner is gone, but the app is still the removal's: the recovery scan
        // must not put the extension back on the list.
        XCTAssertTrue(history.visibleUntrashedApps.isEmpty)
        XCTAssertEqual(history.untrashedApps.count, 1)
        XCTAssertTrue(history.isUntrashedApp(app))
        let added = await ExtensionRecovery.run(history: history, folders: [folder])
        XCTAssertEqual(added, 0, "a dismissed warning still means the user let the app go")
        XCTAssertTrue(history.records.isEmpty)
    }

    // MARK: - The state clears itself

    func testPruneDropsTheEntryOnceTheAppLeavesTheDisk() throws {
        let record = try add("Dark Reader")
        let app = try XCTUnwrap(record.installedPath)
        FakeTrash.failure = CocoaError(.fileWriteNoPermission)
        history.remove(record)
        history.commitPendingRemoval()
        XCTAssertEqual(history.untrashedApps.count, 1)

        try FileManager.default.removeItem(atPath: app)
        history.pruneUntrashedApps()

        XCTAssertTrue(history.untrashedApps.isEmpty)
        XCTAssertFalse(history.isUntrashedApp(app))
    }

    func testANewLaunchDropsAnEntryWhoseAppIsGone() throws {
        let record = try add("Dark Reader")
        let app = try XCTUnwrap(record.installedPath)
        FakeTrash.failure = CocoaError(.fileWriteNoPermission)
        history.remove(record)
        history.commitPendingRemoval()
        XCTAssertEqual(history.untrashedApps.count, 1)

        // The user emptied the Trash while the app was closed.
        try FileManager.default.removeItem(atPath: app)
        let reopened = ConversionHistory(store: HistoryStore(root: root), defaults: defaults)

        XCTAssertTrue(reopened.untrashedApps.isEmpty)
    }

    /// An app on an external volume looks gone the moment the volume is unplugged.
    /// Dropping the marker then would let the scan adopt the app back as a fresh
    /// record when the volume returns — undoing a removal the user asked for — so the
    /// marker stays until the volume is there and the app is really gone.
    func testPruneKeepsTheMarkerWhileItsVolumeIsAway() throws {
        let volumes = base.appendingPathComponent("Volumes", isDirectory: true)
        try FileManager.default.createDirectory(at: volumes, withIntermediateDirectories: true)
        let app = volumes.appendingPathComponent("External/Dark Reader.app").path
        // The marker as a launch would find it: the app was there when the removal
        // failed, and the volume has been away since.
        defaults.set(try JSONEncoder().encode([UntrashedApp(name: "Dark Reader", path: app)]),
                     forKey: "history.untrashedApps")

        let launched = ConversionHistory(store: HistoryStore(root: root), defaults: defaults,
                                        volumesRoot: volumes.path)
        XCTAssertEqual(launched.untrashedApps.map(\.name), ["Dark Reader"],
                       "a volume that is not mounted has not taken its app off the disk")
        launched.pruneUntrashedApps()
        XCTAssertEqual(launched.untrashedApps.count, 1)

        // The volume comes back with something on it, and the app is not among it.
        let external = volumes.appendingPathComponent("External", isDirectory: true)
        try FileManager.default.createDirectory(at: external, withIntermediateDirectories: true)
        try Data("volume".utf8).write(to: external.appendingPathComponent(".VolumeIcon.icns"))
        launched.pruneUntrashedApps()
        XCTAssertTrue(launched.untrashedApps.isEmpty)
        XCTAssertFalse(launched.isUntrashedApp(app))
    }

    /// A mount point left behind by an unclean unmount is an empty folder named after
    /// the volume. It holds no volume, so it says nothing about the app inside it.
    func testADeadMountPointKeepsTheMarker() throws {
        let volumes = base.appendingPathComponent("Volumes", isDirectory: true)
        try FileManager.default.createDirectory(
            at: volumes.appendingPathComponent("External", isDirectory: true),
            withIntermediateDirectories: true)
        let app = volumes.appendingPathComponent("External/Dark Reader.app").path
        defaults.set(try JSONEncoder().encode([UntrashedApp(name: "Dark Reader", path: app)]),
                     forKey: "history.untrashedApps")

        let launched = ConversionHistory(store: HistoryStore(root: root), defaults: defaults,
                                        volumesRoot: volumes.path)
        launched.pruneUntrashedApps()

        XCTAssertEqual(launched.untrashedApps.count, 1)
        XCTAssertTrue(launched.isUntrashedApp(app))
    }

    // MARK: - The old stored shape still loads

    func testTheSavedPathListIsReadBackWithAName() throws {
        let app = try writeApp("Legacy Reader")
        // Wave 9 stored bare paths under the same key.
        defaults.set([app], forKey: "history.untrashedApps")

        let reopened = ConversionHistory(store: HistoryStore(root: root), defaults: defaults)

        XCTAssertEqual(reopened.untrashedApps.map(\.name), ["Legacy Reader"])
        XCTAssertEqual(reopened.untrashedApps.map(\.path), [standardized(app)])
        XCTAssertFalse(reopened.untrashedApps[0].dismissed)
    }

    // MARK: - The folders stay watched with no record left

    func testTheWatcherCoversTheFoldersOfAppsLeftBehind() throws {
        let app = try writeApp("Dark Reader")
        let folder = URL(fileURLWithPath: app).deletingLastPathComponent()

        let watched = ExtensionHealthMonitor.watchedFolders(
            for: [],
            untrashed: [UntrashedApp(name: "Dark Reader", path: app)])

        XCTAssertTrue(watched.contains(folder.resolvingSymlinksInPath().standardizedFileURL.path),
                      "the folder of an app a removal left behind must stay watched")
    }

    func testTheTrashNotificationOpensTheExtensionsPage() {
        XCTAssertEqual(HealthNotifications.page(for: HealthNotifications.trashFailedID), .extensions)
    }

    // MARK: - The banner is placed where a failed removal can still be seen

    func testTheBannerSitsOutsideTheExtensionListInSettings() throws {
        let text = try sourceText("Sources/SettingsView.swift")
        let page = try block(text, from: "private var extensionsPage", to: "/// The bundled Safari extension")
        let banner = try XCTUnwrap(page.range(of: "TrashFailureBanner("),
                                   "Settings must show the trash-failure banner")
        let list = try XCTUnwrap(page.range(of: "extensionsCard"),
                                 "the list card must still exist")
        XCTAssertLessThan(banner.lowerBound, list.lowerBound,
                          "the banner belongs outside the list card, which a failed removal can empty")
    }

    func testTheBannerSitsAboveTheFirstRunChecklistInTheMainWindow() throws {
        let text = try sourceText("Sources/UserModeView.swift")
        let banner = try XCTUnwrap(text.range(of: "TrashFailureBanner("),
                                   "the main window must show the trash-failure banner")
        // The first-run branch follows the banner, so removing the last extension
        // from this window still leaves the warning on screen.
        _ = try XCTUnwrap(text.range(of: "if history.records.isEmpty && vm.nativeExtensions.isEmpty",
                                     range: banner.upperBound..<text.endIndex),
                          "the first-run branch must come after the banner")
    }

    // MARK: - Helpers

    @discardableResult
    private func add(_ name: String) throws -> ConversionRecord {
        let source = try writeSource("\(name).crx")
        let app = try writeApp(name)
        history.add(name: name, sourcePath: source, appName: name, installedPath: app,
                    build: SigningAccount.Build(adHoc: false), iconData: nil)
        return try XCTUnwrap(history.records.first)
    }

    /// A record whose .app is a bundle the recovery scan reads, so the adoption
    /// test runs against the same app a conversion would leave.
    @discardableResult
    private func addConverted(_ name: String) throws -> ConversionRecord {
        let source = try writeSource("\(name).crx")
        let app = try writeConvertedApp(name)
        history.add(name: name, sourcePath: source, appName: name, installedPath: app,
                    build: SigningAccount.Build(adHoc: false), iconData: nil)
        return try XCTUnwrap(history.records.first)
    }

    private func writeApp(_ name: String) throws -> String {
        let folder = base.appendingPathComponent("Applications", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let app = folder.appendingPathComponent("\(name).app", isDirectory: true)
        try FileManager.default.createDirectory(at: app, withIntermediateDirectories: true)
        try Data("app".utf8).write(to: app.appendingPathComponent("Info.plist"))
        return app.path
    }

    private func writeConvertedApp(_ name: String) throws -> String {
        let app = try writeApp(name)
        let contents = URL(fileURLWithPath: app).appendingPathComponent("Contents", isDirectory: true)
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        let bundleID = ConversionRequest.bundleID(for: name)
        let info: [String: Any] = ["CFBundleIdentifier": bundleID, "CFBundleDisplayName": name]
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            .write(to: contents.appendingPathComponent("Info.plist"))
        let appex = contents.appendingPathComponent("PlugIns/\(name) Extension.appex/Contents",
                                                    isDirectory: true)
        try FileManager.default.createDirectory(at: appex, withIntermediateDirectories: true)
        let appexInfo: [String: Any] = [
            "CFBundleIdentifier": "\(bundleID).Extension",
            "NSExtension": ["NSExtensionPointIdentifier": "com.apple.Safari.web-extension"],
        ]
        try PropertyListSerialization.data(fromPropertyList: appexInfo, format: .xml, options: 0)
            .write(to: appex.appendingPathComponent("Info.plist"))
        return app
    }

    private func writeSource(_ name: String) throws -> String {
        let folder = base.appendingPathComponent("incoming", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent(name)
        try Data("body".utf8).write(to: url)
        return url.path
    }

    /// The history stores one spelling of a path; the temporary folder may be
    /// reached through a symlink, so the comparison goes through the same steps.
    private func standardized(_ path: String) -> String {
        URL(fileURLWithPath: path).resolvingSymlinksInPath().standardizedFileURL.path
            .decomposedStringWithCanonicalMapping
    }

    /// Reads a source file from the repository root, for the placement guards.
    private func sourceText(_ relativePath: String) throws -> String {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent(relativePath)
        return try String(contentsOf: url, encoding: .utf8)
    }

    /// The slice of a source file between two markers, so a guard reads one
    /// function instead of the whole file.
    private func block(_ text: String, from start: String, to end: String) throws -> String {
        let lower = try XCTUnwrap(text.range(of: start), "missing marker: \(start)")
        let upper = try XCTUnwrap(text.range(of: end, range: lower.upperBound..<text.endIndex),
                                  "missing marker: \(end)")
        return String(text[lower.lowerBound..<upper.lowerBound])
    }
}
