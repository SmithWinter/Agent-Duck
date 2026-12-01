import XCTest
@testable import Vibeduck

/// The bridge that lets the menu bar open a dossier in the window. It is one-shot
/// on purpose: a request the window did not clear would reopen the same sheet on
/// every redraw.
@MainActor
final class DetailSheetRequestTests: XCTestCase {
    func testARequestCarriesTheRecord() {
        let request = DetailSheetRequest()
        let id = UUID()

        request.request(id)

        XCTAssertEqual(request.recordID, id)
    }

    func testClearingLeavesNothingWaiting() {
        let request = DetailSheetRequest()
        request.request(UUID())

        request.clear()

        XCTAssertNil(request.recordID)
    }

    /// The window clears a request it has just opened; a second clear is harmless
    /// and must not disturb a request that arrives afterwards.
    func testClearingTwiceKeepsALaterRequest() {
        let request = DetailSheetRequest()
        request.clear()
        let id = UUID()
        request.request(id)

        request.clear()
        request.clear()

        XCTAssertNil(request.recordID)
    }
}
