import XCTest
@testable import Vibeduck

/// Covers the folder decision for `<chrome-id>.js` page scripts: a fresh install
/// gets the new folder, and an install that predates it keeps the folder its
/// scripts are already in. Each case builds the folders in a temporary home, so
/// nothing here reads the real one.
final class PageScriptsDirectoryTests: XCTestCase {
    private var home: URL!

    override func setUpWithError() throws {
        home = FileManager.default.temporaryDirectory
            .appendingPathComponent("page-scripts-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: home)
    }

    private func makeFolder(_ path: String) throws {
        try FileManager.default.createDirectory(
            at: home.appendingPathComponent(path, isDirectory: true),
            withIntermediateDirectories: true
        )
    }

    private func resolved() -> String {
        AdvancedConversionSettings.resolvedPageScriptsDirectory(home: home).path
    }

    private func path(_ relative: String) -> String {
        home.appendingPathComponent(relative).path
    }

    func testFreshInstallUsesTheNewFolder() {
        XCTAssertEqual(resolved(), path(".vibeduck/page-scripts"))
    }

    func testLegacyFolderIsUsedWhileTheNewOneIsMissing() throws {
        try makeFolder(".viaduct/page-scripts")
        XCTAssertEqual(resolved(), path(".viaduct/page-scripts"))
    }

    func testTheNewFolderWinsOnceBothExist() throws {
        try makeFolder(".viaduct/page-scripts")
        try makeFolder(".vibeduck/page-scripts")
        XCTAssertEqual(resolved(), path(".vibeduck/page-scripts"))
    }
}
