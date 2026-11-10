import XCTest
@testable import Vibeduck

/// Covers the policy that decides whether the status menu can be presented.
///
/// macOS presents a `.regular` app's status menu over another app's full-screen
/// Space only as far as `menuWillOpen`: no menu window is ever created, so the
/// click looks dead. An `.accessory` app's menu is presented normally, which is
/// why the app has to be `.accessory` whenever it has no window.
@MainActor
final class ActivationPolicyTests: XCTestCase {
    private var window: NSWindow!

    override func setUp() {
        super.setUp()
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 200, height: 120),
                          styleMask: [.titled, .closable], backing: .buffered, defer: false)
    }

    override func tearDown() {
        window.orderOut(nil)
        window = nil
        super.tearDown()
    }

    /// No window on screen is the state the menu-bar item is used in, and the
    /// one that has to be `.accessory`.
    func testNoWindowMeansAccessory() {
        XCTAssertEqual(ActivationPolicy.policy(for: []), .accessory)
    }

    /// A window that is not on screen does not count, or closing the last one
    /// would leave the app `.regular` and the menu dead over a full-screen app.
    func testAWindowThatIsNotOnScreenDoesNotCount() {
        XCTAssertFalse(window.isVisible)

        XCTAssertEqual(ActivationPolicy.policy(for: [window]), .accessory)
    }

    /// The Dock icon and Cmd-Tab entry come back with the window.
    func testAVisibleWindowMeansRegular() {
        window.orderFront(nil)

        XCTAssertEqual(ActivationPolicy.policy(for: [window]), .regular)
    }

    /// The status item's own window and the Agent mode overlay are not app
    /// windows: counting them would keep the app `.regular` with nothing open.
    func testAWindowAboveTheNormalLevelDoesNotCount() {
        window.level = .statusBar
        window.orderFront(nil)

        XCTAssertEqual(ActivationPolicy.policy(for: [window]), .accessory)
    }
}
