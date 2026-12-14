import XCTest
@testable import Vibeduck

/// The team list a build signs with: parsing Xcode's cache dump, merging the
/// sources, the single pick, and classifying an account from a profile's span.
/// Every function under test is pure, so no keychain or defaults database is read.
final class SigningAccountTests: XCTestCase {
    private typealias Team = SigningAccount.Team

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

    func testAccountCacheAloneCannotNominateATeam() {
        // The cache named two teams but the keychain holds an identity for
        // neither: they are not offered, because handing one to the engine as
        // `--team <id>` is a guaranteed "no signing identity for team" failure.
        // Only the certificate's team is.
        let merged = SigningAccount.merge(
            cached: [Team(id: "AAAAAAAAAA", account: .free), Team(id: "BBBBBBBBBB", account: .paid)],
            certs: [Team(id: "CCCCCCCCCC", account: nil)],
            provisioned: [])
        XCTAssertEqual(merged.map(\.id), ["CCCCCCCCCC"])
    }

    func testMergedListLeadsWithPaidTeams() {
        // Priority inside the list: paid membership, then personal team, then
        // unclassified — ad-hoc never appears here.
        let merged = SigningAccount.merge(
            cached: [],
            certs: [Team(id: "FFFFFFFFFF", account: .free),
                    Team(id: "PPPPPPPPPP", account: .paid),
                    Team(id: "UUUUUUUUUU", account: nil)],
            provisioned: [])
        XCTAssertEqual(merged.map(\.id), ["PPPPPPPPPP", "FFFFFFFFFF", "UUUUUUUUUU"])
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

    func testCachedTeamWithoutAKeychainIdentityIsNotPicked() {
        // Regression: a team Xcode cached but whose certificate is not in the
        // keychain must never reach the engine as `--team <id>` — the engine
        // hard-fails "no signing identity for team" on it. The keychain's own
        // team is picked instead, even though the cache ranked its team paid.
        let picked = SigningAccount.pick(
            cached: [Team(id: "DVCPG68JM5", account: .paid)],
            certs: [Team(id: "CS3U3MX3X4", account: nil)],
            provisioned: [])
        XCTAssertEqual(picked?.id, "CS3U3MX3X4")
    }

    func testNoKeychainIdentityMeansNoTeamSoSigningFallsBackToAdHoc() {
        // With no signing identity there is no team to pass as `--team <id>`.
        // The empty answer is the caller's signal to pass "auto", where ad-hoc
        // signing lives — strictly the last resort.
        XCTAssertNil(SigningAccount.pick(
            cached: [Team(id: "AAAAAAAAAA", account: .free)],
            certs: [],
            provisioned: []))
        XCTAssertEqual(SigningAccount.merge(
            cached: [Team(id: "AAAAAAAAAA", account: .free)],
            certs: [],
            provisioned: []), [])
    }

    func testPaidMembershipIsPickedAheadOfAPersonalTeam() {
        let picked = SigningAccount.pick(
            cached: [],
            certs: [Team(id: "FFFFFFFFFF", account: .free), Team(id: "PPPPPPPPPP", account: nil)],
            provisioned: [Team(id: "PPPPPPPPPP", account: .paid)])
        XCTAssertEqual(picked, Team(id: "PPPPPPPPPP", account: .paid))
    }

    func testPaidVerdictFromTheCacheCountsToo() {
        // The certificate class says nothing about PPPPPPPPPP, but the account
        // cache's paid verdict pools in and wins over the free team.
        let picked = SigningAccount.pick(
            cached: [Team(id: "PPPPPPPPPP", account: .paid)],
            certs: [Team(id: "FFFFFFFFFF", account: .free), Team(id: "PPPPPPPPPP", account: nil)],
            provisioned: [])
        XCTAssertEqual(picked, Team(id: "PPPPPPPPPP", account: .paid))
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

    /// Ad-hoc is the difference between an extension Safari keeps and one it turns
    /// off on every quit, and it is read out of the code signature's flags. The
    /// engine the app ships is ad-hoc signed, so it is the fixture: a real artifact,
    /// checked by the code that ships, with no team to name.
    func testTheShipsAdHocEngineIsReadAsAdHoc() throws {
        let engine = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Resources/engine/vibeduck-engine")
        try XCTSkipUnless(FileManager.default.fileExists(atPath: engine.path),
                          "no engine staged in this checkout")

        let signature = try XCTUnwrap(SigningAccount.signature(of: engine))
        XCTAssertTrue(signature.adHoc, "the bundled engine is ad-hoc signed")
        XCTAssertNil(signature.teamID, "an ad-hoc signature names no team")
    }

    // MARK: - shellOutput(_:_:timeout:)

    func testShellOutputReturnsWhatTheToolPrinted() {
        XCTAssertEqual(SigningAccount.shellOutput("/bin/echo", ["ABCDEFGHIJ"], timeout: 10), "ABCDEFGHIJ\n")
    }

    /// A tool that never answers must come back as no answer. These reads sit on the
    /// re-sign path, which asks for the signing team on every run, so a hung
    /// `defaults` or `security` would hold the re-sign on a step that never ends —
    /// the frozen loader the step timeouts were added to prevent.
    func testShellOutputGivesUpWhenTheToolRunsPastItsTimeout() {
        let started = Date()
        XCTAssertNil(SigningAccount.shellOutput("/bin/sleep", ["30"], timeout: 0.2))
        XCTAssertLessThan(Date().timeIntervalSince(started), ProcessSupervisor.killGrace,
                          "a stopped tool must not be waited out")
    }
}
