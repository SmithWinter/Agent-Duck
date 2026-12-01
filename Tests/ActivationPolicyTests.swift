import XCTest
@testable import Vibeduck

/// Covers the policy that decides whether the status menu can be presented.
///
/// macOS presents a `.regular` app's status menu over another app's full-screen
/// Space only as far as `menuWillOpen`: no menu window is ever created, so the
/// click looks dead. The click also activates the app and switches to the Space
/// its window is on. An `.accessory` app's menu is presented where the user is,
/// which is why the app has to be `.accessory` whenever the user is not in it.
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
        XCTAssertEqual(ActivationPolicy.policy(for: [], isActive: true, presenting: false), .accessory)
    }

    /// A window that is not on screen does not count, or closing the last one
    /// would leave the app `.regular` and the menu dead over a full-screen app.
    func testAWindowThatIsNotOnScreenDoesNotCount() {
        XCTAssertFalse(window.isVisible)

        XCTAssertEqual(ActivationPolicy.policy(for: [window], isActive: true, presenting: false), .accessory)
    }

    /// The Dock icon and Cmd-Tab entry come back with the window, while the user
    /// is in the app.
    func testAVisibleWindowInTheActiveAppMeansRegular() {
        window.orderFront(nil)

        XCTAssertEqual(ActivationPolicy.policy(for: [window], isActive: true, presenting: false), .regular)
    }

    /// The user is in another app, so the status item has to work from there —
    /// including over that app's full-screen Space. A `.regular` app's menu is
    /// not presented there, and the click would switch Spaces instead.
    func testAVisibleWindowInAnInactiveAppMeansAccessory() {
        window.orderFront(nil)

        XCTAssertEqual(ActivationPolicy.policy(for: [window], isActive: false, presenting: false), .accessory)
    }

    /// The status item's own window and the Agent mode overlay are not app
    /// windows: counting them would keep the app `.regular` with nothing open.
    func testAWindowAboveTheNormalLevelDoesNotCount() {
        window.level = .statusBar
        window.orderFront(nil)

        XCTAssertEqual(ActivationPolicy.policy(for: [window], isActive: true, presenting: false), .accessory)
    }

    /// The state a `refresh()` reads a pass after a bring-to-front started: the
    /// app is not active yet because the window server still has the activation,
    /// and the window the scene creates is not on screen yet. Read as the
    /// menu-bar state it took the policy back to `.accessory` mid-presentation,
    /// which is what left the window up but never front.
    func testAPresentationInFlightKeepsTheAppRegularBeforeItLands() {
        XCTAssertEqual(ActivationPolicy.policy(for: [], isActive: false, presenting: true), .regular)

        XCTAssertFalse(window.isVisible)
        XCTAssertEqual(ActivationPolicy.policy(for: [window], isActive: false, presenting: true), .regular)
    }

    /// A presentation only holds the policy up for itself. Once it has landed the
    /// usual rule decides again, or an app left in the menu bar would keep its
    /// Dock icon and break its own status menu over a full-screen Space.
    func testAFinishedPresentationLeavesThePolicyToTheUsualRule() {
        window.orderFront(nil)

        XCTAssertEqual(ActivationPolicy.policy(for: [window], isActive: true, presenting: true), .regular)
        XCTAssertEqual(ActivationPolicy.policy(for: [window], isActive: false, presenting: false), .accessory)
        XCTAssertEqual(ActivationPolicy.policy(for: [], isActive: false, presenting: false), .accessory)
    }
}
