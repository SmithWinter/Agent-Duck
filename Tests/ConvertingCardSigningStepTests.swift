import XCTest
@testable import Vibeduck

/// The building step names the Apple team only when that team will sign the build.
/// The copy itself is localized and is not asserted here; only the key choice is.
final class ConvertingCardSigningStepTests: XCTestCase {
    func testTeamSignedRunNamesTheTeam() {
        XCTAssertEqual(ConvertingCard.signingStepKey(hasTeam: true, adhocDespiteAccount: false),
                       "main.phases.signing.team")
    }

    func testRunWithoutTeamIsDescribedAsAdHoc() {
        XCTAssertEqual(ConvertingCard.signingStepKey(hasTeam: false, adhocDespiteAccount: false),
                       "main.phases.signing.adhoc")
    }

    func testForcedAdHocRunIsAdHocEvenWhenATeamExists() {
        XCTAssertEqual(ConvertingCard.signingStepKey(hasTeam: true, adhocDespiteAccount: true),
                       "main.phases.signing.adhoc")
    }
}
