import XCTest
import EngineManifest
@testable import EngineCore

/// The contract's own invariants. These are the tests that fail when someone
/// edits `Contract.swift` without reading `docs/specs/engine-contract.md`.
final class ContractTests: XCTestCase {
    /// §4: the enum must match `ConvertPhase` exactly — same cases, same order,
    /// same `rawValue`. The app's progress ring is driven by that enum.
    func testPhaseMatchesConvertPhase() {
        let expected = [
            "idle", "checking", "extracting", "reading", "staging",
            "packaging", "building", "installing", "finishing", "done", "failed",
        ]
        XCTAssertEqual(Phase.allCases.map(\.wireName), expected)
        XCTAssertEqual(Phase.allCases.map(\.rawValue), Array(0...10))
    }

    /// §4: the engine emits only the phases in `ConvertPhase.track`, in order.
    /// This is the assertion that replaces a stub printing fake phases.
    func testStagePhaseTrackIsTheSixEnginePhases() {
        XCTAssertEqual(
            Stage.phaseTrack,
            [.extracting, .reading, .staging, .packaging, .building, .installing]
        )
    }

    /// §4: phases only move forward. A stage that emitted a lower phase than the
    /// one before it would break the app's guard.
    func testStagePhaseTrackIncreasesStrictly() {
        let values = Stage.phaseTrack.map(\.rawValue)
        XCTAssertEqual(values, values.sorted())
        XCTAssertEqual(Set(values).count, values.count)
    }

    /// §5: 21 codes, and the two the app emits are in the same table.
    func testErrorCodeTableIsComplete() {
        XCTAssertEqual(ErrorCode.allCases.count, 21)
        XCTAssertTrue(ErrorCode.allCases.contains(.engineMissing))
        XCTAssertTrue(ErrorCode.allCases.contains(.engineProtocolViolation))
    }

    /// §5: five fix ids, which is exactly the number of copy keys Phase B adds.
    func testFixIDTableIsComplete() {
        XCTAssertEqual(
            Set(FixID.allCases.map(\.rawValue)),
            ["OPEN_XCODE_SETTINGS", "RETRY_OR_REPORT", "CHOOSE_INPUT", "NONE", "REINSTALL_APP"]
        )
    }

    /// §5: every code has a message, a fix and a blocking default, so no error
    /// can reach the wire with a missing field.
    func testEveryErrorCodeHasDefaults() {
        for code in ErrorCode.allCases {
            XCTAssertFalse(code.defaultMessage.isEmpty, "\(code.rawValue) has no message")
            XCTAssertFalse(code.defaultFix.rawValue.isEmpty, "\(code.rawValue) has no fix")
        }
    }

    /// §3.2: `blocking` is computed by the engine, not derived by the app.
    func testIssueBlockingIsDerivedFromSeverityAndAutoFixed() {
        XCTAssertTrue(Issue(severity: .error, category: "icons", message: "m").blocking)
        XCTAssertFalse(Issue(severity: .error, category: "icons", message: "m", autoFixed: true).blocking)
        XCTAssertFalse(Issue(severity: .warning, category: "api", message: "m").blocking)
        XCTAssertFalse(Issue(severity: .info, category: "api", message: "m").blocking)
    }

    /// §3: the envelope is `v`, `seq`, `type`, `phase` in that order, and an
    /// absent optional field is absent rather than `null`.
    func testEnvelopeFieldOrderAndAbsentOptionals() {
        let line = Event.phase(.reading).json(version: 1, seq: 2).serialized()
        XCTAssertEqual(line, #"{"v":1,"seq":2,"type":"phase","phase":"reading"}"#)
    }

    /// §3.6: an error names the phase it happened in, and that value is the
    /// envelope `phase` — written once, not twice.
    func testErrorCarriesItsPhaseInTheEnvelope() {
        let error = EngineError(code: .buildFailed, message: "xcodebuild exited 65", phase: .building)
        let line = Event.error(error).json(version: 1, seq: 31).serialized()
        XCTAssertEqual(
            line,
            #"{"v":1,"seq":31,"type":"error","phase":"building","code":"BUILD_FAILED","message":"xcodebuild exited 65","blocking":true,"fix":"OPEN_XCODE_SETTINGS"}"#
        )
    }

    /// §3.5: `counts` is an object with four named fields, in a fixed order.
    func testResultCountsShape() {
        let result = Result(
            appPath: "/Applications/Demo.app",
            durationMs: 1,
            counts: Counts(transforms: 2, degraded: 1, issues: 1, blockingIssues: 0),
            reportPath: "/tmp/r.json"
        )
        let line = Event.result(result).json(version: 1, seq: 11).serialized()
        XCTAssertTrue(
            line.contains(#""counts":{"transforms":2,"degraded":1,"issues":1,"blockingIssues":0}"#),
            line
        )
        XCTAssertTrue(line.contains(#""ok":true"#), line)
    }

    /// §2: UTF-8 without escaping. A Vietnamese message must survive the wire
    /// readable, and a quote or newline must not break the line.
    func testStringEscaping() {
        XCTAssertEqual(JSONValue.string("Chuyển đổi xong").serialized(), #""Chuyển đổi xong""#)
        XCTAssertEqual(JSONValue.string("a\"b").serialized(), #""a\"b""#)
        XCTAssertEqual(JSONValue.string("a\nb").serialized(), #""a\nb""#)
        XCTAssertEqual(JSONValue.string("a\u{01}b").serialized(), #""a\u0001b""#)
    }
}
