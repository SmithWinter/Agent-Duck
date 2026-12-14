import XCTest
@testable import Vibeduck

/// Covers the scan that rebuilds the history from the extensions already on
/// disk, which is what restores the list after the app is deleted and
/// reinstalled. Every test builds its own fake app bundles in a temporary
/// folder, so nothing reads the user's real `~/Applications`.
@MainActor
final class ExtensionRecoveryTests: XCTestCase {
    private var base: URL!
    private var root: URL!
    private var suiteName: String!
    private var defaults: UserDefaults!
    private var history: ConversionHistory!

    override func setUpWithError() throws {
        try super.setUpWithError()
        base = FileManager.default.temporaryDirectory
            .appendingPathComponent("vibeduck-recovery-tests-\(UUID().uuidString)", isDirectory: true)
        root = base.appendingPathComponent("Vibeduck", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        suiteName = "vibeduck-recovery-tests-\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        history = ConversionHistory(store: HistoryStore(root: root), defaults: defaults)
    }

    override func tearDownWithError() throws {
        history = nil
        defaults.removePersistentDomain(forName: suiteName)
        try? FileManager.default.removeItem(at: base)
        try super.tearDownWithError()
    }

    // MARK: - Reading one bundle

    func testReadsAConvertedExtension() throws {
        let app = try makeApp(named: "OneTab", version: "2.24")

        let found = try XCTUnwrap(ExtensionRecovery.read(appAt: app))

        XCTAssertEqual(found.name, "OneTab")
        XCTAssertEqual(found.appName, "OneTab")
        XCTAssertEqual(found.installedPath, app.path)
        XCTAssertEqual(found.version, "2.24")
    }

    /// A plain app has no Safari web-extension appex, so it is not one of ours.
    func testIgnoresAnAppWithNoSafariExtension() throws {
        let app = try makeApp(named: "Calculator", version: "1.0", safariExtension: false)

        XCTAssertNil(ExtensionRecovery.read(appAt: app))
    }

    /// A native extension is a host app with the same appex shape, and its
    /// developer may have run Apple's converter too, so the converter's version
    /// key proves nothing. Its own bundle id is what keeps it out.
    func testIgnoresANativeExtensionThatCarriesTheConverterKey() throws {
        let app = try makeApp(named: "TwoFactor", version: "1.0",
                              bundleID: "com.twofas.org.browser", converted: true)

        XCTAssertNil(ExtensionRecovery.read(appAt: app))
    }

    /// A host whose Info.plist carries no bundle id at all cannot be matched to
    /// its app again once it is in the list, so the scan leaves it out. The
    /// native check alone answers false for an empty id, which is why it is not
    /// enough on its own here.
    func testIgnoresAHostWithNoBundleID() throws {
        let app = try makeApp(named: "Anon", version: "1.0")
        let contents = app.appendingPathComponent("Contents", isDirectory: true)
        let nameless: [String: Any] = ["CFBundleDisplayName": "Anon", "CFBundleName": "Anon"]
        let data = try PropertyListSerialization.data(fromPropertyList: nameless, format: .xml, options: 0)
        try data.write(to: contents.appendingPathComponent("Info.plist"))

        XCTAssertNil(ExtensionRecovery.read(appAt: app),
                     "a bundle with no id must not be adopted into the history")
    }

    /// A hand-built Xcode project can carry the same appex shape. Without one of
    /// our bundle ids it was not made by this app, so it stays out.
    func testIgnoresAForeignSafariExtension() throws {
        let app = try makeApp(named: "Homegrown", version: "1.0",
                              bundleID: "com.example.homegrown", converted: false)

        XCTAssertNil(ExtensionRecovery.read(appAt: app))
    }

    /// Builds before the prefix changed named their apps after the engine. Those
    /// apps are still installed and still enabled in Safari, so they still count.
    func testAcceptsTheEnginePrefixFromOlderBuilds() throws {
        let app = try makeApp(named: "OneTab", version: "2.24", bundleID: "com.viaduct.OneTab")

        XCTAssertEqual(ExtensionRecovery.read(appAt: app)?.name, "OneTab")
    }

    /// The version comes from the extension's own manifest, not from the host
    /// app's Info.plist, which carries the converter's build number.
    func testVersionComesFromTheExtensionManifest() throws {
        let app = try makeApp(named: "Voz Next", version: "1.4.35")

        XCTAssertEqual(ExtensionRecovery.read(appAt: app)?.version, "1.4.35")
    }

    func testMissingManifestLeavesTheVersionUnknown() throws {
        let app = try makeApp(named: "NoManifest", version: nil)

        XCTAssertNil(ExtensionRecovery.read(appAt: app)?.version)
    }

    // MARK: - Classifying origin

    /// An app this app built is classified as converted, so a scanner can say
    /// what it is instead of only that it is not native.
    func testClassifiesThisAppsExtensionAsConverted() throws {
        let app = try makeApp(named: "OneTab", version: "2.24")

        XCTAssertEqual(ExtensionOrigin.of(appAt: app.path), .converted)
    }

    func testClassifiesTheEnginePrefixAsConverted() throws {
        let app = try makeApp(named: "OneTab", version: "2.24", bundleID: "com.viaduct.OneTab")

        XCTAssertEqual(ExtensionOrigin.of(appAt: app.path), .converted)
    }

    /// A native extension is the same shape of bundle under another developer's
    /// bundle id. The signature cannot tell them apart — an App Store app is
    /// signed too — so the bundle id does.
    func testClassifiesAnotherDevelopersExtensionAsNative() throws {
        let app = try makeApp(named: "TwoFactor", version: "1.0",
                              bundleID: "com.twofas.org.browser", converted: true)

        XCTAssertEqual(ExtensionOrigin.of(appAt: app.path), .native)
    }

    /// A Mac App Store download carries a MAS receipt: the receipt is what says
    /// App Store, since its bundle id is just the developer's.
    func testClassifiesAnAppStoreDownloadAsAppStore() throws {
        let app = try makeApp(named: "TwoFactor", version: "1.0",
                              bundleID: "com.twofas.org.browser", converted: false,
                              masReceipt: true)

        XCTAssertEqual(ExtensionOrigin.of(appAt: app.path), .appStore)
    }

    /// This app's own bundled extension must read as its own, never as App
    /// Store or native, even though it is signed and lives in /Applications.
    func testClassifiesThisAppsOwnExtensionAsOwn() throws {
        let ownID = Bundle.main.bundleIdentifier ?? ""
        let app = try makeApp(named: "AgentDuck", version: "3.0.3",
                              bundleID: ownID, converted: false, masReceipt: true)

        XCTAssertEqual(ExtensionOrigin.of(appAt: app.path), .own)
    }

    /// The pure classification, exercised directly: own id wins first, then the
    /// converted prefixes, then the receipt, and the rest is native.
    func testClassifyPutsOwnFirstThenConvertedThenReceiptThenNative() {
        let own = "com.smithwinter.agentduck"
        XCTAssertEqual(ExtensionOrigin.classify(bundleID: own,
                                                hasMASReceipt: true, ownBundleID: own),
                       .own)
        // Every prefix the converter has ever stamped: an app converted before the
        // rename is still this app's work, not someone else's native host.
        for prefix in ["com.agentduck.", "com.vibeduck.", "com.viaduct."] {
            XCTAssertEqual(ExtensionOrigin.classify(bundleID: prefix + "OneTab",
                                                    hasMASReceipt: true, ownBundleID: own),
                           .converted, prefix)
        }
        XCTAssertEqual(ExtensionOrigin.classify(bundleID: "com.twofas.org",
                                                hasMASReceipt: true, ownBundleID: own),
                       .appStore)
        XCTAssertEqual(ExtensionOrigin.classify(bundleID: "com.twofas.org",
                                                hasMASReceipt: false, ownBundleID: own),
                       .native)
        XCTAssertEqual(ExtensionOrigin.classify(bundleID: "", hasMASReceipt: false, ownBundleID: ""),
                       .native)
    }

    /// The ids a moved app is matched on: one per prefix, so a record keeps its
    /// identity whichever of the three a conversion stamped.
    func testBundleIDsForAnAppNameCoverEachPrefix() {
        XCTAssertEqual(ExtensionRecovery.bundleIDs(forAppName: "OneTab"),
                       ["com.agentduck.OneTab", "com.vibeduck.OneTab", "com.viaduct.OneTab"])
    }

    /// A record whose installed app came from the App Store (the user replaced
    /// the converted one) reads App Store, not converted.
    func testARecordWhoseAppWasReplacedByAnAppStoreOneReadsAppStore() throws {
        let folder = base.appendingPathComponent("Applications", isDirectory: true)
        let record = ConversionRecord(name: "OneTab", sourcePath: "/archive/OneTab.crx",
                                      appName: "OneTab",
                                      installedPath: folder.appendingPathComponent("OneTab.app").path,
                                      date: Date(), adHoc: nil, iconData: nil, storeId: nil, chromeId: nil)
        _ = try makeApp(named: "OneTab", version: "9.9", in: folder,
                        bundleID: "com.twofas.org.browser", converted: false, masReceipt: true)

        XCTAssertEqual(record.installedOrigin, .appStore)
    }

    /// A plain app is neither: no Safari web-extension appex means Safari never
    /// lists it, so it is not an extension host at all.
    func testAnAppWithNoSafariExtensionHasNoOrigin() throws {
        let app = try makeApp(named: "Calculator", version: "1.0", safariExtension: false)

        XCTAssertNil(ExtensionOrigin.of(appAt: app.path))
    }

    func testAMissingAppHasNoOrigin() {
        XCTAssertNil(ExtensionOrigin.of(appAt: base.appendingPathComponent("Gone.app").path))
    }

    /// The cheap check the row and the re-sign target list use: one Info.plist
    /// read, no PlugIns walk, and the same answer as the full classification.
    func testTheCheapCheckAgreesWithTheFullClassification() throws {
        let converted = try makeApp(named: "OneTab", version: "2.24")
        let native = try makeApp(named: "TwoFactor", version: "1.0", bundleID: "com.twofas.org.browser")

        XCTAssertFalse(ExtensionOrigin.isNative(appAt: converted.path))
        XCTAssertTrue(ExtensionOrigin.isNative(appAt: native.path))
    }

    /// A bundle whose id cannot be read is not turned into a native app: the app
    /// this app built must stay a re-sign target when a read fails.
    func testAnUnreadableBundleIDIsNotNative() {
        XCTAssertFalse(ExtensionOrigin.isNative(bundleID: ""))
        XCTAssertFalse(ExtensionOrigin.isNative(appAt: base.appendingPathComponent("Gone.app").path))
    }

    // MARK: - Scanning a folder

    func testScanFindsEveryConvertedExtensionAndSkipsKnownPaths() throws {
        let folder = base.appendingPathComponent("Applications", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let one = try makeApp(named: "OneTab", version: "2.24", in: folder)
        _ = try makeApp(named: "VozNext", version: "1.4.35", in: folder)
        _ = try makeApp(named: "Calculator", version: "1.0", in: folder, safariExtension: false)

        let all = ExtensionRecovery.scan(folders: [folder])
        XCTAssertEqual(Set(all.map(\.name)), ["OneTab", "VozNext"])

        let skipping = ExtensionRecovery.scan(folders: [folder], skipping: [one.path])
        XCTAssertEqual(skipping.map(\.name), ["VozNext"])
    }

    /// A path and its other Unicode spelling are one path: the known-path skip
    /// must not miss an app because the record spelled its name NFC and the
    /// folder listing (or pluginkit) came back NFD, or the other way round.
    /// The two spellings differ byte for byte, which is what argv and tool
    /// output carry across a process boundary.
    func testScanSkipsAKnownPathInEitherUnicodeSpelling() throws {
        let folder = base.appendingPathComponent("Applications", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let nfc = "Mua Th\u{00F4}ng Minh"
        let nfd = "Mua Tho\u{0302}ng Minh"
        XCTAssertNotEqual(Array(nfc.utf8), Array(nfd.utf8))
        let app = try makeApp(named: nfc, version: "1.0", in: folder)

        let nfcPath = folder.path + "/\(nfc).app"
        XCTAssertEqual(
            ExtensionRecovery.standardized(nfcPath),
            ExtensionRecovery.standardized(app.path)
        )
        XCTAssertTrue(ExtensionRecovery.scan(folders: [folder], skipping: [nfcPath]).isEmpty)
    }

    func testScanOfAMissingFolderIsEmpty() {
        let missing = base.appendingPathComponent("nowhere", isDirectory: true)

        XCTAssertTrue(ExtensionRecovery.scan(folders: [missing]).isEmpty)
    }

    /// The scan that rebuilds the history adopts this app's extensions only. A
    /// native host sitting in the same folder is classified and left out, so
    /// nothing is adopted that this app can neither rebuild nor re-sign.
    func testScanLeavesAnotherDevelopersExtensionOut() throws {
        let folder = base.appendingPathComponent("Applications", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let native = try makeApp(named: "TwoFactor", version: "1.0",
                                 in: folder, bundleID: "com.twofas.org.browser")

        XCTAssertTrue(ExtensionRecovery.scan(folders: [folder]).isEmpty)
        XCTAssertEqual(ExtensionOrigin.of(appAt: native.path), .native)
    }

    /// The native scan is the mirror of `scan`: it keeps only the Safari extension
    /// hosts this app did NOT build, and skips plain apps and the paths in
    /// `skipping` (the converted apps the history already owns).
    func testScanNativeFindsOnlyOtherDevelopersExtensions() throws {
        let folder = base.appendingPathComponent("Applications", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        _ = try makeApp(named: "OneTab", version: "2.24", in: folder)
        _ = try makeApp(named: "Calculator", version: "1.0", in: folder, safariExtension: false)
        let native = try makeApp(named: "TwoFactor", version: "1.0",
                                 in: folder, bundleID: "com.twofas.org.browser")

        let found = ExtensionRecovery.scanNative(folders: [folder])

        XCTAssertEqual(found.map(\.installedPath), [native.path])
        XCTAssertEqual(found.first?.bundleID, "com.twofas.org.browser")
        XCTAssertEqual(found.first?.version, "1.0")
    }

    func testScanNativeSkipsKnownPaths() throws {
        let folder = base.appendingPathComponent("Applications", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        _ = try makeApp(named: "OneTab", version: "2.24", in: folder)
        let native = try makeApp(named: "TwoFactor", version: "1.0",
                                 in: folder, bundleID: "com.twofas.org.browser")

        let skipping = ExtensionRecovery.scanNative(folders: [folder],
                                                    skipping: [ExtensionRecovery.standardized(native.path)])
        XCTAssertTrue(skipping.isEmpty)

        let all = ExtensionRecovery.scanNative(folders: [folder])
        XCTAssertEqual(all.map(\.name), ["TwoFactor"])
    }

    // MARK: - The origin a record reads from its installed app

    func testARecordWhoseAppIsOnDiskReadsConvertedFromTheBundle() throws {
        let folder = base.appendingPathComponent("Applications", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let app = try makeApp(named: "OneTab", version: "2.24", in: folder)
        history.add(name: "OneTab", sourcePath: "/tmp/OneTab.crx", appName: "OneTab",
                    installedPath: app.path, build: SigningAccount.Build(adHoc: false),
                    iconData: nil, version: "2.24")

        XCTAssertEqual(history.records.first?.installedOrigin, .converted)
    }

    /// When the app at a record's path was replaced by another developer's native
    /// extension (same slot, foreign bundle id), the record's label follows the
    /// bundle on disk, not the fact that a conversion once happened.
    func testARecordWhoseAppWasReplacedByANativeOneReadsNative() throws {
        let folder = base.appendingPathComponent("Applications", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let native = try makeApp(named: "OneTab", version: "9.9",
                                 in: folder, bundleID: "com.twofas.org.browser")
        history.add(name: "OneTab", sourcePath: "/tmp/OneTab.crx", appName: "OneTab",
                    installedPath: native.path, build: SigningAccount.Build(adHoc: false),
                    iconData: nil, version: "2.24")

        XCTAssertEqual(history.records.first?.installedOrigin, .native)
    }

    /// A missing app keeps the record converted: the record itself came from a
    /// conversion, and a deleted app is not evidence of anything else.
    func testARecordWhoseAppIsGoneStaysConverted() {
        history.add(name: "OneTab", sourcePath: "/tmp/OneTab.crx", appName: "OneTab",
                    installedPath: base.appendingPathComponent("Gone.app").path,
                    build: SigningAccount.Build(adHoc: false), iconData: nil, version: "2.24")

        XCTAssertEqual(history.records.first?.installedOrigin, .converted)
    }

    func testARecordWithoutAnInstalledPathIsConverted() {
        history.add(name: "OneTab", sourcePath: "/tmp/OneTab.crx", appName: "OneTab",
                    installedPath: nil, build: SigningAccount.Build(adHoc: false),
                    iconData: nil, version: "2.24")

        XCTAssertEqual(history.records.first?.installedOrigin, .converted)
    }

    // MARK: - Adopting into the history

    func testAdoptAddsARecoveredRecordForEachInstalledExtension() throws {
        let folder = base.appendingPathComponent("Applications", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        _ = try makeApp(named: "OneTab", version: "2.24", in: folder)
        _ = try makeApp(named: "VozNext", version: "1.4.35", in: folder)

        let added = history.adopt(ExtensionRecovery.scan(folders: [folder]))

        XCTAssertEqual(added, 2)
        XCTAssertEqual(Set(history.records.map(\.name)), ["OneTab", "VozNext"])
        XCTAssertTrue(history.records.allSatisfy { $0.recovered == true })
        XCTAssertEqual(history.records.first(where: { $0.name == "OneTab" })?.version, "2.24")
    }

    /// A recovered record has no archived source and no store id, so nothing
    /// tries to rebuild it from a file that is not there.
    func testARecoveredRecordPointsAtASourceThatDoesNotExist() throws {
        let folder = base.appendingPathComponent("Applications", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        _ = try makeApp(named: "OneTab", version: "2.24", in: folder)

        history.adopt(ExtensionRecovery.scan(folders: [folder]))

        let record = try XCTUnwrap(history.records.first)
        XCTAssertFalse(FileManager.default.fileExists(atPath: record.sourcePath))
        XCTAssertNil(record.storeId)
        XCTAssertNil(record.chromeId)
    }

    /// Running the scan twice must not double the list: the second pass finds
    /// the same apps and the history already knows them.
    func testAdoptIsIdempotent() throws {
        let folder = base.appendingPathComponent("Applications", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        _ = try makeApp(named: "OneTab", version: "2.24", in: folder)

        XCTAssertEqual(history.adopt(ExtensionRecovery.scan(folders: [folder])), 1)
        XCTAssertEqual(history.adopt(ExtensionRecovery.scan(folders: [folder])), 0)
        XCTAssertEqual(history.records.count, 1)
    }

    /// A record the history already has is left alone, even when the scan finds
    /// the same app: the existing record keeps its source and its store id.
    func testAdoptLeavesAKnownRecordUntouched() throws {
        let folder = base.appendingPathComponent("Applications", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let app = try makeApp(named: "OneTab", version: "2.24", in: folder)
        history.add(name: "OneTab", sourcePath: "/tmp/OneTab.crx", appName: "OneTab",
                    installedPath: app.path, build: SigningAccount.Build(adHoc: false),
                    iconData: nil, storeId: "abc", version: "2.24")

        let added = history.adopt(ExtensionRecovery.scan(folders: [folder]))

        XCTAssertEqual(added, 0)
        XCTAssertEqual(history.records.count, 1)
        XCTAssertEqual(history.records.first?.storeId, "abc")
        XCTAssertNil(history.records.first?.recovered)
    }

    func testAdoptOfNothingChangesNothing() {
        XCTAssertEqual(history.adopt([]), 0)
        XCTAssertTrue(history.records.isEmpty)
    }

    /// One extension on disk twice is still one record: the scan leaves the copy a
    /// record already builds alone instead of adopting it as a second record with
    /// its own id and no source.
    func testAdoptLeavesASecondCopyOfAKnownAppAlone() throws {
        let folder = base.appendingPathComponent("Applications", isDirectory: true)
        let elsewhere = base.appendingPathComponent("Elsewhere", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: elsewhere, withIntermediateDirectories: true)
        let installed = try makeApp(named: "OneTab", version: "2.24", in: folder)
        _ = try makeApp(named: "OneTab", version: "2.24", in: elsewhere)
        history.add(name: "OneTab", sourcePath: "/tmp/OneTab.crx", appName: "OneTab",
                    installedPath: installed.path, build: SigningAccount.Build(adHoc: false),
                    iconData: nil, storeId: "abc", version: "2.24")

        let added = history.adopt(ExtensionRecovery.scan(folders: [elsewhere]))

        XCTAssertEqual(added, 0)
        XCTAssertEqual(history.records.count, 1)
        XCTAssertEqual(history.records.first?.storeId, "abc")
        XCTAssertEqual(history.records.first?.installedPath, installed.path)
    }

    /// A record that never recorded where its app went is pointed at the copy on
    /// disk — the same app, so it keeps its id, its store id and its source — rather
    /// than being shadowed by a recovered record for it.
    func testAdoptPointsARecordWithoutAnInstalledPathAtTheAppOnDisk() throws {
        let folder = base.appendingPathComponent("Applications", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let app = try makeApp(named: "OneTab", version: "2.24", in: folder)
        history.add(name: "OneTab", sourcePath: "/tmp/OneTab.crx", appName: "OneTab",
                    installedPath: nil, build: SigningAccount.Build(adHoc: false),
                    iconData: nil, storeId: "abc", version: "2.24")
        let id = try XCTUnwrap(history.records.first?.id)

        let added = history.adopt(ExtensionRecovery.scan(folders: [folder]))

        XCTAssertEqual(added, 0)
        XCTAssertEqual(history.records.count, 1)
        XCTAssertEqual(history.records.first?.id, id)
        XCTAssertEqual(history.records.first?.installedPath, app.path)
        XCTAssertEqual(history.records.first?.storeId, "abc")
        XCTAssertNil(history.records.first?.recovered)
    }

    // MARK: - Building a fake bundle

    /// A minimal converted extension: a host app carrying one of our bundle ids,
    /// with a Safari web-extension appex inside. `converted` adds the converter's
    /// version key, which a native extension can carry as well.
    @discardableResult
    private func makeApp(named name: String, version: String?, in folder: URL? = nil,
                         bundleID: String? = nil, converted: Bool = true,
                         safariExtension: Bool = true, masReceipt: Bool = false) throws -> URL {
        let parent: URL = folder ?? base
        try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
        let app = parent.appendingPathComponent("\(name).app", isDirectory: true)
        let contents = app.appendingPathComponent("Contents", isDirectory: true)
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)

        if masReceipt {
            let mas = contents.appendingPathComponent("_MASReceipt", isDirectory: true)
            try FileManager.default.createDirectory(at: mas, withIntermediateDirectories: true)
            try Data("receipt".utf8).write(to: mas.appendingPathComponent("receipt"))
        }

        let hostID = bundleID ?? ConversionRequest.bundleID(for: name)
        var info: [String: Any] = [
            "CFBundleIdentifier": hostID,
            "CFBundleDisplayName": name,
            "CFBundleName": name,
        ]
        if converted { info["SFSafariWebExtensionConverterVersion"] = "27.1" }
        let infoData = try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
        try infoData.write(to: contents.appendingPathComponent("Info.plist"))

        guard safariExtension else { return app }

        let appex = contents
            .appendingPathComponent("PlugIns", isDirectory: true)
            .appendingPathComponent("\(name) Extension.appex", isDirectory: true)
        let appexContents = appex.appendingPathComponent("Contents", isDirectory: true)
        let resources = appexContents.appendingPathComponent("Resources", isDirectory: true)
        try FileManager.default.createDirectory(at: resources, withIntermediateDirectories: true)

        let appexInfo: [String: Any] = [
            "CFBundleIdentifier": "\(hostID).Extension",
            "NSExtension": ["NSExtensionPointIdentifier": "com.apple.Safari.web-extension"],
        ]
        let appexData = try PropertyListSerialization.data(fromPropertyList: appexInfo, format: .xml, options: 0)
        try appexData.write(to: appexContents.appendingPathComponent("Info.plist"))

        if let version {
            let manifest: [String: Any] = ["name": name, "version": version, "manifest_version": 3]
            let manifestData = try JSONSerialization.data(withJSONObject: manifest)
            try manifestData.write(to: resources.appendingPathComponent("manifest.json"))
        }
        return app
    }
}

/// The row-mark rules: a foreign app (App Store or another developer's) that is
/// healthy carries no green check, because the tick next to its origin pill reads
/// as "this app converted it". Problems on foreign apps still show.
final class ExtensionOriginMarkTests: XCTestCase {
    func testOwnAndConvertedRowsAlwaysShowTheMark() {
        for origin: ExtensionOrigin in [.own, .converted] {
            for health: ExtensionResigner.Health in
                [.ok, .adHoc, .missingSandbox, .invalidSignature, .unsigned, .notRegistered, .disabledInSafari, .native] {
                XCTAssertTrue(ExtensionOrigin.showsHealthMark(origin: origin, health: health),
                              "\(origin) \(health) should show the mark")
            }
        }
    }

    func testHealthyForeignAppShowsNoMark() {
        for origin: ExtensionOrigin in [.appStore, .native] {
            XCTAssertFalse(ExtensionOrigin.showsHealthMark(origin: origin, health: .ok),
                           "\(origin) healthy should show no mark")
        }
    }

    func testProblemOnForeignAppStillShowsMark() {
        for origin: ExtensionOrigin in [.appStore, .native] {
            for health: ExtensionResigner.Health in
                [.adHoc, .missingSandbox, .invalidSignature, .unsigned, .notRegistered, .disabledInSafari] {
                XCTAssertTrue(ExtensionOrigin.showsHealthMark(origin: origin, health: health),
                              "\(origin) \(health) should show the mark")
            }
        }
    }

    func testOnlyOwnAndConvertedClaimThisAppSignedThem() {
        XCTAssertTrue(ExtensionOrigin.signedByThisApp(origin: .own))
        XCTAssertTrue(ExtensionOrigin.signedByThisApp(origin: .converted))
        XCTAssertFalse(ExtensionOrigin.signedByThisApp(origin: .appStore))
        XCTAssertFalse(ExtensionOrigin.signedByThisApp(origin: .native))
    }

    /// The row menu and the dossier explain a refused re-sign with one key chosen
    /// by origin: an App Store download is not "Safari's own extension", and both
    /// surfaces must say the same thing. Only a foreign origin ever reaches the
    /// key, so own and converted rows never show a refusal at all.
    @MainActor
    func testResignRefusalCopyFollowsTheOrigin() {
        XCTAssertEqual(ExtensionOrigin.resignRefusalKey(origin: .appStore),
                       "settings.extensions.row.resign_foreign")
        XCTAssertEqual(ExtensionOrigin.resignRefusalKey(origin: .native),
                       "settings.extensions.row.resign_native")
        XCTAssertFalse(ExtensionOrigin.signedByThisApp(origin: .appStore))
        XCTAssertFalse(ExtensionOrigin.signedByThisApp(origin: .native))

        for mode: AppMode in [.standard, .agent] {
            let appStore = Vibeduck.copy("settings.extensions.row.resign_foreign", mode: mode)
            let native = Vibeduck.copy("settings.extensions.row.resign_native", mode: mode)
            XCTAssertFalse(appStore.isEmpty)
            XCTAssertFalse(native.isEmpty)
            XCTAssertNotEqual(appStore, native, "an App Store row must not read as Safari's own extension")
        }
    }

    /// A MAS-receipt app reads as `.native` health, but an App Store or native row
    /// carrying that health is not "Bản gốc" — the origin pill already classifies
    /// it, so no mark/pill shows and mixed sections keep their pills aligned.
    func testNativeHealthOnForeignAppShowsNoMark() {
        for origin: ExtensionOrigin in [.appStore, .native] {
            XCTAssertFalse(ExtensionOrigin.showsHealthMark(origin: origin, health: .native),
                           "\(origin) with .native health should show no mark")
        }
    }

    /// Native is never drawn with Safari's compass: the glyph reads as a mark this
    /// app gave, and a native extension is not this app's to judge. The origin chip
    /// carries text only, and the health glyph is a neutral ring, not "safari".
    func testNativeNeverCarriesTheCompassGlyph() {
        XCTAssertNil(OriginLabel.symbol(for: .native))
        XCTAssertNotEqual(ExtensionHealthCopy.symbol(.native), "safari")
        for origin: ExtensionOrigin in [.own, .converted, .appStore] {
            XCTAssertNotNil(OriginLabel.symbol(for: origin))
            XCTAssertNotEqual(OriginLabel.symbol(for: origin), "safari")
        }
    }

    /// Native rows open System Settings' Extensions pane. The path must be that
    /// pane's own bundle id: System Settings resolves only ids it knows, and an
    /// unknown one opens whatever page was showing last, which reads as a dead tap.
    func testSystemExtensionsURLTargetsTheExtensionsPane() {
        let url = ExtensionOrigin.systemExtensionsURL
        XCTAssertEqual(url.scheme, "x-apple.systempreferences")
        XCTAssertEqual(url.absoluteString,
                       "x-apple.systempreferences:com.apple.ExtensionsPreferences")
    }
}
