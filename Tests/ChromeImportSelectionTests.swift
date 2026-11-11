import XCTest
@testable import Vibeduck

/// The import sheet rescans when the user comes back from System Settings, so a
/// reload must not throw away the ticks they already made.
final class ChromeImportSelectionTests: XCTestCase {
    func testFirstScanTakesTheDefaults() {
        let merged = ChromeImportSelection.merged(selected: [],
                                                  previousIds: [],
                                                  presentIds: ["a", "b"],
                                                  defaults: ["a"])
        XCTAssertEqual(merged, ["a"])
    }

    func testReloadKeepsTicksForExtensionsStillListed() {
        let merged = ChromeImportSelection.merged(selected: ["a", "b"],
                                                  previousIds: ["a", "b", "c"],
                                                  presentIds: ["a", "b", "c"],
                                                  defaults: ["a", "c"])
        XCTAssertEqual(merged, ["a", "b"])
    }

    func testReloadKeepsAnUntickedExtensionUnticked() {
        let merged = ChromeImportSelection.merged(selected: [],
                                                  previousIds: ["a"],
                                                  presentIds: ["a"],
                                                  defaults: ["a"])
        XCTAssertEqual(merged, [])
    }

    func testExtensionThatAppearsLaterStartsFromItsDefault() {
        let merged = ChromeImportSelection.merged(selected: ["a"],
                                                  previousIds: ["a"],
                                                  presentIds: ["a", "b"],
                                                  defaults: ["a", "b"])
        XCTAssertEqual(merged, ["a", "b"])
    }

    func testExtensionThatDisappearsDropsOutOfTheSelection() {
        let merged = ChromeImportSelection.merged(selected: ["a", "b"],
                                                  previousIds: ["a", "b"],
                                                  presentIds: ["a"],
                                                  defaults: ["a"])
        XCTAssertEqual(merged, ["a"])
    }

    @MainActor
    func testHasBrowsersFollowsTheInstalledBrowsers() {
        // Computed, not stored: the menu item and the setup steps read it after a
        // browser may have been installed while the app was running.
        XCTAssertEqual(ChromeImport.hasBrowsers, !BrowserProfiles.installed().isEmpty)
    }
}
