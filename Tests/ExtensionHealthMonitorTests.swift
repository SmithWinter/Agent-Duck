import XCTest
@testable import Vibeduck

/// Covers the copy contract of `ExtensionResigner.Health.problem`: the sentence the
/// Settings rows, the banner and the notification all show for a problem.
///
/// The scan loop itself is not covered here. `ExtensionHealthMonitor` is a
/// `@MainActor` singleton with a private initialiser, a `Timer` and
/// `UserDefaults.standard`, so it has no seam to inject a history or a health
/// provider. Testing it needs those seams added to the production file first.
final class ExtensionHealthMonitorTests: XCTestCase {
    private let allCases: [ExtensionResigner.Health] = [
        .ok, .adHoc, .missingSandbox, .invalidSignature, .unsigned, .notRegistered, .native,
    ]

    func testAHealthyExtensionHasNoProblem() {
        XCTAssertEqual(ExtensionResigner.Health.ok.problem, "")
    }

    /// A native host is not a problem: it is Safari's own extension, so it never
    /// earns a banner, a badge or a notification. Its sentence exists because the
    /// row can still show what it is.
    func testANativeHostIsNotAnIssue() {
        XCTAssertFalse(ExtensionResigner.Health.native.isIssue)
        XCTAssertTrue(ExtensionResigner.Health.ok.isIssue == false)
        for health in allCases where health != .ok && health != .native {
            XCTAssertTrue(health.isIssue, "\(health) is a problem Safari hides or disables")
        }
    }

    func testEveryProblemHasItsOwnNonEmptySentence() {
        let problems = allCases.filter { $0 != .ok }.map(\.problem)

        XCTAssertEqual(problems.count, 6)
        for problem in problems {
            XCTAssertFalse(problem.isEmpty, "a problem with no sentence shows as a blank row")
        }
        XCTAssertEqual(Set(problems).count, problems.count, "two problems share one sentence")
    }

    /// The sentence is what the user acts on, so it has to be a sentence, not a
    /// placeholder. Asserted on length rather than on words: `String(localized:)`
    /// resolves against the language the app runs in, so an English substring would
    /// pass on one machine and fail on the next.
    func testEveryProblemSentenceIsLongEnoughToActOn() {
        for health in allCases where health != .ok {
            XCTAssertGreaterThan(health.problem.count, 20,
                                 "\(health) shows a sentence too short to say what to do")
        }
    }
}
