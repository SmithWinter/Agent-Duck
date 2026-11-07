import CryptoKit
import XCTest
@testable import Vibeduck

/// The pinned-engine integrity check and the semver ordering edges that the
/// install tests do not reach on their own.
final class CLIUpdaterTests: XCTestCase {
    private var scratch: URL!

    override func setUpWithError() throws {
        scratch = FileManager.default.temporaryDirectory
            .appendingPathComponent("cli-updater-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: scratch)
    }

    private func write(_ bytes: [UInt8], named name: String = "viaduct.tgz") throws -> URL {
        let url = scratch.appendingPathComponent(name)
        try Data(bytes).write(to: url)
        return url
    }

    private func sha512Pin(of bytes: [UInt8]) -> String {
        "sha512-" + Data(SHA512.hash(data: Data(bytes))).base64EncodedString()
    }

    // MARK: - verifyIntegrity

    func testMatchingDigestPasses() throws {
        let bytes: [UInt8] = Array("engine tarball".utf8)
        let url = try write(bytes)
        XCTAssertNoThrow(try CLIUpdater.verifyIntegrity(fileAt: url, expected: sha512Pin(of: bytes), version: "1.0.0"))
    }

    func testDigestOfADifferentFileIsRefused() throws {
        let url = try write(Array("tampered".utf8))
        let pin = sha512Pin(of: Array("original".utf8))
        XCTAssertThrowsError(try CLIUpdater.verifyIntegrity(fileAt: url, expected: pin, version: "1.0.0")) { error in
            guard case CLIUpdater.UpdateError.integrity(let message)? = error as? CLIUpdater.UpdateError else {
                return XCTFail("expected an integrity error, got \(error)")
            }
            XCTAssertTrue(message.contains("does not match the pinned sha512"))
            XCTAssertTrue(message.contains("1.0.0"))
        }
    }

    func testOtherHashAlgorithmsAreNotAcceptedAsAPin() throws {
        let bytes: [UInt8] = Array("engine tarball".utf8)
        let url = try write(bytes)
        let sha256 = "sha256-" + Data(SHA256.hash(data: Data(bytes))).base64EncodedString()
        XCTAssertThrowsError(try CLIUpdater.verifyIntegrity(fileAt: url, expected: sha256, version: "2.0.0")) { error in
            guard case CLIUpdater.UpdateError.integrity(let message)? = error as? CLIUpdater.UpdateError else {
                return XCTFail("expected an integrity error, got \(error)")
            }
            XCTAssertTrue(message.contains("unrecognized pin"))
        }
    }

    func testPinWithTheWrongDigestLengthIsRefused() throws {
        let url = try write(Array("x".utf8))
        // A SHA-256 digest's worth of base64 under the sha512 prefix.
        let shortDigest = "sha512-" + Data(repeating: 7, count: 32).base64EncodedString()
        XCTAssertThrowsError(try CLIUpdater.verifyIntegrity(fileAt: url, expected: shortDigest, version: "1.0.0")) { error in
            guard case CLIUpdater.UpdateError.integrity? = error as? CLIUpdater.UpdateError else {
                return XCTFail("expected an integrity error, got \(error)")
            }
        }
    }

    func testPinThatIsNotBase64IsRefused() throws {
        let url = try write(Array("x".utf8))
        XCTAssertThrowsError(try CLIUpdater.verifyIntegrity(fileAt: url, expected: "sha512-!!!not-base64!!!", version: "1.0.0")) { error in
            guard case CLIUpdater.UpdateError.integrity? = error as? CLIUpdater.UpdateError else {
                return XCTFail("expected an integrity error, got \(error)")
            }
        }
    }

    func testMissingTarballThrowsInsteadOfPassing() {
        let missing = scratch.appendingPathComponent("never-downloaded.tgz")
        XCTAssertThrowsError(try CLIUpdater.verifyIntegrity(fileAt: missing,
                                                            expected: sha512Pin(of: []),
                                                            version: "1.0.0"))
    }

    // MARK: - semverLess edges not covered by EngineInstallTests

    func testEqualVersionsAreNotLessThanEachOther() {
        XCTAssertFalse(CLIUpdater.semverLess("1.2.3", "1.2.3"))
        XCTAssertFalse(CLIUpdater.semverLess("1.2.3-rc.1", "1.2.3-rc.1"))
    }

    func testMissingCoreComponentsCountAsZero() {
        XCTAssertFalse(CLIUpdater.semverLess("1.2", "1.2.0"))
        XCTAssertFalse(CLIUpdater.semverLess("1.2.0", "1.2"))
        XCTAssertTrue(CLIUpdater.semverLess("1.2", "1.2.1"))
    }

    func testNumericPrereleaseIdentifiersCompareAsNumbers() {
        XCTAssertTrue(CLIUpdater.semverLess("1.0.0-rc.2", "1.0.0-rc.10"))
        XCTAssertFalse(CLIUpdater.semverLess("1.0.0-rc.10", "1.0.0-rc.2"))
    }

    func testNumericPrereleaseIdentifierSortsBelowAlphanumeric() {
        XCTAssertTrue(CLIUpdater.semverLess("1.0.0-1", "1.0.0-alpha"))
        XCTAssertFalse(CLIUpdater.semverLess("1.0.0-alpha", "1.0.0-1"))
    }

    func testLongerPrereleaseListWinsATie() {
        XCTAssertTrue(CLIUpdater.semverLess("1.0.0-alpha", "1.0.0-alpha.1"))
        XCTAssertFalse(CLIUpdater.semverLess("1.0.0-alpha.1", "1.0.0-alpha"))
    }

    func testBuildMetadataDoesNotChangeOrdering() {
        XCTAssertFalse(CLIUpdater.semverLess("1.2.0+a", "1.2.0+b"))
        XCTAssertFalse(CLIUpdater.semverLess("1.2.0+b", "1.2.0+a"))
    }
}
