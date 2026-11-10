import XCTest
@testable import Vibeduck

@MainActor
final class MenuBarDiagnosticsTests: XCTestCase {
    /// A 1512x982 screen's menu bar: the top 24 points, full width.
    private let menuBar = CGRect(x: 0, y: 958, width: 1512, height: 24)
    /// The status item's window, sitting in that menu bar at the right edge.
    private let statusItem = CGRect(x: 1400, y: 958, width: 24, height: 24)

    func testKeepsOnlyTheMostRecentEvents() {
        let diagnostics = MenuBarDiagnostics()
        for index in 0..<60 {
            diagnostics.record("event \(index)")
        }
        XCTAssertEqual(diagnostics.events.count, 40)
        XCTAssertEqual(diagnostics.events.first?.text, "event 20")
        XCTAssertEqual(diagnostics.events.last?.text, "event 59")
    }

    func testLinesAreOldestFirstAndCarryTheAge() {
        let diagnostics = MenuBarDiagnostics()
        diagnostics.record("first")
        diagnostics.record("second")

        let lines = diagnostics.lines(now: Date())

        XCTAssertEqual(lines.count, 2)
        XCTAssertTrue(lines[0].hasPrefix("0.0s ago"), lines[0])
        XCTAssertTrue(lines[0].hasSuffix("first"), lines[0])
        XCTAssertTrue(lines[1].hasSuffix("second"), lines[1])
    }

    // MARK: - Click classification

    func testClickOnTheStatusItemIsInsideItAndInTheMenuBar() {
        let click = MenuBarDiagnostics.classify(point: CGPoint(x: 1410, y: 970),
                                                statusItemFrame: statusItem,
                                                menuBarBand: menuBar)

        XCTAssertTrue(click.insideStatusItem)
        XCTAssertEqual(click.region, .menuBar)
    }

    func testClickInTheMenuBarButOffTheStatusItemIsOutsideIt() {
        let click = MenuBarDiagnostics.classify(point: CGPoint(x: 700, y: 970),
                                                statusItemFrame: statusItem,
                                                menuBarBand: menuBar)

        XCTAssertFalse(click.insideStatusItem)
        XCTAssertEqual(click.region, .menuBar)
    }

    func testClickBelowTheMenuBarIsElsewhere() {
        let click = MenuBarDiagnostics.classify(point: CGPoint(x: 700, y: 500),
                                                statusItemFrame: statusItem,
                                                menuBarBand: menuBar)

        XCTAssertFalse(click.insideStatusItem)
        XCTAssertEqual(click.region, .elsewhere)
    }

    /// Before the status item has a window there is nothing to be inside of, so
    /// the click still records — as outside it.
    func testClickWithNoStatusItemWindowIsOutsideIt() {
        let click = MenuBarDiagnostics.classify(point: CGPoint(x: 1410, y: 970),
                                                statusItemFrame: nil,
                                                menuBarBand: menuBar)

        XCTAssertFalse(click.insideStatusItem)
        XCTAssertEqual(click.region, .menuBar)
    }

    /// A click no screen holds cannot be placed in a menu bar, but it can still
    /// be inside the status item's frame.
    func testClickWithNoMenuBarBandIsElsewhere() {
        let click = MenuBarDiagnostics.classify(point: CGPoint(x: 1410, y: 970),
                                                statusItemFrame: statusItem,
                                                menuBarBand: nil)

        XCTAssertTrue(click.insideStatusItem)
        XCTAssertEqual(click.region, .elsewhere)
    }

    // MARK: - What the report carries

    /// The recorded text is exactly this, which is what keeps a raw coordinate
    /// out of a report meant to be handed to someone else.
    func testRecordedClickNamesTheButtonAndThePlaceAndNoCoordinate() {
        let diagnostics = MenuBarDiagnostics()
        diagnostics.record(click: .init(insideStatusItem: true, region: .menuBar), button: .left)

        XCTAssertEqual(diagnostics.events.map(\.text), ["left mouse down inside status item (menu bar)"])
    }

    func testRecordedRightClickOutsideTheStatusItemSaysSo() {
        let diagnostics = MenuBarDiagnostics()
        diagnostics.record(click: .init(insideStatusItem: false, region: .elsewhere), button: .right)

        XCTAssertEqual(diagnostics.events.map(\.text), ["right mouse down outside status item (elsewhere)"])
    }

    // MARK: - Monitor lifecycle

    /// A second start must not install a second monitor or a second set of
    /// observers: one stop has to be enough to undo it.
    func testStartIsIdempotent() {
        let diagnostics = MenuBarDiagnostics()
        defer { diagnostics.stopRecording() }

        diagnostics.startRecording()
        diagnostics.startRecording()

        XCTAssertTrue(diagnostics.isRecording)
        diagnostics.stopRecording()
        XCTAssertFalse(diagnostics.isRecording)
    }

    func testStopThenStartRecordsAgain() {
        let diagnostics = MenuBarDiagnostics()
        defer { diagnostics.stopRecording() }

        diagnostics.startRecording()
        diagnostics.stopRecording()
        diagnostics.startRecording()

        XCTAssertTrue(diagnostics.isRecording)
    }

    func testStopWhenNotRecordingIsHarmless() {
        let diagnostics = MenuBarDiagnostics()

        diagnostics.stopRecording()

        XCTAssertFalse(diagnostics.isRecording)
    }

    // MARK: - Locating the status item

    func testStatusItemFrameIsTheStatusBarLevelWindow() {
        let plain = window(CGRect(x: 100, y: 100, width: 400, height: 300))
        let item = window(statusItem)
        item.level = .statusBar

        XCTAssertEqual(MenuBarDiagnostics.statusItemFrame(in: [plain, item]), statusItem)
    }

    func testStatusItemFrameIsNilWithNoStatusBarWindow() {
        XCTAssertNil(MenuBarDiagnostics.statusItemFrame(in: [window(CGRect(x: 100, y: 100, width: 400, height: 300))]))
    }

    /// A window that never reaches the screen. `isReleasedWhenClosed` is off
    /// because a programmatic window defaults it on, and closing one that way
    /// frees it out from under the reference the test still holds.
    private func window(_ frame: CGRect) -> NSWindow {
        let window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        return window
    }

    // MARK: - Locating the menu bar

    func testMenuBarBandCoversTheTopOfTheScreen() throws {
        guard let screen = NSScreen.main else { throw XCTSkip("no screen in this environment") }

        let band = try XCTUnwrap(MenuBarDiagnostics.menuBarBand(containing: CGPoint(x: screen.frame.midX,
                                                                                   y: screen.frame.maxY - 1)))

        XCTAssertTrue(band.contains(CGPoint(x: screen.frame.midX, y: screen.frame.maxY - 1)))
        XCTAssertEqual(band.maxY, screen.frame.maxY, accuracy: 0.5)
    }

    func testMenuBarBandIsNilForAPointNoScreenHolds() {
        XCTAssertNil(MenuBarDiagnostics.menuBarBand(containing: CGPoint(x: -1_000_000, y: -1_000_000)))
    }
}
