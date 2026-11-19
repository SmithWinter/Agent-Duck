import XCTest
@testable import EngineCLI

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
        var stdout: [String] = []
        var stderr: [String] = []
        let runner = Runner(
            stdout: { stdout.append($0) },
            stderr: { stderr.append($0) }
        )
        let code = runner.run(arguments: arguments)
        return Output(code: code, stdout: stdout, stderr: stderr)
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

    /// Ingest, parse, model, plan and transform are real now: a valid archive is
    /// extracted, its manifest is parsed into a model, a plan is built, the
    /// transforms run, then the run stops at `emit` because that stage is not
    /// written yet. It must not claim phases it did not reach.
    func testIngestParseModelPlanAndTransformThenStopAtEmit() throws {
        var builder = ZipBuilder()
        builder.add("manifest.json", #"{"manifest_version":3,"name":"Demo","version":"1.0"}"#)
        builder.add("bg.js", "console.log(1)")
        let path = try writeTemporary(builder.build(), as: "ext.zip")

        let output = run([path, "--contract-version", "1"])
        XCTAssertEqual(output.code, .engineError)

        let lines = try output.jsonLines()
        XCTAssertEqual(
            lines.map { $0["type"] as? String },
            ["phase", "phase", "phase", "phase", "error"]
        )
        XCTAssertEqual(lines[0]["phase"] as? String, "extracting")
        XCTAssertEqual(lines[0]["detail"] as? String, "ext.zip")
        XCTAssertEqual(lines[1]["phase"] as? String, "reading")
        XCTAssertEqual(lines[2]["phase"] as? String, "staging")
        // The plan is real: six of the seven quirk transforms can touch a
        // JavaScript file, and the lexical one cannot because `bg.js` is not a
        // content script.
        XCTAssertEqual(lines[2]["detail"] as? String, "6 transforms, 1 files")
        XCTAssertEqual(lines[3]["phase"] as? String, "packaging")
        XCTAssertEqual(lines[4]["code"] as? String, "INTERNAL")
        XCTAssertEqual(lines[4]["phase"] as? String, "packaging")
        // The detail proves the model was actually built, not just that the
        // stages were entered.
        XCTAssertTrue(
            (lines[4]["detail"] as? String ?? "").contains("Demo 1.0"),
            lines[4]["detail"] as? String ?? ""
        )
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
