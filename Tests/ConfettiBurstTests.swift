import XCTest
@testable import Vibeduck

/// ConfettiBurst's particle layout is a pure function of a deterministic hash,
/// so the burst must be identical on every replay and every value must land
/// in 0...1 (a value outside that range would fling a particle off-card).
final class ConfettiBurstTests: XCTestCase {
    func testHashIsDeterministic() {
        for i in 0..<40 {
            for salt in 1...3 {
                XCTAssertEqual(ConfettiBurst.hash(i, salt: salt), ConfettiBurst.hash(i, salt: salt))
            }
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
