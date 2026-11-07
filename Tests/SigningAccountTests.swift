import XCTest
@testable import Vibeduck

/// The team list a build signs with: parsing Xcode's cache dump, merging the
/// sources, the single pick, and classifying an account from a profile's span.
/// Every function under test is pure, so no keychain or defaults database is read.
final class SigningAccountTests: XCTestCase {
    private typealias Team = SigningAccount.Team

    /// A source the case does not expect to be consulted. Passed where an
    /// autoclosure should never run, so an evaluation fails the test.
    private static func unreachable() -> [Team] {
        XCTFail("a source that should have been skipped was read")
        return []
    }

    // MARK: - teams(inTeamDump:)

    func testDumpPairsEachVerdictWithTheNextTeamOnly() {
        let dump = """
        {
            "AAAAAAAAAA" =     {
                isEnterprise = 0;
                isFreeProvisioningTeam = 1;
                isMemberOfProgram = 0;
                teamID = AAAAAAAAAA;
            };
            "BBBBBBBBBB" =     {
                isFreeProvisioningTeam = 0;
                teamID = BBBBBBBBBB;
            };
        }
        """
        XCTAssertEqual(SigningAccount.teams(inTeamDump: dump), [
            Team(id: "AAAAAAAAAA", account: .free),
            Team(id: "BBBBBBBBBB", account: .paid),
        ])
    }

    func testDumpKeepsTheOrderItAppearsIn() {
        let dump = "teamID = BBBBBBBBBB; teamID = AAAAAAAAAA;"
        XCTAssertEqual(SigningAccount.teams(inTeamDump: dump).map(\.id), ["BBBBBBBBBB", "AAAAAAAAAA"])
    }

    func testDuplicateTeamIsListedOnce() {
        let dump = """
        isFreeProvisioningTeam = 1; teamID = AAAAAAAAAA;
        isFreeProvisioningTeam = 0; teamID = AAAAAAAAAA;
        """
        XCTAssertEqual(SigningAccount.teams(inTeamDump: dump), [
            Team(id: "AAAAAAAAAA", account: .free),
        ])
    }

    func testTeamWithoutAVerdictHasNoAccountClass() {
        XCTAssertEqual(SigningAccount.teams(inTeamDump: "teamID = CCCCCCCCCC;"), [
            Team(id: "CCCCCCCCCC", account: nil),
        ])
    }

    func testLatestVerdictBeforeAnIdWins() {
        let dump = "isFreeProvisioningTeam = 1; isFreeProvisioningTeam = 0; teamID = DDDDDDDDDD;"
        XCTAssertEqual(SigningAccount.teams(inTeamDump: dump), [
            Team(id: "DDDDDDDDDD", account: .paid),
        ])
    }

    func testIdsOfTheWrongLengthAreNotTeams() {
        XCTAssertEqual(SigningAccount.teams(inTeamDump: "teamID = ABCDE1234;"), [])
        XCTAssertEqual(SigningAccount.teams(inTeamDump: "teamID = ABCDE12345X;"), [])
    }

    func testLowercaseIdsAreNotTeams() {
        XCTAssertEqual(SigningAccount.teams(inTeamDump: "teamID = abcde12345;"), [])
    }

    func testEmptyDumpHasNoTeams() {
        XCTAssertEqual(SigningAccount.teams(inTeamDump: ""), [])
        XCTAssertEqual(SigningAccount.teams(inTeamDump: "{\n}\n"), [])
    }

    // MARK: - merge(cached:certs:provisioned:)

    func testCachedTeamLeadsAndTheOthersFollow() {
        let merged = SigningAccount.merge(
            cached: [Team(id: "AAAAAAAAAA", account: .free), Team(id: "BBBBBBBBBB", account: .paid)],
            certs: [Team(id: "CCCCCCCCCC", account: nil)],
            provisioned: [])
        XCTAssertEqual(merged.map(\.id), ["AAAAAAAAAA", "BBBBBBBBBB", "CCCCCCCCCC"])
    }

    func testAccountClassIsPooledAcrossSources() {
        // The cache names the team without a verdict; the certificate's class
        // (paid) is the only one that knows it.
        let merged = SigningAccount.merge(
            cached: [Team(id: "AAAAAAAAAA", account: nil)],
            certs: [Team(id: "AAAAAAAAAA", account: .paid)],
            provisioned: [])
        XCTAssertEqual(merged, [Team(id: "AAAAAAAAAA", account: .paid)])
    }

    func testProfileOnlyTeamIsNotOfferedAsAChoice() {
        // A profile can name a team this Mac holds no account for. Offering it
        // would present an ad-hoc build as a choice, so it never reaches the list.
        let merged = SigningAccount.merge(
            cached: [],
            certs: [],
            provisioned: [Team(id: "EEEEEEEEEE", account: .paid)])
        XCTAssertEqual(merged, [])
    }

    func testProfileAccountClassFillsInACertificateWithoutOne() {
        let merged = SigningAccount.merge(
            cached: [],
            certs: [Team(id: "FFFFFFFFFF", account: nil)],
            provisioned: [Team(id: "FFFFFFFFFF", account: .free)])
        XCTAssertEqual(merged, [Team(id: "FFFFFFFFFF", account: .free)])
    }

    func testMergeOfNothingIsEmpty() {
        XCTAssertEqual(SigningAccount.merge(cached: [], certs: [], provisioned: []), [])
    }

    // MARK: - pick(cached:certs:provisioned:)

    func testCacheAnswersWithoutTouchingTheKeychainOrProfiles() {
        let picked = SigningAccount.pick(
            cached: [Team(id: "AAAAAAAAAA", account: .free)],
            certs: Self.unreachable(),
            provisioned: Self.unreachable())
        XCTAssertEqual(picked, Team(id: "AAAAAAAAAA", account: .free))
    }

    func testNoSourceMeansNoTeam() {
        XCTAssertNil(SigningAccount.pick(cached: [], certs: [], provisioned: []))
    }

    func testCertificateTeamIsPickedWhenNoProfileMatches() {
        let picked = SigningAccount.pick(
            cached: [],
            certs: [Team(id: "BBBBBBBBBB", account: nil), Team(id: "CCCCCCCCCC", account: nil)],
            provisioned: [Team(id: "DDDDDDDDDD", account: .paid)])
        XCTAssertEqual(picked, Team(id: "BBBBBBBBBB", account: nil))
    }

    func testProfileChoosesAmongCertificates() {
        let picked = SigningAccount.pick(
            cached: [],
            certs: [Team(id: "BBBBBBBBBB", account: nil), Team(id: "CCCCCCCCCC", account: nil)],
            provisioned: [Team(id: "CCCCCCCCCC", account: nil)])
        XCTAssertEqual(picked?.id, "CCCCCCCCCC")
    }

    func testNewestProfileDecidesWhenSeveralMatch() {
        // provisioned is newest first, so the first profile that matches a
        // certificate is the team to sign with.
        let picked = SigningAccount.pick(
            cached: [],
            certs: [Team(id: "BBBBBBBBBB", account: nil), Team(id: "CCCCCCCCCC", account: nil)],
            provisioned: [Team(id: "CCCCCCCCCC", account: nil), Team(id: "BBBBBBBBBB", account: nil)])
        XCTAssertEqual(picked?.id, "CCCCCCCCCC")
    }

    func testProfileClassWinsOverAMissingCertificateClass() {
        let picked = SigningAccount.pick(
            cached: [],
            certs: [Team(id: "BBBBBBBBBB", account: nil)],
            provisioned: [Team(id: "BBBBBBBBBB", account: .paid)])
        XCTAssertEqual(picked, Team(id: "BBBBBBBBBB", account: .paid))
    }

    func testCertificateClassFillsInAProfileWithoutOne() {
        let picked = SigningAccount.pick(
            cached: [],
            certs: [Team(id: "BBBBBBBBBB", account: .free)],
            provisioned: [Team(id: "BBBBBBBBBB", account: nil)])
        XCTAssertEqual(picked, Team(id: "BBBBBBBBBB", account: .free))
    }

    // MARK: - account(profileSpan:)

    func testSevenDayProfileIsFree() {
        XCTAssertEqual(SigningAccount.account(profileSpan: 7 * 24 * 3600), .free)
    }

    func testYearLongProfileIsPaid() {
        XCTAssertEqual(SigningAccount.account(profileSpan: 365 * 24 * 3600), .paid)
    }

    func testOneMonthIsTheBoundaryAndCountsAsPaid() {
        XCTAssertEqual(SigningAccount.account(profileSpan: 30 * 24 * 3600), .paid)
        XCTAssertEqual(SigningAccount.account(profileSpan: 30 * 24 * 3600 - 1), .free)
    }

    func testZeroSpanIsFree() {
        XCTAssertEqual(SigningAccount.account(profileSpan: 0), .free)
    }
}
