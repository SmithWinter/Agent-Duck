import XCTest
@testable import Vibeduck

/// Fetching a package from a plain web address. Every rule here runs before a
/// byte is written or a package is handed to the converter: a link that answers
/// with an HTML error page must fail here, not three steps into a build.
final class ExtensionDownloadTests: XCTestCase {
    private var scratch: URL!

    override func setUpWithError() throws {
        scratch = FileManager.default.temporaryDirectory
            .appendingPathComponent("vibeduck-download-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: scratch)
    }

    // MARK: - The address

    func testOnlyHttpAndHttpsAddressesAreFetched() {
        XCTAssertTrue(ExtensionDownload.isWebAddress(URL(string: "https://example.com/a.zip")!))
        XCTAssertTrue(ExtensionDownload.isWebAddress(URL(string: "http://example.com/a.crx")!))
        XCTAssertFalse(ExtensionDownload.isWebAddress(URL(string: "file:///Users/someone/a.zip")!))
        XCTAssertFalse(ExtensionDownload.isWebAddress(URL(string: "vibeduck://install/abc")!))
    }

    /// The scheme is what decides; its case is not something the user types on
    /// purpose.
    func testAnUpperCasedSchemeIsStillAWebAddress() {
        XCTAssertTrue(ExtensionDownload.isWebAddress(URL(string: "HTTPS://example.com/a.zip")!))
    }

    func testAnAddressWithoutAHostIsRefused() {
        XCTAssertFalse(ExtensionDownload.isWebAddress(URL(string: "https:///a.zip")!))
    }

    // MARK: - The bytes

    func testAZipIsRecognisedByItsLeadingBytes() throws {
        let file = try write("package.zip", Data([0x50, 0x4B, 0x03, 0x04, 0x00]))
        XCTAssertEqual(ExtensionDownload.kind(ofFileAt: file), .zip)
    }

    func testACrxIsRecognisedByItsMagic() throws {
        let file = try write("package.crx", Data("Cr24".utf8) + Data([0x02, 0x00, 0x00, 0x00]))
        XCTAssertEqual(ExtensionDownload.kind(ofFileAt: file), .crx)
    }

    func testAnHtmlPageIsNotAPackage() throws {
        let file = try write("page.zip", Data("<!DOCTYPE html>".utf8))
        XCTAssertNil(ExtensionDownload.kind(ofFileAt: file))
    }

    func testATruncatedFileIsNotAPackage() throws {
        let file = try write("short.zip", Data([0x50, 0x4B]))
        XCTAssertNil(ExtensionDownload.kind(ofFileAt: file))
    }

    func testAMissingFileIsNotAPackage() {
        XCTAssertNil(ExtensionDownload.kind(ofFileAt: scratch.appendingPathComponent("absent.zip")))
    }

    // MARK: - The name it is written under

    func testTheNameKeepsOneComponentAndTakesTheBytesExtension() {
        let url = URL(string: "https://example.com/files/../evil.zip")!
        XCTAssertEqual(ExtensionDownload.fileName(suggested: nil, url: url, kind: .crx), "evil.crx")
    }

    /// A server that names the download is believed over the link's own path, and
    /// the extension follows the bytes rather than the name.
    func testTheSuggestedNameWinsAndIsRetitled() {
        let url = URL(string: "https://example.com/download")!
        XCTAssertEqual(ExtensionDownload.fileName(suggested: "uBlock-Origin.crx", url: url, kind: .zip),
                       "uBlock-Origin.zip")
    }

    func testALinkThatNamesNothingFallsBackToTheDefaultName() {
        let url = URL(string: "https://example.com/")!
        XCTAssertEqual(ExtensionDownload.fileName(suggested: nil, url: url, kind: .zip), "extension.zip")
    }

    /// `SafeName`'s own fallback means the component held nothing usable, so the
    /// suggestion is skipped rather than written from a name that is only separators.
    func testAnUnusableSuggestionFallsThroughToTheLink() {
        let url = URL(string: "https://example.com/releases/theme.zip")!
        XCTAssertEqual(ExtensionDownload.fileName(suggested: "///", url: url, kind: .zip), "theme.zip")
    }

    // MARK: - Helpers

    private func write(_ name: String, _ data: Data) throws -> URL {
        let url = scratch.appendingPathComponent(name)
        try data.write(to: url)
        return url
    }
}
