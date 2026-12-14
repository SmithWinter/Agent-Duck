import XCTest
@testable import Vibeduck

/// ConfettiBurst's particle layout is a pure function of a deterministic hash,
/// so the burst must be identical on every replay and every value must land
/// in 0...1 (a value outside that range would fling a particle off-card).
final class ConfettiBurstTests: XCTestCase {
    /// Pinned values for the first particles. A change to the formula moves them,
    /// and the burst the app replays — on the delivered card and on the batch's
    /// finish — would no longer be the one that was reviewed.
    func testHashIsDeterministic() {
        let expected: [(i: Int, salt: Int, value: Double)] = [
            (0, 1, 0.325611427055), (0, 2, 0.809039696258), (0, 3, 0.726176985139),
            (1, 1, 0.294930943994), (1, 2, 0.732614639945), (1, 3, 0.355049011298),
            (2, 1, 0.641847326489), (2, 2, 0.212131452889), (2, 3, 0.885202342630),
            (3, 1, 0.041254700975), (3, 2, 0.272660064707), (3, 3, 0.326627837849),
        ]
        for entry in expected {
            XCTAssertEqual(ConfettiBurst.hash(entry.i, salt: entry.salt), entry.value,
                           accuracy: 1e-9,
                           "particle \(entry.i), salt \(entry.salt)")
        }
    }

    func testHashStaysInUnitRange() {
        for i in 0..<200 {
            for salt in 1...7 {
                let v = ConfettiBurst.hash(i, salt: salt)
                XCTAssertGreaterThanOrEqual(v, 0)
                XCTAssertLessThan(v, 1)
            }
        }
    }

    func testHashSpreadsAcrossParticles() {
        // Not a real distribution test — just guards against a hash that
        // collapses to one value and makes all 40 particles identical.
        let values = Set((0..<40).map { ConfettiBurst.hash($0, salt: 1) })
        XCTAssertGreaterThan(values.count, 30)
    }
}
