import XCTest
@testable import Vibeduck

/// Pins the reveal's time-of-day greeting, its copy keys, and the glyph each mode draws.
final class RevealMotionTests: XCTestCase {

    func testGreetingFollowsTheHourOfDay() {
        XCTAssertEqual(RevealGreeting.key(forHour: 0), "reveal.greeting.evening")
        XCTAssertEqual(RevealGreeting.key(forHour: 4), "reveal.greeting.evening")
        XCTAssertEqual(RevealGreeting.key(forHour: 5), "reveal.greeting.morning")
        XCTAssertEqual(RevealGreeting.key(forHour: 11), "reveal.greeting.morning")
        XCTAssertEqual(RevealGreeting.key(forHour: 12), "reveal.greeting.afternoon")
        XCTAssertEqual(RevealGreeting.key(forHour: 17), "reveal.greeting.afternoon")
        XCTAssertEqual(RevealGreeting.key(forHour: 18), "reveal.greeting.evening")
        XCTAssertEqual(RevealGreeting.key(forHour: 23), "reveal.greeting.evening")
    }

    func testCurrentKeyReadsTheHourInTheGivenCalendar() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Saigon")!
        let date = calendar.date(from: DateComponents(year: 2026, month: 11, day: 7, hour: 14))!
        XCTAssertEqual(RevealGreeting.currentKey(now: date, calendar: calendar), "reveal.greeting.afternoon")
    }

    @MainActor
    func testEveryGreetingVariantHasCopyInBothModeTables() {
        for hour in [7, 14, 21] {
            let key = RevealGreeting.key(forHour: hour)
            XCTAssertNotNil(CopyTables.lookup(key, table: CopyTables.standard), "\(key) missing from standard table")
            XCTAssertNotNil(CopyTables.lookup(key, table: CopyTables.agent), "\(key) missing from agent table")
        }
    }

    func testDropGlyphIsAPuzzlePieceInStandardAndTheCrateInAgent() {
        XCTAssertEqual(DropGlyph.symbolName(for: .standard), "puzzlepiece.extension")
        XCTAssertEqual(DropGlyph.symbolName(for: .agent), "shippingbox.fill")
    }

    func testStampTiltRotatesOnlyWhenMotionIsAllowed() {
        XCTAssertEqual(Theme.Motion.stampTilt(stamped: true, reduceMotion: false), -12)
        XCTAssertEqual(Theme.Motion.stampTilt(stamped: false, reduceMotion: false), 0)
        // Reduce Motion keeps the seal upright: rotation is movement, not fade.
        XCTAssertEqual(Theme.Motion.stampTilt(stamped: true, reduceMotion: true), 0)
        XCTAssertEqual(Theme.Motion.stampTilt(stamped: false, reduceMotion: true), 0)
    }
}
