import XCTest
@testable import Vibeduck

/// Snappy raw-block decoding, which reads LevelDB table blocks from files a browser
/// wrote. The known vectors are hand-encoded from the format description, and the
/// fuzz loop feeds it hostile input and requires a throw or a value, never a trap.
final class SnappyTests: XCTestCase {

    /// Deterministic generator (SplitMix64), so every run sees the same inputs.
    private struct SeededGenerator: RandomNumberGenerator {
        private var state: UInt64

        init(seed: UInt64) { state = seed }

        mutating func next() -> UInt64 {
            state &+= 0x9e37_79b9_7f4a_7c15
            var z = state
            z = (z ^ (z >> 30)) &* 0xbf58_476d_1ce4_e5b9
            z = (z ^ (z >> 27)) &* 0x94d0_49bb_1331_11eb
            return z ^ (z >> 31)
        }
    }

    private func decode(_ bytes: [UInt8]) throws -> [UInt8] {
        try Snappy.decompress(bytes[...])
    }

    private func text(_ value: String) -> [UInt8] { Array(value.utf8) }

    // MARK: - Known vectors

    func testEmptyStreamDecodesToNothing() throws {
        XCTAssertEqual(try decode([0x00]), [])
    }

    func testSingleLiteralByte() throws {
        XCTAssertEqual(try decode([0x01, 0x00, 0x61]), text("a"))
    }

    func testOneByteOffsetCopyExtendsARun() throws {
        // "a" as a literal, then a copy of 9 bytes at offset 1.
        XCTAssertEqual(try decode([0x0a, 0x00, 0x61, 0x15, 0x01]), text("aaaaaaaaaa"))
    }

    func testTwoByteOffsetCopyRepeatsAPattern() throws {
        // "abc" as a literal, then a copy of 9 bytes at offset 3.
        XCTAssertEqual(try decode([0x0c, 0x08, 0x61, 0x62, 0x63, 0x22, 0x03, 0x00]),
                       text("abcabcabcabc"))
    }

    func testFourByteOffsetCopyRepeatsAPattern() throws {
        // "wxyz" as a literal, then a copy of 4 bytes at offset 4 with a 32-bit offset.
        XCTAssertEqual(try decode([0x08, 0x0c, 0x77, 0x78, 0x79, 0x7a, 0x0f, 0x04, 0x00, 0x00, 0x00]),
                       text("wxyzwxyz"))
    }

    func testLiteralLongerThanSixtyBytesCarriesAnExtraLengthByte() throws {
        let payload = (0..<70).map { UInt8($0) }
        // Preamble 70, then a literal tag for 60+ with one length byte holding 69.
        let stream: [UInt8] = [0x46, 0xf0, 0x45] + payload
        XCTAssertEqual(try decode(stream), payload)
    }

    // MARK: - Round trip

    /// A literal-only encoder, the simplest valid Snappy stream. Round-tripping
    /// through it checks every literal length form the decoder accepts.
    private func literalOnlyEncode(_ data: [UInt8]) -> [UInt8] {
        var out: [UInt8] = []
        var n = UInt64(data.count)
        repeat {
            var byte = UInt8(n & 0x7f)
            n >>= 7
            if n > 0 { byte |= 0x80 }
            out.append(byte)
        } while n > 0

        var start = 0
        while start < data.count {
            let length = min(data.count - start, 1 << 24)
            let count = length - 1
            if count < 60 {
                out.append(UInt8(count << 2))
            } else {
                let extra = count < 0x100 ? 1 : count < 0x1_0000 ? 2 : count < 0x100_0000 ? 3 : 4
                out.append(UInt8((59 + extra) << 2))
                for i in 0..<extra { out.append(UInt8((count >> (8 * i)) & 0xff)) }
            }
            out += data[start..<(start + length)]
            start += length
        }
        return out
    }

    func testRoundTripAcrossLiteralLengthForms() throws {
        var generator = SeededGenerator(seed: 0xC0FFEE)
        for size in [0, 1, 59, 60, 61, 255, 256, 257, 65_535, 65_536, 70_000] {
            let data = (0..<size).map { _ in UInt8.random(in: 0...255, using: &generator) }
            XCTAssertEqual(try decode(literalOnlyEncode(data)), data, "size \(size)")
        }
    }

    // MARK: - Malformed input throws

    func testEmptyInputIsTruncated() {
        XCTAssertThrowsError(try decode([]))
    }

    func testUnterminatedPreambleIsTruncated() {
        XCTAssertThrowsError(try decode([0x80]))
    }

    func testLiteralRunningPastTheInputIsTruncated() {
        // Declares 5 bytes of literal and supplies 1.
        XCTAssertThrowsError(try decode([0x05, 0x10, 0x61])) { error in
            XCTAssertEqual(error as? Snappy.DecodeError, .truncated)
        }
    }

    func testCopyBeforeAnyOutputHasABadOffset() {
        XCTAssertThrowsError(try decode([0x04, 0x01, 0x05])) { error in
            XCTAssertEqual(error as? Snappy.DecodeError, .badOffset)
        }
    }

    func testCopyWithMissingOffsetBytesIsTruncated() {
        XCTAssertThrowsError(try decode([0x04, 0x02])) { error in
            XCTAssertEqual(error as? Snappy.DecodeError, .truncated)
        }
    }

    func testOutputShorterThanDeclaredIsABadLength() {
        XCTAssertThrowsError(try decode([0x05, 0x08, 0x61, 0x62, 0x63])) { error in
            XCTAssertEqual(error as? Snappy.DecodeError, .badLength)
        }
    }

    func testOutputLongerThanDeclaredIsABadLength() {
        XCTAssertThrowsError(try decode([0x02, 0x08, 0x61, 0x62, 0x63])) { error in
            XCTAssertEqual(error as? Snappy.DecodeError, .badLength)
        }
    }

    func testDeclaredSizeFarBeyondTheInputIsRefusedBeforeAllocating() {
        XCTAssertThrowsError(try decode([0xff, 0xff, 0xff, 0xff, 0x0f])) { error in
            XCTAssertEqual(error as? Snappy.DecodeError, .badLength)
        }
    }

    // MARK: - Fuzz

    /// Random streams, and valid streams with bytes flipped or cut short. Each one
    /// must either decode or throw. A trap would stop the test run, so reaching the
    /// end of the loop is the assertion.
    func testTenThousandHostileInputsThrowOrDecodeAndNeverTrap() {
        var generator = SeededGenerator(seed: 0x5EED_2026)
        let seeds: [[UInt8]] = [
            [0x0a, 0x00, 0x61, 0x15, 0x01],
            [0x0c, 0x08, 0x61, 0x62, 0x63, 0x22, 0x03, 0x00],
            [0x08, 0x0c, 0x77, 0x78, 0x79, 0x7a, 0x0f, 0x04, 0x00, 0x00, 0x00],
        ]

        var decoded = 0
        var rejected = 0
        for iteration in 0..<10_000 {
            let input: [UInt8]
            if iteration % 2 == 0 {
                let count = Int.random(in: 0...300, using: &generator)
                input = (0..<count).map { _ in UInt8.random(in: 0...255, using: &generator) }
            } else {
                var mutated = seeds[iteration % seeds.count]
                for _ in 0..<Int.random(in: 1...3, using: &generator) {
                    mutated[Int.random(in: 0..<mutated.count, using: &generator)] =
                        UInt8.random(in: 0...255, using: &generator)
                }
                if Bool.random(using: &generator) {
                    mutated.removeLast(Int.random(in: 0..<mutated.count, using: &generator))
                }
                input = mutated
            }

            do {
                _ = try Snappy.decompress(input[...])
                decoded += 1
            } catch {
                rejected += 1
            }
        }
        XCTAssertEqual(decoded + rejected, 10_000)
        XCTAssertGreaterThan(rejected, 0, "random input should exercise the error paths")
    }
}
