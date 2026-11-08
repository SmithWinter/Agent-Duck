import XCTest
@testable import Vibeduck

/// The four changelogs ship inside the app, and each has a section for the version
/// the app reports. The Sparkle notes and the What's New window read these files at
/// runtime, so a missing file or heading would show up only after a release.
final class ChangelogBundleTests: XCTestCase {
    private static let changelogs = ["CHANGELOG", "CHANGELOG.vi", "CHANGELOG.agent", "CHANGELOG.agent.vi"]

    /// The app bundle that hosts the tests, which holds the resources the app reads.
    private var appBundle: Bundle { Bundle(for: AppDelegate.self) }

    func testEveryChangelogIsBundled() {
        for name in Self.changelogs {
            XCTAssertNotNil(appBundle.url(forResource: name, withExtension: "md"),
                            "\(name).md is missing from the app bundle")
        }
    }

    func testEveryChangelogHasASectionForTheBundleVersion() throws {
        let version = try XCTUnwrap(appBundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)

        for name in Self.changelogs {
            let url = try XCTUnwrap(appBundle.url(forResource: name, withExtension: "md"),
                                    "\(name).md is missing from the app bundle")
            let text = try String(contentsOf: url, encoding: .utf8)
            let hasSection = text.split(separator: "\n").contains { line in
                guard line.hasPrefix("## ") else { return false }
                return line.dropFirst(3).split(separator: " ").first.map(String.init) == version
            }
            XCTAssertTrue(hasSection, "\(name).md has no '## \(version)' section")
        }
    }
}
