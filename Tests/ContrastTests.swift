import XCTest
@testable import Vibeduck

/// Pins the light-mode status text to WCAG AA. Status text must reach 4.5:1
/// on white and on its accent's 15% pill tint, which is how the status pills
/// paint behind their labels.
final class ContrastTests: XCTestCase {
    private typealias LightHex = Theme.Colors.LightHex

    private let white: UInt = 0xFFFFFF
    private let minimumTextRatio = 4.5

    /// A text token paired with the fill it sits on.
    private struct TextPair {
        let name: String
        let text: UInt
        let fill: UInt
    }

    private var textPairs: [TextPair] {
        [
            TextPair(name: "accentRedText", text: LightHex.accentRedText, fill: LightHex.accentRed),
            TextPair(name: "accentGreenText", text: LightHex.accentGreenText, fill: LightHex.accentGreen),
            TextPair(name: "accentYellowText", text: LightHex.accentYellowText, fill: LightHex.accentYellow),
            TextPair(name: "ashText", text: LightHex.ashText, fill: LightHex.ash),
        ]
    }

    func testStatusTextMeetsAAOnWhite() {
        for pair in textPairs {
            let ratio = Contrast.ratio(pair.text, white)
            XCTAssertGreaterThanOrEqual(
                ratio, minimumTextRatio,
                "\(pair.name) on white is \(String(format: "%.2f", ratio)):1")
        }
    }

    func testStatusTextMeetsAAOnItsPillTint() {
        for pair in textPairs {
            let tint = Contrast.blend(pair.fill, over: white, alpha: 0.15)
            let ratio = Contrast.ratio(pair.text, tint)
            XCTAssertGreaterThanOrEqual(
                ratio, minimumTextRatio,
                "\(pair.name) on its 15% tint is \(String(format: "%.2f", ratio)):1")
        }
    }

    func testRelativeLuminanceMatchesWCAGReferencePoints() {
        XCTAssertEqual(Contrast.relativeLuminance(0xFFFFFF), 1, accuracy: 0.0001)
        XCTAssertEqual(Contrast.relativeLuminance(0x000000), 0, accuracy: 0.0001)
    }

    func testRatioMatchesWCAGReferencePoints() {
        XCTAssertEqual(Contrast.ratio(0x000000, 0xFFFFFF), 21, accuracy: 0.001)
        // #767676 is the lightest neutral grey that reaches 4.5:1 on white.
        XCTAssertEqual(Contrast.ratio(0x767676, 0xFFFFFF), 4.54, accuracy: 0.01)
        XCTAssertEqual(Contrast.ratio(0xFFFFFF, 0x767676), Contrast.ratio(0x767676, 0xFFFFFF), accuracy: 0.0001)
    }

    func testBlendComposesPerChannel() {
        XCTAssertEqual(Contrast.blend(0x000000, over: 0xFFFFFF, alpha: 0.5), 0x808080)
        XCTAssertEqual(Contrast.blend(0xFFFFFF, over: 0x000000, alpha: 1), 0xFFFFFF)
        XCTAssertEqual(Contrast.blend(0xFFFFFF, over: 0x000000, alpha: 0), 0x000000)
    }
}
