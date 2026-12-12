import XCTest
@testable import Vibeduck

/// The convert readiness check: a healthy install tree reads ready, and each way
/// it can be broken reads as the branch that names it. Every fixture is a temp
/// directory standing in for `Contents/Resources`, so nothing here reads the real
/// bundle except the one test that says the test host itself is whole.
final class ConvertReadinessTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("convert-readiness-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    // MARK: - Fixtures

    /// The template the way the build stages it — `engine/host-template/HostTemplate.app`
    /// with a stamped `Info.plist` and one appex — unless a test leaves a piece
    /// out.
    private func makeTemplate(
        app: Bool = true,
        infoPlist: Bool = true,
        stamp: Bool = true,
        appex: Bool = true
    ) throws {
        let folder = root.appendingPathComponent(ConvertReadiness.templateDirectory, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        guard app else { return }

        let contents = folder
            .appendingPathComponent(ConvertReadiness.templateAppName, isDirectory: true)
            .appendingPathComponent("Contents", isDirectory: true)
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)

        if infoPlist {
            let body = stamp
                ? "<dict><key>VDTemplateVersion</key><integer>1</integer></dict>"
                : "<dict><key>CFBundleName</key><string>HostTemplate</string></dict>"
            let plist = """
            <?xml version="1.0" encoding="UTF-8"?>
            <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" \
            "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
            <plist version="1.0">\(body)</plist>

            """
            try plist.write(to: contents.appendingPathComponent("Info.plist"),
                            atomically: true, encoding: .utf8)
        }

        if appex {
            try FileManager.default.createDirectory(
                at: contents.appendingPathComponent("PlugIns/HostTemplate Extension.appex",
                                                    isDirectory: true),
                withIntermediateDirectories: true)
        }
    }

    /// An engine where the build puts it, executable, so the fixture tree is the
    /// install a healthy Mac has.
    @discardableResult
    private func makeEngine() throws -> URL {
        let engine = root.appendingPathComponent("engine/vibeduck-engine")
        try FileManager.default.createDirectory(at: engine.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        try "#!/bin/sh\n".write(to: engine, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755],
                                              ofItemAtPath: engine.path)
        return engine
    }

    /// A stand-in for `/usr/bin/codesign`: the check reads the execute bit, so the
    /// fixture is a file carrying it — or not, when a test wants it broken.
    private func makeCodesign(executable: Bool = true) throws -> URL {
        let codesign = root.appendingPathComponent("usr/bin/codesign")
        try FileManager.default.createDirectory(at: codesign.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        try "#!/bin/sh\n".write(to: codesign, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: executable ? 0o755 : 0o644],
                                              ofItemAtPath: codesign.path)
        return codesign
    }

    private func check(engine: URL?, codesign: URL) -> ConvertReadiness.Snapshot {
        ConvertReadiness.check(resources: root, engine: engine, codesign: codesign)
    }

    // MARK: - The healthy install

    func testAHealthyInstallIsReady() throws {
        try makeTemplate()

        let snapshot = check(engine: try makeEngine(), codesign: try makeCodesign())

        XCTAssertTrue(snapshot.engineReady)
        XCTAssertEqual(snapshot.templateState, .ok)
        XCTAssertTrue(snapshot.codesignReady)
        XCTAssertTrue(snapshot.isReady)
    }

    /// The live check reads this app's own bundle, which is built by the same
    /// script phases that stage the engine and the template — so the install the
    /// tests run in is whole, and a packaging regression that stopped staging
    /// either one turns this red.
    func testTheTestHostsOwnInstallIsReady() async throws {
        try XCTSkipIf(NativeEngine.bundledBinary == nil,
                      "the test host carries no engine binary")
        let snapshot = await ConvertReadiness.shared.snapshot()

        XCTAssertTrue(snapshot.engineReady)
        XCTAssertEqual(snapshot.templateState, .ok,
                       "Contents/Resources/engine/host-template is not a template the engine can fill")
        XCTAssertTrue(snapshot.codesignReady)
        XCTAssertTrue(snapshot.isReady)
    }

    // MARK: - Engine

    func testMissingEngineIsNotReady() throws {
        try makeTemplate()

        let snapshot = check(engine: nil, codesign: try makeCodesign())

        XCTAssertFalse(snapshot.engineReady)
        XCTAssertEqual(snapshot.templateState, .ok, "the template is fine; only the engine is gone")
        XCTAssertFalse(snapshot.isReady)
    }

    // MARK: - Template

    func testMissingTemplateFolderIsMissing() throws {
        let snapshot = check(engine: try makeEngine(), codesign: try makeCodesign())

        XCTAssertEqual(snapshot.templateState, .missing)
        XCTAssertFalse(snapshot.isReady)
    }

    func testTemplateFolderWithoutTheAppIsBroken() throws {
        try makeTemplate(app: false)

        let snapshot = check(engine: try makeEngine(), codesign: try makeCodesign())

        XCTAssertEqual(snapshot.templateState, .broken(.noApp))
        XCTAssertFalse(snapshot.isReady)
    }

    func testAnAppWithoutInfoPlistIsBroken() throws {
        try makeTemplate(infoPlist: false)

        XCTAssertEqual(check(engine: try makeEngine(), codesign: try makeCodesign()).templateState,
                       .broken(.noInfoPlist))
    }

    func testAPlistWithoutTheStampIsBroken() throws {
        try makeTemplate(stamp: false)

        XCTAssertEqual(check(engine: try makeEngine(), codesign: try makeCodesign()).templateState,
                       .broken(.noStamp))
    }

    /// A plist that is not a plist carries no readable stamp, which is the same
    /// diagnosis as a template built before the stamp existed.
    func testAPlistThatCannotBeReadHasNoStamp() throws {
        try makeTemplate()
        let plist = root.appendingPathComponent(ConvertReadiness.templateDirectory, isDirectory: true)
            .appendingPathComponent(ConvertReadiness.templateAppName, isDirectory: true)
            .appendingPathComponent("Contents/Info.plist")
        try "not a plist".write(to: plist, atomically: true, encoding: .utf8)

        XCTAssertEqual(check(engine: try makeEngine(), codesign: try makeCodesign()).templateState,
                       .broken(.noStamp))
    }

    func testAnAppWithoutAnAppexIsBroken() throws {
        try makeTemplate(appex: false)

        XCTAssertEqual(check(engine: try makeEngine(), codesign: try makeCodesign()).templateState,
                       .broken(.noAppex))
    }

    /// The engine fills exactly one appex and refuses a template that holds two:
    /// reporting such a template ready would promise a conversion that stops with
    /// `ENGINE_MISSING` on the first extension dropped in.
    func testAnAppWithTwoAppexesIsBroken() throws {
        try makeTemplate()
        let contents = root
            .appendingPathComponent(ConvertReadiness.templateDirectory, isDirectory: true)
            .appendingPathComponent(ConvertReadiness.templateAppName, isDirectory: true)
            .appendingPathComponent("Contents", isDirectory: true)
        try FileManager.default.createDirectory(
            at: contents.appendingPathComponent("PlugIns", isDirectory: true)
                .appendingPathComponent("Second Extension.appex", isDirectory: true),
            withIntermediateDirectories: true
        )

        XCTAssertEqual(check(engine: try makeEngine(), codesign: try makeCodesign()).templateState,
                       .broken(.noAppex))
    }

    // MARK: - codesign

    func testACodesignThatCannotRunIsNotReady() throws {
        try makeTemplate()
        let engine = try makeEngine()

        let notExecutable = check(engine: engine, codesign: try makeCodesign(executable: false))
        XCTAssertFalse(notExecutable.codesignReady)
        XCTAssertFalse(notExecutable.isReady)

        let absent = check(engine: engine,
                           codesign: root.appendingPathComponent("usr/bin/no-codesign"))
        XCTAssertFalse(absent.codesignReady)
    }

    // MARK: - Caching

    /// The bundle cannot change while the app runs, so the second read comes from
    /// the cache instead of measuring again.
    func testTheSnapshotIsMeasuredOnceAndReused() async {
        let counter = Counter()
        let readiness = ConvertReadiness(check: {
            counter.bump()
            return ConvertReadiness.Snapshot(engineReady: true, templateState: .ok, codesignReady: true)
        })

        let first = await readiness.snapshot()
        let second = await readiness.snapshot()

        XCTAssertEqual(first, second)
        XCTAssertEqual(counter.value, 1)
    }
}

/// Counts measurements across the check's thread and the test's.
private final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0

    func bump() {
        lock.lock()
        defer { lock.unlock() }
        count += 1
    }

    var value: Int {
        lock.lock()
        defer { lock.unlock() }
        return count
    }
}
