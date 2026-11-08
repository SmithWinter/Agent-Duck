import XCTest
@testable import Vibeduck

final class InputValidationTests: XCTestCase {
    private let validId = "abcdefghijklmnopabcdefghijklmnop"

    // MARK: - ChromeExtensionID

    func testWellFormedIdIsAccepted() {
        XCTAssertEqual(ChromeExtensionID(validId)?.rawValue, validId)
    }

    func testUppercaseIsRejected() {
        XCTAssertNil(ChromeExtensionID(validId.uppercased()))
    }

    func testLettersPastPAreRejected() {
        XCTAssertNil(ChromeExtensionID(String(repeating: "q", count: 32)))
        XCTAssertNil(ChromeExtensionID(String(repeating: "z", count: 32)))
    }

    func testWrongLengthIsRejected() {
        XCTAssertNil(ChromeExtensionID(""))
        XCTAssertNil(ChromeExtensionID(String(validId.dropLast())))
        XCTAssertNil(ChromeExtensionID(validId + "a"))
    }

    func testPathCharactersAreRejected() {
        XCTAssertNil(ChromeExtensionID("abcde/ghijklmnopabcdefghijklmnop"))
        XCTAssertNil(ChromeExtensionID("../../../../etc/passwd/abcdefgh"))
    }

    func testUrlEncodedTraversalIsRejected() {
        XCTAssertNil(ChromeExtensionID("%2e%2e%2f" + String(validId.prefix(23))))
        XCTAssertNil(ChromeExtensionID("%2E%2E%2F" + String(validId.prefix(23))))
    }

    func testNonAsciiWithTheRightCharacterCountIsRejected() {
        XCTAssertNil(ChromeExtensionID("é" + String(validId.dropFirst())))
    }

    // MARK: - VibeduckURLRequest

    func testInstallWithTokenAndNameParses() {
        let url = URL(string: "vibeduck://install?id=\(validId)&name=Duck%20Finder&token=t0k3n")!
        XCTAssertEqual(VibeduckURLRequest(url: url),
                       .install(ChromeExtensionID(validId)!, name: "Duck Finder", token: "t0k3n"))
    }

    func testInstallWithoutTokenHasNoToken() {
        let url = URL(string: "vibeduck://install?id=\(validId)")!
        XCTAssertEqual(VibeduckURLRequest(url: url),
                       .install(ChromeExtensionID(validId)!, name: nil, token: nil))
    }

    func testNameIsCleanedWithSafeName() {
        let url = URL(string: "vibeduck://install?id=\(validId)&name=../../Desktop/Report")!
        guard case let .install(_, name, _)? = VibeduckURLRequest(url: url) else {
            return XCTFail("expected an install request")
        }
        XCTAssertEqual(name, "DesktopReport")
        XCTAssertFalse(name?.contains("/") ?? true)
    }

    func testEmptyNameAndTokenAreDropped() {
        let url = URL(string: "vibeduck://install?id=\(validId)&name=&token=")!
        XCTAssertEqual(VibeduckURLRequest(url: url),
                       .install(ChromeExtensionID(validId)!, name: nil, token: nil))
    }

    func testRemoveParses() {
        let url = URL(string: "vibeduck://remove?id=\(validId)")!
        XCTAssertEqual(VibeduckURLRequest(url: url), .remove(ChromeExtensionID(validId)!))
    }

    func testInvalidOrMissingIdIsIgnored() {
        XCTAssertNil(VibeduckURLRequest(url: URL(string: "vibeduck://install")!))
        XCTAssertNil(VibeduckURLRequest(url: URL(string: "vibeduck://install?id=ABC")!))
        XCTAssertNil(VibeduckURLRequest(url: URL(string: "vibeduck://remove?id=ABC")!))
    }

    func testEncodedTraversalInIdIsIgnored() {
        let url = URL(string: "vibeduck://install?id=%2e%2e%2f%2e%2e%2fetc%2fpasswd")!
        XCTAssertNil(VibeduckURLRequest(url: url))
    }

    func testUnknownHostOrSchemeIsIgnored() {
        XCTAssertNil(VibeduckURLRequest(url: URL(string: "vibeduck://open?id=\(validId)")!))
        XCTAssertNil(VibeduckURLRequest(url: URL(string: "https://install?id=\(validId)")!))
    }

    // MARK: - Install authorization

    func testMatchingTokenRunsHeadless() {
        XCTAssertEqual(InstallAuthorization.decide(presentedToken: "abc", expectedToken: "abc"), .headless)
    }

    func testMissingTokenAsksFirst() {
        XCTAssertEqual(InstallAuthorization.decide(presentedToken: nil, expectedToken: "abc"), .confirm)
    }

    func testWrongTokenAsksFirst() {
        XCTAssertEqual(InstallAuthorization.decide(presentedToken: "abd", expectedToken: "abc"), .confirm)
    }

    func testNoExpectedTokenNeverRunsHeadless() {
        XCTAssertEqual(InstallAuthorization.decide(presentedToken: "", expectedToken: ""), .confirm)
    }

    func testUrlWithoutTokenGoesToConfirmAndUrlWithTokenGoesHeadless() {
        let expected = "5f0c2e9a1b7d4c3e8a6f0b1d2c3e4f5a"
        let bare = VibeduckURLRequest(url: URL(string: "vibeduck://install?id=\(validId)")!)
        let withToken = VibeduckURLRequest(url: URL(string: "vibeduck://install?id=\(validId)&token=\(expected)")!)
        guard case let .install(_, _, bareToken)? = bare,
              case let .install(_, _, presented)? = withToken else {
            return XCTFail("expected install requests")
        }
        XCTAssertEqual(InstallAuthorization.decide(presentedToken: bareToken, expectedToken: expected), .confirm)
        XCTAssertEqual(InstallAuthorization.decide(presentedToken: presented, expectedToken: expected), .headless)
    }

    func testGeneratedTokensAre128BitsOfHexAndDiffer() {
        let first = InstallAuthorization.makeToken()
        let second = InstallAuthorization.makeToken()
        XCTAssertEqual(first.count, 32)
        XCTAssertTrue(first.allSatisfy { $0.isHexDigit && !$0.isUppercase })
        XCTAssertNotEqual(first, second)
    }

    // MARK: - Failure codes

    func testFailureCodePrefersTheMostSpecificCause() {
        XCTAssertEqual(FailureCode.classify(needsXcode: true, needsAppleAccount: true, incompatible: true,
                                            failureSummary: "x", downloadFailureSummary: "x"), .xcode)
        XCTAssertEqual(FailureCode.classify(needsXcode: false, needsAppleAccount: true, incompatible: true,
                                            failureSummary: "x", downloadFailureSummary: "x"), .signing)
        XCTAssertEqual(FailureCode.classify(needsXcode: false, needsAppleAccount: false, incompatible: true,
                                            failureSummary: "x", downloadFailureSummary: "x"), .incompatible)
    }

    func testDownloadFailureOnlyCountsWhenItIsTheSameFailure() {
        XCTAssertEqual(FailureCode.classify(needsXcode: false, needsAppleAccount: false, incompatible: false,
                                            failureSummary: "download failed", downloadFailureSummary: "download failed"),
                       .network)
        XCTAssertEqual(FailureCode.classify(needsXcode: false, needsAppleAccount: false, incompatible: false,
                                            failureSummary: "Pick an extension first.", downloadFailureSummary: "download failed"),
                       .unknown)
        XCTAssertEqual(FailureCode.classify(needsXcode: false, needsAppleAccount: false, incompatible: false,
                                            failureSummary: nil, downloadFailureSummary: nil),
                       .unknown)
    }

    // MARK: - Migration manifests

    /// A scratch folder that is removed when the test ends.
    private func makeScratchDirectory() throws -> URL {
        let url = try ZipFixture.makeScratchDirectory()
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        return url
    }

    /// Builds an export the way `MigrationArchive.export` lays one out, with the
    /// manifest entries given as raw JSON, then zips it. A `sources/link` symlink
    /// to /etc/hosts is included to check that such a source never reaches the queue.
    private func makeExport(entries: String) throws -> URL {
        let work = try makeScratchDirectory()
        let root = work.appendingPathComponent("Vibeduck extensions", isDirectory: true)
        let sources = root.appendingPathComponent("sources", isDirectory: true)
        try FileManager.default.createDirectory(at: sources, withIntermediateDirectories: true)
        try "local".write(to: sources.appendingPathComponent("0.txt"), atomically: true, encoding: .utf8)
        try FileManager.default.createSymbolicLink(atPath: sources.appendingPathComponent("link").path,
                                                   withDestinationPath: "/etc/hosts")
        let manifest = #"{"format":1,"exported":"2026-11-07T00:00:00Z","extensions":[\#(entries)]}"#
        try manifest.write(to: root.appendingPathComponent("vibeduck-extensions.json"),
                           atomically: true, encoding: .utf8)
        let archive = work.appendingPathComponent("export.zip")
        try ZipFixture.run("/usr/bin/zip", in: work, ["-qry", "-y", archive.path, "Vibeduck extensions"])
        return archive
    }

    func testUnpackKeepsSafeEntriesAndDropsUnsafeOnes() throws {
        let entries = [
            // A store entry with no local source: kept, named by its store id.
            #"{"name":"Good","appName":"Good Duck","storeId":"\#(validId)"}"#,
            // A source that climbs out of the export: dropped.
            #"{"name":"Escape","appName":"Escape","source":"../../x"}"#,
            // An absolute source: dropped.
            #"{"name":"Absolute","appName":"Absolute","source":"/etc/hosts"}"#,
            // A malformed store id: dropped.
            #"{"name":"Bad id","appName":"Bad id","storeId":"ABC"}"#,
            // A local source with a traversal name: kept, with the name cleaned.
            #"{"name":"Local","appName":"../../Desktop/Report","source":"sources/0.txt"}"#,
            // A symlink that leads outside the export: dropped, since nothing else identifies it.
            #"{"name":"Link","appName":"Link","source":"sources/link"}"#,
        ].joined(separator: ",")
        let archive = try makeExport(entries: entries)
        let folder = try makeScratchDirectory()

        let unpacked = try MigrationArchive.unpack(archive, into: folder)

        XCTAssertEqual(unpacked.items.map(\.name), ["Good Duck", "DesktopReport"])
        XCTAssertEqual(unpacked.items.first?.storeId, validId)
        XCTAssertEqual(unpacked.items.first?.chromeId, validId)
    }

    func testMigrationEntryWithUnsafeSourceNeverCarriesAStoreIdThrough() throws {
        let entries = #"{"name":"Escape","appName":"Escape","storeId":"\#(validId)","source":"../../x"}"#
        let archive = try makeExport(entries: entries)
        let folder = try makeScratchDirectory()

        let unpacked = try MigrationArchive.unpack(archive, into: folder)

        XCTAssertTrue(unpacked.items.isEmpty, "an entry whose source escapes is rejected, even with a store id")
    }

    func testConfinedSourceStaysInsideTheExport() {
        let root = URL(fileURLWithPath: "/tmp/vibeduck-export-root", isDirectory: true)
        XCTAssertNotNil(MigrationArchive.confinedSource("sources/0.crx", under: root))
        XCTAssertNil(MigrationArchive.confinedSource("", under: root))
        XCTAssertNil(MigrationArchive.confinedSource("/etc/hosts", under: root))
        XCTAssertNil(MigrationArchive.confinedSource("../../x", under: root))
        XCTAssertNil(MigrationArchive.confinedSource("sources/../../x", under: root))
    }
}
