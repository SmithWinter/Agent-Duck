import AppKit
import XCTest
@testable import Vibeduck

/// Reads an extension's name, version and icon from a zip that is built at run
/// time. The archive is unpacked through SafeUnzip, which runs unzip under the
/// process supervisor.
final class ExtensionInfoTests: XCTestCase {
    private var base: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        base = try ZipFixture.makeScratchDirectory()
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: base)
        try super.tearDownWithError()
    }

    /// A folder holding a manifest that names the extension and a real PNG icon.
    private func makeExtensionFolder(name: String) throws -> URL {
        let folder = base.appendingPathComponent("ext", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let manifest: [String: Any] = [
            "manifest_version": 3,
            "name": name,
            "version": "2.4.1",
            "icons": ["128": "icon-128.png"],
        ]
        let json = try JSONSerialization.data(withJSONObject: manifest, options: [.sortedKeys])
        try json.write(to: folder.appendingPathComponent("manifest.json"))
        try makePNG(side: 128).write(to: folder.appendingPathComponent("icon-128.png"))
        return folder
    }

    private func makePNG(side: Int) throws -> Data {
        let rep = try XCTUnwrap(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        return try XCTUnwrap(rep.representation(using: .png, properties: [:]))
    }

    func testReadsNameVersionAndIconFromAZip() throws {
        let folder = try makeExtensionFolder(name: "Reading Ruler")
        let archive = base.appendingPathComponent("reading-ruler.zip")
        try ZipFixture.zip(folder: folder, into: archive)

        let info = try XCTUnwrap(ExtensionInspector.inspectSync(path: archive.path))

        XCTAssertEqual(info.name, "Reading Ruler")
        XCTAssertEqual(info.version, "2.4.1")
        let icon = try XCTUnwrap(info.icon)
        XCTAssertTrue(icon.isValid)
    }

    func testFallsBackToTheFileNameWhenTheArchiveIsRefused() throws {
        let archive = base.appendingPathComponent("not-a-zip.zip")
        try Data("plain text".utf8).write(to: archive)

        let info = try XCTUnwrap(ExtensionInspector.inspectSync(path: archive.path))

        XCTAssertEqual(info.name, "not-a-zip")
        XCTAssertNil(info.icon)
        XCTAssertNil(info.version)
    }
}
