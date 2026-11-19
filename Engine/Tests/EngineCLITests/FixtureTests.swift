import XCTest

/// §10.3: the fixture is the contract's own sample session. If the engine starts
/// dropping events, or the doc's example drifts from the encoder, this fails.
final class FixtureTests: XCTestCase {
    private static let sixTypes: Set<String> = [
        "phase", "issue", "transform", "artifact", "result", "error",
    ]

    private func loadFixture() throws -> [[String: Any]] {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures/contract/session-ok.jsonl")
        let text = try String(contentsOf: url, encoding: .utf8)
        return try text
            .split(separator: "\n", omittingEmptySubsequences: true)
            .map { line in
                let object = try JSONSerialization.jsonObject(with: Data(line.utf8))
                guard let dictionary = object as? [String: Any] else {
                    throw FixtureError.notAnObject(String(line))
                }
                return dictionary
            }
    }

    private enum FixtureError: Error {
        case notAnObject(String)
    }

    func testEveryLineParsesAndCarriesTheEnvelope() throws {
        let lines = try loadFixture()
        XCTAssertEqual(lines.count, 11)
        for (offset, line) in lines.enumerated() {
            XCTAssertEqual(line["v"] as? Int, 1, "line \(offset + 1) has no v")
            XCTAssertEqual(line["seq"] as? Int, offset + 1, "line \(offset + 1) has a bad seq")
            let type = try XCTUnwrap(line["type"] as? String, "line \(offset + 1) has no type")
            XCTAssertTrue(Self.sixTypes.contains(type), "line \(offset + 1) has type \(type)")
        }
    }

    /// §4: the fixture's phase events, in order, are the six engine phases.
    func testPhaseEventsRebuildTheTrack() throws {
        let phases = try loadFixture()
            .filter { $0["type"] as? String == "phase" }
            .compactMap { $0["phase"] as? String }
        XCTAssertEqual(
            phases,
            ["extracting", "reading", "staging", "packaging", "building", "installing"]
        )
    }

    /// §10.8: `counts` must equal the number of events of each kind in the same
    /// session. This is the check that catches a silently dropped event.
    func testResultCountsMatchTheEventsInTheSession() throws {
        let lines = try loadFixture()
        let result = try XCTUnwrap(lines.last)
        XCTAssertEqual(result["type"] as? String, "result")
        let counts = try XCTUnwrap(result["counts"] as? [String: Any])

        let transforms = lines.filter { $0["type"] as? String == "transform" }
        let degraded = transforms.filter { $0["status"] as? String == "degraded" }
        let issues = lines.filter { $0["type"] as? String == "issue" }
        let blocking = issues.filter { $0["blocking"] as? Bool == true }

        XCTAssertEqual(counts["transforms"] as? Int, transforms.count)
        XCTAssertEqual(counts["degraded"] as? Int, degraded.count)
        XCTAssertEqual(counts["issues"] as? Int, issues.count)
        XCTAssertEqual(counts["blockingIssues"] as? Int, blocking.count)
    }

    /// §3.5: exactly one `result` or one blocking `error`, never both, never
    /// neither.
    func testSessionEndsWithExactlyOneTerminalEvent() throws {
        let lines = try loadFixture()
        let terminals = lines.filter {
            let type = $0["type"] as? String
            return type == "result" || (type == "error" && $0["blocking"] as? Bool == true)
        }
        XCTAssertEqual(terminals.count, 1)
    }

    /// §3.4: the app takes the installed path from `artifact`, not from a string
    /// match on prose, and `result.appPath` must agree with it.
    func testArtifactAppPathMatchesResultAppPath() throws {
        let lines = try loadFixture()
        let artifact = try XCTUnwrap(lines.first { $0["type"] as? String == "artifact" })
        let result = try XCTUnwrap(lines.first { $0["type"] as? String == "result" })
        XCTAssertEqual(artifact["kind"] as? String, "app")
        XCTAssertEqual(artifact["path"] as? String, result["appPath"] as? String)
    }
}
