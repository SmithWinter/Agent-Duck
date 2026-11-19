import Foundation
import XCTest
@testable import Vibeduck

/// Covers `Stager.holdsSeed`, the check that decides whether a staged copy carries
/// the user's settings. It is a privacy boundary: a copy that holds the seed must
/// never leave the Mac, so a false negative puts `chrome.storage` — tokens,
/// passwords, sessions — into an export in plain text.
final class StagerTests: XCTestCase {
    private var scratch: URL!
    private var seeded: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        scratch = FileManager.default.temporaryDirectory
            .appendingPathComponent("vibeduck-stager-tests-\(UUID().uuidString)", isDirectory: true)
        seeded = scratch.appendingPathComponent("seeded", isDirectory: true)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: scratch)
        try super.tearDownWithError()
    }

    private var snapshot: ExtensionStorageSnapshot {
        ExtensionStorageSnapshot(local: ["theme": "\"dark\""], sync: [:])
    }

    /// An unpacked extension whose background is written with `encoding`, so a test
    /// can hand `Stager` a file that is not UTF-8.
    private func makeExtension(background: String, encoding: String.Encoding) throws -> URL {
        let root = scratch.appendingPathComponent("source-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let manifest = #"{"manifest_version": 3, "name": "Sample", "version": "1.0", "background": {"service_worker": "background.js"}}"#
        try Data(manifest.utf8).write(to: root.appendingPathComponent("manifest.json"))
        let bytes = try XCTUnwrap(background.data(using: encoding))
        try bytes.write(to: root.appendingPathComponent("background.js"))
        return root
    }

    func testASeededUTF8BackgroundIsDetected() throws {
        let source = try makeExtension(background: "// a plain background\n", encoding: .utf8)
        let staged = try Stager.stage(source: source, snapshot: snapshot, name: "Sample", in: seeded)

        XCTAssertTrue(Stager.holdsSeed(staged))
    }

    /// The seed is written as UTF-8 bytes into whatever the file already was, so a
    /// background that is not UTF-8 becomes a mixed-encoding file. Reading it as a
    /// `String` fails, and the old check then reported "no seed" — which is exactly
    /// the case that leaks the settings into an export.
    func testASeededLatin1BackgroundIsDetected() throws {
        let source = try makeExtension(background: "// café: a background that is not UTF-8\n",
                                       encoding: .isoLatin1)
        let staged = try Stager.stage(source: source, snapshot: snapshot, name: "Sample", in: seeded)

        XCTAssertTrue(Stager.holdsSeed(staged),
                      "a seeded copy that is not UTF-8 must still be recognised as holding settings")
    }

    func testAnUnseededCopyIsNotDetected() throws {
        let source = try makeExtension(background: "// a plain background\n", encoding: .utf8)
        // An empty snapshot stages the copy without a script.
        let staged = try Stager.stage(source: source, snapshot: ExtensionStorageSnapshot(local: [:], sync: [:]),
                                      name: "Sample", in: seeded)

        XCTAssertFalse(Stager.holdsSeed(staged))
    }

    func testAFolderWithNoScriptsIsNotDetected() throws {
        let root = scratch.appendingPathComponent("empty", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try Data(#"{"manifest_version": 3, "name": "Sample", "version": "1.0"}"#.utf8)
            .write(to: root.appendingPathComponent("manifest.json"))

        XCTAssertFalse(Stager.holdsSeed(root))
    }
}
