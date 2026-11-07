import Foundation
import XCTest
@testable import Vibeduck

/// Covers the seed's hook into an extension's background. The byte-level helpers
/// (comment stripping, directive prologues, the HTML tag) are tested directly. The
/// hook itself runs on extensions written to a temporary folder for each background
/// shape Chrome allows, and each test stages one through the same path a conversion uses.
final class BackgroundHookPatcherTests: XCTestCase {
    private var scratch: URL!
    private var seeded: URL!
    private let seedName = SeedScriptBuilder.fileName

    override func setUpWithError() throws {
        try super.setUpWithError()
        scratch = FileManager.default.temporaryDirectory
            .appendingPathComponent("vibeduck-hook-tests-\(UUID().uuidString)", isDirectory: true)
        seeded = scratch.appendingPathComponent("seeded", isDirectory: true)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: scratch)
        try super.tearDownWithError()
    }

    private var snapshot: ExtensionStorageSnapshot {
        ExtensionStorageSnapshot(local: ["theme": "\"dark\""], sync: ["size": "3"])
    }

    private var tag: String { "<script src=\"/\(seedName)\"></script>" }

    // MARK: - stripJSONComments

    func testStripJSONCommentsRemovesCommentsAndTrailingCommas() throws {
        let source = """
        {
          // a line comment
          "name": "Sample", /* a block
          comment */ "list": [1, 2,], // trailing
          "nested": {"on": true,},
        }
        """
        let stripped = BackgroundHookPatcher.stripJSONComments(Array(source.utf8))
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(stripped)) as? [String: Any])
        XCTAssertEqual(object["name"] as? String, "Sample")
        XCTAssertEqual(object["list"] as? [Int], [1, 2])
        XCTAssertEqual((object["nested"] as? [String: Bool])?["on"], true)
    }

    func testStripJSONCommentsLeavesStringContentsAlone() {
        let source = #"{"url": "https://example.test//x", "note": "a /* not */ comment", "quote": "say \"// hi\""}"#
        let stripped = BackgroundHookPatcher.stripJSONComments(Array(source.utf8))
        XCTAssertEqual(String(decoding: stripped, as: UTF8.self), source)
    }

    func testStripJSONCommentsDropsAByteOrderMark() {
        let bytes: [UInt8] = [0xEF, 0xBB, 0xBF] + Array("{}".utf8)
        XCTAssertEqual(BackgroundHookPatcher.stripJSONComments(bytes), Array("{}".utf8))
    }

    // MARK: - directivePrologueEnd

    func testDirectivePrologueEndStopsAfterUseStrict() {
        XCTAssertEqual(BackgroundHookPatcher.directivePrologueEnd(Array("\"use strict\";\nfoo();".utf8)), 13)
    }

    func testDirectivePrologueEndSkipsBOMAndCommentsAndTakesEveryDirective() {
        let bom: [UInt8] = [0xEF, 0xBB, 0xBF]
        let prologue = "// header\n'use strict'\n/* note */ \"second\";"
        let source = bom + Array((prologue + "\ncode();").utf8)
        let end = BackgroundHookPatcher.directivePrologueEnd(source)
        XCTAssertEqual(end, bom.count + Array(prologue.utf8).count)
    }

    func testDirectivePrologueEndIgnoresAnExpressionThatStartsWithAString() {
        XCTAssertEqual(BackgroundHookPatcher.directivePrologueEnd(Array("\"use strict\".length;\n".utf8)), 0)
    }

    func testDirectivePrologueEndIsZeroWithoutDirectives() {
        XCTAssertEqual(BackgroundHookPatcher.directivePrologueEnd(Array("console.log(1);".utf8)), 0)
    }

    // MARK: - insertingSeedTag

    func testSeedTagGoesBeforeTheFirstScript() {
        let html = #"<html><head><title>x</title><script src="lib.js"></script></head></html>"#
        let expected = #"<html><head><title>x</title>"# + tag + "\n" + #"<script src="lib.js"></script></head></html>"#
        XCTAssertEqual(BackgroundHookPatcher.insertingSeedTag(into: html), expected)
    }

    func testSeedTagSkipsScriptsInsideHTMLComments() {
        let html = #"<!-- <script src="old.js"></script> --><script src="new.js"></script>"#
        let expected = #"<!-- <script src="old.js"></script> -->"# + tag + "\n" + #"<script src="new.js"></script>"#
        XCTAssertEqual(BackgroundHookPatcher.insertingSeedTag(into: html), expected)
    }

    func testSeedTagGoesAfterHeadWhenThereAreNoScripts() {
        let html = "<html><head><title>x</title></head><body></body></html>"
        XCTAssertEqual(BackgroundHookPatcher.insertingSeedTag(into: html),
                       "<html><head>\n" + tag + "<title>x</title></head><body></body></html>")
    }

    func testSeedTagGoesAfterTheDoctypeWhenThereIsNoHead() {
        XCTAssertEqual(BackgroundHookPatcher.insertingSeedTag(into: "<!DOCTYPE html><p>hi</p>"),
                       "<!DOCTYPE html>\n" + tag + "<p>hi</p>")
    }

    func testSeedTagGoesFirstInAPlainPage() {
        XCTAssertEqual(BackgroundHookPatcher.insertingSeedTag(into: "hello"), tag + "\nhello")
    }

    // MARK: - hookSeed on in-memory input

    func testHookSeedPlansTheWritesWithoutTouchingTheDisk() throws {
        let manifest = Array(#"{"manifest_version": 2, "background": {"scripts": ["lib.js", "bg.js"]}}"#.utf8)
        let writes = try BackgroundHookPatcher.hookSeed("SEED", manifest: manifest) { path in
            path == "lib.js" || path == "bg.js" ? Array("x".utf8) : nil
        }
        XCTAssertEqual(Set(writes.keys), ["manifest.json", seedName])
        XCTAssertEqual(writes[seedName], Array("SEED".utf8))
        let rewritten = try XCTUnwrap(writes["manifest.json"])
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(rewritten)) as? [String: Any])
        let background = object["background"] as? [String: Any]
        XCTAssertEqual(background?["scripts"] as? [String], [seedName, "lib.js", "bg.js"])
    }

    func testHookSeedKeepsANonUTF8PageByteForByte() throws {
        let manifest = Array(#"{"background": {"page": "bg.html"}}"#.utf8)
        let latin1Page: [UInt8] = Array("<p>".utf8) + [0xE9] + Array("</p>".utf8)
        let writes = try BackgroundHookPatcher.hookSeed("SEED", manifest: manifest) { path in
            path == "bg.html" ? latin1Page : nil
        }
        // No script, head or doctype, so the tag goes first and the é byte survives.
        XCTAssertEqual(writes["bg.html"], Array((tag + "\n<p>").utf8) + [0xE9] + Array("</p>".utf8))
    }

    func testHookSeedRefusesAMissingWorkerAndAManifestWithNoBackground() {
        let worker = Array(#"{"background": {"service_worker": "sw.js"}}"#.utf8)
        XCTAssertThrowsError(try BackgroundHookPatcher.hookSeed("SEED", manifest: worker) { _ in nil }) { error in
            guard case .missingBackgroundFile? = error as? ExtensionSettingsTransfer.TransferError else {
                return XCTFail("expected missingBackgroundFile, got \(error)")
            }
        }
        XCTAssertThrowsError(try BackgroundHookPatcher.hookSeed("SEED", manifest: Array("{}".utf8)) { _ in nil }) { error in
            guard case .noBackground? = error as? ExtensionSettingsTransfer.TransferError else {
                return XCTFail("expected noBackground, got \(error)")
            }
        }
    }

    // MARK: - hookSeed on extensions written to disk

    func testMV2BackgroundScriptsGetTheSeedFirst() throws {
        let ext = try makeExtension([
            "manifest.json": #"{"manifest_version": 2, "name": "A", "background": {"scripts": ["lib.js", "bg.js"]}}"#,
            "lib.js": "var lib = 1;",
            "bg.js": "var bg = 2;",
        ])
        let staged = try stage(ext)

        let manifest = try object(at: staged.appendingPathComponent("manifest.json"))
        XCTAssertEqual((manifest["background"] as? [String: Any])?["scripts"] as? [String],
                       [seedName, "lib.js", "bg.js"])
        XCTAssertTrue(try text(staged, seedName).contains(#""theme": "dark""#))
        XCTAssertEqual(try text(staged, "bg.js"), "var bg = 2;")
        XCTAssertTrue(ExtensionSettingsTransfer.holdsSeed(staged))
    }

    func testMV2BackgroundPageGetsTheTagInFrontOfItsFirstScript() throws {
        let ext = try makeExtension([
            "manifest.json": #"{"manifest_version": 2, "background": {"page": "bg.html"}}"#,
            "bg.html": "<!DOCTYPE html><html><head><script src=\"lib.js\"></script></head></html>",
            "lib.js": "var lib = 1;",
        ])
        let staged = try stage(ext)

        XCTAssertEqual(try text(staged, "bg.html"),
                       "<!DOCTYPE html><html><head>" + tag + "\n<script src=\"lib.js\"></script></head></html>")
        XCTAssertTrue(FileManager.default.fileExists(atPath: staged.appendingPathComponent(seedName).path))
    }

    func testMV3ClassicWorkerKeepsItsDirectiveFirstAndInlinesTheSeed() throws {
        let ext = try makeExtension([
            "manifest.json": #"{"manifest_version": 3, "background": {"service_worker": "sw.js"}}"#,
            "sw.js": "\"use strict\";\nconsole.log('worker');\n",
        ])
        let staged = try stage(ext)

        let worker = try text(staged, "sw.js")
        XCTAssertTrue(worker.hasPrefix("\"use strict\";\n// Added by Vibeduck"), worker)
        XCTAssertTrue(worker.hasSuffix("console.log('worker');\n"))
        XCTAssertFalse(FileManager.default.fileExists(atPath: staged.appendingPathComponent(seedName).path))
    }

    func testMV3ModuleWorkerImportsTheSeedBeforeItsOwnImports() throws {
        let ext = try makeExtension([
            "manifest.json": #"{"manifest_version": 3, "background": {"service_worker": "sw.js"}}"#,
            "sw.js": "import { value } from './lib.js';\nconsole.log(value);\n",
            "lib.js": "export const value = 1;\n",
        ])
        let staged = try stage(ext)

        XCTAssertTrue(try text(staged, "sw.js").hasPrefix("import \"/\(seedName)\";\nimport { value }"))
        XCTAssertTrue(try text(staged, seedName).contains(#""theme": "dark""#))
    }

    func testMV3WorkerThatCallsImportScriptsLoadsTheSeedBeforeItsOwnCalls() throws {
        let ext = try makeExtension([
            "manifest.json": #"{"manifest_version": 3, "background": {"service_worker": "sw.js"}}"#,
            "sw.js": "importScripts('lib.js');\nconsole.log('worker');\n",
            "lib.js": "var lib = 1;",
        ])
        let staged = try stage(ext)

        XCTAssertTrue(try text(staged, "sw.js").hasPrefix("importScripts(\"/\(seedName)\");\nimportScripts('lib.js');"))
        XCTAssertTrue(FileManager.default.fileExists(atPath: staged.appendingPathComponent(seedName).path))
    }

    func testWorkerPathThatLeavesTheExtensionIsRefusedAndUntouched() throws {
        let outside = scratch.appendingPathComponent("outside.js")
        try "secret".write(to: outside, atomically: true, encoding: .utf8)
        let ext = try makeExtension([
            "manifest.json": #"{"manifest_version": 3, "background": {"service_worker": "../outside.js"}}"#,
        ])

        XCTAssertThrowsError(try stage(ext)) { error in
            guard case .missingBackgroundFile? = error as? ExtensionSettingsTransfer.TransferError else {
                return XCTFail("expected missingBackgroundFile, got \(error)")
            }
        }
        XCTAssertEqual(try String(contentsOf: outside, encoding: .utf8), "secret")
    }

    func testEmptySnapshotStagesTheExtensionUnchangedAndDropsTheStoreSignature() throws {
        let ext = try makeExtension([
            "manifest.json": #"{"manifest_version": 3, "background": {"service_worker": "sw.js"}}"#,
            "sw.js": "console.log('x');",
            "_metadata/verified_contents.json": "{}",
        ])
        let staged = try stage(ext, snapshot: ExtensionStorageSnapshot(local: [:], sync: [:]))

        XCTAssertEqual(try text(staged, "sw.js"), "console.log('x');")
        XCTAssertFalse(FileManager.default.fileExists(atPath: staged.appendingPathComponent("_metadata").path))
        XCTAssertFalse(ExtensionSettingsTransfer.holdsSeed(staged))
        XCTAssertTrue(FileManager.default.fileExists(atPath: ext.appendingPathComponent("_metadata").path),
                      "the source folder is never changed")
    }

    func testBackgroundWithNoEntryPointIsRefusedOnDisk() throws {
        let ext = try makeExtension(["manifest.json": #"{"manifest_version": 3}"#])
        XCTAssertThrowsError(try stage(ext)) { error in
            guard case .noBackground? = error as? ExtensionSettingsTransfer.TransferError else {
                return XCTFail("expected noBackground, got \(error)")
            }
        }
    }

    // MARK: - Helpers

    /// Writes `files` (relative path to contents) into a new folder and returns it.
    private func makeExtension(_ files: [String: String]) throws -> URL {
        let folder = scratch.appendingPathComponent("ext-\(UUID().uuidString)", isDirectory: true)
        for (path, body) in files {
            let url = folder.appendingPathComponent(path)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            try body.write(to: url, atomically: true, encoding: .utf8)
        }
        return folder
    }

    private func stage(_ folder: URL, snapshot: ExtensionStorageSnapshot? = nil) throws -> URL {
        try ExtensionSettingsTransfer.stageWithSeed(source: folder, snapshot: snapshot ?? self.snapshot,
                                                    name: "Fixture", in: seeded)
    }

    private func text(_ folder: URL, _ path: String) throws -> String {
        try String(contentsOf: folder.appendingPathComponent(path), encoding: .utf8)
    }

    private func object(at file: URL) throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
    }
}
