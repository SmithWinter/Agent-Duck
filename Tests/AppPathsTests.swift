import XCTest
@testable import Vibeduck

/// Covers the folder decision that keeps the Dev build out of the installed app's
/// data. The decision is a pure function of the bundle id, so these tests never
/// touch Application Support or Caches.
final class AppPathsTests: XCTestCase {
    func testDevBundleIDUsesDevFolder() {
        XCTAssertEqual(AppPaths.folderName(forBundleID: "com.smithwinter.agentduck.dev"), "Vibeduck Dev")
        XCTAssertTrue(AppPaths.isDevBundleID("com.smithwinter.agentduck.dev"))
    }

    func testProductionBundleIDUsesProductionFolder() {
        XCTAssertEqual(AppPaths.folderName(forBundleID: "com.smithwinter.agentduck"), "Vibeduck")
        XCTAssertFalse(AppPaths.isDevBundleID("com.smithwinter.agentduck"))
    }

    func testMissingBundleIDUsesProductionFolder() {
        XCTAssertEqual(AppPaths.folderName(forBundleID: nil), "Vibeduck")
        XCTAssertFalse(AppPaths.isDevBundleID(nil))
    }

    func testOnlyAWholeDevSuffixSelectsTheDevFolder() {
        XCTAssertEqual(AppPaths.folderName(forBundleID: "com.smithwinter.agentduck.devtools"), "Vibeduck")
        XCTAssertEqual(AppPaths.folderName(forBundleID: "com.smithwinter.agentduckdev"), "Vibeduck")
    }

    func testRootsEndInTheRunningAppsFolder() {
        XCTAssertEqual(AppPaths.supportRoot.lastPathComponent, AppPaths.folderName)
        XCTAssertEqual(AppPaths.supportRoot.deletingLastPathComponent().lastPathComponent, "Application Support")
        XCTAssertEqual(AppPaths.cachesRoot.lastPathComponent, AppPaths.folderName)
        XCTAssertEqual(AppPaths.cachesRoot.deletingLastPathComponent().lastPathComponent, "Caches")
    }
}
