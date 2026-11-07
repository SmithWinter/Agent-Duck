import XCTest
@testable import Vibeduck

final class SafariSettingsTests: XCTestCase {
    private var scratch: URL!

    override func setUpWithError() throws {
        scratch = FileManager.default.temporaryDirectory
            .appendingPathComponent("safari-settings-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: scratch)
    }

    func testFindsTheBundleIdOfTheExtensionInsideAHostApp() throws {
        let host = scratch.appendingPathComponent("Host.app", isDirectory: true)
        let appex = host.appendingPathComponent("Contents/PlugIns/Host Extension.appex", isDirectory: true)
        try writeInfoPlist(bundleId: "com.example.host.Extension", into: appex)

        XCTAssertEqual(SafariSettings.extensionId(inHostApp: host.path), "com.example.host.Extension")
    }

    func testHostAppWithoutAnExtensionHasNoBundleId() throws {
        let host = scratch.appendingPathComponent("Plain.app", isDirectory: true)
        try FileManager.default.createDirectory(
            at: host.appendingPathComponent("Contents", isDirectory: true),
            withIntermediateDirectories: true)

        XCTAssertNil(SafariSettings.extensionId(inHostApp: host.path))
    }

    private func writeInfoPlist(bundleId: String, into bundle: URL) throws {
        let contents = bundle.appendingPathComponent("Contents", isDirectory: true)
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        let plist: [String: Any] = ["CFBundleIdentifier": bundleId, "CFBundlePackageType": "XPC!"]
        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try data.write(to: contents.appendingPathComponent("Info.plist"))
    }
}
