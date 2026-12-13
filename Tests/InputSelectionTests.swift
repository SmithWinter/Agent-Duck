import XCTest
@testable import Vibeduck

/// Covers what picking an input does to the name it converts under, and what a
/// late inspection of a replaced input may still write. Every path here runs
/// against a temporary history and archive, a fake engine and a fake toolchain.
@MainActor
final class InputSelectionTests: XCTestCase {
    private var root: URL!
    private var suiteName: String!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("input-selection-\\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        suiteName = "input-selection-\\(UUID().uuidString)"
        ExtensionUpdater.root = root.appendingPathComponent("sources", isDirectory: true)
    }

    override func tearDownWithError() throws {
        ExtensionUpdater.root = nil
        UserDefaults.standard.removePersistentDomain(forName: suiteName)
        try? FileManager.default.removeItem(at: root)
    }

    // MARK: - App name

    /// A second pick is a second extension, so it must not inherit the first one's
    /// app name: the run would install it over that app and replace its record.
    func testPickingASecondInputDerivesItsOwnAppName() throws {
        let vm = try makeViewModel()
        let alpha = try makeExtension("Alpha")
        let beta = try makeExtension("Beta")

        vm.selectInput(path: alpha.path)
        XCTAssertEqual(vm.options.appName, "Alpha")

        vm.selectInput(path: beta.path)

        XCTAssertEqual(vm.options.appName, "Beta",
                       "the second input kept the first one's app name")
    }

    /// Picking the same input again is not a new extension, so a name the user
    /// typed for it stays.
    func testPickingTheSameInputAgainKeepsTheTypedName() throws {
        let vm = try makeViewModel()
        let alpha = try makeExtension("Alpha")
        vm.selectInput(path: alpha.path)
        vm.options.appName = "My Reader"

        vm.selectInput(path: alpha.path)

        XCTAssertEqual(vm.options.appName, "My Reader")
    }

    /// A reconvert names the run after its record, so the rebuild lands on the same
    /// app and history replaces that record instead of adding a second one.
    func testReconvertKeepsTheRecordsAppName() async throws {
        let vm = try makeViewModel(xcode: .notInstalled)
        let folder = try makeExtension("Alpha")
        let record = ConversionRecord(id: UUID(), name: "Alpha", sourcePath: folder.path,
                                      appName: "Alpha App", installedPath: nil, date: Date(),
                                      adHoc: nil, iconData: nil, storeId: nil, chromeId: nil,
                                      version: nil)

        vm.reconvert(record)

        XCTAssertEqual(vm.options.appName, "Alpha App",
                       "the record's app name must survive the input being picked again")
        let failed = await waitUntil { vm.phase == .failed }
        XCTAssertTrue(failed, "the run reached the engine and failed there")
        // Xcode no longer gates a conversion, so a Mac without it gets no card.
        XCTAssertFalse(vm.needsXcode)
    }

    /// A reconvert carries the store and Chrome identities onto the new run, so the
    /// rebuilt record still answers to the store page and to Import from Chrome.
    func testReconvertCarriesTheRecordsIdentities() throws {
        let vm = try makeViewModel(xcode: .notInstalled)
        let folder = try makeExtension("Alpha")
        let record = ConversionRecord(id: UUID(), name: "Alpha", sourcePath: folder.path,
                                      appName: "Alpha App", installedPath: nil, date: Date(),
                                      adHoc: nil, iconData: nil, storeId: "abc123",
                                      chromeId: "def456", version: "1.0")

        vm.reconvert(record)

        XCTAssertEqual(vm.pendingStoreId, "abc123",
                       "auto-update re-downloads the store listing by its id")
        XCTAssertEqual(vm.pendingChromeId, "def456",
                       "Import from Chrome tells an already-converted extension by its id")
    }

    // MARK: - Inspection

    /// Two inspections can finish in either order. The one for an input that has
    /// since been replaced must not put its name and icon on the newer input.
    func testInspectionOfAReplacedInputDoesNotOverwriteTheNewOne() throws {
        var pending: [(path: String, completion: (ExtensionInfo?) -> Void)] = []
        let vm = try makeViewModel(inspect: { path, completion in
            pending.append((path, completion))
        })
        let alpha = try makeExtension("Alpha")
        let beta = try makeExtension("Beta")

        vm.selectInput(path: alpha.path)
        vm.selectInput(path: beta.path)
        XCTAssertEqual(pending.map(\.path), [alpha.path, beta.path])

        // The newer input's inspection lands first, then the replaced one's.
        pending[1].completion(ExtensionInfo(name: "Beta", icon: nil, version: nil))
        pending[0].completion(ExtensionInfo(name: "Alpha", icon: nil, version: nil))

        XCTAssertEqual(vm.extInfo?.name, "Beta",
                       "the replaced input's inspection stamped its name on the new one")
        XCTAssertEqual(vm.options.appName, "Beta")
        XCTAssertFalse(vm.inspecting)
    }

    /// A flow that moves on while the manifest is still being read keeps the card
    /// on "Inspecting…" unless the answer ends the waiting itself. The reset takes
    /// the input away, so the answer must not need it to still be picked: the card
    /// would otherwise show a spinner for a pick that is gone, and the Convert
    /// button beside it stays disabled, until another file is picked.
    func testAForgottenInspectionStillEndsTheWaiting() throws {
        var pending: [(path: String, completion: (ExtensionInfo?) -> Void)] = []
        let vm = try makeViewModel(inspect: { path, completion in
            pending.append((path, completion))
        })
        let alpha = try makeExtension("Alpha")

        vm.selectInput(path: alpha.path)
        XCTAssertTrue(vm.inspecting)
        // A store install, a retry or a batch starts and takes the input away.
        vm.resetUserFlow()
        pending[0].completion(ExtensionInfo(name: "Alpha", icon: nil, version: nil))

        XCTAssertFalse(vm.inspecting,
                       "the card kept waiting on an input the flow had already left")
        XCTAssertNil(vm.extInfo, "a forgotten input's inspection must not be stamped")
    }

    // MARK: - Helpers

    /// A view model wired to fakes. The toolchain answer is `xcode`, with one signing
    /// team, and `inspect` stands in for reading the input's manifest.
    private func makeViewModel(xcode: CLIRunner.XcodeStatus = .ready,
                               inspect: @escaping ConverterViewModel.InputInspection = ExtensionInspector.inspect) throws -> ConverterViewModel {
        let store = HistoryStore(root: root.appendingPathComponent("history", isDirectory: true))
        let history = ConversionHistory(store: store,
                                        defaults: try XCTUnwrap(UserDefaults(suiteName: suiteName)))
        let probe = ToolchainProbe(measure: {
            ToolchainProbe.Snapshot(xcode: xcode,
                                    teams: [SigningAccount.Team(id: "TEAMTEST01", account: nil)],
                                    xcodeAccountPresent: true)
        })
        return ConverterViewModel(history: history,
                                  engine: SilentEngine(),
                                  lease: CLILease(),
                                  probe: probe,
                                  inspect: inspect)
    }

    /// An unpacked extension folder with a manifest the inspector can read.
    private func makeExtension(_ name: String) throws -> URL {
        let dir = root.appendingPathComponent(name, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let manifest = #"{"manifest_version":3,"name":"\#(name)","version":"1.0"}"#
        try manifest.write(to: dir.appendingPathComponent("manifest.json"),
                           atomically: true, encoding: .utf8)
        return dir
    }

    /// Polls on the main actor until `condition` holds or the timeout passes.
    private func waitUntil(timeout: TimeInterval = 15, _ condition: () -> Bool) async -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition() {
            if Date() > deadline { return false }
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        return true
    }
}

/// Stands in for the engine so no test here reaches the real CLI. Nothing in this
/// file starts a run that gets past the toolchain gate.
private final class SilentEngine: ConversionEngine, @unchecked Sendable {
    func run(args: [String],
             onLine: @escaping (String) -> Void,
             onExit: @escaping (Int32) -> Void) throws {
        DispatchQueue.main.async { onExit(1) }
    }

    func cancel() {}
}
