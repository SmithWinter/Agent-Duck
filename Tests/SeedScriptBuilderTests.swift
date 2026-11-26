import Foundation
import JavaScriptCore
import XCTest
@testable import Vibeduck

/// Checks the seed's text against JavaScriptCore: a value that goes into the seed
/// must come out of the script as the same value. Random inputs come from fixed
/// seeds, so a failure reproduces exactly.
final class SeedScriptBuilderTests: XCTestCase {

    // MARK: - Data literals

    func testJSLiteralEvaluatesBackToTheSameJSONForRandomValues() throws {
        var generator = RandomJSON(seed: 0x5EED_0001)
        let context = try makeContext()
        for index in 0..<400 {
            let text = generator.document()
            let literal = try XCTUnwrap(SeedScriptBuilder.jsLiteral(json: text),
                                        "case \(index) is strict JSON but was rejected: \(text)")
            let evaluated = try evaluate("JSON.stringify((\(literal)))", in: context)
            let expected = try canonical(text)
            XCTAssertEqual(try canonical(evaluated), expected, "case \(index): \(text)")
        }
    }

    func testJSLiteralRejectsWhatIsNotStrictJSON() {
        let rejected = ["01", "{a:1}", "[1,]", "{\"a\":1,}", "NaN", "'single'", "\"open",
                        "[1 2]", "{\"a\" 1}", "\"\\x41\"", "\"\u{01}\"", "1.", "+1", "[]x",
                        "\"\\ud800\"", ""]
        for text in rejected {
            XCTAssertNil(SeedScriptBuilder.jsLiteral(json: text), "accepted \(text.debugDescription)")
        }
    }

    func testJSLiteralAcceptsChromesNestingLimitAndNoDeeper() {
        let limit = 200
        let atLimit = String(repeating: "[", count: limit) + String(repeating: "]", count: limit)
        let beyond = String(repeating: "[", count: limit + 1) + String(repeating: "]", count: limit + 1)
        XCTAssertNotNil(SeedScriptBuilder.jsLiteral(json: atLimit))
        XCTAssertNil(SeedScriptBuilder.jsLiteral(json: beyond))
    }

    func testProtoKeyStaysAnOwnPropertyOfTheSeededObject() throws {
        let literal = try XCTUnwrap(SeedScriptBuilder.jsLiteral(json: #"{"__proto__": {"x": 1}, "a": true}"#))
        let context = try makeContext()
        let check = "(function (o) { return JSON.stringify(Object.keys(o)) + ' ' + (Object.getPrototypeOf(o) === Object.prototype); })(\(literal))"
        XCTAssertEqual(try evaluate(check, in: context), #"["__proto__","a"] true"#)
    }

    // MARK: - Strings

    func testJSStringEvaluatesBackToTheSameTextForRandomText() throws {
        var generator = RandomJSON(seed: 0x5EED_0002)
        let context = try makeContext()
        for _ in 0..<500 {
            try assertStringRoundTrips(generator.text(maxLength: 24), in: context)
        }
    }

    func testJSStringRoundTripsTheCharactersThatBreakScripts() throws {
        let context = try makeContext()
        let hard = ["</script>", "chrome-extension:", "chrome.scripting.ExecutionWorld.MAIN",
                    "importScripts(\"x.js\")", "import x from 'y';", "onClicked", "__proto__",
                    "\u{2028}\u{2029}", "line\nbreak\ttab\r", "emoji \u{1F986} 中文 tiếng Việt", ""]
        for text in hard {
            try assertStringRoundTrips(text, in: context)
        }
    }

    // MARK: - Seed text

    func testSeedIsNilWhenNothingCanBeWritten() {
        XCTAssertNil(SeedScriptBuilder.seed(for: ExtensionStorageSnapshot(local: [:], sync: [:])))
        XCTAssertNil(SeedScriptBuilder.seed(for: ExtensionStorageSnapshot(local: ["key": "not json"], sync: [:])))
    }

    func testSeedCarriesEachAreaAndTheMarker() throws {
        let seed = try XCTUnwrap(SeedScriptBuilder.seed(
            for: ExtensionStorageSnapshot(local: ["theme": "\"dark\""], sync: ["size": "3"])))
        XCTAssertTrue(seed.contains("Added by Vibeduck: this extension's saved settings, carried over from Chrome."))
        XCTAssertTrue(seed.contains(#""theme": "dark""#))
        XCTAssertTrue(seed.contains(#""size": 3"#))
    }

    func testSeedEmptiesTheAreaThatHasNothingToWrite() throws {
        let seed = try XCTUnwrap(SeedScriptBuilder.seed(
            for: ExtensionStorageSnapshot(local: [:], sync: ["size": "3"])))
        XCTAssertTrue(seed.contains("local: {}"))
    }

    // MARK: - Own-key prefixes

    func testSeedWritesWhenStorageHoldsOnlyOwnPrefixedKeys() throws {
        for prefix in ["__c2s", "__viaduct", "__vibeduck"] {
            let written = try runSeed(currentLocal: #"{"\#(prefix)Session": "1"}"#,
                                      seedLocal: ["theme": "\"dark\""])
            XCTAssertEqual(written, try canonical(#"{"theme":"dark"}"#),
                           "prefix \(prefix) must count as the converter's own bookkeeping")
        }
    }

    func testSeedSkipsWhenStorageHoldsAUserKey() throws {
        let written = try runSeed(currentLocal: #"{"__vibeduckSession": "1", "theme": "light"}"#,
                                  seedLocal: ["theme": "\"dark\""])
        XCTAssertEqual(written, "__none__")
    }

    func testSeedSkipsWhenOwnPrefixIsNotAtTheStart() throws {
        let written = try runSeed(currentLocal: #"{"x__vibeduck": "1"}"#,
                                  seedLocal: ["theme": "\"dark\""])
        XCTAssertEqual(written, "__none__")
    }

    /// The seed ships inside converted extensions, so its text must not carry the
    /// legacy converter's name as a literal; the runtime still matches the prefix.
    func testSeedTextDoesNotSpellTheLegacyConverterName() throws {
        let seed = try XCTUnwrap(SeedScriptBuilder.seed(
            for: ExtensionStorageSnapshot(local: ["theme": "\"dark\""], sync: [:])))
        XCTAssertFalse(seed.lowercased().contains("viaduct"),
                       "shipped seed script must not contain the legacy name")
    }

    /// Runs the seed against a mock `chrome.storage` whose local area currently
    /// holds `currentLocal`, and returns what the seed wrote ("__none__" if nothing).
    private func runSeed(currentLocal: String, seedLocal: [String: String]) throws -> String {
        let seed = try XCTUnwrap(SeedScriptBuilder.seed(
            for: ExtensionStorageSnapshot(local: seedLocal, sync: [:])))
        let context = try makeContext()
        try evaluate("""
            var written = null;
            var chrome = {
              storage: {
                local: {
                  get: function (keys, cb) { cb(\(currentLocal)); },
                  set: function (items, cb) { written = items; if (cb) cb(); },
                  remove: function () {}, clear: function () {}, getBytesInUse: function () {}
                },
                sync: {
                  get: function (keys, cb) { cb({}); },
                  set: function (items, cb) { if (cb) cb(); },
                  remove: function () {}, clear: function () {}, getBytesInUse: function () {}
                }
              },
              runtime: {}
            };
            """, in: context)
        try evaluate(seed, in: context)
        return try evaluate("written === null ? \"__none__\" : JSON.stringify(written)", in: context)
    }

    // MARK: - Helpers

    private func makeContext() throws -> JSContext {
        try XCTUnwrap(JSContext())
    }

    private func evaluate(_ script: String, in context: JSContext) throws -> String {
        context.exception = nil
        let value = context.evaluateScript(script)
        if let exception = context.exception {
            throw JavaScriptFailure(message: exception.toString() ?? "unknown error", script: script)
        }
        return try XCTUnwrap(value?.toString())
    }

    private func assertStringRoundTrips(_ text: String, in context: JSContext,
                                        file: StaticString = #filePath, line: UInt = #line) throws {
        let literal = SeedScriptBuilder.jsString(text)
        XCTAssertEqual(try evaluate("(\(literal))", in: context), text, file: file, line: line)
        // Inside the quotes, ASCII appears only as lowercase letters, digits, spaces
        // and escape sequences, which is what keeps the converter's text rewrites away.
        for scalar in literal.unicodeScalars.dropFirst().dropLast() where scalar.isASCII {
            let allowed = (0x61...0x7A).contains(scalar.value) || (0x30...0x39).contains(scalar.value)
                || scalar == " " || scalar == "\\"
            XCTAssertTrue(allowed, "unescaped \(scalar) in \(literal)", file: file, line: line)
        }
    }

    /// The JSON with sorted keys and Foundation's spelling, so texts for the same value compare equal.
    private func canonical(_ json: String) throws -> String {
        let object = try JSONSerialization.jsonObject(with: Data(json.utf8), options: [.fragmentsAllowed])
        let data = try JSONSerialization.data(withJSONObject: object,
                                              options: [.fragmentsAllowed, .sortedKeys, .withoutEscapingSlashes])
        return String(decoding: data, as: UTF8.self)
    }
}

private struct JavaScriptFailure: Error, CustomStringConvertible {
    let message: String
    let script: String
    var description: String { "JavaScript threw \"\(message)\" while evaluating \(script)" }
}

/// SplitMix64: a small generator whose sequence is fixed by its seed.
private struct SplitMix64: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// Random strict JSON from a fixed seed. The values are valid, but their spelling
/// varies: escapes, surrogate pairs, whitespace and number forms all change.
private struct RandomJSON {
    private var rng: SplitMix64

    init(seed: UInt64) { rng = SplitMix64(seed: seed) }

    /// A document: usually an object, the shape chrome.storage values take, and sometimes any value.
    mutating func document() -> String {
        roll(4) == 0 ? value(depth: 0) : object(depth: 0)
    }

    /// Text of up to `maxLength` characters, drawn from characters that need escaping.
    mutating func text(maxLength: Int) -> String {
        var scalars = String.UnicodeScalarView()
        for _ in 0..<roll(maxLength + 1) {
            scalars.append(Self.pool[roll(Self.pool.count)])
        }
        return String(scalars)
    }

    private static let pool: [Unicode.Scalar] = {
        var scalars = Array("abcxyzABCXYZ0189 ".unicodeScalars)
        scalars += (0x00...0x1F).map { Unicode.Scalar(UInt8($0)) }
        scalars += Array("\"\\/<>'$`{}".unicodeScalars)
        let extra: [UInt32] = [0x7F, 0xE9, 0x4E2D, 0x1F986, 0x2028, 0x2029, 0xFEFF, 0xFFFD]
        scalars += extra.compactMap { Unicode.Scalar($0) }
        return scalars
    }()

    private mutating func roll(_ upperBound: Int) -> Int {
        Int.random(in: 0..<upperBound, using: &rng)
    }

    private mutating func value(depth: Int) -> String {
        switch roll(depth >= 4 ? 4 : 6) {
        case 0: return "null"
        case 1: return roll(2) == 0 ? "true" : "false"
        case 2: return number()
        case 3: return quoted(text(maxLength: 12))
        case 4: return object(depth: depth + 1)
        default: return array(depth: depth + 1)
        }
    }

    private mutating func object(depth: Int) -> String {
        var seen = Set<String>()
        var members: [String] = []
        for _ in 0..<roll(5) {
            let key = roll(12) == 0 ? "__proto__" : text(maxLength: 8)
            guard seen.insert(key).inserted else { continue }
            let keyText = quoted(key)
            let separator = ws()
            members.append(keyText + separator + ":" + ws() + value(depth: depth))
        }
        return "{" + ws() + members.joined(separator: "," + ws()) + ws() + "}"
    }

    private mutating func array(depth: Int) -> String {
        var items: [String] = []
        for _ in 0..<roll(5) {
            items.append(value(depth: depth))
        }
        return "[" + ws() + items.joined(separator: "," + ws()) + ws() + "]"
    }

    private mutating func number() -> String {
        let magnitude: String
        switch roll(4) {
        case 0: magnitude = "0"
        case 1: magnitude = String(roll(100_000))
        case 2: magnitude = "\(roll(1_000)).\(roll(900) + 100)"
        default: magnitude = "\(roll(9) + 1)e\(roll(2) == 0 ? "+" : "-")\(roll(3) + 1)"
        }
        let negative = magnitude != "0" && roll(3) == 0
        return (negative ? "-" : "") + magnitude
    }

    private mutating func ws() -> String {
        ["", "", " ", "\n", "\t", "\r\n"][roll(6)]
    }

    private mutating func quoted(_ text: String) -> String {
        var out = "\""
        for scalar in text.unicodeScalars {
            out += encode(scalar)
        }
        return out + "\""
    }

    private mutating func encode(_ scalar: Unicode.Scalar) -> String {
        let v = scalar.value
        switch v {
        case 0x22: return "\\\""
        case 0x5C: return "\\\\"
        case 0x2F: return roll(2) == 0 ? "/" : "\\/"
        case 0x00..<0x20:
            let named: [UInt32: String] = [0x08: "\\b", 0x09: "\\t", 0x0A: "\\n", 0x0C: "\\f", 0x0D: "\\r"]
            if let escape = named[v], roll(2) == 0 { return escape }
            return String(format: "\\u%04x", v)
        case 0x10000...:
            guard roll(2) == 0 else { return String(Character(scalar)) }
            let rest = v - 0x10000
            let high = 0xD800 + (rest >> 10)
            let low = 0xDC00 + (rest & 0x3FF)
            return String(format: "\\u%04X\\u%04x", high, low)
        default:
            return roll(4) == 0 ? String(format: "\\u%04x", v) : String(Character(scalar))
        }
    }
}
