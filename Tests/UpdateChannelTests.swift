import XCTest
@testable import Vibeduck

/// The beta channel is a second feed, not a Sparkle channel: opting in points
/// Sparkle at appcast-beta.xml, which carries only beta builds, so the official
/// feed stays official for everyone who has not opted in.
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

    /// A fresh install has no opt-in, so it stays on official releases.
    func testTheChannelIsOffUntilTheUserAsksForIt() {
        let suite = "vibeduck-update-channel-tests-\(UUID().uuidString)"
        let defaults = try? XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults?.removePersistentDomain(forName: suite) }

        XCTAssertFalse(defaults?.bool(forKey: Updater.betaChannelKey) ?? true)
    }
}
