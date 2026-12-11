import XCTest
@testable import Vibeduck

/// The guidance under the Xcode card that offers to create the signing
/// certificate. The copy is localized, so the tests check what each state must
/// say structurally: which Xcode it names, and that every state gets its own text
/// rather than a shared fallback.
@MainActor
final class XcodeCertificateMessageTests: XCTestCase {
    func testReadyStateHasNoGuidance() {
        XCTAssertEqual(ConverterViewModel.xcodeMessage(for: .ready), "")
    }

    func testEveryBlockedStateHasItsOwnNonEmptyGuidance() {
        let states: [CLIRunner.XcodeStatus] = [
            .notInstalled,
            .notSelected(developerDir: "/Applications/Xcode.app/Contents/Developer"),
            .setupIncomplete(developerDir: "/Applications/Xcode.app/Contents/Developer"),
            .installIncomplete(developerDir: "/Applications/Xcode.app/Contents/Developer"),
            .tooOld(version: "15.0", minimum: "16.0"),
        ]
        let messages = states.map { ConverterViewModel.xcodeMessage(for: $0) }
        XCTAssertTrue(messages.allSatisfy { !$0.isEmpty })
        XCTAssertEqual(Set(messages).count, states.count)
    }

    func testNotSelectedNamesTheBetaCopyTheUserPointedAt() {
        let message = ConverterViewModel.xcodeMessage(
            for: .notSelected(developerDir: "/Applications/Xcode-beta.app/Contents/Developer"))
        XCTAssertTrue(message.contains("Xcode-beta"), message)
    }

    func testNotSelectedFallsBackToXcodeForAPathOutsideAnAppBundle() {
        let message = ConverterViewModel.xcodeMessage(
            for: .notSelected(developerDir: "/opt/custom/Developer"))
        XCTAssertTrue(message.hasPrefix("Xcode "), message)
    }

    func testNotSelectedNameIsTheAppBundleNotTheDeveloperSubfolder() {
        let message = ConverterViewModel.xcodeMessage(
            for: .notSelected(developerDir: "/Applications/Xcode 16.app/Contents/Developer"))
        XCTAssertTrue(message.contains("Xcode 16"), message)
        XCTAssertFalse(message.contains("Contents/Developer"), message)
    }

    func testTooOldMessageNamesBothVersions() {
        let message = ConverterViewModel.xcodeMessage(for: .tooOld(version: "15.3", minimum: "16.0"))
        XCTAssertTrue(message.contains("15.3"), message)
        XCTAssertTrue(message.contains("16.0"), message)
    }

    func testTooOldMessageMentionsAgentDuck() {
        let message = ConverterViewModel.xcodeMessage(for: .tooOld(version: "15.0", minimum: "16.0"))
        XCTAssertTrue(message.contains("Agent Duck"), message)
    }
}
