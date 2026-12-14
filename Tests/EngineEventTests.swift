import XCTest
@testable import Vibeduck

/// The native engine answers in JSONL, so these hold the decoder to the six event
/// shapes in `docs/specs/engine-contract.md` §3 — and to the tolerance the same
/// document requires: unknown fields and unknown types cost the line, not the run.
final class EngineEventTests: XCTestCase {
    func testPhaseCarriesTheStepAndItsDetail() {
        let line = #"{"v":1,"seq":1,"type":"phase","phase":"extracting","detail":"demo.zip"}"#

        XCTAssertEqual(EngineEvent.decode(line), .phase(.extracting, detail: "demo.zip"))
    }

    func testEveryPhaseNameOnTheWireMapsToItsScreenPhase() {
        let names = ["idle", "checking", "extracting", "reading", "staging", "packaging",
                     "building", "installing", "finishing", "done", "failed"]

        XCTAssertEqual(names.compactMap(EngineEvent.phase(named:)), ConvertPhase.allCases)
    }

    func testIssueKeepsTheEnginesOwnBlockingVerdict() throws {
        let line = #"{"v":1,"seq":3,"type":"issue","severity":"error","category":"icons","message":"manifest.json: icon 128 not found","file":"manifest.json","autoFixed":false,"blocking":true}"#

        let issue = try XCTUnwrap(Self.issue(in: line))
        XCTAssertEqual(issue.severity, "error")
        XCTAssertEqual(issue.category, "icons")
        XCTAssertEqual(issue.file, "manifest.json")
        XCTAssertNil(issue.line)
        XCTAssertFalse(issue.autoFixed)
        XCTAssertTrue(issue.blocking)
    }

    func testTransformKeepsADegradedChangeAndItsReason() throws {
        let line = #"{"v":1,"seq":10,"type":"transform","id":"api.webRequest.blocking","file":"background.js","quirk":"WEBREQUEST_BLOCKING","status":"degraded","reason":"NO_SAFARI_EQUIVALENT","diffBytes":0,"budgetBytes":0}"#

        let transform = try XCTUnwrap(Self.transform(in: line))
        XCTAssertEqual(transform.id, "api.webRequest.blocking")
        XCTAssertEqual(transform.status, "degraded")
        XCTAssertEqual(transform.reason, "NO_SAFARI_EQUIVALENT")
        XCTAssertEqual(transform.quirk, "WEBREQUEST_BLOCKING")
        XCTAssertEqual(transform.diffBytes, 0)
    }

    func testArtifactNamesTheInstalledApp() throws {
        let line = #"{"v":1,"seq":20,"type":"artifact","kind":"app","path":"/Applications/Demo.app","bundleID":"com.agentduck.demo","signed":true,"adhoc":true}"#

        let artifact = try XCTUnwrap(Self.artifact(in: line))
        XCTAssertEqual(artifact.kind, .app)
        XCTAssertEqual(artifact.path, "/Applications/Demo.app")
        XCTAssertEqual(artifact.bundleID, "com.agentduck.demo")
        XCTAssertEqual(artifact.adhoc, true)
    }

    func testResultCarriesTheCountsACallerCanCheck() throws {
        let line = #"{"v":1,"seq":30,"type":"result","ok":true,"appPath":"/Applications/Demo.app","bundleID":"com.agentduck.demo","durationMs":41230,"counts":{"transforms":2,"degraded":1,"issues":1,"blockingIssues":0},"reportPath":"/tmp/report.json"}"#

        guard case let .result(outcome)? = EngineEvent.decode(line) else {
            return XCTFail("a result line must decode as a result")
        }
        XCTAssertEqual(outcome.appPath, "/Applications/Demo.app")
        XCTAssertEqual(outcome.durationMs, 41230)
        XCTAssertEqual(outcome.counts, EngineEvent.Outcome.Counts(transforms: 2,
                                                                 degraded: 1,
                                                                 issues: 1,
                                                                 blockingIssues: 0))
        XCTAssertEqual(outcome.reportPath, "/tmp/report.json")
    }

    func testFailureKeepsTheCodeMessageAndFix() throws {
        let line = #"{"v":1,"seq":31,"type":"error","code":"BUILD_FAILED","message":"xcodebuild exited 65","blocking":true,"fix":"OPEN_XCODE_SETTINGS","phase":"building"}"#

        let failure = try XCTUnwrap(Self.failure(in: line))
        XCTAssertEqual(failure.code, "BUILD_FAILED")
        XCTAssertEqual(failure.message, "xcodebuild exited 65")
        XCTAssertEqual(failure.fix, "OPEN_XCODE_SETTINGS")
        XCTAssertTrue(failure.blocking)
        XCTAssertNil(failure.detail)
    }

    /// The `detail` field is the engine's specific reason — which file, which
    /// limit — and is what makes a generic message like "cannot read the
    /// archive" diagnosable on the failure card.
    func testFailureKeepsTheDetail() throws {
        let line = #"{"v":1,"seq":2,"type":"error","phase":"extracting","code":"INPUT_UNREADABLE","message":"cannot read the archive","detail":"/tmp/ext.zip: unsupportedCompression(method: 93, path: bg.js)","blocking":true,"fix":"CHOOSE_INPUT"}"#

        let failure = try XCTUnwrap(Self.failure(in: line))
        XCTAssertEqual(failure.code, "INPUT_UNREADABLE")
        XCTAssertEqual(failure.detail, "/tmp/ext.zip: unsupportedCompression(method: 93, path: bg.js)")
    }

    func testLinesWithoutAnEventDecodeToNothing() {
        // Prose from the node engine, which shares this callback.
        XCTAssertNil(EngineEvent.decode("Installed → /tmp/x"))
        XCTAssertNil(EngineEvent.decode(""))
        // An event type this build does not know, which the contract says to skip.
        XCTAssertNil(EngineEvent.decode(#"{"v":1,"seq":40,"type":"progress","percent":40}"#))
        // A phase name from a newer engine, which cannot exist without a version bump.
        XCTAssertNil(EngineEvent.decode(#"{"v":1,"seq":41,"type":"phase","phase":"uploading"}"#))
        // Valid JSON that is not an event.
        XCTAssertNil(EngineEvent.decode(#"{"hello":"world"}"#))
    }

    // MARK: - Native engine argv

    func testRunArgumentsAskForTheContractVersion() {
        XCTAssertEqual(NativeEngine.arguments(["/tmp/demo.zip", "--install"]),
                       ["/tmp/demo.zip", "--install", "--contract-version", "1"])
    }

    func testRunArgumentsKeepAContractVersionTheCallerChose() {
        let args = ["/tmp/demo.zip", "--contract-version", "1"]

        XCTAssertEqual(NativeEngine.arguments(args), args)
    }

    // MARK: - Helpers

    private static func issue(in line: String) -> EngineEvent.Issue? {
        guard case let .issue(issue)? = EngineEvent.decode(line) else { return nil }
        return issue
    }

    private static func transform(in line: String) -> EngineEvent.Transform? {
        guard case let .transform(transform)? = EngineEvent.decode(line) else { return nil }
        return transform
    }

    private static func artifact(in line: String) -> EngineEvent.Artifact? {
        guard case let .artifact(artifact)? = EngineEvent.decode(line) else { return nil }
        return artifact
    }

    private static func failure(in line: String) -> EngineEvent.Failure? {
        guard case let .failure(failure)? = EngineEvent.decode(line) else { return nil }
        return failure
    }
}
