import XCTest
@testable import Vibeduck

/// The name a Shortcuts hand-off is written under comes from the shortcut, so it
/// must never be able to point the write outside the temporary folder.
final class ShortcutFileNameTests: XCTestCase {
    func testTraversalKeepsOnlyTheLastComponent() {
        XCTAssertEqual(ShortcutFileName.sanitized("../../evil.zip"), "evil.zip")
        XCTAssertEqual(ShortcutFileName.sanitized("/etc/passwd"), "passwd")
        XCTAssertEqual(ShortcutFileName.sanitized("a/b/c.zip"), "c.zip")
    }

    func testEmptyDotAndDotDotFallBack() {
        for raw in ["", ".", "..", "../..", "/"] {
            XCTAssertEqual(ShortcutFileName.sanitized(raw), ShortcutFileName.fallback,
                           "input \(raw.debugDescription)")
        }
    }

    func testOrdinaryNameIsKept() {
        XCTAssertEqual(ShortcutFileName.sanitized("uBlock-Origin.zip"), "uBlock-Origin.zip")
        XCTAssertEqual(ShortcutFileName.sanitized("My Ext.crx"), "My Ext.crx")
    }

    func testResultIsOneComponentWithNoLeadingDot() {
        for raw in ["../../x", ".hidden", "a/b", "...", " . . y"] {
            let name = ShortcutFileName.sanitized(raw)
            XCTAssertFalse(name.contains("/"), "separator left in \(raw.debugDescription)")
            XCTAssertFalse(name.hasPrefix("."), "leading dot left in \(raw.debugDescription)")
            XCTAssertFalse(name.isEmpty, "empty name for \(raw.debugDescription)")
        }
    }

    func testDestinationStaysInsideTheTemporaryFolder() {
        let folder = URL(fileURLWithPath: "/tmp/vibeduck-shortcut-ABC", isDirectory: true)
        // A backslash is an ordinary character on macOS, so it is kept as part of
        // one component rather than treated as a separator.
        for raw in ["../../evil.zip", "/etc/passwd", "..", ".", "", "a/../../b.zip", "..\\..\\evil.zip"] {
            let destination = folder.appendingPathComponent(ShortcutFileName.sanitized(raw))
            XCTAssertEqual(destination.deletingLastPathComponent().standardizedFileURL.path,
                           folder.path,
                           "\(raw.debugDescription) escaped the temporary folder")
        }
    }
}
