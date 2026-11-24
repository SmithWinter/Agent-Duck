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
    private func run(_ arguments: [String]) -> (code: ExitCode, stdout: [String], stderr: [String]) {
        var stdout: [String] = []
        var stderr: [String] = []
        let runner = Runner(
            stdout: { stdout.append($0) },
            stderr: { stderr.append($0) }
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

    /// The run stops at the emit stage with `INTERNAL`, blocking, at phase
    /// `packaging` — §5's last row, `RETRY_OR_REPORT` fix. Exit 1 per §6.
    func testRunStopsAtEmitWithBlockingInternalError() throws {
        let output = run([try demoZip(), "--contract-version", "1"])
        XCTAssertEqual(output.code, .engineError)
        XCTAssertTrue(output.stderr.isEmpty)

        let lines = try jsonLines(output.stdout)
        let last = try XCTUnwrap(lines.last)
        XCTAssertEqual(last["type"] as? String, "error")
        XCTAssertEqual(last["code"] as? String, "INTERNAL")
        XCTAssertEqual(last["blocking"] as? Bool, true)
        XCTAssertEqual(last["fix"] as? String, "RETRY_OR_REPORT")
        XCTAssertEqual(last["phase"] as? String, "packaging")
        XCTAssertEqual(last["message"] as? String, "stage emit is not implemented")
    }

    /// §4 and pipeline.md: a stage emits only the phases it actually reached.
    /// Emit has not run, so `building` and `installing` must not appear.
    func testEmitNeverClaimsBuildingOrInstalling() throws {
        let output = run([try demoZip(), "--contract-version", "1"])
        let phases = try jsonLines(output.stdout)
            .filter { $0["type"] as? String == "phase" }
            .compactMap { $0["phase"] as? String }
        XCTAssertEqual(phases, ["extracting", "reading", "staging", "packaging"])
    }

    /// §3.5 makes `reportPath` required on `result`, and the report stage is not
    /// written (`Report.implemented == false`), so no run may emit `result` —
    /// and no `artifact` either, because no `.app`/`.appex` exists. Claiming
    /// either would be the silent path §1.4 forbids, in reverse.
    func testNoArtifactOrResultIsClaimedBeforeEmitCompletes() throws {
        let output = run([try demoZip(), "--contract-version", "1"])
        XCTAssertFalse(output.stdout.contains { $0.contains(#""type":"artifact""#) })
        XCTAssertFalse(output.stdout.contains { $0.contains(#""type":"result""#) })
        XCTAssertFalse(output.stdout.contains { $0.contains("reportPath") })
    }

    /// The error's `detail` carries the model (`Demo 1.0`), which is the proof
    /// that ingest → parse → model → plan → transform really happened before the
    /// run stopped at emit.
    func testErrorDetailProvesTheModelReachedEmit() throws {
        let output = run([try demoZip(), "--contract-version", "1"])
        let last = try XCTUnwrap(try jsonLines(output.stdout).last)
        let detail = try XCTUnwrap(last["detail"] as? String)
        XCTAssertTrue(detail.contains("Demo 1.0"), detail)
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
            bundleID: "com.vibeduck.demo",
            signed: true,
            adhoc: true
        )))
        XCTAssertEqual(
            lines[1],
            #"{"v":1,"seq":2,"type":"artifact","phase":"installing","kind":"app","path":"/Applications/Demo.app","bundleID":"com.vibeduck.demo","signed":true,"adhoc":true}"#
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
            bundleID: "com.vibeduck.demo",
            durationMs: 41_230,
            counts: Counts(transforms: 2, degraded: 1, issues: 1, blockingIssues: 0),
            reportPath: "/tmp/reports/2026-01-01T10-00-00.json"
        )))
        XCTAssertEqual(
            lines[1],
            #"{"v":1,"seq":2,"type":"result","phase":"installing","ok":true,"appPath":"/Applications/Demo.app","bundleID":"com.vibeduck.demo","durationMs":41230,"counts":{"transforms":2,"degraded":1,"issues":1,"blockingIssues":0},"reportPath":"/tmp/reports/2026-01-01T10-00-00.json"}"#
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
}
