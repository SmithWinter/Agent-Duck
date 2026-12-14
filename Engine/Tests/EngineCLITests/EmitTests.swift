import EngineManifest
import XCTest
@testable import EngineCLI
@testable import EngineCore

/// The emit stage — pipeline stage 6 of `docs/architecture/pipeline.md` §2, owned
/// by phase `packaging`.
///
/// Everything up to `emit` is implemented; the packager call is not. These tests
/// pin the boundary from both sides: the run must stop exactly at `packaging`
/// with a blocking `INTERNAL` error (never invent an `.app`), and the wire shapes
/// of the `artifact` and `result` events the stage will one day emit are already
/// fixed by `docs/specs/engine-contract.md` §3.4 and §3.5.
final class EmitTests: XCTestCase {
    /// The packaging route is asked for by name here: these tests are about what
    /// emit produces, and `HostTemplateTests` owns which route a run takes.
    private func run(
        _ arguments: [String],
        launcher: @escaping ToolLauncher = ScriptedToolchain().launcher
    ) -> (code: ExitCode, stdout: [String], stderr: [String]) {
        var arguments = arguments
        if !arguments.contains("--packaging") { arguments += ["--packaging", "xcode"] }
        var stdout: [String] = []
        var stderr: [String] = []
        let runner = Runner(
            stdout: { stdout.append($0) },
            stderr: { stderr.append($0) },
            launcher: launcher
        )
        let code = runner.run(arguments: arguments)
        return (code, stdout, stderr)
    }

    private func jsonLines(_ stdout: [String]) throws -> [[String: Any]] {
        try stdout.map { line in
            let object = try JSONSerialization.jsonObject(with: Data(line.utf8))
            return try XCTUnwrap(object as? [String: Any], "not an object: \(line)")
        }
    }

    private func writeTemporary(_ bytes: [UInt8], as name: String) throws -> String {
        let directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("vibeduck-emit-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent(name)
        try Data(bytes).write(to: url)
        return url.path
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

    /// The emit stage is implemented end to end: with the toolchain scripted, a
    /// valid archive runs to `result`, exit 0 per §6, and the last event is the
    /// `result` — never an `error`.
    func testScriptedRunCompletesWithAResultEvent() throws {
        let output = run([try demoZip(), "--contract-version", "1"])
        XCTAssertEqual(output.code, .ok)
        XCTAssertTrue(output.stderr.isEmpty)

        let lines = try jsonLines(output.stdout)
        let last = try XCTUnwrap(lines.last)
        XCTAssertEqual(last["type"] as? String, "result")
        XCTAssertEqual(last["ok"] as? Bool, true)
        XCTAssertEqual(last["bundleID"] as? String, "com.agentduck.demo")
        XCTAssertFalse(lines.contains { $0["type"] as? String == "error" })
    }

    /// §4 and pipeline.md: a stage emits only the phases it actually reached.
    /// Without `--install` the run stops after `building`; `installing` must not
    /// appear.
    func testScriptedRunEmitsPackagingAndBuildingButNotInstalling() throws {
        let output = run([try demoZip(), "--contract-version", "1"])
        let phases = try jsonLines(output.stdout)
            .filter { $0["type"] as? String == "phase" }
            .compactMap { $0["phase"] as? String }
        XCTAssertEqual(phases, ["extracting", "reading", "staging", "packaging", "building"])
    }

    /// §3.4/§3.5: the stage claims exactly what it produced — the `appex` and the
    /// `app`, then the report, and a `result` that carries the report's path.
    func testScriptedRunEmitsAppexAppAndReportArtifacts() throws {
        let output = run([try demoZip(), "--contract-version", "1"])
        let lines = try jsonLines(output.stdout)
        let artifacts = lines.filter { $0["type"] as? String == "artifact" }
            .compactMap { $0["kind"] as? String }
        XCTAssertEqual(artifacts, ["appex", "app", "report"])
        let result = try XCTUnwrap(lines.last)
        XCTAssertTrue((result["reportPath"] as? String ?? "").hasSuffix("CONVERSION_REPORT.json"))
    }

    /// The staged manifest is rewritten before packaging starts: the transform
    /// event for `manifest.json` is on the wire, which is the proof that
    /// ingest → parse → model → plan → transform → staging really happened.
    func testStagingRewroteTheManifestBeforePackaging() throws {
        let output = run([try demoZip(), "--contract-version", "1"])
        let lines = try jsonLines(output.stdout)
        let manifestTransforms = lines.filter {
            $0["type"] as? String == "transform" && $0["file"] as? String == "manifest.json"
        }
        XCTAssertFalse(manifestTransforms.isEmpty, output.stdout.joined(separator: "\n"))
        XCTAssertTrue(
            manifestTransforms.contains { $0["id"] as? String == "mv3.service-worker" },
            output.stdout.joined(separator: "\n")
        )
    }

    /// §3.4, field order pinned: `kind`, `path`, then the optional `bundleID`,
    /// `signed`, `adhoc` — absent rather than `null` when not set.
    func testArtifactEventWireFormat() throws {
        var lines: [String] = []
        let emitter = Emitter(version: 1) { lines.append($0) }
        emitter.emit(.phase(.installing))
        emitter.emit(.artifact(Artifact(
            kind: .app,
            path: "/Applications/Demo.app",
            bundleID: "com.agentduck.demo",
            signed: true,
            adhoc: true
        )))
        XCTAssertEqual(
            lines[1],
            #"{"v":1,"seq":2,"type":"artifact","phase":"installing","kind":"app","path":"/Applications/Demo.app","bundleID":"com.agentduck.demo","signed":true,"adhoc":true}"#
        )

        emitter.emit(.artifact(Artifact(kind: .report, path: "/tmp/r.json")))
        let minimal = try XCTUnwrap(lines.last)
        XCTAssertFalse(minimal.contains("bundleID"), minimal)
        XCTAssertFalse(minimal.contains("signed"), minimal)
        XCTAssertFalse(minimal.contains("adhoc"), minimal)
        XCTAssertFalse(minimal.contains("null"), minimal)
        XCTAssertTrue(minimal.contains(#""kind":"report""#), minimal)
    }

    /// §3.5, field order pinned: `ok` is always `true`, `counts` is an object
    /// with the four fields in fixed order, and `reportPath` is always present.
    func testResultEventWireFormat() throws {
        var lines: [String] = []
        let emitter = Emitter(version: 1) { lines.append($0) }
        emitter.emit(.phase(.installing))
        emitter.emit(.result(Result(
            appPath: "/Applications/Demo.app",
            bundleID: "com.agentduck.demo",
            durationMs: 41_230,
            counts: Counts(transforms: 2, degraded: 1, issues: 1, blockingIssues: 0),
            reportPath: "/tmp/reports/2026-01-01T10-00-00.json"
        )))
        XCTAssertEqual(
            lines[1],
            #"{"v":1,"seq":2,"type":"result","phase":"installing","ok":true,"appPath":"/Applications/Demo.app","bundleID":"com.agentduck.demo","durationMs":41230,"counts":{"transforms":2,"degraded":1,"issues":1,"blockingIssues":0},"reportPath":"/tmp/reports/2026-01-01T10-00-00.json"}"#
        )
    }

    /// The emit invariant of `docs/architecture/pipeline.md` §4: before the
    /// packager is called, every path the manifest declares must exist in the
    /// staging tree. `ExtensionModel.missingReferencedPaths()` is that check, and
    /// empty is its only healthy value.
    func testEmitInvariantEveryManifestPathExistsOnDisk() throws {
        let directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("vibeduck-emit-model-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }

        try #"{"manifest_version":3,"name":"Demo","version":"1.0","background":{"service_worker":"bg.js"},"icons":{"128":"icons/128.png"}}"#
            .write(to: directory.appendingPathComponent("manifest.json"), atomically: true, encoding: .utf8)
        try "console.log(1)".write(
            to: directory.appendingPathComponent("bg.js"), atomically: true, encoding: .utf8
        )

        let manifest = try Manifest.load(from: directory)
        let model = ExtensionModel(root: directory, manifest: manifest)
        XCTAssertEqual(model.missingReferencedPaths(), ["icons/128.png"])
        XCTAssertEqual(model.referencedPaths.sorted(), ["bg.js", "icons/128.png"])

        let icons = directory.appendingPathComponent("icons", isDirectory: true)
        try FileManager.default.createDirectory(at: icons, withIntermediateDirectories: true)
        try Data([0x89, 0x50]).write(to: icons.appendingPathComponent("128.png"))
        XCTAssertEqual(model.missingReferencedPaths(), [])
    }

    private func zipWithManifest(_ manifest: String) throws -> String {
        var builder = ZipBuilder()
        builder.add("manifest.json", manifest)
        builder.add("bg.js", "console.log(chrome.runtime.id)")
        return try writeTemporary(builder.build(), as: "demo.zip")
    }

    /// Real store extensions (e.g. Pinterest Love) ship `web_accessible_resources`
    /// entries naming files the CRX does not contain; Chrome 404s those requests
    /// at runtime, so the engine must warn, never block with CONVERSION_INCOMPLETE.
    func testMissingWebAccessibleResourceWarnsButDoesNotBlock() throws {
        let manifest = #"{"manifest_version":3,"name":"Demo","version":"1.0","background":{"service_worker":"bg.js"},"web_accessible_resources":[{"resources":["bg.js","options/news.json"]}]}"#
        let output = run([try zipWithManifest(manifest), "--contract-version", "1"])
        XCTAssertEqual(output.code, .ok, output.stderr.joined(separator: "\n"))
        let lines = try jsonLines(output.stdout)
        XCTAssertFalse(lines.contains { $0["type"] as? String == "error" })
        let warnings = lines.filter {
            $0["type"] as? String == "issue"
                && $0["severity"] as? String == "warning"
                && $0["category"] as? String == "emit"
        }
        XCTAssertEqual(warnings.count, 1, output.stdout.joined(separator: "\n"))
        let message = try XCTUnwrap(warnings.first?["message"] as? String)
        XCTAssertTrue(message.contains("options/news.json"), message)
        XCTAssertFalse(message.contains("bg.js"), message)
    }

    /// The warning cap: a manifest naming 25 missing WAR-only files emits 20
    /// individual warnings plus one "5 more" summary — 21 lines total, so a sloppy
    /// manifest cannot flood the app's log ring now that warnings are logged.
    func testWarningEmissionIsCappedWithASummaryLine() throws {
        let resources = (0..<25).map { "\"war/file\($0).js\"" }.joined(separator: ",")
        let manifest = #"{"manifest_version":3,"name":"Demo","version":"1.0","background":{"service_worker":"bg.js"},"web_accessible_resources":[{"resources":[\#(resources)]}]}"#
        let output = run([try zipWithManifest(manifest), "--contract-version", "1"])
        XCTAssertEqual(output.code, .ok, output.stderr.joined(separator: "\n"))
        let warnings = try jsonLines(output.stdout).filter {
            $0["type"] as? String == "issue"
                && $0["severity"] as? String == "warning"
                && $0["category"] as? String == "emit"
        }
        XCTAssertEqual(warnings.count, 21, output.stdout.joined(separator: "\n"))
        let summary = try XCTUnwrap(warnings.last?["message"] as? String)
        XCTAssertTrue(summary.contains("5 more"), summary)
        XCTAssertTrue(summary.contains("web_accessible_resources"), summary)
    }

    /// A path that is BOTH required (here: the service worker) and listed in
    /// `web_accessible_resources` must still block when missing — the warn-only
    /// carve-out covers WAR-only paths, not required ones. Real store manifests
    /// do name the same file in both places.
    func testRequiredPathAlsoListedAsWebAccessibleStillBlocks() throws {
        let manifest = #"{"manifest_version":3,"name":"Demo","version":"1.0","background":{"service_worker":"bg.js"},"web_accessible_resources":[{"resources":["bg.js","options/news.json"]}]}"#
        var builder = ZipBuilder()
        builder.add("manifest.json", manifest)
        // bg.js deliberately absent from the archive.
        let zip = try writeTemporary(builder.build(), as: "demo.zip")
        let output = run([zip, "--contract-version", "1"])
        XCTAssertNotEqual(output.code, .ok)
        let lines = try jsonLines(output.stdout)
        let error = try XCTUnwrap(lines.last)
        XCTAssertEqual(error["type"] as? String, "error")
        XCTAssertEqual(error["code"] as? String, "CONVERSION_INCOMPLETE")
    }

    /// The blocking half of the check is unchanged: a missing icon — anything
    /// outside `web_accessible_resources` — is still CONVERSION_INCOMPLETE.
    func testMissingIconStillBlocksWithConversionIncomplete() throws {
        let manifest = #"{"manifest_version":3,"name":"Demo","version":"1.0","background":{"service_worker":"bg.js"},"icons":{"128":"icons/128.png"}}"#
        let output = run([try zipWithManifest(manifest), "--contract-version", "1"])
        XCTAssertNotEqual(output.code, .ok)
        let lines = try jsonLines(output.stdout)
        let error = try XCTUnwrap(lines.last)
        XCTAssertEqual(error["type"] as? String, "error")
        XCTAssertEqual(error["code"] as? String, "CONVERSION_INCOMPLETE")
    }
}
