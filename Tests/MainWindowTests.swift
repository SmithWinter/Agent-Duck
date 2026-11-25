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

    /// A headless store install hides the app only while a window is visible.
    /// When the app is off (window closed or hidden), the install turns it on,
    /// so a conversion started from the store page never runs invisibly and
    /// leaves the page polling a run it cannot see or answer.
    func testHeadlessInstallTurnsAnOffAppOn() {
        XCTAssertEqual(MainWindow.headlessPresentation(windowVisible: true), .hide)
        XCTAssertEqual(MainWindow.headlessPresentation(windowVisible: false), .show)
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
