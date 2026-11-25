import XCTest
@testable import Vibeduck

/// How a bulk re-sign and a bulk fix lay one 0…1 run across their records. The
/// loader under the status line reads it, and the sheet's copy of the record's own
/// progress is placed inside it, so a mistake here is a bar that jumps, stalls or
/// overshoots.
final class BulkResignRangeTests: XCTestCase {
    func testOneRecordCoversTheWholeRun() {
        XCTAssertEqual(SettingsView.bulkRange(index: 0, count: 1), 0.0..<1.0)
    }

    func testTheSlicesMeetAndTheLastOneEndsTheRun() {
        let count = 5
        let ranges = (0..<count).map { SettingsView.bulkRange(index: $0, count: count) }
        XCTAssertEqual(ranges.first?.lowerBound, 0)
        XCTAssertEqual(ranges.last?.upperBound, 1, "the loader has to reach 100% on the last record")
        for (previous, next) in zip(ranges, ranges.dropFirst()) {
            XCTAssertEqual(previous.upperBound, next.lowerBound, accuracy: 0.0000001,
                           "a gap or an overlap shows as a bar that jumps")
        }
    }

    func testEverySliceIsAForwardRange() {
        for count in 1...20 {
            for index in 0..<count {
                let range = SettingsView.bulkRange(index: index, count: count)
                XCTAssertLessThan(range.lowerBound, range.upperBound,
                                  "an empty slice is a loader that cannot move")
                XCTAssertGreaterThanOrEqual(range.lowerBound, 0)
                XCTAssertLessThanOrEqual(range.upperBound, 1)
            }
        }
    }

    /// Counting an empty list divides by zero, and `0 / 0` is a not-a-number: the
    /// range keeps it and every percentage derived from it is not a number too, which
    /// traps when the loader prints it. Both callers guard against an empty list
    /// today, so this holds the arithmetic safe for the caller that stops guarding.
    func testAnEmptyRunStillGivesAUsableRange() {
        let range = SettingsView.bulkRange(index: 0, count: 0)
        XCTAssertEqual(range, 0.0..<1.0)
        XCTAssertTrue(range.lowerBound.isFinite)
        XCTAssertTrue(range.upperBound.isFinite)
    }
}
