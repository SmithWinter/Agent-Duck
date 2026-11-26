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

    /// The Settings subtitle names the folder the engine actually resolves, so an
    /// upgrader whose scripts still live in the legacy folder is shown that folder —
    /// not the new one the app would prefer. The copy carries a format placeholder
    /// the view fills with the resolved, `~`-abbreviated path.
    @MainActor
    func testSubtitleCopyRendersTheResolvedFolder() throws {
        try makeFolder(".viaduct/page-scripts")
        let resolved = AdvancedConversionSettings.resolvedPageScriptsDirectory(home: home)
        let tilde = (resolved.path as NSString).abbreviatingWithTildeInPath
        XCTAssertTrue(tilde.contains(".viaduct"), "the legacy folder must stay in use for an upgrader")

        let rendered = Vibeduck.copy("settings.advanced.page_script.subtitle", mode: .standard, args: [tilde])
        XCTAssertTrue(rendered.contains(tilde), "the subtitle must show the resolved folder: \(rendered)")
        XCTAssertFalse(rendered.contains("~/.vibeduck/page-scripts"),
                       "the subtitle must not name the new folder while the legacy one is in use")
    }
}
