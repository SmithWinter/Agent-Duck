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
    /// The yellow pill paints its own `accentYellowText` as the fill too — the
    /// plain `accentYellow` is too light to read as a tint at 15% — so that
    /// pair checks the text variant on itself, the way the app paints it.
    /// The `mute` pair is the ad-hoc and native pills, which paint `body` on a
    /// `mute` capsule.
    ///
    /// The ground here is `surface`, where a list row paints its pills.
    func testStatusTextMeetsAAOnItsPillTint() {
        for scheme in schemes {
            let pairs: [(String, UInt, UInt)] = [
                ("accentRedText", scheme.accentRedText, scheme.accentRed),
                ("accentGreenText", scheme.accentGreenText, scheme.accentGreen),
                ("accentYellowText", scheme.accentYellowText, scheme.accentYellowText),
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

    /// The status pills' red and yellow text miss AA on the bare sheet canvas
    /// (4.18:1 and 4.31:1 in Light), so the dossier's header carries a card
    /// ground and the pills no longer sit on canvas anywhere. Pinned to the
    /// card ground they actually paint on, which they clear.
    func testStatusTextMeetsAAOnTheCardGroundItSits() {
        for scheme in schemes {
            let pairs: [(String, UInt, UInt)] = [
                ("accentRedText", scheme.accentRedText, scheme.accentRed),
                ("accentGreenText", scheme.accentGreenText, scheme.accentGreen),
                ("accentYellowText", scheme.accentYellowText, scheme.accentYellowText),
            ]
            for (name, text, fill) in pairs {
                let tint = Contrast.blend(fill, over: scheme.surface, alpha: 0.15)
                let ratio = Contrast.ratio(text, tint)
                XCTAssertGreaterThanOrEqual(
                    ratio, minimumTextRatio,
                    "\(scheme.name): \(name) on its 15% tint over the card ground is \(String(format: "%.2f", ratio)):1")
            }
        }
    }

    /// The `OriginLabel` chips: 12% capsules, with their own text variant.
    ///
    /// They appear on a list row (`surface`), on a row inside the queue panel
    /// (`surfaceElevated`), in the detail sheet's header (`canvas`) and on the main
    /// window's glass card, which falls back to `surfaceCard`. The tint used to be
    /// laid straight over each of those, and the App Store chip came to 4.35:1 on
    /// the dark `surfaceCard`; the chip now paints the opaque `surface` under its
    /// tint, which is the ground pinned here and the reason it reads the same
    /// everywhere. No red chip exists — the origin groups are green, teal, blue and
    /// mute — so the red pair is not part of this table.
    func testOriginChipTextMeetsAAOnItsOpaqueGround() {
        for scheme in schemes {
            let chips: [(String, UInt, UInt)] = [
                ("own: accentGreenText on green", scheme.accentGreenText, scheme.accentGreen),
                ("converted: primaryText on primary", scheme.primaryText, scheme.primary),
                ("appStore: accentBlueText on blue", scheme.accentBlueText, scheme.accentBlue),
                ("native: body on mute", scheme.body, scheme.mute),
            ]
            for (name, text, fill) in chips {
                let tint = Contrast.blend(fill, over: scheme.surface, alpha: 0.12)
                let ratio = Contrast.ratio(text, tint)
                XCTAssertGreaterThanOrEqual(
                    ratio, minimumTextRatio,
                    "\(scheme.name): \(name) on its opaque ground is \(String(format: "%.2f", ratio)):1")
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

    // MARK: - Components and overlays

    /// Every `StatusPill` kind on the opaque `surface` the pill now paints under
    /// its tint. With that ground the pill reads the same on a list row, on the
    /// queue card's glass and on the lift a hover adds, instead of borrowing
    /// whatever is behind it.
    func testStatusPillsMeetAAOnTheOpaqueGroundTheyPaint() {
        for scheme in schemes {
            let pairs: [(String, UInt, UInt)] = [
                ("healthy", scheme.accentGreenText, scheme.accentGreen),
                ("needsResign", scheme.accentYellowText, scheme.accentYellowText),
                ("expired", scheme.accentRedText, scheme.accentRed),
                ("adHoc", scheme.body, scheme.mute),
                ("removed", scheme.body, scheme.mute),
            ]
            for (name, text, fill) in pairs {
                let tint = Contrast.blend(fill, over: scheme.surface, alpha: 0.15)
                let ratio = Contrast.ratio(text, tint)
                XCTAssertGreaterThanOrEqual(
                    ratio, minimumTextRatio,
                    "\(scheme.name): \(name) pill on its opaque ground is \(String(format: "%.2f", ratio)):1")
            }
        }
    }

    /// The setup row's optional tag: warning words on a 12% warning tint over the
    /// opaque ground the tag now paints. The tint alone, on the setup card's glass,
    /// left the light scheme under AA.
    func testTagPillMeetsAAOnItsOpaqueGround() {
        for scheme in schemes {
            let tint = Contrast.blend(scheme.accentYellow, over: scheme.surface, alpha: 0.12)
            let ratio = Contrast.ratio(scheme.accentYellowText, tint)
            XCTAssertGreaterThanOrEqual(
                ratio, minimumTextRatio,
                "\(scheme.name): tag pill on its opaque ground is \(String(format: "%.2f", ratio)):1")
        }
    }

    /// The open step's number. It sits on a 12% teal tint inside a card, and on a
    /// 6% tinted row the badge's own tint stacks on top, which is the heavier
    /// ground of the two.
    func testOpenStepBadgeMeetsAAOnItsCardAndOnItsOpenRow() {
        for scheme in schemes {
            let cardTint = Contrast.blend(scheme.primary, over: scheme.surfaceCard, alpha: 0.12)
            let cardRatio = Contrast.ratio(scheme.primaryText, cardTint)
            XCTAssertGreaterThanOrEqual(
                cardRatio, minimumTextRatio,
                "\(scheme.name): open step number on its card tint is \(String(format: "%.2f", cardRatio)):1")

            let openRow = Contrast.blend(scheme.primary, over: scheme.surfaceCard, alpha: 0.06)
            let rowTint = Contrast.blend(scheme.primary, over: openRow, alpha: 0.12)
            let rowRatio = Contrast.ratio(scheme.primaryText, rowTint)
            XCTAssertGreaterThanOrEqual(
                rowRatio, minimumTextRatio,
                "\(scheme.name): open step number on its open row is \(String(format: "%.2f", rowRatio)):1")
        }
    }

    /// A page dot is a button and the indicator of the current page, so the bar is
    /// the 3:1 component threshold (WCAG 1.4.11). The unselected dot used to be
    /// `ash`, which misses that bar at any opacity.
    func testUnselectedPageDotMeetsTheComponentThreshold() {
        for scheme in schemes {
            let dot = Contrast.blend(scheme.mute, over: scheme.canvas, alpha: 0.80)
            let ratio = Contrast.ratio(dot, scheme.canvas)
            XCTAssertGreaterThanOrEqual(
                ratio, minimumIconRatio,
                "\(scheme.name): unselected page dot is \(String(format: "%.2f", ratio)):1")
        }
    }

    /// The transformation overlay's words: white at full and at 85% strength, on
    /// the scrim and at the centre of its glow, over both grounds the overlay can
    /// cover. The scrim is deliberately deep enough that the glow cannot lift the
    /// ground back under AA.
    func testOverlayCopyMeetsAAOnTheScrimAndItsGlow() {
        for scheme in schemes {
            for (groundName, ground) in [("canvas", scheme.canvas), ("surface", scheme.surface)] {
                let scrim = Contrast.blend(0x000000, over: ground, alpha: 0.70)
                let glow = Contrast.blend(0x2CD5C4, over: scrim, alpha: 0.18)
                let pairs: [(String, Double)] = [
                    ("white", Contrast.ratio(0xFFFFFF, scrim)),
                    ("white at 85%", Contrast.ratio(Contrast.blend(0xFFFFFF, over: scrim, alpha: 0.85), scrim)),
                    ("white on the glow", Contrast.ratio(0xFFFFFF, glow)),
                    ("white at 85% on the glow",
                     Contrast.ratio(Contrast.blend(0xFFFFFF, over: glow, alpha: 0.85), glow)),
                ]
                for (name, ratio) in pairs {
                    XCTAssertGreaterThanOrEqual(
                        ratio, minimumTextRatio,
                        "\(scheme.name): \(name) over \(groundName) is \(String(format: "%.2f", ratio)):1")
                }
            }
        }
    }

    /// The `TrashFailureBanner` draws `accentYellowText` at 12% on `canvas` in
    /// Settings and on the glass card's `surfaceCard` fallback in the main window.
    /// Its words are `ink` and `body`; `mute` misses AA on that tint, which is why
    /// no detail line uses it.
    func testNoticeBannerCopyMeetsAAOnItsWarningTint() {
        for scheme in schemes {
            for (groundName, ground) in [("canvas", scheme.canvas),
                                         ("surfaceCard", scheme.surfaceCard)] {
                let tint = Contrast.blend(scheme.accentYellowText, over: ground, alpha: 0.12)
                for (name, text) in [("ink", scheme.ink), ("body", scheme.body)] {
                    let ratio = Contrast.ratio(text, tint)
                    XCTAssertGreaterThanOrEqual(
                        ratio, minimumTextRatio,
                        "\(scheme.name): \(name) on the warning tint over \(groundName) is \(String(format: "%.2f", ratio)):1")
                }
                // The lone warning glyph is a UI component: 3:1 (WCAG 1.4.11).
                let iconRatio = Contrast.ratio(scheme.accentYellowText, tint)
                XCTAssertGreaterThanOrEqual(
                    iconRatio, minimumIconRatio,
                    "\(scheme.name): warning icon on its tint over \(groundName) is \(String(format: "%.2f", iconRatio)):1")
            }
        }
    }

    /// The failure excerpt's error strip paints `accentRed` at 10% over the opaque
    /// `surface`, and its words and its lone glyph are `accentRedText`. Both must
    /// keep their thresholds on that tint, in both schemes — the strip is where a
    /// user reads what failed, so it may not be the one place the pair slips.
    func testLogExcerptErrorHeaderMeetsAAOnItsTint() {
        for scheme in schemes {
            let tint = Contrast.blend(scheme.accentRed, over: scheme.surface, alpha: 0.10)
            let textRatio = Contrast.ratio(scheme.accentRedText, tint)
            XCTAssertGreaterThanOrEqual(
                textRatio, minimumTextRatio,
                "\(scheme.name): accentRedText on the error strip is \(String(format: "%.2f", textRatio)):1")
            let iconRatio = Contrast.ratio(scheme.accentRedText, tint)
            XCTAssertGreaterThanOrEqual(
                iconRatio, minimumIconRatio,
                "\(scheme.name): error icon on its strip is \(String(format: "%.2f", iconRatio)):1")
        }
    }

    /// A palette test cannot see what a component paints behind its own words, so
    /// this reads the sources: each pill must lay the opaque `surface` down before
    /// the accent tint, or the words blend straight onto glass again.
    func testPillsPaintAnOpaqueGroundUnderTheirTint() throws {
        let componentsText = try sourceText("Sources/Design/Components.swift")
        let setupText = try sourceText("Sources/Features/Setup/SetupView.swift")
        let originText = try sourceText("Sources/Features/Shared/OriginLabel.swift")
        let healthText = try sourceText("Sources/Features/Health/HealthBanner.swift")

        let statusStart = try XCTUnwrap(componentsText.range(of: "struct StatusPill"))
        let statusEnd = try XCTUnwrap(componentsText.range(of: "// MARK: - Buttons",
                                                           range: statusStart.upperBound..<componentsText.endIndex))
        let statusPill = componentsText[statusStart.lowerBound..<statusEnd.lowerBound]
        let statusGround = try XCTUnwrap(statusPill.range(of: ".fill(Theme.Colors.surface)"),
                                         "StatusPill must paint Theme.Colors.surface under its tint")
        let statusTint = try XCTUnwrap(statusPill.range(of: "kind.tint.opacity("),
                                       "StatusPill must paint its accent tint")
        XCTAssertLessThan(statusGround.lowerBound, statusTint.lowerBound,
                          "StatusPill paints its tint before its opaque ground")

        let tagStart = try XCTUnwrap(setupText.range(of: "private struct TagPill"))
        let tagEnd = try XCTUnwrap(setupText.range(of: "/// The screen that ends setup",
                                                   range: tagStart.upperBound..<setupText.endIndex))
        let tagPill = setupText[tagStart.lowerBound..<tagEnd.lowerBound]
        let tagGround = try XCTUnwrap(tagPill.range(of: ".fill(Theme.Colors.surface)"),
                                      "TagPill must paint Theme.Colors.surface under its tint")
        let tagTint = try XCTUnwrap(tagPill.range(of: "Theme.Colors.accentYellow.opacity("),
                                    "TagPill must paint its warning tint")
        XCTAssertLessThan(tagGround.lowerBound, tagTint.lowerBound,
                          "TagPill paints its tint before its opaque ground")

        let originStart = try XCTUnwrap(originText.range(of: "private func chip(text:"))
        let originEnd = try XCTUnwrap(originText.range(of: "extension ExtensionListFilter.OriginFilter",
                                                       range: originStart.upperBound..<originText.endIndex))
        let originChip = originText[originStart.lowerBound..<originEnd.lowerBound]
        let originGround = try XCTUnwrap(originChip.range(of: ".fill(Theme.Colors.surface)"),
                                         "OriginLabel must paint Theme.Colors.surface under its tint")
        let originTint = try XCTUnwrap(originChip.range(of: "tint.opacity("),
                                       "OriginLabel must paint its origin tint")
        XCTAssertLessThan(originGround.lowerBound, originTint.lowerBound,
                          "OriginLabel paints its tint before its opaque ground")

        let healthStart = try XCTUnwrap(healthText.range(of: "struct ExtensionHealthPill"))
        let healthEnd = try XCTUnwrap(healthText.range(of: "// MARK: - Extension health banner",
                                                       range: healthStart.upperBound..<healthText.endIndex))
        let healthPill = healthText[healthStart.lowerBound..<healthEnd.lowerBound]
        let healthGround = try XCTUnwrap(healthPill.range(of: ".fill(Theme.Colors.surface)"),
                                         "ExtensionHealthPill must paint Theme.Colors.surface under its tint")
        let healthTint = try XCTUnwrap(healthPill.range(of: "tint.opacity("),
                                       "ExtensionHealthPill must paint its status tint")
        XCTAssertLessThan(healthGround.lowerBound, healthTint.lowerBound,
                          "ExtensionHealthPill paints its tint before its opaque ground")
    }

    /// The upgrade sheet's phase pill and the scene's version stamp reuse the
    /// three pairs the palette tests above already measure (teal, amber and green
    /// words on their own 15% tint over `surface`), so the numbers need no second
    /// table. What this pins is their order: the opaque `surface` goes down first
    /// and the accent tint over it, or the words would blend onto whatever the pill
    /// happens to sit on.
    func testTheUpgradePillAndStampPaintAnOpaqueGroundUnderTheirTint() throws {
        let sheetText = try sourceText("Sources/Features/Updates/UpdateUpgradeSheet.swift")
        let pillStart = try XCTUnwrap(sheetText.range(of: "struct UpdatePhasePill"))
        let pillEnd = try XCTUnwrap(sheetText.range(of: "// MARK: - Indeterminate bar",
                                                    range: pillStart.upperBound..<sheetText.endIndex))
        let pill = sheetText[pillStart.lowerBound..<pillEnd.lowerBound]
        let pillGround = try XCTUnwrap(pill.range(of: ".fill(Theme.Colors.surface)"),
                                       "UpdatePhasePill must paint Theme.Colors.surface under its tint")
        let pillTint = try XCTUnwrap(pill.range(of: "accent.tint.opacity("),
                                     "UpdatePhasePill must paint its accent tint")
        XCTAssertLessThan(pillGround.lowerBound, pillTint.lowerBound,
                          "UpdatePhasePill paints its tint before its opaque ground")

        let sceneText = try sourceText("Sources/Features/Updates/UpdateUpgradeScene.swift")
        let stampStart = try XCTUnwrap(sceneText.range(of: "private var versionStamp"))
        let stampEnd = try XCTUnwrap(sceneText.range(of: "private var statusStamp",
                                                     range: stampStart.upperBound..<sceneText.endIndex))
        let stamp = sceneText[stampStart.lowerBound..<stampEnd.lowerBound]
        let stampGround = try XCTUnwrap(stamp.range(of: ".fill(Theme.Colors.surface)"),
                                        "the version stamp must paint Theme.Colors.surface under its tint")
        let stampTint = try XCTUnwrap(stamp.range(of: "Theme.Colors.primary.opacity(0.15)"),
                                      "the version stamp must paint its teal tint")
        XCTAssertLessThan(stampGround.lowerBound, stampTint.lowerBound,
                          "the version stamp paints its tint before its opaque ground")
    }

    /// The open step's number is words on a teal tint, which `primary` itself does
    /// not carry. It has to be the text token; the badge's ring keeps `primary`.
    func testOpenStepBadgeUsesTheTextTokenForItsNumber() throws {
        let componentsText = try sourceText("Sources/Design/Components.swift")
        let start = try XCTUnwrap(componentsText.range(of: "struct StepBadge"))
        let badge = componentsText[start.lowerBound...]
        XCTAssertTrue(badge.contains(".foregroundStyle(open ? Theme.Colors.primaryText : Theme.Colors.mute)"),
                      "the open step's number must use primaryText")
        XCTAssertFalse(badge.contains(".foregroundStyle(open ? Theme.Colors.primary : Theme.Colors.mute)"),
                       "primary drops under AA on its own 12% tint")
    }

    /// Reads a source file from the repository root, for the source-guard tests.
    private func sourceText(_ relativePath: String) throws -> String {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent(relativePath)
        return try String(contentsOf: url, encoding: .utf8)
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
