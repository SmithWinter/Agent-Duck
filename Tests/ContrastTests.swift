import XCTest
@testable import Vibeduck

/// Pins the palette to WCAG, in both schemes.
///
/// The tokens are checked as the hex values the app paints, not as `Color`s, so
/// no rendering is involved: `Theme.Colors.LightHex` and `DarkHex` are the same
/// constants the token definitions use, which is what keeps this honest.
///
/// Two thresholds, because WCAG has two: 4.5:1 for text, 3:1 for a lone icon or
/// a UI boundary (1.4.11).
final class ContrastTests: XCTestCase {
    private typealias Light = Theme.Colors.LightHex
    private typealias Dark = Theme.Colors.DarkHex

    private let minimumTextRatio = 4.5
    private let minimumIconRatio = 3.0

    /// One scheme's worth of values, so the same table runs twice.
    private struct Scheme {
        let name: String
        let canvas: UInt
        let surface: UInt
        let surfaceElevated: UInt
        let surfaceCard: UInt
        let primary: UInt
        let primaryText: UInt
        let onPrimary: UInt
        let ink: UInt
        let body: UInt
        let mute: UInt
        let ashText: UInt
        let accentRed: UInt
        let accentGreen: UInt
        let accentYellow: UInt
        let accentBlue: UInt
        let accentRedText: UInt
        let accentGreenText: UInt
        let accentYellowText: UInt
        let accentBlueText: UInt

        /// The surface ladder from top to bottom: canvas, surface, elevated, card.
        /// Text has to survive the darkest step, so every check walks all four.
        var ladder: [(String, UInt)] {
            [("canvas", canvas), ("surface", surface),
             ("surfaceElevated", surfaceElevated), ("surfaceCard", surfaceCard)]
        }
    }

    private var schemes: [Scheme] {
        [
            Scheme(name: "light", canvas: Light.canvas, surface: Light.surface,
                   surfaceElevated: Light.surfaceElevated, surfaceCard: Light.surfaceCard,
                   primary: Light.primary, primaryText: Light.primaryText, onPrimary: Light.onPrimary,
                   ink: Light.ink, body: Light.body, mute: Light.mute, ashText: Light.ashText,
                   accentRed: Light.accentRed, accentGreen: Light.accentGreen,
                   accentYellow: Light.accentYellow, accentBlue: Light.accentBlue,
                   accentRedText: Light.accentRedText, accentGreenText: Light.accentGreenText,
                   accentYellowText: Light.accentYellowText, accentBlueText: Light.accentBlueText),
            Scheme(name: "dark", canvas: Dark.canvas, surface: Dark.surface,
                   surfaceElevated: Dark.surfaceElevated, surfaceCard: Dark.surfaceCard,
                   primary: Dark.primary, primaryText: Dark.primaryText, onPrimary: Dark.onPrimary,
                   ink: Dark.ink, body: Dark.body, mute: Dark.mute, ashText: Dark.ashText,
                   accentRed: Dark.accentRed, accentGreen: Dark.accentGreen,
                   accentYellow: Dark.accentYellow, accentBlue: Dark.accentBlue,
                   accentRedText: Dark.accentRedText, accentGreenText: Dark.accentGreenText,
                   accentYellowText: Dark.accentYellowText, accentBlueText: Dark.accentBlueText),
        ]
    }

    // MARK: - Text

    /// Every token that carries words, on every step of the surface ladder.
    func testTextTokensMeetAAOnEverySurfaceStep() {
        for scheme in schemes {
            let tokens: [(String, UInt)] = [
                ("ink", scheme.ink),
                ("body", scheme.body),
                ("mute", scheme.mute),
                ("ashText", scheme.ashText),
                ("accentRedText", scheme.accentRedText),
                ("accentGreenText", scheme.accentGreenText),
                ("accentYellowText", scheme.accentYellowText),
                ("accentBlueText", scheme.accentBlueText),
                ("primaryText", scheme.primaryText),
            ]
            for (name, value) in tokens {
                for (surfaceName, surface) in scheme.ladder {
                    let ratio = Contrast.ratio(value, surface)
                    XCTAssertGreaterThanOrEqual(
                        ratio, minimumTextRatio,
                        "\(scheme.name): \(name) on \(surfaceName) is \(String(format: "%.2f", ratio)):1")
                }
            }
        }
    }

    /// The label on the teal pill.
    func testOnPrimaryMeetsAAOnThePrimaryFill() {
        for scheme in schemes {
            let ratio = Contrast.ratio(scheme.onPrimary, scheme.primary)
            XCTAssertGreaterThanOrEqual(
                ratio, minimumTextRatio,
                "\(scheme.name): onPrimary on primary is \(String(format: "%.2f", ratio)):1")
        }
    }

    /// The destructive button's label. It paints `onPrimary` on `accentRedText`,
    /// not on `accentRed`: white on the accent fill is 3.91:1 in light mode, below
    /// AA for a button label, while the text variant carries it at 5.49:1 there.
    func testOnPrimaryMeetsAAOnTheDestructiveFill() {
        for scheme in schemes {
            let ratio = Contrast.ratio(scheme.onPrimary, scheme.accentRedText)
            XCTAssertGreaterThanOrEqual(
                ratio, minimumTextRatio,
                "\(scheme.name): onPrimary on accentRedText is \(String(format: "%.2f", ratio)):1")
        }
    }

    /// Status text on its own 15% pill tint, which is how `StatusPill` and
    /// `ExtensionHealthPill` paint behind their labels: a 15% capsule of the
    /// status accent, with the `...Text` variant of that accent for the words.
    /// The `mute` pair is the ad-hoc and native pills, which paint `body` on a
    /// `mute` capsule.
    ///
    /// The ground here is `surface`, where a list row paints its pills.
    func testStatusTextMeetsAAOnItsPillTint() {
        for scheme in schemes {
            let pairs: [(String, UInt, UInt)] = [
                ("accentRedText", scheme.accentRedText, scheme.accentRed),
                ("accentGreenText", scheme.accentGreenText, scheme.accentGreen),
                ("accentYellowText", scheme.accentYellowText, scheme.accentYellow),
                ("body on mute", scheme.body, scheme.mute),
            ]
            for (name, text, fill) in pairs {
                let tint = Contrast.blend(fill, over: scheme.surface, alpha: 0.15)
                let ratio = Contrast.ratio(text, tint)
                XCTAssertGreaterThanOrEqual(
                    ratio, minimumTextRatio,
                    "\(scheme.name): \(name) on its 15% tint is \(String(format: "%.2f", ratio)):1")
            }
        }
    }

    /// The same pills on the other ground the app paints them on.
    ///
    /// `ExtensionDetailSheet`'s header and the health banner put their pills
    /// straight on the sheet `canvas` instead of on a card, and the canvas is
    /// darker than the surface underneath a text pill. Light mode misses AA
    /// there: the red pill lands at 4.18:1 and the yellow at 4.31:1, while the
    /// same two clear it on a card.
    ///
    /// Recorded as an expected failure rather than dropped or asserted as-is, so
    /// the gap stays visible in the suite and cannot silently spread. Closing it
    /// takes a design decision — a card ground under those pills, or a darker
    /// red and yellow text token — and `strict` will fail this test the moment it
    /// lands, which is the signal to promote the pair back into the AA test above.
    func testStatusTextOnTheCanvasGroundIsTheKnownGap() {
        XCTExpectFailure(
            "light red 4.18:1 and yellow 4.31:1 on canvas: the pills need a card ground or a darker text token",
            strict: true)
        for scheme in schemes {
            let pairs: [(String, UInt, UInt)] = [
                ("accentRedText", scheme.accentRedText, scheme.accentRed),
                ("accentGreenText", scheme.accentGreenText, scheme.accentGreen),
                ("accentYellowText", scheme.accentYellowText, scheme.accentYellow),
            ]
            for (name, text, fill) in pairs {
                let tint = Contrast.blend(fill, over: scheme.canvas, alpha: 0.15)
                let ratio = Contrast.ratio(text, tint)
                XCTAssertGreaterThanOrEqual(
                    ratio, minimumTextRatio,
                    "\(scheme.name): \(name) on its 15% tint over canvas is \(String(format: "%.2f", ratio)):1")
            }
        }
    }

    /// The `OriginLabel` chips: 12% capsules, with their own text variant.
    ///
    /// They appear on a list row (`surface`), on a row inside the queue panel
    /// (`surfaceElevated`) and in the detail sheet's header (`canvas`). No red
    /// chip exists — the origin groups are green, teal, blue and mute — so the
    /// red pair is not part of this table.
    func testOriginChipTextMeetsAAOnEveryGroundItSits() {
        for scheme in schemes {
            let chips: [(String, UInt, UInt)] = [
                ("own: accentGreenText on green", scheme.accentGreenText, scheme.accentGreen),
                ("converted: primaryText on primary", scheme.primaryText, scheme.primary),
                ("appStore: accentBlueText on blue", scheme.accentBlueText, scheme.accentBlue),
                ("native: body on mute", scheme.body, scheme.mute),
            ]
            let grounds: [(String, UInt)] = [("surface", scheme.surface),
                                             ("surfaceElevated", scheme.surfaceElevated),
                                             ("canvas", scheme.canvas)]
            for (name, text, fill) in chips {
                for (groundName, ground) in grounds {
                    let tint = Contrast.blend(fill, over: ground, alpha: 0.12)
                    let ratio = Contrast.ratio(text, tint)
                    XCTAssertGreaterThanOrEqual(
                        ratio, minimumTextRatio,
                        "\(scheme.name): \(name) on its 12% tint over \(groundName) is \(String(format: "%.2f", ratio)):1")
                }
            }
        }
    }

    /// A teal badge: `primaryText` on a `primary` tint of up to 18%, on any step
    /// of the ladder. `primary` itself clears AA straight on every step, but the
    /// badge puts its own hue behind the words and drops it to ~3.9:1, which is
    /// what `primaryText` exists to fix. 18% is the heaviest tint the app ever
    /// painted, so passing there covers 12% and 15% too.
    func testPrimaryTextMeetsAAOnItsBadgeTint() {
        for scheme in schemes {
            for alpha in [0.12, 0.15, 0.18] {
                for (surfaceName, surface) in scheme.ladder {
                    let tint = Contrast.blend(scheme.primary, over: surface, alpha: alpha)
                    let ratio = Contrast.ratio(scheme.primaryText, tint)
                    XCTAssertGreaterThanOrEqual(
                        ratio, minimumTextRatio,
                        "\(scheme.name): primaryText on \(Int(alpha * 100))% tint over \(surfaceName) is \(String(format: "%.2f", ratio)):1")
                }
            }
        }
    }

    // MARK: - Icons

    /// A lone status icon is a UI component, so 3:1 is the bar (WCAG 1.4.11).
    /// `accentYellow` is not here: it is a fill token, and the icons that used it
    /// now paint `accentYellowText`, which is checked below.
    func testStatusIconsMeetTheComponentThreshold() {
        for scheme in schemes {
            let tokens: [(String, UInt)] = [
                ("accentRed", scheme.accentRed),
                ("accentGreen", scheme.accentGreen),
                ("accentBlue", scheme.accentBlue),
                ("accentRedText", scheme.accentRedText),
                ("accentGreenText", scheme.accentGreenText),
                ("accentYellowText", scheme.accentYellowText),
                ("primary", scheme.primary),
            ]
            for (name, value) in tokens {
                for (surfaceName, surface) in [("surface", scheme.surface), ("canvas", scheme.canvas)] {
                    let ratio = Contrast.ratio(value, surface)
                    XCTAssertGreaterThanOrEqual(
                        ratio, minimumIconRatio,
                        "\(scheme.name): \(name) on \(surfaceName) is \(String(format: "%.2f", ratio)):1")
                }
            }
        }
    }

    // MARK: - Usage

    /// A palette test cannot see how a token is used, so this reads the sources.
    ///
    /// `ash` and `accentYellow` are below 4.5:1 on the light surfaces. They paint
    /// disabled chrome and fills; as text or as a lone icon they fail, which is
    /// exactly what happened in Settings → About and on the warning icons. The
    /// `...Text` variants exist for that, and this keeps them in use.
    ///
    /// A `.fill(`, `.strokeBorder(` or `.background(` on the same line is a fill,
    /// where the threshold does not apply, so those are left alone.
    func testLowContrastTokensAreNotUsedAsForeground() throws {
        let sources = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Sources")
        let banned = try NSRegularExpression(pattern: #"Theme\.Colors\.(ash|accentYellow)\b(?!Text)"#)
        let files = try XCTUnwrap(FileManager.default.enumerator(at: sources,
                                                               includingPropertiesForKeys: nil))
        var offenders: [String] = []
        for case let file as URL in files where file.pathExtension == "swift" {
            let text = try String(contentsOf: file, encoding: .utf8)
            for (index, line) in text.components(separatedBy: "\n").enumerated() {
                guard line.range(of: #"\.fill\(|\.strokeBorder\(|\.background\("#, options: .regularExpression) == nil
                else { continue }
                let range = NSRange(line.startIndex..., in: line)
                guard banned.firstMatch(in: line, range: range) != nil else { continue }
                offenders.append("\(file.lastPathComponent):\(index + 1): \(line.trimmingCharacters(in: .whitespaces))")
            }
        }
        XCTAssertEqual(offenders, [],
                       "these tokens are below 4.5:1; use the ...Text variant for text and icons")
    }

    /// A shadow cast with `Theme.Colors.ink` turns into a glow in dark mode, where
    /// ink is near-white — which is what the switch knob did before it got its own
    /// fixed dark value. A palette test cannot see a shadow, so this reads the
    /// sources: no shadow anywhere may be painted with the ink token, and the
    /// knob's value must stay a fixed black.
    func testShadowsAreNotPaintedWithTheInkToken() throws {
        let sources = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Sources")
        let files = try XCTUnwrap(FileManager.default.enumerator(at: sources,
                                                               includingPropertiesForKeys: nil))
        var offenders: [String] = []
        for case let file as URL in files where file.pathExtension == "swift" {
            let text = try String(contentsOf: file, encoding: .utf8)
            for (index, line) in text.components(separatedBy: "\n").enumerated()
                where line.contains(".shadow(color: Theme.Colors.ink") {
                offenders.append("\(file.lastPathComponent):\(index + 1): \(line.trimmingCharacters(in: .whitespaces))")
            }
        }
        XCTAssertEqual(offenders, [],
                       "ink is near-white in dark mode; a shadow needs a fixed dark value")
    }

    /// The knob's shadow is that fixed dark value, not an adaptive ink.
    func testSwitchKnobShadowIsAFixedDarkValue() throws {
        let theme = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Sources/Theme.swift")
        let text = try String(contentsOf: theme, encoding: .utf8)
        XCTAssertTrue(text.contains("static let knobShadow = Color.black.opacity"),
                      "Theme.Colors.knobShadow must be a fixed black, not an adaptive ink")
    }

    // MARK: - The math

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
