import XCTest
@testable import Vibeduck

/// The failure card's context line and Copy Error text, which the card shows in
/// three shapes depending on what the run left behind.
@MainActor
final class FailureMetaTests: XCTestCase {
    func testPhaseAndExitReadAsOneLine() {
        let text = FailureMeta.text(phase: .building, exitCode: 65, mode: .standard)

        XCTAssertEqual(text, Vibeduck.copy("main.failed.meta.phase_exit", mode: .standard,
                                   args: [Vibeduck.copy("main.failed.phase.building", mode: .standard), 65]))
        XCTAssertTrue(text?.contains("65") == true)
    }

    func testAnExitWithoutAPhaseNamesOnlyTheExit() {
        XCTAssertEqual(FailureMeta.text(phase: nil, exitCode: 1, mode: .standard),
                       Vibeduck.copy("main.failed.meta.exit_only", mode: .standard, args: [1]))
    }

    func testAPhaseWithoutAnExitNamesOnlyThePhase() {
        XCTAssertEqual(FailureMeta.text(phase: .packaging, exitCode: nil, mode: .standard),
                       Vibeduck.copy("main.failed.meta.phase_only", mode: .standard,
                            args: [Vibeduck.copy("main.failed.phase.packaging", mode: .standard)]))
    }

    func testNeitherMeansNoLine() {
        XCTAssertNil(FailureMeta.text(phase: nil, exitCode: nil, mode: .standard))
    }

    /// A phase outside the track is not a step a run stopped at.
    func testOnlyTrackPhasesHaveLabels() {
        XCTAssertNotNil(FailureMeta.phaseKey(.extracting))
        XCTAssertNotNil(FailureMeta.phaseKey(.installing))
        XCTAssertNil(FailureMeta.phaseKey(.idle))
        XCTAssertNil(FailureMeta.phaseKey(.failed))
        XCTAssertNil(FailureMeta.text(phase: .idle, exitCode: nil, mode: .standard))
    }

    /// The copy is whole in both modes: agent mode has its own words, not a gap.
    func testEveryPhaseHasCopyInBothModes() {
        for phase in ConvertPhase.track {
            let key = FailureMeta.phaseKey(phase)
            XCTAssertNotNil(key, "\(phase)")
            guard let key else { continue }
            for mode in [AppMode.standard, .agent] {
                XCTAssertNotEqual(Vibeduck.copy(key, mode: mode), key, "\(key) missing in \(mode)")
            }
        }
    }

    func testErrorReportJoinsWhatItHasAndSkipsTheRest() {
        XCTAssertEqual(
            FailureMeta.errorReport(name: "Alpha", meta: "Stopped at Build & Sign · Exit 65",
                                    summary: "Xcode could not build it.", detail: "error: bad"),
            "Alpha\nStopped at Build & Sign · Exit 65\nXcode could not build it.\nerror: bad")
        XCTAssertEqual(FailureMeta.errorReport(name: "", meta: nil, summary: "Broke.", detail: nil),
                       "Broke.")
        XCTAssertNil(FailureMeta.errorReport(name: nil, meta: nil, summary: nil, detail: nil))
    }
}
