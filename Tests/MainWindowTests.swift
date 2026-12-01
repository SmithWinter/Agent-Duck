import XCTest
import AppKit
@testable import Vibeduck

/// The main window is the one SwiftUI names after the scene's id. Finding it is what
/// lets the app bring that window up when the scene's open action was never captured,
/// and what keeps the restore from touching the Settings window.
@MainActor
final class MainWindowTests: XCTestCase {
    func testFindsTheWindowNamedAfterTheScene() {
        let main = window(identifier: MainWindow.mainWindowIdentifier)
        let settings = window(identifier: nil)
        let panel = window(identifier: "something-else")

        XCTAssertIdentical(MainWindow.mainWindow(among: [settings, panel, main]), main)
    }

    /// No window carries the identifier when the app has none open, which is the
    /// case that sends `show` down the reopen path instead of ordering a window front.
    func testFindsNoWindowWhenTheAppHasNoneOpen() {
        XCTAssertNil(MainWindow.mainWindow(among: [window(identifier: nil)]))
        XCTAssertNil(MainWindow.mainWindow(among: []))
    }

    /// The scene keeps a window the user closed, so the identifier alone can
    /// match one that is not on screen. Ordering that one front would look like
    /// the reopen did nothing, which is why the visible window wins.
    func testPrefersTheVisibleWindowWhenTheSceneKeepsAClosedOne() {
        let closed = window(identifier: MainWindow.mainWindowIdentifier)
        let visible = window(identifier: MainWindow.mainWindowIdentifier)
        visible.orderFront(nil)
        defer { visible.orderOut(nil) }

        XCTAssertIdentical(MainWindow.mainWindow(among: [closed, visible]), visible)
    }

    /// A window that is never ordered front, so the test host shows nothing.
    private func window(identifier: String?) -> NSWindow {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 200, height: 120),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable],
                              backing: .buffered,
                              defer: false)
        window.isRestorable = false
        window.identifier = identifier.map { NSUserInterfaceItemIdentifier($0) }
        return window
    }
}
