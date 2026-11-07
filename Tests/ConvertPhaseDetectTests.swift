import XCTest
@testable import Vibeduck

/// The phase the progress track moves to, read from one line of engine output.
/// The copy is localized and so is not asserted here; only the transitions are.
final class ConvertPhaseDetectTests: XCTestCase {
    func testEachEngineMarkerStartsItsPhase() {
        XCTAssertEqual(ConvertPhase.detect(from: "Extracting archive…"), .extracting)
        XCTAssertEqual(ConvertPhase.detect(from: "Loaded \"Dark Reader\" 4.9.0"), .reading)
        XCTAssertEqual(ConvertPhase.detect(from: "Staging clean copy"), .staging)
        XCTAssertEqual(ConvertPhase.detect(from: "Running safari-web-extension-packager"), .packaging)
        XCTAssertEqual(ConvertPhase.detect(from: "Building (Debug)"), .building)
    }

    func testInstalledLineStartsInstallingWithEitherSeparator() {
        XCTAssertEqual(ConvertPhase.detect(from: "Installed → /Applications/Dark Reader.app"), .installing)
        XCTAssertEqual(ConvertPhase.detect(from: "Installed: /Applications/Dark Reader.app"), .installing)
    }

    func testOrdinaryProgressLinesAreNoTransition() {
        XCTAssertNil(ConvertPhase.detect(from: ""))
        XCTAssertNil(ConvertPhase.detect(from: "Copying 42 files"))
        XCTAssertNil(ConvertPhase.detect(from: "Loaded without the quote"))
        XCTAssertNil(ConvertPhase.detect(from: "Building"))
    }

    func testTrackRunsInConversionOrder() {
        XCTAssertEqual(ConvertPhase.track, [
            .extracting, .reading, .staging, .packaging, .building, .installing,
        ])
        XCTAssertEqual(ConvertPhase.track.map(\.rawValue), ConvertPhase.track.map(\.rawValue).sorted())
    }

    func testOnlyTrackPhasesAreReportedAsProgressSteps() {
        for phase in [ConvertPhase.idle, .checking, .finishing, .done, .failed] {
            XCTAssertFalse(ConvertPhase.track.contains(phase), "\(phase) is not a track step")
        }
    }
}
