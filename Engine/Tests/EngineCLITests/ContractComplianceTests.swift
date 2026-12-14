import EngineCLI
import EngineCore
import Foundation
import XCTest

/// §2, §3, §6 and §7 of `docs/specs/engine-contract.md` from the wire's side.
///
/// `ContractTests` owns the payload shapes and `RunnerTests` owns the
/// subprocess-level cases; this file owns the invariants that only hold across a
/// whole session — numbering, the envelope carrying the current phase, one
/// version on every line, and the four exit codes. Nothing here spawns a process
/// or touches a file, so a failure names one rule of the contract and nothing
/// else.
final class ContractComplianceTests: XCTestCase {
    /// §3: the six event types, and nothing else goes on stdout.
    private static let sixTypes: Set<String> = [
        "phase", "issue", "transform", "artifact", "result", "error",
    ]

    /// The authority for a compliant line: one JSON object, and no newline
    /// hiding inside a string that would split it into two lines (§2).
    private func decode(_ lines: [String]) throws -> [[String: Any]] {
        try lines.map { line in
            XCTAssertFalse(line.contains("\n"), "a line carries a newline: \(line)")
            let object = try JSONSerialization.jsonObject(with: Data(line.utf8))
            return try XCTUnwrap(object as? [String: Any], "not a JSON object: \(line)")
        }
    }

    private func session(_ events: [Event], version: Int = Contract.version) -> [String] {
        var lines: [String] = []
        let emitter = Emitter(version: version, sink: { lines.append($0) })
        for event in events {
            emitter.emit(event)
        }
        return lines
    }

    /// The sample session from §9, minus the `result` counts it would need to be
    /// self-consistent — that check belongs to `FixtureTests`, which reads the
    /// fixture on disk.
    private func sampleSession() -> [Event] {
        [
            .phase(.extracting, detail: "demo.zip"),
            .phase(.reading),
            .issue(
                Issue(
                    severity: .warning,
                    category: "api",
                    message: "chrome.tabs.executeScript is deprecated",
                    file: "background.js",
                    line: 12
                )
            ),
            .phase(.staging),
            .transform(
                TransformEvent(
                    id: "manifest.background.service_worker",
                    file: "manifest.json",
                    quirk: "MV3_SERVICE_WORKER",
                    status: .applied,
                    diffBytes: 42,
                    budgetBytes: 4096
                )
            ),
            .transform(
                TransformEvent(
                    id: "api.webRequest.blocking",
                    file: "background.js",
                    quirk: "WEBREQUEST_BLOCKING",
                    status: .degraded,
                    reason: "NO_SAFARI_EQUIVALENT",
                    diffBytes: 0,
                    budgetBytes: 0
                )
            ),
            .phase(.packaging),
            .phase(.building),
            .phase(.installing),
            .artifact(
                Artifact(
                    kind: .app,
                    path: "/Applications/Demo.app",
                    bundleID: "com.agentduck.demo",
                    signed: true,
                    adhoc: true
                )
            ),
            .result(
                Result(
                    appPath: "/Applications/Demo.app",
                    bundleID: "com.agentduck.demo",
                    durationMs: 41230,
                    counts: Counts(transforms: 2, degraded: 1, issues: 1, blockingIssues: 0),
                    reportPath: "/tmp/report.json"
                )
            ),
        ]
    }

    // MARK: - Envelope

    /// §3: six types, and every one of them is a single JSON object carrying the
    /// envelope. A seventh type or a bare string is a protocol violation.
    func testEveryEventTypeIsOneObjectInTheSixTypeVocabulary() throws {
        let events = sampleSession()
        let decoded = try decode(session(events))

        XCTAssertEqual(decoded.count, events.count)
        XCTAssertEqual(decoded.compactMap { $0["type"] as? String }, events.map(\.typeName))

        for line in decoded {
            let type = try XCTUnwrap(line["type"] as? String)
            XCTAssertTrue(Self.sixTypes.contains(type), "unknown type: \(type)")
            XCTAssertEqual(line["v"] as? Int, Contract.version)
            XCTAssertNotNil(line["seq"] as? Int, "no seq on a \(type) line")
        }
    }

    /// §2: `seq` is 1-based, strictly increasing, no gaps. The app uses it to
    /// notice a dropped line and a replayed one, so it cannot restart or skip.
    func testSeqStartsAtOneAndNeverSkips() throws {
        let lines = session(sampleSession())
        let sequences = try decode(lines).compactMap { $0["seq"] as? Int }

        XCTAssertEqual(sequences.count, lines.count)
        XCTAssertEqual(sequences, Array(1...sequences.count))
    }

    /// §7 rule 4: a line whose `v` differs from the first one's is a violation,
    /// so the emitter must not be able to write two versions in one session.
    func testEveryLineCarriesTheNegotiatedVersion() throws {
        let lines = session(sampleSession(), version: 7)
        for line in try decode(lines) {
            XCTAssertEqual(line["v"] as? Int, 7, "\(line)")
        }
    }

    /// §2: `phase` on every event is the phase the engine was in when it
    /// emitted, so the app can rebuild a timeline after missing a `phase` event.
    func testEventsThatNameNoPhaseInheritTheCurrentOne() throws {
        let events: [Event] = [
            .phase(.reading),
            .issue(Issue(severity: .info, category: "api", message: "m")),
            .transform(
                TransformEvent(id: "quirk.gecko-settings", file: "a.js", status: .applied, diffBytes: 1, budgetBytes: 2)
            ),
            .artifact(Artifact(kind: .report, path: "/tmp/report.json")),
            .result(Result(appPath: "/Applications/Demo.app", durationMs: 1, counts: Counts(), reportPath: "/tmp/r.json")),
        ]

        let decoded = try decode(session(events))
        XCTAssertEqual(decoded.first?["phase"] as? String, "reading")
        for line in decoded.dropFirst() {
            XCTAssertEqual(line["phase"] as? String, "reading", "\(line)")
        }
    }

    /// §3.1 and §4: a `phase` event's own value wins over the tracked one, and
    /// the next event inherits the new value — phases only move forward.
    func testAPhaseEventCarriesItsOwnValueAndMovesTheEnvelopeOn() throws {
        let events: [Event] = [
            .phase(.extracting),
            .phase(.staging),
            .issue(Issue(severity: .info, category: "plan", message: "m")),
        ]

        let decoded = try decode(session(events))
        XCTAssertEqual(decoded.map { $0["phase"] as? String }, ["extracting", "staging", "staging"])
    }

    /// §3: an absent optional field is absent, never `null`. Writing null hides
    /// the difference between "the engine has nothing to say" and "the engine
    /// meant to say something and lost it".
    func testNoOptionalFieldIsWrittenAsNull() {
        for line in session(sampleSession()) {
            XCTAssertFalse(line.contains(":null"), line)
        }
    }

    // MARK: - Payloads the report depends on

    /// §3.2: an issue carries everything the report shows, and `blocking` is the
    /// engine's answer rather than something the app recomputes.
    func testIssueCarriesWhatTheReportNeeds() throws {
        let issue = Issue(
            severity: .error,
            category: "icons",
            message: "manifest.json: icon 128 not found",
            file: "manifest.json"
        )
        let line = try XCTUnwrap(try decode(session([.issue(issue)])).first)

        XCTAssertEqual(line["severity"] as? String, "error")
        XCTAssertEqual(line["category"] as? String, "icons")
        XCTAssertEqual(line["message"] as? String, "manifest.json: icon 128 not found")
        XCTAssertEqual(line["file"] as? String, "manifest.json")
        XCTAssertEqual(line["autoFixed"] as? Bool, false)
        XCTAssertEqual(line["blocking"] as? Bool, true)
        // `line` was not given, so it must not appear at all.
        XCTAssertNil(line["line"])
    }

    /// §3.3: a degraded transform is emitted even when it changed nothing. A
    /// feature lost without an event is the one failure this contract exists to
    /// prevent, and `diffBytes: 0` is exactly that case.
    func testDegradedTransformIsEmittedWithNothingChanged() throws {
        let event = Event.transform(
            TransformEvent(
                id: "api.webRequest.blocking",
                file: "background.js",
                quirk: "WEBREQUEST_BLOCKING",
                status: .degraded,
                reason: "NO_SAFARI_EQUIVALENT",
                diffBytes: 0,
                budgetBytes: 0
            )
        )
        let line = try XCTUnwrap(try decode(session([event])).first)

        XCTAssertEqual(line["type"] as? String, "transform")
        XCTAssertEqual(line["status"] as? String, "degraded")
        XCTAssertEqual(line["reason"] as? String, "NO_SAFARI_EQUIVALENT")
        XCTAssertEqual(line["diffBytes"] as? Int, 0)
        XCTAssertEqual(line["budgetBytes"] as? Int, 0)
    }

    /// §3.6: `blocking: false` is a real error the run survived, so it keeps its
    /// code and its fix — the app files it in the report instead of stopping.
    func testANonBlockingErrorStillCarriesCodeFixAndPhase() throws {
        let event = Event.error(
            EngineError(
                code: .parseCheckFailed,
                message: "transform broke background.js",
                blocking: false,
                phase: .staging
            )
        )
        let line = try XCTUnwrap(try decode(session([event])).first)

        XCTAssertEqual(line["type"] as? String, "error")
        XCTAssertEqual(line["code"] as? String, "PARSE_CHECK_FAILED")
        XCTAssertEqual(line["blocking"] as? Bool, false)
        XCTAssertEqual(line["fix"] as? String, "RETRY_OR_REPORT")
        XCTAssertEqual(line["phase"] as? String, "staging")
    }

    // MARK: - Exit codes

    /// §6: four codes and no others. An unlisted value reaches the app as an
    /// unclassified failure, which is the state this contract removes.
    func testExitCodeTableIsTheFourTheAppUnderstands() {
        XCTAssertEqual(ExitCode.ok.rawValue, 0)
        XCTAssertEqual(ExitCode.engineError.rawValue, 1)
        XCTAssertEqual(ExitCode.usage.rawValue, 2)
        XCTAssertEqual(ExitCode.cancelled.rawValue, 130)
    }

    /// §6: cancel is a user action, not a fault, so nothing in the error table
    /// names it and the engine has no code to report it with.
    func testNoErrorCodeDescribesACancel() {
        for code in ErrorCode.allCases {
            XCTAssertFalse(
                code.rawValue.contains("CANCEL"),
                "\(code.rawValue) would page the user for their own cancel"
            )
        }
    }
}
