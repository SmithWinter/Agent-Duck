import XCTest
@testable import Vibeduck

/// Which team a stored signing pick signs with. Every case runs through the pure
/// resolver, so neither the keychain nor the defaults database is read.
final class SigningSelectionTests: XCTestCase {
    private typealias Team = SigningAccount.Team

    private let free = Team(id: "FREEFREETE", account: .free)
    private let paid = Team(id: "PAIDPAIDTE", account: .paid)

    // MARK: - Parsing

    func testAutoAndAdhocAreTheTwoNamedChoices() {
        XCTAssertEqual(SigningSelection(raw: "auto"), .auto)
        XCTAssertEqual(SigningSelection(raw: "adhoc"), .adhoc)
    }

    func testAnythingElseIsATeamID() {
        XCTAssertEqual(SigningSelection(raw: "ABCDE12345"), .team("ABCDE12345"))
    }

    func testEmptyReadsAsAuto() {
        XCTAssertEqual(SigningSelection(raw: ""), .auto)
        XCTAssertEqual(SigningSelection(raw: "  "), .auto)
    }

    func testSurroundingWhitespaceIsDropped() {
        XCTAssertEqual(SigningSelection(raw: " adhoc\n"), .adhoc)
        XCTAssertEqual(SigningSelection(raw: " ABCDE12345 "), .team("ABCDE12345"))
    }

    // MARK: - Resolving

    func testAutoSignsWithThePaidTeamEvenWhenItDoesNotLeadTheList() {
        let teams = [free, paid]
        XCTAssertEqual(SigningSelection.teamArgument(selection: "auto", teams: teams), paid.id)
    }

    func testAutoSignsWithThePaidTeamWhenItLeads() {
        let teams = [paid, free]
        XCTAssertEqual(SigningSelection.teamArgument(selection: "auto", teams: teams), paid.id)
    }

    func testAutoWithNoTeamsLetsTheEngineDetectOne() {
        XCTAssertNil(SigningSelection.teamArgument(selection: "auto", teams: []))
    }

    func testEmptySelectionSignsLikeAuto() {
        XCTAssertEqual(SigningSelection.teamArgument(selection: "", teams: [free, paid]), paid.id)
        XCTAssertNil(SigningSelection.teamArgument(selection: "", teams: []))
    }

    func testAdhocReachesTheEngineWithTeamsAvailable() {
        XCTAssertEqual(SigningSelection.teamArgument(selection: "adhoc", teams: [paid, free]),
                       "adhoc")
    }

    func testAdhocIsChosenEvenWithNoTeams() {
        XCTAssertEqual(SigningSelection.teamArgument(selection: "adhoc", teams: []), "adhoc")
    }

    func testNamedTeamSignsEvenWhenItDoesNotLeadTheList() {
        XCTAssertEqual(SigningSelection.teamArgument(selection: free.id, teams: [paid, free]),
                       free.id)
    }

    func testStaleTeamFallsBackToTheBestTeam() {
        XCTAssertEqual(SigningSelection.teamArgument(selection: "GONEGONE00", teams: [free, paid]),
                       paid.id)
    }

    func testStaleTeamWithNoTeamsLetsTheEngineDetectOne() {
        XCTAssertNil(SigningSelection.teamArgument(selection: "GONEGONE00", teams: []))
    }
}
