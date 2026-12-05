import XCTest
@testable import Vibeduck

/// The Vietnamese tables have to cover exactly the English ones, and no key or
/// value may still name the product by its old name: a key that doesn't match the
/// English source never resolves, so that string silently falls back to English.
final class LocalizationParityTests: XCTestCase {
    /// The localization sources, found from this file so the test reads the
    /// checked-in tables rather than whatever the last build copied.
    private static let folder = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("Resources/Localization", isDirectory: true)

    private static let oldProductName = "Vibeduck"

    func testGeneratedCopyTablesHaveTheSameKeysInBothLanguages() {
        for table in ["Copy", "CopyAgent"] {
            let english = entries(table, "en")
            let vietnamese = entries(table, "vi")
            XCTAssertFalse(english.isEmpty, "\(table).strings is empty")
            XCTAssertEqual(Set(english.keys).subtracting(vietnamese.keys).sorted(), [],
                           "\(table).strings keys missing from vi")
            XCTAssertEqual(Set(vietnamese.keys).subtracting(english.keys).sorted(), [],
                           "\(table).strings keys missing from en")
        }
    }

    func testInfoPlistStringsHaveTheSameKeysInBothLanguages() {
        let english = entries("InfoPlist", "en")
        let vietnamese = entries("InfoPlist", "vi")
        XCTAssertFalse(english.isEmpty, "InfoPlist.strings is empty")
        XCTAssertEqual(Set(english.keys), Set(vietnamese.keys))
    }

    func testVietnameseTablesDoNotUseTheOldProductName() {
        for table in ["Copy", "CopyAgent", "InfoPlist", "Localizable"] {
            let vietnamese = entries(table, "vi")
            XCTAssertFalse(vietnamese.isEmpty, "\(table).strings is empty")
            for (key, value) in vietnamese {
                XCTAssertFalse(key.contains(Self.oldProductName),
                               "\(table).strings key still names the old product: \(key)")
                XCTAssertFalse(value.contains(Self.oldProductName),
                               "\(table).strings value still names the old product: \(value)")
            }
        }
    }

    /// An `Int` interpolation makes `String(localized:)` look its text up under a key
    /// that spells the argument `%lld`; a table entry keyed with a narrower specifier
    /// never resolves, so the translation silently never renders. The literals gate
    /// compares keys by shape and cannot see the difference. `Int32` arguments really
    /// do use a bare `%d`, which is why this pins the count case instead of banning it.
    func testTheFixAllResultIsKeyedAsSwiftLooksItUp() {
        let vietnamese = entries("Localizable", "vi")
        XCTAssertFalse(vietnamese.isEmpty)

        let value = vietnamese["Fixed %lld extensions."]
        XCTAssertNotNil(value,
                        "an Int interpolation is looked up as %lld, so a %d key never resolves")
        XCTAssertEqual(value?.contains("%lld"), true,
                       "the value has to spell its Int argument the same way: \(value ?? "")")
    }

    // MARK: - Reading .strings

    private func entries(_ table: String, _ language: String) -> [String: String] {
        let url = Self.folder
            .appendingPathComponent("\(language).lproj", isDirectory: true)
            .appendingPathComponent("\(table).strings")
        guard let text = try? String(contentsOf: url, encoding: .utf8) else {
            XCTFail("cannot read \(url.path)")
            return [:]
        }
        var out: [String: String] = [:]
        for line in text.split(separator: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard trimmed.hasPrefix("\"") else { continue }
            guard let (key, value) = Self.pair(in: trimmed) else {
                XCTFail("cannot parse \(table).strings line: \(trimmed)")
                continue
            }
            out[key] = value
        }
        return out
    }

    /// Splits one `"key" = "value";` line into its two strings, unescaping both.
    private static func pair(in line: String) -> (String, String)? {
        let scalars = Array(line.unicodeScalars)
        var index = 0

        func readQuoted() -> String? {
            guard index < scalars.count, scalars[index] == "\"" else { return nil }
            index += 1
            var out = String.UnicodeScalarView()
            while index < scalars.count {
                let scalar = scalars[index]
                index += 1
                if scalar == "\\" {
                    guard index < scalars.count else { return nil }
                    out.append(scalars[index])
                    index += 1
                } else if scalar == "\"" {
                    return String(out)
                } else {
                    out.append(scalar)
                }
            }
            return nil
        }

        func skipSpaces() {
            while index < scalars.count, scalars[index] == " " || scalars[index] == "\t" {
                index += 1
            }
        }

        guard let key = readQuoted() else { return nil }
        skipSpaces()
        guard index < scalars.count, scalars[index] == "=" else { return nil }
        index += 1
        skipSpaces()
        guard let value = readQuoted() else { return nil }
        return (key, value)
    }
}
