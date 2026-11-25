import XCTest
@testable import Vibeduck

/// The ⌘K palette's filtering and registry invariants: the matcher is pure so
/// the list behaves the same however the query is typed.
final class CommandPaletteTests: XCTestCase {
    private func command(_ name: String, titleKey: String = "k.x") -> PaletteCommand {
        PaletteCommand(id: name, titleKey: titleKey, icon: "doc", isEnabled: { true }, run: {})
    }

    // MARK: - matches

    func testEmptyOrWhitespaceQueryMatchesEverything() {
        XCTAssertTrue(CommandRegistry.matches("Convert Extension…", query: ""))
        XCTAssertTrue(CommandRegistry.matches("Convert Extension…", query: "   "))
        XCTAssertTrue(CommandRegistry.matches("", query: "\n\t "))
    }

    func testMatchIsCaseInsensitiveSubstring() {
        XCTAssertTrue(CommandRegistry.matches("Re-sign All", query: "sign"))
        XCTAssertTrue(CommandRegistry.matches("Re-sign All", query: "RE-SIGN"))
        XCTAssertTrue(CommandRegistry.matches("Re-sign All", query: " all"))
        XCTAssertFalse(CommandRegistry.matches("Re-sign All", query: "fix"))
    }

    func testFilterUsesLocalizedTitlesNotKeys() {
        let commands = [command("a", titleKey: "k.a"), command("b", titleKey: "k.b")]
        let titles = ["a": "Convert Extension…", "b": "Open Settings"]
        let out = CommandRegistry.filter(commands, titles: titles, query: "settings")
        XCTAssertEqual(out.map(\.id), ["b"], "the filter matches the shown title, not the raw key")
    }

    func testFilterWithEmptyQueryReturnsAllInOrder() {
        let commands = [command("a"), command("b"), command("c")]
        XCTAssertEqual(CommandRegistry.filter(commands, titles: [:], query: "").map(\.id), ["a", "b", "c"])
    }

    // MARK: - Registry

    @MainActor
    func testRegistryCommandIDsAreUniqueAndComplete() {
        let commands = CommandRegistry.shared.commands
        XCTAssertGreaterThanOrEqual(commands.count, 8, "palette should list the app's real actions plus the settings pages")
        let ids = commands.map(\.id)
        XCTAssertEqual(Set(ids).count, ids.count, "a duplicate id breaks list identity and keyboard selection")
        for c in commands {
            XCTAssertFalse(c.titleKey.isEmpty, "\(c.id) has no copy key")
            XCTAssertFalse(c.icon.isEmpty, "\(c.id) has no icon")
        }
    }

    @MainActor
    func testRegistryTitlesResolveToCopyKeys() {
        // In the test host the bundle has no Copy.strings, so copy() falls back to
        // the key itself — which is exactly what proves every titleKey is a key,
        // not literal text that would bypass localization.
        for c in CommandRegistry.shared.commands {
            XCTAssertTrue(c.titleKey.contains("."), "\(c.id) title should be a copy key, got \(c.titleKey)")
        }
    }

    // MARK: - Copy tables

    func testPaletteKeysExistInEveryModeAndLanguage() throws {
        let folder = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Resources/Localization/copy", isDirectory: true)
        let data = try Data(contentsOf: folder.appendingPathComponent("copy-sheets.json"))
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: [String: [String: String]]])
        for key in ["palette.title", "palette.placeholder", "palette.no_results", "palette.menu.open", "palette.hint"] {
            let entry = try XCTUnwrap(json[key], "\(key) missing from copy-sheets.json")
            for mode in ["standard", "agent"] {
                for lang in ["en", "vi"] {
                    XCTAssertFalse(entry[mode]?[lang]?.isEmpty ?? true, "\(key) missing \(mode)/\(lang)")
                }
            }
        }
    }
}
