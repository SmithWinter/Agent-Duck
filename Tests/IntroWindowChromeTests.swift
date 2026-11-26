import XCTest
@testable import Vibeduck

/// The intro-family windows (Welcome, What's New) are sized in code and must never
/// outgrow the screen they open on: the visible frame already excludes the menu bar
/// and Dock, and the close/CTA buttons sit at the bottom of the content.
@MainActor
final class IntroWindowChromeTests: XCTestCase {

    func testASizeThatFitsIsKeptUnchanged() {
        let frame = NSRect(x: 0, y: 0, width: 1280, height: 800)
        let size = NSSize(width: 560, height: 680)
        XCTAssertEqual(IntroWindowChrome.clampedSize(size, visibleFrame: frame), size)
    }

    /// The 680 pt What's New window does not fit a 650 pt visible frame (a 720 pt
    /// screen minus menu bar and Dock), so its height is clamped to the frame.
    func testAHeightBeyondTheVisibleFrameIsClamped() {
        let frame = NSRect(x: 0, y: 0, width: 1280, height: 650)
        let clamped = IntroWindowChrome.clampedSize(NSSize(width: 560, height: 680), visibleFrame: frame)
        XCTAssertEqual(clamped.height, 650)
        XCTAssertEqual(clamped.width, 560)
    }

    /// A window that still fits the visible frame keeps its full size.
    func testAHeightWithinTheVisibleFrameIsKept() {
        let frame = NSRect(x: 0, y: 0, width: 1280, height: 700)
        let clamped = IntroWindowChrome.clampedSize(NSSize(width: 560, height: 680), visibleFrame: frame)
        XCTAssertEqual(clamped.height, 680)
    }

    func testAWidthBeyondTheVisibleFrameIsClamped() {
        let frame = NSRect(x: 0, y: 0, width: 500, height: 800)
        let clamped = IntroWindowChrome.clampedSize(NSSize(width: 560, height: 680), visibleFrame: frame)
        XCTAssertEqual(clamped.width, 500)
        XCTAssertEqual(clamped.height, 680)
    }

    /// A window that cannot find a screen (test host, off-screen display) keeps its
    /// requested size rather than collapsing to zero.
    func testNoScreenKeepsTheRequestedSize() {
        let size = NSSize(width: 560, height: 680)
        XCTAssertEqual(IntroWindowChrome.clampedSize(size, visibleFrame: nil), size)
    }
}
