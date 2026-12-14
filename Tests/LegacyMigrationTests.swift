import XCTest
@testable import Vibeduck

/// Covers the defaults carry-over: an install that predates a bundle id change
/// must find its settings in the domain the app runs under now, and must never
/// have a value it changed afterwards stamped back to the old one. Every test
/// drives throwaway suites, so nothing reads or writes a real preference domain.
final class LegacyMigrationTests: XCTestCase {
    private var suites: [(name: String, defaults: UserDefaults)] = []

    override func tearDownWithError() throws {
        for suite in suites {
            suite.defaults.removePersistentDomain(forName: suite.name)
        }
        suites = []
        try super.tearDownWithError()
    }

    /// A suite with nothing in it, and the name needed to read its domain back.
    private func suite() throws -> (name: String, defaults: UserDefaults) {
        let name = "vibeduck-legacy-migration-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defaults.removePersistentDomain(forName: name)
        suites.append((name, defaults))
        return (name, defaults)
    }

    /// The whole point of the step: every settings key the old domain holds
    /// arrives in the domain the app runs under now. SUFeedURL comes with it — it
    /// is a preference like any other, not one the carry-over gets to drop.
    func testCarriesEveryKeyTheNewDomainLacks() throws {
        let old = try suite()
        let new = try suite()
        old.defaults.set(2, forKey: "appMode")
        old.defaults.set("https://example.test/appcast.xml", forKey: "SUFeedURL")
        old.defaults.set("Dark Reader", forKey: "storeButtonLastSeen")

        let copied = LegacyMigration.carry(
            old.defaults.persistentDomain(forName: old.name), flag: "flag", into: new.defaults
        )

        XCTAssertEqual(copied, 3)
        XCTAssertEqual(new.defaults.integer(forKey: "appMode"), 2)
        XCTAssertEqual(new.defaults.string(forKey: "SUFeedURL"), "https://example.test/appcast.xml")
        XCTAssertEqual(new.defaults.string(forKey: "storeButtonLastSeen"), "Dark Reader")
    }

    /// A key the new domain already sets is the user's value, not the old one.
    func testDoesNotOverwriteAKeyTheNewDomainAlreadySets() throws {
        let new = try suite()
        new.defaults.set(0.4, forKey: "opacity")

        let copied = LegacyMigration.carry(["opacity": 0.9, "appMode": 1], flag: "flag", into: new.defaults)

        XCTAssertEqual(copied, 1)
        XCTAssertEqual(new.defaults.double(forKey: "opacity"), 0.4, accuracy: 0.0001)
        XCTAssertEqual(new.defaults.integer(forKey: "appMode"), 1)
    }

    /// The flag makes the step one-way: a second launch copies nothing, so a value
    /// the user changed since the first one is never replaced by the old domain's.
    func testTheFlagStopsASecondRun() throws {
        let new = try suite()
        XCTAssertEqual(LegacyMigration.carry(["appMode": 1], flag: "flag", into: new.defaults), 1)
        new.defaults.set(3, forKey: "appMode")

        let copied = LegacyMigration.carry(["appMode": 1], flag: "flag", into: new.defaults)

        XCTAssertEqual(copied, 0)
        XCTAssertEqual(new.defaults.integer(forKey: "appMode"), 3)
    }

    /// Even with its flag gone — a defaults domain reset by a cleaner, a restored
    /// backup — a rerun cannot overwrite what the user set, because a key the new
    /// domain holds is kept as it is.
    func testAValueChangedAfterTheCopySurvivesARunWithoutTheFlag() throws {
        let new = try suite()
        LegacyMigration.carry(["appMode": 1], flag: "flag", into: new.defaults)
        new.defaults.set(3, forKey: "appMode")
        new.defaults.removeObject(forKey: "flag")

        LegacyMigration.carry(["appMode": 1], flag: "flag", into: new.defaults)

        XCTAssertEqual(new.defaults.integer(forKey: "appMode"), 3)
    }

    /// A domain that is not there copies nothing, and still marks the step done so
    /// a launch with no old settings does not retry it forever.
    func testAMissingDomainCopiesNothingAndMarksTheStepDone() throws {
        let new = try suite()

        XCTAssertEqual(LegacyMigration.carry(nil, flag: "flag", into: new.defaults), 0)
        XCTAssertTrue(new.defaults.bool(forKey: "flag"))
    }

    /// System state — the language list, a window frame — is not a setting this
    /// app owns, so neither carry-over brings it along.
    func testLeavesSystemStateKeysBehind() {
        XCTAssertTrue(LegacyMigration.isSystemStateKey("AppleLanguages"))
        XCTAssertTrue(LegacyMigration.isSystemStateKey("NSWindow Frame main"))
        XCTAssertFalse(LegacyMigration.isSystemStateKey("appMode"))
        XCTAssertFalse(LegacyMigration.isSystemStateKey("SUFeedURL"))
    }

    /// The domains the carry-over reads and the id it runs under. These are what an
    /// install's settings are filed under, so a typo here silently loses them —
    /// including the case that jumps two renames and still needs the Viaduct
    /// domain read on its way to the current one.
    func testNamesTheDomainsItReads() {
        XCTAssertEqual(LegacyMigration.legacyBundleID, "com.magicelk235.viaduct")
        XCTAssertEqual(LegacyMigration.previousBundleID, "com.smithwinter.vibeduck")
        XCTAssertEqual(LegacyMigration.releaseBundleID, "com.smithwinter.agentduck")
    }
}
