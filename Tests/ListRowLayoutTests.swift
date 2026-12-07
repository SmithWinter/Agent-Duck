import XCTest
@testable import Vibeduck

/// The two row kinds of an extension list share one trailing cluster, so their
/// origin pills line up only while both reserve the same slot for the row menu:
/// the ellipsis control on a record row, and the invisible placeholder a native
/// row carries in its place.
@MainActor
final class ListRowLayoutTests: XCTestCase {
    /// The menu is a 15 pt glyph in a square click target — 28 pt, the smallest
    /// target macOS asks for. A placeholder that is narrower than this leaves the
    /// native row's pill further right than the record row's, which is the drift
    /// the aligned pills were meant to end.
    func testTheRowMenuSlotIsOneClickTargetWide() {
        XCTAssertEqual(SettingsView.rowMenuSlotWidth, 28)
    }
}
