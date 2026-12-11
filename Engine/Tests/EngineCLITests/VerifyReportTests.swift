import XCTest
@testable import EngineCLI
@testable import EngineCore

/// Stage 8's product, per `docs/specs/report-format.md`: a successful run leaves
/// `CONVERSION_REPORT.json` and `.md` in the report directory, the wire events
/// point at the file that is really on disk, and the JSON satisfies the §4.1
/// schema and the §4.3 invariants. A run that fails before the report stage
/// ends in exactly one blocking `error` and never claims a `result`.
///
/// The toolchain is scripted, so these assert the report and the events around
/// it, not a real build.
final class VerifyReportTests: XCTestCase {
    private struct Output {
        var code: ExitCode
        var stdout: [String]
        var stderr: [String]

        /// §2: in contract mode every stdout line is one JSON object.
        func jsonLines() throws -> [[String: Any]] {
            try stdout.map { line in
                let object = try JSONSerialization.jsonObject(with: Data(line.utf8))
                return try XCTUnwrap(object as? [String: Any], "not an object: \(line)")
            }
        }
    }

    /// The report is what these tests read, so the route is named rather than
    /// defaulted: `HostTemplateTests` pins which route a bare run takes.
    private func run(
        _ arguments: [String],
        toolchain: ScriptedToolchain = ScriptedToolchain(),
        reportDirectory: URL? = nil
    ) -> Output {
        var arguments = arguments
        if !arguments.contains("--packaging") { arguments += ["--packaging", "xcode"] }
        var stdout: [String] = []
        var stderr: [String] = []
        let reports = reportDirectory
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
                .appendingPathComponent("vibeduck-verify-report-\(UUID().uuidString)")
        addTeardownBlock { try? FileManager.default.removeItem(at: reports) }
        let runner = Runner(
            stdout: { stdout.append($0) },
            stderr: { stderr.append($0) },
            launcher: toolchain.launcher,
            reportDirectory: reports
        )
        let code = runner.run(arguments: arguments)
        return Output(code: code, stdout: stdout, stderr: stderr)
    }

    private func demoZip() throws -> String {
        var builder = ZipBuilder()
        builder.add(
            "manifest.json",
            #"{"manifest_version":3,"name":"Demo","version":"1.0","background":{"service_worker":"bg.js"},"permissions":["storage","webRequestBlocking"]}"#
        )
        builder.add("bg.js", "console.log(chrome.runtime.id)")
        return try writeTemporary(builder.build(), as: "demo.zip")
    }

    /// Runs a successful conversion and returns the parsed report JSON from
    /// `result.reportPath` — the same file the app would read.
    private func reportJSON(_ output: Output) throws -> (report: [String: Any], result: [String: Any]) {
        let lines = try output.jsonLines()
        let result = try XCTUnwrap(lines.last)
        XCTAssertEqual(result["type"] as? String, "result")
        let reportPath = try XCTUnwrap(result["reportPath"] as? String)
        XCTAssertTrue(FileManager.default.fileExists(atPath: reportPath), reportPath)
        let data = try Data(contentsOf: URL(fileURLWithPath: reportPath))
        let object = try JSONSerialization.jsonObject(with: data)
        return (try XCTUnwrap(object as? [String: Any]), result)
    }

    private func writeTemporary(_ bytes: [UInt8], as name: String) throws -> String {
        let directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("vibeduck-vr-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent(name)
        try Data(bytes).write(to: url)
        return url.path
    }

    /// §2: the report is written in both forms, side by side, same stem, and the
    /// Markdown is rendered — not an empty stub.
    func testSuccessfulRunWritesJsonAndMarkdownReportBesideEachOther() throws {
        let input = try demoZip()
        let output = run([input, "--contract-version", "1"])
        XCTAssertEqual(output.code, .ok)
        XCTAssertTrue(output.stderr.isEmpty)

        let lines = try output.jsonLines()
        let result = try XCTUnwrap(lines.last)
        let reportPath = try XCTUnwrap(result["reportPath"] as? String)
        XCTAssertTrue(reportPath.hasSuffix("CONVERSION_REPORT.json"), reportPath)
        XCTAssertTrue(FileManager.default.fileExists(atPath: reportPath))

        let markdownPath = (reportPath as NSString).deletingPathExtension + ".md"
        XCTAssertTrue(FileManager.default.fileExists(atPath: markdownPath))
        let markdown = try String(contentsOf: URL(fileURLWithPath: markdownPath), encoding: .utf8)
        XCTAssertFalse(markdown.isEmpty)
        XCTAssertTrue(markdown.contains("Safari"), "the Markdown form is rendered, not a stub")
    }

    /// §4.1: every top-level key is present, `v` matches the envelope, and the
    /// absolute paths in `run` point at real files (§2: `run.input.path` and
    /// `run.output.appPath` are absolute because the app opens them).
    func testReportJSONCarriesTheFullSchema41Tree() throws {
        let input = try demoZip()
        let output = run([input, "--contract-version", "1"])
        XCTAssertEqual(output.code, .ok)

        let (report, _) = try reportJSON(output)
        for key in [
            "v", "engine", "run", "verdict", "files", "transforms", "issues",
            "permissions", "degradations", "postConditions", "unparsed", "artifacts",
        ] {
            XCTAssertNotNil(report[key], "missing §4.1 top-level key `\(key)`")
        }
        XCTAssertEqual(report["v"] as? Int, 1)

        let engine = try XCTUnwrap(report["engine"] as? [String: Any])
        XCTAssertEqual(engine["name"] as? String, "vibeduck-engine")

        let run = try XCTUnwrap(report["run"] as? [String: Any])
        let inputObject = try XCTUnwrap(run["input"] as? [String: Any])
        XCTAssertEqual(inputObject["path"] as? String, input)
        XCTAssertTrue((inputObject["path"] as? String ?? "").hasPrefix("/"))
        let runOutput = try XCTUnwrap(run["output"] as? [String: Any])
        // Without `--install` the app lives in the workspace, which the run
        // deletes on exit — so the report names the same path the `result`
        // event did, not a file that still exists.
        let result = try XCTUnwrap(output.jsonLines().last)
        XCTAssertEqual(runOutput["appPath"] as? String, result["appPath"] as? String)
    }

    /// §3.5 + §10.8: `result.counts` must equal the number of events of each
    /// kind actually emitted on stdout. The app reconciles the two; a mismatch
    /// means the engine dropped an event silently.
    func testResultCountsMatchTheEventsOnTheWire() throws {
        let input = try demoZip()
        let output = run([input, "--contract-version", "1"])
        XCTAssertEqual(output.code, .ok)

        let lines = try output.jsonLines()
        let result = try XCTUnwrap(lines.last)
        let counts = try XCTUnwrap(result["counts"] as? [String: Any])

        let transforms = lines.filter { $0["type"] as? String == "transform" }
        let degraded = transforms.filter { $0["status"] as? String == "degraded" }
        let issues = lines.filter { $0["type"] as? String == "issue" }
        let blocking = issues.filter { $0["blocking"] as? Bool == true }

        XCTAssertEqual(counts["transforms"] as? Int, transforms.count)
        XCTAssertEqual(counts["degraded"] as? Int, degraded.count)
        XCTAssertEqual(counts["issues"] as? Int, issues.count)
        XCTAssertEqual(counts["blockingIssues"] as? Int, blocking.count)
        // The demo manifest needs real rewrites, so the count is not vacuously 0.
        XCTAssertGreaterThan(transforms.count, 0)
    }

    /// §4.3, checked on the report itself: `verdict.caveatCount == degradations.count`,
    /// `convertible == false` implies non-empty `reasons`, `counts.degraded` equals
    /// the degradations whose state is `"degraded"`, every changed file is claimed
    /// by some transform, and every transform carries all three post-conditions.
    func testReportSatisfiesTheSection43Invariants() throws {
        let input = try demoZip()
        let output = run([input, "--contract-version", "1"])
        XCTAssertEqual(output.code, .ok)

        let (report, result) = try reportJSON(output)

        let verdict = try XCTUnwrap(report["verdict"] as? [String: Any])
        let degradations = report["degradations"] as? [[String: Any]] ?? []
        XCTAssertEqual(verdict["caveatCount"] as? Int, degradations.count, "§4.3: caveatCount == degradations.count")
        if let convertible = verdict["convertible"] as? Bool, !convertible {
            let reasons = verdict["reasons"] as? [[String: Any]] ?? []
            XCTAssertFalse(reasons.isEmpty, "§4.3: convertible == false needs reasons")
        }

        let counts = try XCTUnwrap(result["counts"] as? [String: Any])
        let degradedStates = degradations.filter { $0["state"] as? String == "degraded" }.count
        XCTAssertEqual(counts["degraded"] as? Int, degradedStates, "§4.3: wire degraded == report degraded")

        let files = report["files"] as? [[String: Any]] ?? []
        let transforms = report["transforms"] as? [[String: Any]] ?? []
        let changedFiles = files.filter { $0["changed"] as? Bool == true }
            .map { $0["path"] as? String ?? "" }
        let claimedFiles = Set(transforms.flatMap { ($0["files"] as? [String]) ?? [] })
        for file in changedFiles {
            XCTAssertTrue(claimedFiles.contains(file), "§4.3: changed file `\(file)` has no transform claiming it")
        }

        XCTAssertFalse(transforms.isEmpty)
        for transform in transforms {
            let post = try XCTUnwrap(transform["postConditions"] as? [String: Any])
            XCTAssertNotNil(post["parseCheck"], "§4.3: postConditions.parseCheck always present")
            XCTAssertNotNil(post["idempotency"], "§4.3: postConditions.idempotency always present")
            XCTAssertNotNil(post["diffBudget"], "§4.3: postConditions.diffBudget always present")
        }

        // The manifest rewrites are recorded, with bytes measured (§3.2).
        let manifestEntry = try XCTUnwrap(files.first { ($0["path"] as? String) == "manifest.json" })
        XCTAssertEqual(manifestEntry["read"] as? Bool, true)
        XCTAssertEqual(manifestEntry["changed"] as? Bool, true)
        XCTAssertGreaterThan(manifestEntry["diffBytes"] as? Int ?? 0, 0)
        // Files that were only read are still listed, with changed: false (§3.1).
        let scriptEntry = try XCTUnwrap(files.first { ($0["path"] as? String) == "bg.js" })
        XCTAssertEqual(scriptEntry["read"] as? Bool, true)
        XCTAssertEqual(scriptEntry["changed"] as? Bool, false)
    }

    /// §3.3: a permission the extension asked for and Safari does not provide
    /// is reported as dropped, not silently removed.
    func testReportListsTheDroppedWebRequestBlockingPermission() throws {
        let input = try demoZip()
        let output = run([input, "--contract-version", "1"])
        let (report, _) = try reportJSON(output)

        let permissions = try XCTUnwrap(report["permissions"] as? [String: Any])
        let dropped = permissions["dropped"] as? [[String: Any]] ?? []
        XCTAssertTrue(
            dropped.contains { ($0["name"] as? String) == "webRequestBlocking" },
            "dropped permissions: \(dropped)"
        )
    }

    /// §3.4/§3.5: the `artifact` of kind `report` comes before the `result`, and
    /// its `path` is the same file `result.reportPath` names — one that exists.
    func testReportArtifactPrecedesResultAndNamesTheFileOnDisk() throws {
        let input = try demoZip()
        let output = run([input, "--contract-version", "1"])
        let lines = try output.jsonLines()

        let artifacts = lines.enumerated().filter { $0.element["type"] as? String == "artifact" }
        XCTAssertEqual(artifacts.map { $0.element["kind"] as? String }, ["appex", "app", "report"])

        let resultIndex = try XCTUnwrap(lines.firstIndex { $0["type"] as? String == "result" })
        let reportArtifact = try XCTUnwrap(artifacts.last)
        XCTAssertLessThan(reportArtifact.offset, resultIndex)

        let result = lines[resultIndex]
        XCTAssertEqual(reportArtifact.element["path"] as? String, result["reportPath"] as? String)
        let path = try XCTUnwrap(result["reportPath"] as? String)
        XCTAssertTrue(FileManager.default.fileExists(atPath: path))
    }

    /// §5: a build whose `.appex` ignored the patched project is a
    /// `BUNDLE_ID_MISMATCH` — blocking, with the report-fix id, and no `result`.
    func testAppexBundleIDMismatchEndsWithOneBlockingErrorAndNoResult() throws {
        let input = try demoZip()
        let toolchain = ScriptedToolchain()
        toolchain.appexBundleIDOverride = "com.wrong.id"
        let output = run([input, "--contract-version", "1"], toolchain: toolchain)

        XCTAssertEqual(output.code, .engineError)
        let lines = try output.jsonLines()
        let error = try XCTUnwrap(lines.last)
        XCTAssertEqual(error["type"] as? String, "error")
        XCTAssertEqual(error["code"] as? String, "BUNDLE_ID_MISMATCH")
        XCTAssertEqual(error["blocking"] as? Bool, true)
        XCTAssertEqual(error["fix"] as? String, "RETRY_OR_REPORT")
        XCTAssertFalse(lines.contains { $0["type"] as? String == "result" })
    }

    /// §5: the packager refusing is `PACKAGER_NO_OUTPUT` at phase `packaging`,
    /// and a run that never produced a bundle emits no `artifact` at all.
    func testPackagerRefusalIsPackagerNoOutputWithNoArtifacts() throws {
        let input = try demoZip()
        let toolchain = ScriptedToolchain()
        toolchain.fail(.packager("safari-web-extension-packager: demo.zip: no manifest"))
        let output = run([input, "--contract-version", "1"], toolchain: toolchain)

        XCTAssertEqual(output.code, .engineError)
        let lines = try output.jsonLines()
        let error = try XCTUnwrap(lines.last)
        XCTAssertEqual(error["type"] as? String, "error")
        XCTAssertEqual(error["code"] as? String, "PACKAGER_NO_OUTPUT")
        XCTAssertEqual(error["phase"] as? String, "packaging")
        XCTAssertEqual(error["blocking"] as? Bool, true)
        XCTAssertEqual(error["fix"] as? String, "RETRY_OR_REPORT")
        XCTAssertFalse(lines.contains { $0["type"] as? String == "artifact" })
        XCTAssertFalse(lines.contains { $0["type"] as? String == "result" })
    }

    /// §5: when the report directory cannot be created the run fails with
    /// `REPORT_WRITE_FAILED` — after the build, so the artifacts exist, but
    /// there is no report artifact and no `result` pointing at a missing file.
    func testUnwritableReportDirectoryIsReportWriteFailed() throws {
        let input = try demoZip()
        // A regular file where the report directory should be created.
        let blocking = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("vibeduck-vr-blocked-\(UUID().uuidString)")
        try Data("x".utf8).write(to: blocking)
        addTeardownBlock { try? FileManager.default.removeItem(at: blocking) }

        let output = run([input, "--contract-version", "1"], reportDirectory: blocking)
        XCTAssertEqual(output.code, .engineError)

        let lines = try output.jsonLines()
        let error = try XCTUnwrap(lines.last)
        XCTAssertEqual(error["type"] as? String, "error")
        XCTAssertEqual(error["code"] as? String, "REPORT_WRITE_FAILED")
        XCTAssertEqual(error["blocking"] as? Bool, true)
        XCTAssertEqual(error["fix"] as? String, "NONE")
        XCTAssertFalse(lines.contains { $0["type"] as? String == "result" })
        XCTAssertFalse(lines.contains {
            $0["type"] as? String == "artifact" && $0["kind"] as? String == "report"
        })
    }
}
