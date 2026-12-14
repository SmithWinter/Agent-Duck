import XCTest
@testable import EngineCLI
@testable import EngineCore

/// Whole sessions through `Runner` with a scripted toolchain: the §9 argv end
/// to end, the §5 failure matrix, CRX input, version negotiation, and the §2
/// transport rules — one JSON object per line, `seq` continuous from 1, no ANSI,
/// and the workspace removed afterwards.
final class EndToEndTests: XCTestCase {
    private struct Output {
        var code: ExitCode
        var stdout: [String]
        var stderr: [String]

        func jsonLines() throws -> [[String: Any]] {
            try stdout.map { line in
                let object = try JSONSerialization.jsonObject(with: Data(line.utf8))
                return try XCTUnwrap(object as? [String: Any], "not an object: \(line)")
            }
        }
    }

    /// These sessions are about the contract, not about which route produces the
    /// `.app`, so they drive the xcodebuild route by name — the template route
    /// needs a staged template this suite does not build, and route selection is
    /// pinned in `HostTemplateTests`.
    private func run(
        _ arguments: [String],
        toolchain: ScriptedToolchain = ScriptedToolchain(),
        reportDirectory: URL? = nil,
        installDirectory: URL? = nil
    ) -> Output {
        var arguments = arguments
        if !arguments.contains("--packaging") { arguments += ["--packaging", "xcode"] }
        var stdout: [String] = []
        var stderr: [String] = []
        let reports = reportDirectory
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
                .appendingPathComponent("vibeduck-e2e-reports-\(UUID().uuidString)")
        addTeardownBlock { try? FileManager.default.removeItem(at: reports) }
        let install = installDirectory
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
                .appendingPathComponent("vibeduck-e2e-install-\(UUID().uuidString)")
        addTeardownBlock { try? FileManager.default.removeItem(at: install) }
        let runner = Runner(
            stdout: { stdout.append($0) },
            stderr: { stderr.append($0) },
            launcher: toolchain.launcher,
            reportDirectory: reports,
            installDirectory: install
        )
        let code = runner.run(arguments: arguments)
        return Output(code: code, stdout: stdout, stderr: stderr)
    }

    private func demoZip() throws -> String {
        var builder = ZipBuilder()
        builder.add(
            "manifest.json",
            #"{"manifest_version":3,"name":"Demo","version":"1.0","background":{"service_worker":"bg.js"}}"#
        )
        builder.add("bg.js", "console.log(chrome.runtime.id)")
        return try writeTemporary(builder.build(), as: "demo.zip")
    }

    private func writeTemporary(_ bytes: [UInt8], as name: String) throws -> String {
        let directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("vibeduck-e2e-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent(name)
        try Data(bytes).write(to: url)
        return url.path
    }

    private func makeZip(_ entries: (inout ZipBuilder) -> Void) throws -> String {
        var builder = ZipBuilder()
        entries(&builder)
        return try writeTemporary(builder.build(), as: "case.zip")
    }

    /// §9 verbatim: the documented argv produces the documented session — six
    /// phases in order, `appex`/`app`/`report` artifacts, a `result` last that
    /// names the installed app and the on-disk report, exit 0.
    func testSectionNineArgvRunsTheFullSession() throws {
        let input = try demoZip()
        let install = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("vibeduck-e2e-install-\(UUID().uuidString)")
        addTeardownBlock { try? FileManager.default.removeItem(at: install) }

        let output = run([
            input,
            "--install",
            "--team", "auto",
            "--app-name", "Demo",
            "--bundle-id", "com.agentduck.demo",
            "--contract-version", "1",
        ], installDirectory: install)

        XCTAssertEqual(output.code, .ok)
        XCTAssertTrue(output.stderr.isEmpty)

        let lines = try output.jsonLines()
        let phases = lines.filter { $0["type"] as? String == "phase" }
            .compactMap { $0["phase"] as? String }
        XCTAssertEqual(phases, ["extracting", "reading", "staging", "packaging", "building", "installing"])

        let artifactEvents = lines.filter { $0["type"] as? String == "artifact" }
        XCTAssertEqual(artifactEvents.compactMap { $0["kind"] as? String }, ["appex", "app", "report"])

        let result = try XCTUnwrap(lines.last)
        XCTAssertEqual(result["type"] as? String, "result")
        XCTAssertEqual(result["ok"] as? Bool, true)
        XCTAssertEqual(result["bundleID"] as? String, "com.agentduck.demo")

        // `--install` copied the app into the install directory, and `result`
        // names exactly that copy — the same path the `artifact` claimed.
        let appPath = try XCTUnwrap(result["appPath"] as? String)
        XCTAssertEqual(appPath, install.appendingPathComponent("Demo.app").path)
        XCTAssertTrue(FileManager.default.fileExists(atPath: appPath), appPath)
        let appArtifact = try XCTUnwrap(artifactEvents.first { $0["kind"] as? String == "app" })
        XCTAssertEqual(appArtifact["path"] as? String, appPath)

        let reportPath = try XCTUnwrap(result["reportPath"] as? String)
        XCTAssertTrue(FileManager.default.fileExists(atPath: reportPath), reportPath)
    }

    /// §2 hard rules on every raw line of a full session: no empty lines, no
    /// ANSI escapes, no banner — one JSON object per line, envelope
    /// `v,seq,type` first, `seq` continuous from 1, `v` the negotiated one.
    func testEveryStdoutLineIsOneFlushedJsonObjectWithContinuousSeq() throws {
        let input = try demoZip()
        let output = run([input, "--contract-version", "1"])
        XCTAssertEqual(output.code, .ok)
        XCTAssertFalse(output.stdout.isEmpty)

        for (index, raw) in output.stdout.enumerated() {
            XCTAssertFalse(raw.isEmpty, "§2: no empty lines")
            XCTAssertFalse(raw.contains("\u{1b}"), "§2: no ANSI on stdout: \(raw)")
            XCTAssertTrue(
                raw.hasPrefix("{\"v\":1,\"seq\":\(index + 1),\"type\":\""),
                "§2 envelope v,seq,type in order: \(raw)"
            )
            let object = try JSONSerialization.jsonObject(with: Data(raw.utf8)) as? [String: Any]
            XCTAssertEqual(object?["v"] as? Int, 1)
            XCTAssertEqual(object?["seq"] as? Int, index + 1)
        }
    }

    /// §5: each broken input ends the session with exactly one blocking `error`
    /// carrying the documented code, fix and phase — exit 1, continuous `seq`,
    /// no `result`, no `artifact`.
    func testFailureMatrixProducesTheContractErrorTable() throws {
        struct Row {
            var name: String
            var input: () throws -> String
            var code: String
            var fix: String
            var phase: String
        }


        let validManifest = #"{"manifest_version":3,"name":"Demo","version":"1.0"}"#
        let rows = [
            Row(name: "missing input", input: {
                "/tmp/vibeduck-e2e-missing-\(UUID().uuidString).zip"
            }, code: "INPUT_NOT_FOUND", fix: "CHOOSE_INPUT", phase: "extracting"),
            Row(name: "corrupt archive", input: {
                try self.writeTemporary(Array("this is not a zip".utf8), as: "bad.zip")
            }, code: "INPUT_UNREADABLE", fix: "CHOOSE_INPUT", phase: "extracting"),
            Row(name: "zip-slip entry", input: {
                try self.makeZip { builder in
                    builder.add("manifest.json", validManifest)
                    builder.add("../evil.txt", "x")
                }
            }, code: "INPUT_UNREADABLE", fix: "CHOOSE_INPUT", phase: "extracting"),
            Row(name: "symlink entry", input: {
                try self.makeZip { builder in
                    builder.add("manifest.json", validManifest)
                    builder.addSymlink("evil", target: "manifest.json")
                }
            }, code: "INPUT_UNREADABLE", fix: "CHOOSE_INPUT", phase: "extracting"),
            Row(name: "no manifest", input: {
                try self.makeZip { builder in builder.add("readme.txt", "not an extension") }
            }, code: "INPUT_UNSUPPORTED", fix: "CHOOSE_INPUT", phase: "reading"),
            Row(name: "broken manifest JSON", input: {
                try self.makeZip { builder in builder.add("manifest.json", "{not json") }
            }, code: "MANIFEST_INVALID", fix: "RETRY_OR_REPORT", phase: "reading"),
            Row(name: "manifest v1", input: {
                try self.makeZip { builder in
                    builder.add("manifest.json", #"{"manifest_version":1,"name":"Old","version":"1"}"#)
                }
            }, code: "INPUT_UNSUPPORTED", fix: "CHOOSE_INPUT", phase: "reading"),
        ]

        for row in rows {
            let input = try row.input()
            let output = run([input, "--contract-version", "1"])
            XCTAssertEqual(output.code, ExitCode.engineError, row.name)

            let lines = try output.jsonLines()
            // `seq` stays continuous even on the failure path.
            XCTAssertEqual(
                lines.compactMap { $0["seq"] as? Int },
                Array(1...lines.count),
                row.name
            )
            XCTAssertTrue(lines.allSatisfy { $0["v"] as? Int == 1 }, row.name)

            guard let error: [String: Any] = lines.last else {
                XCTFail("no events emitted: \(row.name)")
                continue
            }
            XCTAssertEqual(error["type"] as? String, "error", row.name)
            XCTAssertEqual(error["code"] as? String, row.code, row.name)
            XCTAssertEqual(error["fix"] as? String, row.fix, row.name)
            XCTAssertEqual(error["phase"] as? String, row.phase, row.name)
            XCTAssertEqual(error["blocking"] as? Bool, true, row.name)
            XCTAssertFalse(lines.contains { $0["type"] as? String == "result" }, row.name)
            XCTAssertFalse(lines.contains { $0["type"] as? String == "artifact" }, row.name)
        }
    }

    /// A CRX3 archive (zip behind a 12-byte CRX header) is a first-class input:
    /// the same full session comes out the other end.
    func testCrx3InputConvertsEndToEnd() throws {
        var builder = ZipBuilder()
        builder.add(
            "manifest.json",
            #"{"manifest_version":3,"name":"Demo","version":"1.0","background":{"service_worker":"bg.js"}}"#
        )
        builder.add("bg.js", "console.log(1)")
        let crx = try writeTemporary(ZipBuilder.crx3(builder.build()), as: "demo.crx")

        let output = run([crx, "--contract-version", "1"])
        XCTAssertEqual(output.code, .ok)

        let lines = try output.jsonLines()
        let result = try XCTUnwrap(lines.last)
        XCTAssertEqual(result["type"] as? String, "result")
        XCTAssertEqual(result["ok"] as? Bool, true)
        let reportPath = try XCTUnwrap(result["reportPath"] as? String)
        XCTAssertTrue(FileManager.default.fileExists(atPath: reportPath))
    }

    /// A directory input — an unpacked extension, as the app stages for
    /// browser imports — is a first-class input: the same full session as a
    /// zip comes out the other end.
    func testDirectoryInputConvertsEndToEnd() throws {
        let dir = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("vibeduck-e2e-dir-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        try #"{"manifest_version":3,"name":"Demo","version":"1.0","background":{"service_worker":"bg.js"}}"#
            .write(to: dir.appendingPathComponent("manifest.json"), atomically: true, encoding: .utf8)
        try "console.log(1)".write(to: dir.appendingPathComponent("bg.js"), atomically: true, encoding: .utf8)

        let output = run([dir.path, "--contract-version", "1"])
        XCTAssertEqual(output.code, .ok)

        let lines = try output.jsonLines()
        let phases = lines.filter { $0["type"] as? String == "phase" }
            .compactMap { $0["phase"] as? String }
        XCTAssertEqual(phases.first, "extracting")
        let result = try XCTUnwrap(lines.last)
        XCTAssertEqual(result["type"] as? String, "result")
        XCTAssertEqual(result["ok"] as? Bool, true)
        let reportPath = try XCTUnwrap(result["reportPath"] as? String)
        XCTAssertTrue(FileManager.default.fileExists(atPath: reportPath))
    }

    /// §7 on a full run: asking for a version above what the engine speaks
    /// negotiates down to 1 on every line; asking for 0 is the one case that
    /// emits `CONTRACT_VERSION_UNSUPPORTED` and exits 2.
    func testVersionNegotiationOnAFullSession() throws {
        let input = try demoZip()

        let negotiated = run([input, "--contract-version", "5"])
        XCTAssertEqual(negotiated.code, .ok)
        let lines = try negotiated.jsonLines()
        XCTAssertFalse(lines.isEmpty)
        XCTAssertTrue(lines.allSatisfy { $0["v"] as? Int == 1 })

        let refused = run([input, "--contract-version", "0"])
        XCTAssertEqual(refused.code, .usage)
        XCTAssertEqual(refused.stdout.count, 1)
        let error = try XCTUnwrap(try refused.jsonLines().first)
        XCTAssertEqual(error["type"] as? String, "error")
        XCTAssertEqual(error["code"] as? String, "CONTRACT_VERSION_UNSUPPORTED")
        XCTAssertEqual(error["blocking"] as? Bool, true)
        XCTAssertEqual(error["fix"] as? String, "REINSTALL_APP")
    }

    /// `--probe` is the app's liveness check: one `phase checking` line, exit 0.
    func testProbeEmitsOneCheckingPhaseAndExitsZero() throws {
        let output = run(["--probe", "--contract-version", "1"])
        XCTAssertEqual(output.code, .ok)
        XCTAssertEqual(output.stdout.count, 1)
        let line = try XCTUnwrap(try output.jsonLines().first)
        XCTAssertEqual(line["type"] as? String, "phase")
        XCTAssertEqual(line["phase"] as? String, "checking")
        XCTAssertEqual(line["detail"] as? String, "probe")
    }

    /// §6 cancel semantics need the workspace gone even on failure, and a
    /// successful run must not leak its `vibeduck-engine-*` workspace into the
    /// temporary directory.
    func testWorkspaceIsRemovedAfterTheRun() throws {
        func workspaceEntries() -> [String] {
            (try? FileManager.default.contentsOfDirectory(atPath: NSTemporaryDirectory()))?
                .filter { $0.hasPrefix("vibeduck-engine-") }
                .sorted() ?? []
        }

        let input = try demoZip()
        let before = workspaceEntries()
        let output = run([input, "--contract-version", "1"])
        XCTAssertEqual(output.code, .ok)
        XCTAssertEqual(workspaceEntries(), before, "the workspace must be deleted when the run ends")
    }
}
