import XCTest
@testable import EngineCLI
@testable import EngineCore

final class RunnerTests: XCTestCase {
    private struct Output {
        var code: ExitCode
        var stdout: [String]
        var stderr: [String]

        /// Every stdout line in JSONL mode must parse. §2 makes one unparseable
        /// line a protocol violation for the whole session.
        func jsonLines() throws -> [[String: Any]] {
            try stdout.map { line in
                let object = try JSONSerialization.jsonObject(with: Data(line.utf8))
                return try XCTUnwrap(object as? [String: Any], "not an object: \(line)")
            }
        }
    }

    private func run(_ arguments: [String]) -> Output {
        run(arguments, launcher: nil)
    }

    /// A full conversion runs the real toolchain unless a scripted one is given:
    /// `xcodebuild` takes tens of seconds and needs a signed-in Xcode, so tests
    /// that reach the packaging stage inject `ScriptedToolchain` instead.
    private func run(_ arguments: [String], launcher: ToolLauncher?) -> Output {
        // A session that reaches emit is driven down the xcodebuild route by
        // name: the template route needs a staged template, and it is pinned in
        // `HostTemplateTests` instead.
        var arguments = arguments
        if !arguments.contains("--packaging") { arguments += ["--packaging", "xcode"] }
        var stdout: [String] = []
        var stderr: [String] = []
        let reports = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("vibeduck-runner-reports-\(UUID().uuidString)")
        addTeardownBlock { try? FileManager.default.removeItem(at: reports) }
        let runner = Runner(
            stdout: { stdout.append($0) },
            stderr: { stderr.append($0) },
            launcher: launcher ?? Subprocess.system,
            reportDirectory: reports
        )
        let code = runner.run(arguments: arguments)
        return Output(code: code, stdout: stdout, stderr: stderr)
    }

    /// A run that is signalled never executes its cleanup `defer`, so its
    /// `vibeduck-engine-*` workspace (a full DerivedData build inside) survives in
    /// the temp directory. The start-of-run sweep removes the old ones and leaves
    /// anything young enough to belong to a live run, plus everything unrelated.
    func testStaleWorkspacesAreSweptAndFreshOnesKept() throws {
        let fm = FileManager.default
        let dir = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("vibeduck-sweep-test-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        // Capture the path, not the manager: the teardown block is MainActor-isolated.
        let dirPath = dir.path
        addTeardownBlock { try? FileManager.default.removeItem(atPath: dirPath) }

        let stale = dir.appendingPathComponent("vibeduck-engine-stale", isDirectory: true)
        let fresh = dir.appendingPathComponent("vibeduck-engine-fresh", isDirectory: true)
        let unrelated = dir.appendingPathComponent("other-folder", isDirectory: true)
        try fm.createDirectory(at: stale, withIntermediateDirectories: true)
        try fm.createDirectory(at: fresh, withIntermediateDirectories: true)
        try fm.createDirectory(at: unrelated, withIntermediateDirectories: true)
        try fm.setAttributes([.modificationDate: Date().addingTimeInterval(-48 * 3600)],
                             ofItemAtPath: stale.path)

        Runner.removeStaleWorkspaces(in: dir, now: Date(), maxAge: 24 * 3600)

        XCTAssertFalse(fm.fileExists(atPath: stale.path), "a workspace older than a day is swept")
        XCTAssertTrue(fm.fileExists(atPath: fresh.path), "a fresh workspace may be a live run's")
        XCTAssertTrue(fm.fileExists(atPath: unrelated.path), "only vibeduck-engine-* folders are swept")
    }

    /// §7: `--probe` proves the binary runs and speaks the contract. One line,
    /// exit 0.
    func testProbeEmitsOneLineAndExitsZero() throws {
        let output = run(["--contract-version", "1", "--probe"])
        XCTAssertEqual(output.code, .ok)
        XCTAssertEqual(output.stdout.count, 1)
        XCTAssertTrue(output.stderr.isEmpty)

        let line = try XCTUnwrap(output.jsonLines().first)
        XCTAssertEqual(line["v"] as? Int, 1)
        XCTAssertEqual(line["seq"] as? Int, 1)
        XCTAssertEqual(line["type"] as? String, "phase")
        XCTAssertEqual(line["phase"] as? String, "checking")
        XCTAssertEqual(line["detail"] as? String, "probe")
    }

    /// §7 rule 2: no version in common is the one case where the engine writes
    /// JSONL before the version is agreed, and it exits 2.
    ///
    /// The trigger is a request *below* everything the engine speaks, not above:
    /// asking for 99 negotiates down to 1, which is the "engine older than app"
    /// case and is not an error.
    func testUnsupportedContractVersionEmitsTheErrorAndExitsTwo() throws {
        let output = run(["--contract-version", "0", "--probe"])
        XCTAssertEqual(output.code, .usage)
        XCTAssertEqual(output.stdout.count, 1)

        let line = try XCTUnwrap(output.jsonLines().first)
        XCTAssertEqual(line["type"] as? String, "error")
        XCTAssertEqual(line["code"] as? String, "CONTRACT_VERSION_UNSUPPORTED")
        XCTAssertEqual(line["blocking"] as? Bool, true)
        XCTAssertEqual(line["fix"] as? String, "REINSTALL_APP")
        // The engine uses its own `v` here, and the app must still read the line.
        XCTAssertEqual(line["v"] as? Int, 1)
    }

    /// §7 rule 1: the answer is the highest supported version at or below what
    /// the caller asked for, and it is the `v` on every line.
    func testNegotiationPicksTheHighestSupportedVersionAtOrBelowTheRequest() throws {
        let output = run(["--contract-version", "5", "--probe"])
        XCTAssertEqual(output.code, .ok)
        let line = try XCTUnwrap(output.jsonLines().first)
        XCTAssertEqual(line["v"] as? Int, 1)
    }

    /// §2: without `--contract-version` stdout is prose, never JSONL.
    func testProseModeWritesNoJSON() {
        let output = run(["/tmp/demo.zip"])
        XCTAssertEqual(output.code, .engineError)
        XCTAssertFalse(output.stdout.isEmpty)
        for line in output.stdout {
            XCTAssertFalse(line.hasPrefix("{"), "prose mode wrote JSON: \(line)")
        }
    }

    func testHelpExitsZeroAndWritesProse() {
        let output = run(["--help"])
        XCTAssertEqual(output.code, .ok)
        XCTAssertTrue(output.stdout.contains { $0.contains("Usage:") })
    }

    /// A usage error goes to stderr and leaves stdout clean, so the app never
    /// sees a half-written session.
    func testUnknownFlagExitsTwoWithNothingOnStdout() {
        let output = run(["--nope"])
        XCTAssertEqual(output.code, .usage)
        XCTAssertTrue(output.stdout.isEmpty)
        XCTAssertFalse(output.stderr.isEmpty)
    }

    func testMissingInputExitsTwo() {
        let output = run(["--contract-version", "1"])
        XCTAssertEqual(output.code, .usage)
        XCTAssertTrue(output.stdout.isEmpty)
        XCTAssertFalse(output.stderr.isEmpty)
    }

    /// A missing input is `INPUT_NOT_FOUND`, not a generic failure: the app shows
    /// "choose another file" for one and "retry or report" for the other.
    func testMissingInputEmitsInputNotFound() throws {
        let output = run(["/tmp/definitely-not-here-\(UUID().uuidString).zip", "--contract-version", "1"])
        XCTAssertEqual(output.code, .engineError)
        let line = try XCTUnwrap(output.jsonLines().last)
        XCTAssertEqual(line["type"] as? String, "error")
        XCTAssertEqual(line["code"] as? String, "INPUT_NOT_FOUND")
        XCTAssertEqual(line["fix"] as? String, "CHOOSE_INPUT")
    }

    /// All eight stages are real now: a valid archive goes in, a full JSONL
    /// session comes out and the exit code is 0. The toolchain is scripted, so
    /// this asserts the session shape, not a real build.
    func testFullConversionSucceedsEndToEnd() throws {
        var builder = ZipBuilder()
        builder.add("manifest.json", #"{"manifest_version":3,"name":"Demo","version":"1.0"}"#)
        builder.add("bg.js", "console.log(1)")
        let path = try writeTemporary(builder.build(), as: "ext.zip")

        let output = run([path, "--contract-version", "1"], launcher: ScriptedToolchain().launcher)
        XCTAssertEqual(output.code, .ok)
        XCTAssertTrue(output.stderr.isEmpty)

        let lines = try output.jsonLines()
        XCTAssertEqual(
            lines.map { $0["type"] as? String },
            ["phase", "phase", "phase", "transform", "phase", "phase", "artifact", "artifact", "artifact", "result"]
        )
        XCTAssertEqual(lines[0]["phase"] as? String, "extracting")
        XCTAssertEqual(lines[0]["detail"] as? String, "ext.zip")
        XCTAssertEqual(lines[1]["phase"] as? String, "reading")
        XCTAssertEqual(lines[2]["phase"] as? String, "staging")
        // The plan is real: six of the seven quirk transforms can touch a
        // JavaScript file, and the lexical one cannot because `bg.js` is not a
        // content script.
        XCTAssertEqual(lines[2]["detail"] as? String, "6 transforms, 1 files")
        // The one manifest rewrite this extension needs, reported where it
        // happened rather than after the fact.
        XCTAssertEqual(lines[3]["id"] as? String, "manifest.safari-settings")
        XCTAssertEqual(lines[3]["file"] as? String, "manifest.json")
        XCTAssertEqual(lines[3]["status"] as? String, "applied")
        XCTAssertEqual(lines[4]["phase"] as? String, "packaging")
        XCTAssertEqual(lines[5]["phase"] as? String, "building")
        // §3.4: the appex first, then the app, then the report — and `result`
        // last, carrying the app path and the report path.
        XCTAssertEqual(lines[6]["kind"] as? String, "appex")
        XCTAssertEqual(lines[7]["kind"] as? String, "app")
        XCTAssertEqual(lines[8]["kind"] as? String, "report")
        let result = lines[9]
        XCTAssertEqual(result["ok"] as? Bool, true)
        XCTAssertEqual(result["appPath"] as? String, lines[7]["path"] as? String)
        XCTAssertEqual(result["reportPath"] as? String, lines[8]["path"] as? String)
    }

    /// An archive with no `manifest.json` is not an extension at all, which is a
    /// different problem from a broken one and gets a different fix.
    func testArchiveWithoutManifestIsInputUnsupported() throws {
        var builder = ZipBuilder()
        builder.add("readme.txt", "not an extension")
        let path = try writeTemporary(builder.build(), as: "notanext.zip")

        let output = run([path, "--contract-version", "1"])
        XCTAssertEqual(output.code, .engineError)

        let lines = try output.jsonLines()
        XCTAssertEqual(lines.map { $0["type"] as? String }, ["phase", "phase", "error"])
        XCTAssertEqual(lines[2]["code"] as? String, "INPUT_UNSUPPORTED")
        XCTAssertEqual(lines[2]["fix"] as? String, "CHOOSE_INPUT")
        XCTAssertEqual(lines[2]["phase"] as? String, "reading")
        XCTAssertTrue((lines[2]["detail"] as? String ?? "").contains("readme.txt"))
    }

    func testBrokenManifestIsManifestInvalid() throws {
        var builder = ZipBuilder()
        builder.add("manifest.json", "{not json")
        let path = try writeTemporary(builder.build(), as: "broken.zip")

        let output = run([path, "--contract-version", "1"])
        XCTAssertEqual(output.code, .engineError)

        let lines = try output.jsonLines()
        XCTAssertEqual(lines.last?["code"] as? String, "MANIFEST_INVALID")
        XCTAssertEqual(lines.last?["fix"] as? String, "RETRY_OR_REPORT")
    }

    /// A manifest that parses but lacks `version` is a real answer, not a JSON
    /// syntax error: the file parses, and telling its owner otherwise sends them
    /// looking for a comma out of place. The case name stays in `detail`, where
    /// a log reader can still see exactly which field was missing.
    func testAManifestThatParsesButLacksAFieldNamesTheField() throws {
        var builder = ZipBuilder()
        builder.add("manifest.json", #"{"manifest_version":3,"name":"NoVer"}"#)
        let path = try writeTemporary(builder.build(), as: "nover.zip")

        let output = run([path, "--contract-version", "1"])
        XCTAssertEqual(output.code, .engineError)

        let lines = try output.jsonLines()
        XCTAssertEqual(lines.last?["code"] as? String, "MANIFEST_INVALID")
        let message = try XCTUnwrap(lines.last?["message"] as? String)
        XCTAssertTrue(message.contains("version"), message)
        XCTAssertFalse(message.contains("not valid JSON"), message)
        let detail = try XCTUnwrap(lines.last?["detail"] as? String)
        XCTAssertTrue(detail.contains("missingField"), detail)
    }

    /// A manifest that parses but declares MV1 is not something this engine can
    /// convert, and saying so is better than failing later inside the packager.
    func testManifestVersionOneIsInputUnsupported() throws {
        var builder = ZipBuilder()
        builder.add("manifest.json", #"{"manifest_version":1,"name":"Old","version":"1"}"#)
        let path = try writeTemporary(builder.build(), as: "mv1.zip")

        let output = run([path, "--contract-version", "1"])
        let lines = try output.jsonLines()
        XCTAssertEqual(lines.last?["code"] as? String, "INPUT_UNSUPPORTED")
    }

    /// A corrupt archive is `INPUT_UNREADABLE`, and the run stops at `extracting`
    /// without ever claiming to have read anything.
    func testCorruptArchiveEmitsInputUnreadable() throws {
        let path = try writeTemporary(Array("this is not a zip".utf8), as: "bad.zip")

        let output = run([path, "--contract-version", "1"])
        XCTAssertEqual(output.code, .engineError)

        let lines = try output.jsonLines()
        XCTAssertEqual(lines.map { $0["type"] as? String }, ["phase", "error"])
        XCTAssertEqual(lines[1]["code"] as? String, "INPUT_UNREADABLE")
        XCTAssertEqual(lines[1]["phase"] as? String, "extracting")
    }

    /// §2: `seq` is 1-based, strictly increasing, no gaps — across every event
    /// the engine writes in one session.
    func testSequenceIsContinuous() throws {
        var builder = ZipBuilder()
        builder.add("manifest.json", "{}")
        let path = try writeTemporary(builder.build(), as: "ext.zip")

        let output = run([path, "--contract-version", "1"])
        let sequences = try output.jsonLines().compactMap { $0["seq"] as? Int }
        XCTAssertEqual(sequences, Array(1...sequences.count))
    }

    /// A batch converts several extensions at once, so several runs start inside
    /// the same second. One folder per timestamp let the last writer of that second
    /// overwrite the evidence of the others: every row reported the same report
    /// path, and only one file was there. The folder now identifies the run.
    func testEachRunGetsItsOwnReportFolderInTheSameSecond() throws {
        let now = Date(timeIntervalSince1970: 1_797_000_000)
        let first = Runner.reportDirectory(date: now, runID: "aaaaaa")
        let second = Runner.reportDirectory(date: now, runID: "bbbbbb")
        XCTAssertNotEqual(first, second)

        // Still sortable by the second the run started, which is what the folder
        // name is for.
        let stamp = first.lastPathComponent
        XCTAssertTrue(stamp.hasPrefix("20261211-144000-"), stamp)
        XCTAssertEqual(second.lastPathComponent, stamp.replacingOccurrences(of: "aaaaaa", with: "bbbbbb"))

        // And the default is unique without being told to be.
        XCTAssertNotEqual(Runner.reportDirectory(date: now), Runner.reportDirectory(date: now))
    }

    private func writeTemporary(_ bytes: [UInt8], as name: String) throws -> String {
        let directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("vibeduck-runner-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent(name)
        try Data(bytes).write(to: url)
        return url.path
    }
}
