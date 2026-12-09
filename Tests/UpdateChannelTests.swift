import XCTest
@testable import Vibeduck

/// The beta channel is a second feed, not a Sparkle channel: opting in points
/// Sparkle at appcast-beta.xml, which carries beta builds and every official
/// release, so the official feed stays official for everyone who has not opted in
/// and an opted-in user still receives official releases.
final class UpdateChannelTests: XCTestCase {
    private let official = "https://example.com/appcast.xml"
    private let beta = "https://example.com/appcast-beta.xml"

    /// Off means the production feed, whatever the build carries.
    func testOptingOutChecksTheOfficialFeed() {
        XCTAssertEqual(Updater.feedURL(beta: false, official: official, betaFeed: beta), official)
    }

    func testOptingInChecksTheBetaFeed() {
        XCTAssertEqual(Updater.feedURL(beta: true, official: official, betaFeed: beta), beta)
    }

    /// A build without SUBetaFeedURL — a test build, or one older than the beta
    /// feed — must keep checking the production feed rather than checking nothing.
    func testAMissingBetaFeedFallsBackToTheOfficialOne() {
        XCTAssertEqual(Updater.feedURL(beta: true, official: official, betaFeed: nil), official)
        XCTAssertEqual(Updater.feedURL(beta: true, official: official, betaFeed: ""), official)
    }

    /// The key has to match the one project.yml writes, or the opt-in selects
    /// nothing and the app silently stays on the official feed.
    func testTheBetaFeedKeyIsTheOneTheBuildWrites() {
        XCTAssertEqual(Updater.betaFeedURLKey, "SUBetaFeedURL")
    }

    /// Both feeds are published side by side in the same public repo, and an
    /// official release is written to both in one commit. A beta feed that pointed
    /// anywhere else would never receive an official release, which is the bug this
    /// pairing exists to prevent.
    func testTheBetaFeedSitsNextToTheOfficialOne() throws {
        let official = try XCTUnwrap(
            Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") as? String)
        let beta = try XCTUnwrap(
            Bundle.main.object(forInfoDictionaryKey: Updater.betaFeedURLKey) as? String)

        XCTAssertEqual((official as NSString).lastPathComponent, "appcast.xml")
        XCTAssertEqual((beta as NSString).lastPathComponent, "appcast-beta.xml")
        XCTAssertEqual((beta as NSString).deletingLastPathComponent,
                       (official as NSString).deletingLastPathComponent)
    }

    /// A fresh install has no opt-in, so it stays on official releases. Pinning
    /// the feed the app would actually read, not the raw default's own value:
    /// the app's rule is what keeps a fresh install official, and the feeds must
    /// differ or the pin cannot tell them apart.
    func testTheChannelIsOffUntilTheUserAsksForIt() throws {
        let suite = "vibeduck-update-channel-tests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let official = try XCTUnwrap(
            Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") as? String)
        let betaFeed = try XCTUnwrap(
            Bundle.main.object(forInfoDictionaryKey: Updater.betaFeedURLKey) as? String)

        XCTAssertNotEqual(betaFeed, official,
                          "the feeds must differ, or the test cannot tell them apart")
        XCTAssertEqual(
            Updater.feedURL(beta: defaults.bool(forKey: Updater.betaChannelKey),
                            official: official,
                            betaFeed: betaFeed),
            official,
            "with no opt-in the resolved feed must be the official one")
    }

    /// The update entry is always offered in a test build, where choosing it
    /// explains that updates are off.
    func testATestBuildAlwaysOffersTheUpdateEntry() {
        XCTAssertTrue(Updater.canOfferCheck(devBuild: true, started: false, checking: false))
        XCTAssertTrue(Updater.canOfferCheck(devBuild: true, started: false, checking: true))
    }

    /// A release build offers the entry only when Sparkle started and no check
    /// is running — switching channel starts a check, so the entry must come
    /// back by itself when that check ends, not stay disabled.
    func testAReleaseBuildOffersTheEntryOnlyWhenIdleAndStarted() {
        XCTAssertTrue(Updater.canOfferCheck(devBuild: false, started: true, checking: false))
        XCTAssertFalse(Updater.canOfferCheck(devBuild: false, started: true, checking: true))
        XCTAssertFalse(Updater.canOfferCheck(devBuild: false, started: false, checking: false))
    }

    /// Switching channel starts a check so the new feed is read now rather than on
    /// the next launch, but a claim is only worth making when Sparkle will run the
    /// check it marks: nothing but a delegate callback clears `checkInProgress`, so
    /// a claim Sparkle declines leaves every update entry disabled until the app is
    /// launched again.
    func testACheckIsClaimedOnlyWhenSparkleWillRunIt() {
        XCTAssertTrue(Updater.claimsCheck(started: true, checking: false, sparkleCanCheck: true))
        XCTAssertFalse(Updater.claimsCheck(started: true, checking: false, sparkleCanCheck: false),
                       "a claim Sparkle declines is never cleared")
        XCTAssertFalse(Updater.claimsCheck(started: true, checking: true, sparkleCanCheck: true),
                       "a check already in flight already owns the flag")
        XCTAssertFalse(Updater.claimsCheck(started: false, checking: false, sparkleCanCheck: true),
                       "an updater that never started runs nothing")
    }
}
